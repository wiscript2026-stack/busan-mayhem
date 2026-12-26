"""A shoulder-length card groom for the photographer's beanie and asymmetric coat.

Work in metres in the scan's +Y-forward frame. Fit the groom to the measured
outer surface, then comb a separate set of locks from the hat rim to the coat.
"""
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, gaussian_filter1d
from scipy.interpolate import PchipInterpolator, RegularGridInterpolator
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree


# Root azimuth, middle azimuth, tip azimuth, tip height in metres. Zero faces
# the nape. The model's left section falls forward, the right sits behind the ear.
LOCKS = np.array([
    [-99,-107,-136,1.252], [-93,-99,-127,1.232], [-87,-94,-116,1.248],
    [-82,-89,-103,1.265], [-77,-84,-85,1.306], [-72,-76,-71,1.254],
    [-66,-68,-63,1.224], [-58,-61,-56,1.232], [-49,-49,-46,1.208],
    [-38,-40,-36,1.208], [-27,-28,-25,1.193], [-15,-17,-13,1.186],
    [-3,-4,-2,1.191], [10,10,12,1.195], [22,22,23,1.202],
    [35,37,35,1.201], [46,46,47,1.221], [56,54,55,1.229],
    [64,59,57,1.251], [70,66,63,1.313], [79,80,78,1.352],
    [88,91,96,1.340], [97,98,105,1.346], [101,102,108,1.360],
])
AXIS = np.array([-.013, -.023])


def unit(v):
    return v / np.maximum(1.e-10, np.linalg.norm(v, axis=-1, keepdims=True))


def polar(pos):
    x, y = (pos[:, :2] - AXIS).T
    return np.degrees(np.arctan2(x, -y)), np.hypot(x, y)


def isolate(pos, faces, uv, corners, diffuse):
    """Combine anatomical limits, diffuse pigment and connected surface votes."""
    image = np.asarray(Image.open(diffuse).resize((2048,2048), Image.Resampling.LANCZOS))
    samples = []
    for weights in ((1/3,1/3,1/3),(.62,.19,.19),(.19,.62,.19),(.19,.19,.62)):
        p = np.einsum("t,nth->nh", weights, uv[corners])
        ix, iy = np.clip((p * 2048).astype(int), 0, 2047).T
        samples.append(image[iy, ix])
    r, g, b = np.median(samples, axis=0).T
    center = pos[faces].mean(axis=1)
    x, y, z = center.T
    angle, radius = polar(center)
    anatomy = ((z > 1.169) & (z < 1.551) & (y < .111) & (abs(x+.013) < .215)
               & (abs(angle) < np.where((z < 1.412) & (x < -.06), 147., 127.))
               & ~((angle > 65) & (z < 1.330))
               & ~((abs(angle) > 78) & (z < 1.405) & (radius < .057)))
    brown = (r-g > np.maximum(3., .097*r)) & (r-b > np.maximum(7., .152*r))
    strong = anatomy & brown & (r < 146) & (g < 109)
    rows = np.repeat(np.arange(len(faces)),3)
    face_vert = coo_matrix((np.ones(len(rows)),(rows,faces.ravel())),
                           shape=(len(faces),len(pos))).tocsr()
    neighbors = face_vert @ face_vert.T
    degree = np.asarray(neighbors.sum(axis=1)).ravel()
    votes = strong.astype(float)
    for _ in range(4):
        wave = (neighbors @ votes) / degree
        votes = np.where(anatomy, .35*strong+.65*wave, 0)
    candidate = anatomy & ((votes > .46) | ((votes > .24) & brown & (g < 109)))
    # Remove isolated dark coat seams and shadows in the ears.
    graph = neighbors[candidate][:,candidate]
    _, component = connected_components(graph, directed=False)
    allowed = np.bincount(component)[component] >= 38
    selected = np.zeros(len(faces), dtype=bool)
    selected[np.flatnonzero(candidate)[allowed]] = True
    return selected


def relax(pos, faces, selected):
    """Flatten the scan's fused creases underneath the cards, pinning the seam."""
    hair = faces[selected]
    rows = hair[:,[0,1,2,1,2,0]].ravel()
    cols = hair[:,[1,2,0,0,1,2]].ravel()
    adjacency = coo_matrix((np.ones(len(rows)),(rows,cols)),shape=(len(pos),len(pos))).tocsr()
    degree = np.asarray(adjacency.sum(axis=1)).ravel()
    movable = degree > 0
    movable[faces[~selected].ravel()] = False
    result = pos.copy()
    denominator = np.maximum(1,degree[:,None])
    for _ in range(50):
        average = (adjacency @ result) / denominator
        result[movable] += .65*(average[movable]-result[movable])
    return result


def root_height(angle):
    angles = [-105,-90,-75,-55,-30,0,32,55,74,89,104]
    heights = [1.528,1.516,1.495,1.476,1.466,1.463,1.466,1.481,1.502,1.523,1.541]
    return np.interp(angle, angles, heights)


def comb_angle(root, middle, end, t):
    # Quadratic through the three guide stations, with a shallow S-bend shared
    # by neighbouring locks. Use the same flow for the scanned underlayer.
    control = 2*middle-(root+end)*.5
    sweep = root*(1-t)**2+2*control*t*(1-t)+end*t*t
    # Guide the long front section along the shoulder, outside the folded lapel.
    sweep += 12*np.clip((-root-64)/32,0,1)*t**1.65
    return sweep + 2.5*np.sin(np.pi*t)*np.sin(2*np.pi*t+np.radians(root*2.3))


def tuck_at_ear(angle, height):
    weight = np.clip((abs(angle)-63)/32,0,1)*np.clip((height-1.444)/.048,0,1)
    under_left_ear = np.clip((-angle-56)/28,0,1)*np.clip((height-1.457)/.035,0,1)
    return angle - np.sign(angle)*20*weight + 16*under_left_ear


class ShoulderClearance:
    """Outermost radial intersection of the rebuilt shoulder with each guide ray."""
    def __init__(self, pos, cloth):
        from scipy.ndimage import distance_transform_edt, maximum_filter
        az = np.arange(-161.,-59.9,.5)
        height = np.arange(1.151,1.403,.0015)
        table = np.full((len(az),len(height)),-np.inf)
        angle, _ = polar(pos)
        a = angle[cloth]
        z = pos[cloth,2]
        rows = ((a.max(1)>az[0]) & (a.min(1)<az[-1]) & (np.ptp(a,axis=1)<90)
                & (z.max(1)>height[0]) & (z.min(1)<height[-1]))
        for face in cloth[rows]:
            tri = pos[face].astype(float)
            angles = angle[face]
            ia = np.arange(np.searchsorted(az,angles.min()),np.searchsorted(az,angles.max(),side="right"))
            iz = np.arange(np.searchsorted(height,tri[:,2].min()),np.searchsorted(height,tri[:,2].max(),side="right"))
            if not len(ia) or not len(iz):
                continue
            i,j = np.meshgrid(ia,iz,indexing="ij")
            rad = np.radians(az[i])
            dx,dy = np.sin(rad),-np.cos(rad)
            u,v = tri[1]-tri[0],tri[2]-tri[0]
            n = np.cross(u,v)
            den = n[0]*dx+n[1]*dy
            good = abs(den)>1.e-11
            numerator = n[0]*(tri[0,0]-AXIS[0])+n[1]*(tri[0,1]-AXIS[1])+n[2]*(tri[0,2]-height[j])
            distance = numerator/np.where(good,den,1)
            delta = np.stack((AXIS[0]+distance*dx-tri[0,0],AXIS[1]+distance*dy-tri[0,1],height[j]-tri[0,2]),axis=-1)
            nn = max(n@n,1.e-20)
            b,c = (np.cross(delta,v)@n)/nn,(np.cross(u,delta)@n)/nn
            good &= (b>=-1.e-6)&(c>=-1.e-6)&(b+c<=1.000001)&(distance>.050)&(distance<.255)
            table[i[good],j[good]] = np.maximum(table[i[good],j[good]],distance[good])
        missing = ~np.isfinite(table)
        distance, nearest = distance_transform_edt(missing,sampling=(.00125,.0015),return_indices=True)
        table = table[tuple(nearest)]
        # Span holes below the hem only locally. The free-hanging end otherwise
        # inherits the preceding groom guide rather than snapping to the torso.
        # A guide segment spans about a centimetre. Reserve the greater radius
        # around grazing hits so straight segments and the interior of a wide card
        # also pass outside the shoulder, between projected control points.
        swept = maximum_filter(table,size=(9,11),mode="nearest")
        swept = np.maximum(swept,gaussian_filter(swept,(1.25,1.35)))
        table = swept*np.clip(1-(distance-.011)/.019,0,1)
        self.contact = RegularGridInterpolator((az,height),table,bounds_error=False,fill_value=0.)

    def clear(self, points, gap):
        p = points.reshape(-1,3)
        a,r = polar(p)
        active = (a>-161)&(a<-60)&(p[:,2]>1.151)&(p[:,2]<1.402)
        if np.any(active):
            minimum = self.contact(np.column_stack((a[active],p[active,2]))) + gap
            factor = np.maximum(1,minimum/np.maximum(r[active],.001))
            p[active,:2] = AXIS+(p[active,:2]-AXIS)*factor[:,None]
        return points


class HairSurface:
    def __init__(self, pos, faces, selected, coat, garment_pos):
        self.shoulder = ShoulderClearance(garment_pos,faces[coat])
        garment = garment_pos[faces[coat]]
        middle = garment.mean(axis=1)
        self.collar = garment[(abs(middle[:,0])<.15)&(middle[:,1]<.093)
                              &(middle[:,2]>1.29)&(middle[:,2]<1.435)]
        centers = pos[faces].mean(axis=1)
        angle, radius = polar(centers)
        azimuth = np.linspace(-150,132,142)
        heights = np.linspace(1.155,1.553,101)
        aa, zz = np.meshgrid(azimuth, heights, indexing="ij")
        query = np.column_stack((np.radians(aa.ravel())*.123, zz.ravel()))
        coords = np.column_stack((np.radians(angle)*.123, centers[:,2]))
        def envelope(eligible, percentile):
            tree = cKDTree(coords[eligible])
            _, idx = tree.query(query, k=48, workers=4)
            return np.percentile(radius[eligible][idx],percentile,axis=1).reshape(aa.shape)
        hair = envelope(selected,85)
        torso = ((centers[:,2] > 1.13) & (centers[:,2] < 1.38) & (radius < .25)
                 & (centers[:,1] < .123))
        coat = envelope(torso,80)
        below = np.clip((1.357-zz)/.05,0,1)
        hair += below*np.clip(coat-hair,0,.011)
        def grid(field):
            return RegularGridInterpolator((azimuth,heights),field,bounds_error=False,fill_value=None)
        self.radius = grid(gaussian_filter(hair,(2.20,3.45)))
        # The ears project out of the hairline. The hat and the skin occlude
        # the roots wherever the original outer surface is visible in this scan.
        protected = (~selected & (centers[:,2]>1.434) & (centers[:,2]<1.598)
                     & (radius<.157) & (radius>.052) & (abs(angle)<150))
        distances, ids = cKDTree(coords[protected]).query(query,k=7,workers=4)
        cover = np.percentile(radius[protected][ids],70,axis=1).reshape(aa.shape)
        distance = distances[:,3].reshape(aa.shape)
        confidence = (np.clip((.013-distance)/.009,0,1)
                      * np.clip((cover-hair+.020)/.014,0,1)
                      * np.clip((zz-1.435)/.016,0,1))
        self.cover = grid(gaussian_filter(cover,(.70,.70)))
        self.cover_weight = grid(gaussian_filter(confidence,(.60,.55)))

    def project(self, angle, height, lift):
        samples = np.column_stack((angle,height))
        r = self.radius(samples) + lift
        r += np.clip(self.cover_weight(samples),0,1)*np.minimum(0,self.cover(samples)-.009-r)
        a = np.radians(angle)
        return np.column_stack((AXIS[0]+r*np.sin(a), AXIS[1]-r*np.cos(a), height))


def underlayer(pos, faces, normals, selected):
    vertices, indices = np.unique(faces[selected], return_inverse=True)
    verts = pos[vertices]
    angle, _ = polar(verts)
    # Invert the forward comb for UVs. A constant U follows a lock as it drapes
    # over the shoulder, so the hair shader has a root-to-tip tangent even here.
    z = verts[:,2]
    roots, mids, ends, tips = LOCKS.T
    hs = root_height(roots)
    heights = np.linspace(1.16,1.56,161)
    corrected = np.empty(len(z))
    indices_z = np.clip(np.rint((z-heights[0])/(heights[1]-heights[0])).astype(int),0,len(heights)-1)
    for j in np.unique(indices_z):
        t = np.clip((hs-heights[j])/(hs-tips),0,1)
        a = comb_angle(roots,mids,ends,t)
        order = np.argsort(a)
        sel = indices_z == j
        corrected[sel] = np.interp(angle[sel],a[order],roots[order])
        corrected[sel] += np.minimum(0,angle[sel]-a.min())+np.maximum(0,angle[sel]-a.max())
    u = (np.radians(corrected)+1.91)*.122/(8*.022)
    v = np.clip((1.555-z)/.400,.008,.985)
    return verts, normals[vertices], np.column_stack((u,v)), indices.reshape(-1,3)


def make_cards(surface, layers):
    rng = np.random.default_rng(3928)
    verts, norms, uvs, faces = [], [], [], []
    # Foundation coverage, broken-up outer locks, then fine, separated edge hairs.
    for layer in layers:
        count = (60,65,39,27)[layer]
        roots = np.linspace(-97.8,100.0,count)+rng.uniform(-.6,.6,count)
        for i, root in enumerate(roots):
            mid, end, tip = [np.interp(root,LOCKS[:,0],a) for a in LOCKS.T[1:]]
            start = root_height(root)+rng.uniform(.0,.006)
            spread = [.007,.011,.015,.021][layer]
            tip += rng.uniform(-spread,spread) - [.012,.018,.017,.014][layer]
            t = np.linspace(0,1,24)
            height = start + (tip-start)*t
            phase = rng.uniform(0,2*np.pi)
            angle = comb_angle(root,mid,end,t)
            angle += (rng.uniform(-2.1,2.1)*t+np.sin(2*np.pi*t+phase)*np.sin(np.pi*t)
                      * [1.7,2.5,3.1,4.5][layer])
            angle = tuck_at_ear(angle,height)
            flare = np.sin(np.pi*t)**.8
            lift = [-.0045,-.003,-.001,.0005][layer]+.0016*np.sin(2*np.pi*t+phase)
            lift = lift - .013*np.exp(-t/.075) + ([.0018,.0025,.005,.008][layer])*flare
            lift -= .002*np.clip((t-.87)/.13,0,1)
            center = surface.project(angle,height,lift)
            direction = unit(np.gradient(center,axis=0))
            a = np.radians(angle)
            radial = np.column_stack((np.sin(a),-np.cos(a),np.zeros_like(t)))
            across = unit(np.cross(radial,direction))
            outward = unit(np.cross(direction,across))
            width = [.017,.0125,.006,.0021][layer]*rng.uniform(.70,1.30)
            widths = width*(.62+.52*np.sin(.86*np.pi*t))*(1-.48*t**4)
            tile = rng.integers(0,6) if layer < 2 else rng.integers(6,8)
            base = len(verts)
            transverse = np.linspace(-1,1,5) if layer<2 else np.array([-1.,0.,1.])
            for j,s in enumerate(t):
                for p in transverse:
                    ridge = (.12*(1-p*p)+.052*p*np.sin(phase+s*7))*widths[j]
                    verts.append(center[j]+across[j]*(p*widths[j]*.5)+outward[j]*ridge)
                    norms.append(unit(outward[j]+across[j]*(.48*p)))
                    uvs.append(((tile+.012+.976*(p+1)*.5)/8, .002+.996*s))
            stride = len(transverse)
            for j in range(len(t)-1):
                for k in range(stride-1):
                    n = base+j*stride+k
                    faces.extend(((n,n+stride,n+1),(n+1,n+stride,n+stride+1)))
    verts = surface.shoulder.clear(np.asarray(verts),.0028)
    return verts,np.asarray(norms),np.asarray(uvs),np.asarray(faces)


def inner_strands(surface, knots):
    """Short layers behind both ears bridge the hollow above the clavicles."""
    rng = np.random.default_rng(1907)
    heights = [1.307,1.337,1.360,1.382,1.405,1.434,1.470]
    # Sideways and forward offsets measured across the inner hair of this pose.
    # The guides hang across the recess and turn outward before the coat opens.
    guides = (
        (-1, [.076,.063,.048,.047,.049,.054,.063], [-.013,-.022,-.029,-.032,-.034,-.044,-.053], 1.324),
        ( 1, [.057,.043,.042,.041,.041,.045,.052], [ .026, .024, .020, .017, .015, .000,-.018], 1.351))
    sample = np.linspace(0,1,knots)[None,:]
    count = 48
    strands, finishes = [],[]
    collar=surface.collar
    collar_tree=cKDTree(collar.mean(axis=1))

    def trim_at_first_contact(curves):
        # These hairs hang inside the open lapel. A radial constraint against
        # its outside would push them sideways across several centimetres.
        root,delta=curves[:,:-1],np.diff(curves,axis=1)
        near=collar[collar_tree.query(root+delta*.5,k=20,workers=4)[1]]
        a,b=near[:,:,:,1]-near[:,:,:,0],near[:,:,:,2]-near[:,:,:,0]
        normal=np.cross(a,b)
        ray=delta[:,:,None,:]
        start=root[:,:,None,:]-near[:,:,:,0]
        denom=np.sum(normal*ray,axis=-1)
        fraction=-np.sum(normal*start,axis=-1)/np.where(abs(denom)>1.e-13,denom,1.)
        point=start+ray*fraction[:,:,:,None]
        norm2=np.maximum(np.sum(normal**2,axis=-1),1.e-16)
        u=np.sum(np.cross(point,b)*normal,axis=-1)/norm2
        v=np.sum(np.cross(a,point)*normal,axis=-1)/norm2
        hit=(abs(denom)>1.e-13)&(fraction>=0)&(fraction<=1)&(u>=0)&(v>=0)&(u+v<=1)
        stop=np.min(np.where(hit,np.arange(knots-1)[None,:,None]+fraction,np.inf),axis=(1,2))
        for row in np.flatnonzero(np.isfinite(stop)):
            t=np.linspace(0,max(.1,stop[row]-rng.uniform(.35,1.15)),knots)
            curves[row]=np.column_stack([np.interp(t,np.arange(knots),coord) for coord in curves[row].T])

    for side,lateral,front,hem in guides:
        side_line = PchipInterpolator(heights,lateral)
        front_line = PchipInterpolator(heights,front)
        for ribbon in np.linspace(.001,.040,22):
            offset = ribbon+rng.normal(0,.0011,(count,1))
            start = 1.466+rng.normal(0,.0016,(count,1))
            tip = hem+.009*np.sin(238*ribbon)+rng.normal(0,.0046,(count,1))
            z = start+(tip-start)*sample
            phase = rng.uniform(-.42,.42,(count,1))+ribbon*138
            arc = np.sin(np.pi*sample)
            u = side*(side_line(z)+offset*(.64+.36*sample)+.0016*arc*np.sin(sample*5+phase))
            v = (front_line(z)+(.15 if side<0 else .11)*offset+.0036*arc*np.sin(sample*3+phase)
                 +rng.normal(0,.0009,(count,1))-.0040*np.exp(-sample/.10))
            xyz = np.stack((.948*u+.318*v, -.318*u+.948*v,z),axis=2)
            trim_at_first_contact(xyz)
            width = rng.uniform(.0055,.0082,(count,1))*(1-.12*sample)*np.clip((1-sample)/.17,.048,1)
            strands.append(np.concatenate((xyz[:,:,[1,0,2]]*100,width[:,:,None]),axis=2))
            shade = np.clip(rng.lognormal(0,.34,(count,1))*rng.uniform(.76,1.28),.37,2.45)
            finishes.append(np.column_stack((shade*np.array([.024,.012,.0076]),rng.normal(.48,.033,count))))
    return np.concatenate(strands).astype('<f4'),np.concatenate(finishes).astype('<f4')


def write_strands(path, surface):
    """Real fibre centre-lines with per-point diameter and per-fibre pigment."""
    rng = np.random.default_rng(70128)
    locks, children, knots = 320, 120, 28
    count = locks*children
    finishes = np.empty((count,4),dtype="<f4")
    points = np.empty((count,knots,4),dtype="<f4")
    t = np.linspace(0,1,knots)[None,:]
    roots = np.linspace(-98,100,locks)+rng.uniform(-.49,.49,locks)
    for i, root in enumerate(roots):
        span = slice(i*children,(i+1)*children)
        mid, tip, hem = [np.interp(root,LOCKS[:,0],a) for a in LOCKS.T[1:]]
        loose = rng.random((children,1)) < .024
        bias = rng.normal(0,.85,(children,1))
        start = root_height(root)+.006+rng.normal(0,.003,(children,1))
        end = hem-.014+rng.normal(0,.007)+rng.normal(0,.010,(children,1))
        end += .0065*np.sin(np.radians(root*9.2))+.014*rng.random((children,1))**3
        end += loose*rng.uniform(-.012,.055,(children,1))
        height = start + (end-start)*t
        phase = rng.uniform(-np.pi,np.pi)
        phase_child = rng.uniform(-np.pi,np.pi,(children,1))
        angle = comb_angle(root+bias,mid+rng.normal(0,1.6)+bias*.65,
                           tip+rng.normal(0,2.7)+bias*1.15,t)
        angle += (1.35*np.sin(7.3*t+phase)+.49*np.sin(11.2*t+phase_child))*np.sin(np.pi*t)
        angle -= 1.95*np.sin(np.radians(root*31.3))*t**1.7
        angle += loose*3.5*np.sin(6.8*t+phase_child)*np.sin(np.pi*t)
        angle = tuck_at_ear(angle,height)
        lift = (.006+rng.uniform(-.004,.004)+rng.normal(0,.0025,(children,1))
                +.0023*np.sin(8*t+phase)+.0012*np.sin(8.5*t+phase_child)
                +loose*rng.uniform(.004,.014,(children,1))*np.sin(np.pi*t))
        lift -= .017*np.exp(-t/.09)
        xyz = surface.project(angle.ravel(),height.ravel(),lift.ravel()).reshape(children,knots,3)
        xyz[:,1:-1] = gaussian_filter1d(xyz,.74,axis=1,mode="nearest")[:,1:-1]
        surface.shoulder.clear(xyz,.0040)
        points[span,:,:3] = xyz[:,:,[1,0,2]]*100
        diameter = np.clip(rng.normal(.0088,.0018,(children,1)),.0053,.013)
        points[span,:,3] = diameter*(1-.12*t)*np.maximum(.055,np.minimum(1,(1-t)/.115))
        warmth = rng.normal(0,.08,(children,1))+rng.normal(0,.055)
        lightness = np.clip(rng.lognormal(0,.30,(children,1))*rng.lognormal(0,.24),.34,2.45)
        finishes[span,:3] = lightness*np.array([.022,.0105,.0062])*np.exp(warmth*np.array([.4,-.15,-.65]))
        finishes[span,3] = np.clip(rng.normal(.46,.047,children)+rng.normal(0,.018),.33,.62)
    inner, inner_finish = inner_strands(surface,knots)
    with path.open("wb") as output:
        np.array([count+len(inner),knots],dtype="<u4").tofile(output)
        finishes.tofile(output)
        inner_finish.tofile(output)
        points.tofile(output)
        inner.tofile(output)


def make_atlas(path):
    """Pack pigment, local tangent variation, roughness variation and coverage.

    Each tile is a different lock. Composite subpixel filaments along continuous
    curved paths; each tapers out at its own length and retains its own pigment.
    """
    rng = np.random.default_rng(2816)
    size, width = 2048, 256
    t = np.linspace(0,1,size)[:,None]
    x = np.arange(width)[None,:]
    atlas = np.empty((size,size,4),dtype=np.uint8)
    for tile in range(8):
        phase = rng.uniform(0,2*np.pi)
        warp = (3.8*np.sin(2*np.pi*t+phase)+1.9*np.sin(4.1*np.pi*t+phase*.7)
                +3.5*np.sin((x/width)*6+4.5*t+phase)*np.sin(np.pi*t))
        coord = x-warp
        def noise(scale):
            noise1d = gaussian_filter1d(rng.normal(size=width+32),scale,mode="wrap")
            noise1d /= max(noise1d.std(),.001)
            return np.interp(coord.ravel()+16,np.arange(len(noise1d)),noise1d).reshape(size,width)
        grain, ribbon, broad = noise(.85), noise(4.7), noise(16.)
        # Fill gutters with a continuous fibre field for the fully opaque base.
        pigment = np.clip(.48+.093*grain+.118*ribbon+.091*broad, .05,.94)
        lean = .50+.12*np.sin(5.6*t+phase+x/width*4.1)+.092*ribbon
        gloss = np.clip(.50+.075*grain+.095*ribbon+.124*broad,.08,.94)
        coverage = np.zeros((size,width),dtype=np.float32)
        columns = np.arange(-3,4,dtype=int)
        rows = np.arange(size)[:,None]
        clusters = np.linspace(.074,.926,13) + rng.uniform(-.018,.018,13)
        scatter = rng.uniform(.010,.033,len(clusters))
        tint = rng.normal(.47,.17,len(clusters))
        for strand in range(166 if tile<6 else 42):
            group = rng.integers(len(clusters))
            x0 = np.clip(clusters[group]+rng.normal(0,scatter[group]),.024,.976)
            sway = np.sin(t[:,0]*6.1+phase+group*.39)
            wave = np.sin((t[:,0]*1.68+.17*x0)*2*np.pi+phase)
            xx = (width*(.5+(x0-.5)*(1-.23*t[:,0]**2))
                  + 7.8*sway+4.5*wave+2.6*np.sin(10*t[:,0]+rng.uniform(0,6.28))
                  + rng.uniform(-11,11)*t[:,0]**2)
            length = np.clip(rng.normal(.927-.095*abs(2*x0-1),.081),.58,.999)
            radius = rng.uniform(.68,1.32) if tile < 6 else rng.uniform(.57,1.22)
            taper = np.clip((length-t[:,0])/rng.uniform(.04,.16),0,1)
            taper *= np.clip((t[:,0]-rng.uniform(-.018,.019))/.023,0,1)
            distance = xx[:,None]-(np.floor(xx).astype(int)[:,None]+columns)
            weight = np.clip(radius*taper[:,None]+.5-abs(distance),0,1)
            weight *= (taper[:,None] > 0)
            ix = np.clip(np.floor(xx).astype(int)[:,None]+columns,0,width-1)
            existing = coverage[rows,ix]
            coverage[rows,ix] = 1-(1-existing)*(1-weight)
            color = np.clip(rng.normal(tint[group],.15),.045,.95)
            pigment[rows,ix] += (color-pigment[rows,ix])*weight*.76
        channels = np.stack((pigment,np.clip(lean,0,1),gloss,coverage),axis=2)
        atlas[:,tile*width:(tile+1)*width] = np.uint8(np.clip(channels,0,1)*255+.5)
    Image.fromarray(atlas).save(path)
