"""Local scan restoration in the photographer's source frame (metres, +Y forward)."""
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter
from scipy.sparse import coo_matrix
from scipy.spatial import cKDTree

from groom import AXIS, LOCKS, polar


def ramp(lo, hi, value):
    t = np.clip((value-lo)/(hi-lo), 0, 1)
    return t*t*(3-2*t)


def skin_regions(points):
    x, y, z = points.T
    # Include the wrist and fingertips, feathering into the cuff.
    hand = ramp(.18,.197,x) * ramp(1.299,1.330,z) * ramp(.065,.083,y)
    # The seam curves from the temple behind the cheek into the side of the neck.
    # Leave the eye, mouth, nose and front of the chin at full scan resolution.
    temple = np.sqrt(((x+.077)/.032)**2+((y+.003)/.036)**2+((z-1.512)/.031)**2)
    along = np.clip((z-1.425)/.061,0,1)
    jaw = np.sqrt(((x+.044+.030*along)/.027)**2+((y+.019-.008*along)/.040)**2)
    jaw = (1-ramp(.65,1.24,jaw))*ramp(1.388,1.417,z)*(1-ramp(1.473,1.490,z))
    ear = np.sqrt(((x+.089)/.025)**2+((y+.031)/.029)**2+((z-1.486)/.026)**2)
    side = np.maximum.reduce((1-ramp(.48,1.24,temple), jaw, .72*(1-ramp(.48,1.12,ear))))
    return np.clip(hand,0,1), side


def cartilage(points):
    x,y,z = points.T
    d = np.sqrt(((x+.089)/.022)**2+((y+.033)/.022)**2+((z-1.487)/.020)**2)
    return 1-ramp(.60,1.36,d)


def neck_edge(points):
    """Body-fixed transverse coordinates along both sides of the neck and clavicle."""
    x,y,z = points.T
    lateral=.948*x-.318*y
    front=.318*x+.948*y
    heights=[1.248,1.279,1.300,1.321,1.339,1.353,1.365,1.386,1.406,1.425,1.440,1.456,1.467]
    left=np.interp(z,heights,[.074,.078,.079,.075,.066,.052,.048,.046,.048,.050,.052,.056,.061])
    right=np.interp(z,heights,[.042,.042,.041,.037,.032,.037,.041,.040,.040,.040,.042,.045,.050])
    rear=np.interp(z,heights,[-.019,-.026,-.043,-.057,-.065,-.068,-.069,-.070,-.064,-.059,-.056,-.050,-.044])
    return np.minimum.reduce((lateral+left,right-lateral,front-rear))


def neckline_selection(pos,faces,pigment,coat,support):
    c = pos[faces].mean(1)
    x,y,z = c.T
    r,g,b = pigment.T
    edge = neck_edge(c)
    lateral=.948*x-.318*y
    front=.318*x+.948*y
    region = ((abs(lateral)>.017)&(abs(lateral)<.118)&(front>-.093)&(front<.054)
              &(z>1.251)&(z<1.454)&~coat)
    hair_distance = cKDTree(c[support]).query(c,k=1,workers=4)[0]
    boundary = region & ((abs(edge)<.030)|(support & (edge>-.048))) & (hair_distance<.052)
    # Include shaded chest skin immediately inside the old scan seam.
    tissue = region & ~support & ~boundary & (edge>-.003) & (edge<.032) & (r>106)&(r-g>14)&(g-b>5)
    return boundary,tissue


def inner_hair(pos,normals,faces):
    ids,indices=np.unique(faces,return_inverse=True)
    p=pos[ids]
    x,y,z=p.T
    distance=neck_edge(p)
    side=np.sign(.948*x-.318*y)
    # A constant U follows a lock down the side of the throat. Avoid pinched
    # azimuth UVs on the nearly radial surface between the long locks and neck.
    u=.49+side*(distance+.16*(.318*x+.948*y))/.149
    flow=np.column_stack((u,(1.468-z)/.29))
    contact=np.column_stack((distance*1000,np.zeros(len(p))))
    return p+.00055*normals[ids],normals[ids],(flow,contact),indices.reshape(-1,3)


def split_neckline(pos,faces,uv,corners,eligible):
    """Cut the measured contour through triangles so the hairline is not a staircase."""
    # Skin continues beneath the wispy edge of the independent hair section.
    d = neck_edge(pos)+.0048
    sign = d[faces]
    cut = eligible & (sign.min(1)<0)&(sign.max(1)>0)
    keep = np.flatnonzero(~cut)
    verts,tex = [],[]
    geo_cache,uv_cache = {},{}
    pieces,coords,ancestors,skin_side = [],[],[],[]
    for i in np.flatnonzero(cut):
        f,t = faces[i],corners[i]
        for positive in (True,False):
            polygon,chart = [],[]
            for a,b in ((0,1),(1,2),(2,0)):
                va,vb = int(f[a]),int(f[b])
                ta,tb = int(t[a]),int(t[b])
                inside = (d[va]>=0)==positive
                if inside:
                    polygon.append(va); chart.append(ta)
                if inside==((d[vb]>=0)==positive):
                    continue
                w = d[va]/(d[va]-d[vb])
                edge = (min(va,vb),max(va,vb))
                if edge not in geo_cache:
                    geo_cache[edge]=len(pos)+len(verts)
                    verts.append(pos[va]+w*(pos[vb]-pos[va]))
                tex_edge = (edge,min(ta,tb),max(ta,tb))
                if tex_edge not in uv_cache:
                    uv_cache[tex_edge]=len(uv)+len(tex)
                    tex.append(uv[ta]+w*(uv[tb]-uv[ta]))
                polygon.append(geo_cache[edge]); chart.append(uv_cache[tex_edge])
            for j in range(1,len(polygon)-1):
                pieces.append([polygon[0],polygon[j],polygon[j+1]])
                coords.append([chart[0],chart[j],chart[j+1]])
                ancestors.append(i); skin_side.append(positive)
    return (np.vstack((pos,verts)),np.vstack((faces[keep],pieces)),np.vstack((uv,tex)),
            np.vstack((corners[keep],coords)),np.r_[keep,ancestors],np.r_[sign[keep].mean(1)>=0,skin_side])


def face_pigments(uv, corners, color_path):
    img = np.asarray(Image.open(color_path).resize((2048,2048),Image.Resampling.LANCZOS))
    samples = []
    for weights in ((1/3,1/3,1/3),(.6,.2,.2),(.2,.6,.2),(.2,.2,.6)):
        ix,iy = np.clip((np.einsum("i,nij->nj",weights,uv[corners])*2048).astype(int),0,2047).T
        samples.append(img[iy,ix])
    return np.median(samples,axis=0)


def classify(pos, faces, pigments, hair):
    c = pos[faces].mean(axis=1)
    x,y,z = c.T
    r,g,b = pigments.T
    angle,rad = polar(c)
    hand,side = skin_regions(c)
    pink = (r>99) & (r-g>np.maximum(12,r*.075)) & (g-b>5) & (r-b>np.maximum(23,.16*r))
    # A geodesic neighbourhood keeps inner finger gaps and the black remote distinct.
    rows = np.repeat(np.arange(len(faces)),3)
    incident = coo_matrix((np.ones(len(rows)),(rows,faces.ravel())),
                          shape=(len(faces),len(pos))).tocsr()
    around = incident @ incident.T
    degree = np.asarray(around.sum(axis=1)).ravel()
    def votes(values):
        return np.asarray(around @ values.astype(float)).ravel()/degree
    protected_hand = (hand>.001) & ((pink & (g-b<66)) | ((votes(pink)>.52) & (r>115) & (r-g>8)))
    # Only bridge tiny dark scan tears that touch the same contiguous skin surface.
    face_skin = (side>.001) & (pink | ((votes(pink)>.26) & (z<1.538) & (r>b+3)))
    skin = protected_hand | face_skin
    hair = hair & ~face_skin
    neutral = (r>55) & (abs(r-g)<np.maximum(13.,.117*r)) & (abs(r-b)<np.maximum(20.,.215*r))
    coat_space = (z>.449) & (z<1.414) & ~hair & ~skin
    coat_seed = coat_space & neutral
    nearby = votes(coat_seed)
    cloth = coat_space & ((neutral & (nearby>.27)) | (nearby>.67))
    # Fill shadowed folds, but preserve broad openings, skin, buttons, and trousers.
    for _ in range(4):
        nearby = votes(cloth)
        cloth = coat_space & ((cloth & (nearby>.30)) | (nearby>.63))
    # Outer cuff and its return are the same cloth, even in the near-black
    # crevice between them. Keep the shirt and skin in the central wrist opening.
    wrist_radius = np.hypot(x-.248,y-.116)
    cuff_return = (x>.195) & (y>.031) & (z>1.171) & (z<1.332) & (wrist_radius>.053)
    cloth |= coat_space & cuff_return & ~pink

    # The scan contains solid hair tips fused with the garment. Replace them with
    # the same continuous coat shell under the independent cards and native strands.
    front = (angle < -80) & (x<-.060) & (y>-.038) & (rad>.076) & (z<1.394)
    terminal = z < np.interp(angle,LOCKS[:,2],LOCKS[:,3])+.047
    distance = cKDTree(c[cloth & (z>1.10)]).query(c,k=1,workers=4)[0]
    lining = (hair & ((terminal & (distance<.027)) | front))
    fringe = front & (distance<.035) & (z>1.17) & ~pink & ~cloth
    cloth |= lining | fringe
    hair &= ~cloth
    return cloth, hair, skin, lining | fringe


def fair_surface(pos, faces, coat, skin, lining):
    edges = np.sort(faces[:,[0,1,1,2,2,0]].reshape(-1,2),axis=1)
    edges = np.unique(edges,axis=0)
    i,j = np.concatenate((edges,edges[:,::-1])).T
    weights = 1/np.maximum(.001,np.linalg.norm(pos[i]-pos[j],axis=1))
    graph = coo_matrix((weights,(i,j)),shape=(len(pos),len(pos))).tocsr()
    degree = np.maximum(.001,np.asarray(graph.sum(axis=1)))
    def vertex_selection(selected):
        counts = np.bincount(faces[selected].ravel(),minlength=len(pos))
        total = np.bincount(faces.ravel(),minlength=len(pos))
        return ramp(.08,.82,counts/np.maximum(total,1))
    hand,side = skin_regions(pos)
    x,y,z = pos.T
    cuff = np.maximum(ramp(.138,.191,x)*ramp(1.14,1.20,z),
                      (1-ramp(-.20,-.14,x))*(1-ramp(.80,.88,z)))
    lapel = ramp(.93,1.13,z)*ramp(-.040,.020,y)*(1-ramp(.120,.166,abs(x)))
    cloth = vertex_selection(coat)
    repair = vertex_selection(skin)
    hem = vertex_selection(lining)
    ear = cartilage(pos)
    amount = np.maximum.reduce((cloth*(.25+.62*np.maximum(cuff,lapel)), hem,
                                repair*np.maximum(.49*hand,side*(1-.77*ear))))
    limit = np.maximum.reduce((cloth*(.0019+.0045*np.maximum(cuff,lapel)), .012*hem,
                               repair*np.maximum(.00115*hand,.0062*side*(1-.89*ear))))
    fit = pos.copy()
    active = amount>.0001
    for _ in range(44):
        delta = ((graph @ fit)/degree - fit)*(.58*amount[:,None])
        offset = fit-pos+delta
        offset *= np.minimum(1,limit/np.maximum(1.e-12,np.linalg.norm(offset,axis=1)))[:,None]
        fit[active] = (pos+offset)[active]
    # Reconstruct the old fused tips on the long-haired shoulder from the
    # surrounding fabric boundary, preserving height and angle across the seam.
    angle,radius = polar(fit)
    patch = hem*ramp(-.043,-.020,y)*(1-ramp(-86,-69,angle))
    shell = radius.copy()
    for _ in range(195):
        average = (graph @ shell)/degree[:,0]
        shell += .72*patch*(average-shell)
    scale = 1+np.clip(shell-radius,-.022,.022)/np.maximum(radius,.001)
    fit[:,:2] = AXIS+(fit[:,:2]-AXIS)*scale[:,None]
    return fit


def refine_skin_contours(pos, normals, faces, uv, corners, skin, region=None):
    """Round visible finger/ear silhouettes and stitch adjacent triangles to each split."""
    if region is None:
        hand,side = skin_regions(pos[faces].mean(1))
        region = (hand>.006)|(side>.04)|skin
    edges = np.sort(faces[:,[0,1,1,2,2,0]].reshape(-1,2),axis=1)
    unique,lookup = np.unique(edges,axis=0,return_inverse=True)
    lookup = lookup.reshape(-1,3)
    chosen = np.unique(lookup[region])
    a,b = unique[chosen].T
    chord = pos[b]-pos[a]
    d0 = np.einsum("ij,ij->i",normals[a],chord)
    d1 = np.einsum("ij,ij->i",normals[b],chord)
    bend = (normals[b]*d1[:,None]-normals[a]*d0[:,None])*.125
    bend *= np.minimum(1,.00125/np.maximum(np.linalg.norm(bend,axis=1),1.e-9))[:,None]
    mids = (pos[a]+pos[b])*.5+bend
    mid_ids = np.full(len(unique),-1,dtype=int)
    mid_ids[chosen] = np.arange(len(chosen))+len(pos)
    mid_on_face = mid_ids[lookup]
    new_pos = np.vstack((pos,mids))
    # Each texture island gets its own UV midpoint at a seam. Only positions weld.
    uv_edges = np.sort(corners[:,[0,1,1,2,2,0]].reshape(-1,2),axis=1)
    ta,inv = np.unique(uv_edges[(mid_on_face>=0).ravel()],axis=0,return_inverse=True)
    mid_uv = np.full_like(mid_on_face,-1)
    mid_uv[mid_on_face>=0] = len(uv)+inv.ravel()
    new_uv = np.vstack((uv,uv[ta].mean(axis=1)))
    ids = np.concatenate((faces,mid_on_face),axis=1)
    tex = np.concatenate((corners,mid_uv),axis=1)
    pattern = (mid_on_face>=0) @ np.array([1,2,4])
    templates = (
        ((0,1,2),),
        ((0,3,2),(3,1,2)),
        ((1,4,0),(4,2,0)),
        ((1,4,3),(0,3,4),(0,4,2)),
        ((2,5,1),(5,0,1)),
        ((0,3,5),(3,1,2),(3,2,5)),
        ((2,5,4),(1,4,5),(1,5,0)),
        ((0,3,5),(3,1,4),(5,4,2),(3,4,5)))
    tris,tex_tris,parent = [],[],[]
    for code,template in enumerate(templates):
        selected = np.flatnonzero(pattern==code)
        for order in template:
            tris.append(ids[selected][:,order])
            tex_tris.append(tex[selected][:,order])
            parent.append(selected)
    return new_pos,np.vstack(tris),new_uv,np.vstack(tex_tris),np.concatenate(parent)


def fold_coordinates(pos, normals, faces):
    """Pattern edges measured along the folded garment, in the scan's millimetres."""
    from scipy.interpolate import PchipInterpolator
    cloth = np.unique(faces)
    tree = cKDTree(pos[cloth])
    distances = np.full(len(pos),.5)
    length = np.zeros(len(pos))
    facing = np.zeros(len(pos))
    seam = np.zeros(len(pos))
    # Walk from the break in each lapel to its point and up the outer edge.
    paths = (
        ((-5,74,1221),(7,89,1217),(27,94,1208),(44,94,1203),(62,95,1197),(78,93,1190),
         (94,90,1199),(109,89,1212),(123,74,1230),(134,52,1259),(139,31,1291),
         (139,9,1321),(136,-14,1341)),
        ((-42,89,1237),(-62,100,1223),(-80,100,1212),(-94,96,1198),(-113,84,1187),
         (-129,77,1186),(-142,66,1192),(-149,40,1195),(-156,35,1203),(-158,25,1218),
         (-166,21,1239),(-168,18,1269),(-160,29,1299),(-141,30,1325),(-109,24,1349)))
    for path,side in zip(paths,(1,-1)):
        points = np.array(path)*.001
        stations = np.r_[0,np.cumsum(np.linalg.norm(np.diff(points,axis=0),axis=1))]
        along = np.linspace(0,stations[-1],int(stations[-1]/.001)+1)
        curve = PchipInterpolator(stations,points,axis=0)(along)
        unit = lambda v: v/np.maximum(1.e-9,np.linalg.norm(v,axis=1,keepdims=True))
        # Average the exterior normal on each station to keep the fold continuous
        # across the irregular scan triangulation and the two faces of the turned edge.
        near,idx = tree.query(curve,k=16)
        n = unit(np.einsum("ij,ijk->ik",1/(.001+near),normals[cloth[idx]]))
        t = unit(np.gradient(curve,axis=0))
        across = side*unit(np.cross(t,n))
        dist,i = cKDTree(curve).query(pos)
        off = pos-curve[i]
        d = np.einsum("ij,ij->i",off,across[i])
        shell = abs(np.einsum("ij,ij->i",off,n[i]))
        # The facing has a quieter, slightly lighter finish than the outside.
        panel = (1-ramp(.035,.09,shell))*(1-ramp(.080,.145,dist))*ramp(-.0015,.003,d)
        weight = ((1-ramp(.011,.029,shell))*(1-ramp(.028,.055,dist))
                  *ramp(0,.009,along[i])*(1-ramp(along[-1]-.012,along[-1],along[i])))
        select = weight>seam
        distances[select],length[select],seam[select] = d[select],along[i[select]],weight[select]
        facing = np.maximum(facing,panel)

    # The raised cuff is a complete turn-back, including its hidden inner side.
    ring = np.array(((320,182,1209),(308,183,1202),(296,183,1200),(278,180,1203),
                     (266,172,1207),(250,164,1217),(235,157,1224),(220,149,1229),
                     (211,133,1235),(207,116,1241),(208,94,1249)))*.001
    center = np.array([.272,.120])
    def azimuth(p):
        return np.arctan2(p[:,1]-center[1],p[:,0]-center[0])
    axis = np.array([.066,.421,.905])
    a = azimuth(pos)
    lower = np.interp(a,azimuth(ring),ring@axis,period=2*np.pi)
    d = pos@axis-lower
    x,y,z = pos.T
    arm = ramp(.165,.192,x)*ramp(1.09,1.16,z)*ramp(-.002,.048,y)
    use = arm>.01
    distances[use],length[use],seam[use] = d[use],(a[use]+np.pi)*.063,arm[use]
    facing = np.maximum(facing,arm*ramp(-.001,.003,d))
    # The hanging cuff points the other way around the wrist.
    lower_arm = (1-ramp(-.208,-.183,x))*ramp(-.01,.025,y)*(1-ramp(.875,.920,z))*ramp(.70,.745,z)
    d = .826-z-.12*(x+.229)+.14*(y-.071)
    use = lower_arm>.02
    distances[use],length[use],seam[use] = d[use],np.arctan2(y[use]-.063,x[use]+.236)*.051,lower_arm[use]
    facing = np.maximum(facing,lower_arm*ramp(-.001,.003,d))
    # UVs carry signed distance and arclength in centimetres, allowing fine
    # threadwork to remain continuous on triangles wider than the thread.
    return np.column_stack((distances,length))*100,np.column_stack((facing,seam))


def wool_primitive(pos, normals, faces):
    # UVs are in real metres of cloth, independent of density and orientation
    # of the scanned colour islands. A single repeat is 64 mm in both directions.
    tri = pos[faces]
    n = np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
    axis = abs(n).argmax(axis=1)
    pair, idx = np.unique(np.stack((faces,np.broadcast_to(axis[:,None],faces.shape)),axis=2).reshape(-1,2),
                          axis=0,return_inverse=True)
    points = pos[pair[:,0]]
    tex = np.empty((len(pair),2))
    for direction, coords in enumerate(((1,2),(0,2),(0,1))):
        sel = pair[:,1]==direction
        tex[sel] = points[sel][:,coords]/.064
    pattern,finish = fold_coordinates(pos,normals,faces)
    channels = (tex,pattern[pair[:,0]],finish[pair[:,0]])
    return points,normals[pair[:,0]],channels,idx.reshape(-1,3)


def make_melton(path):
    # A seamless original height/colour field for milled, raised, close-cropped wool.
    # Loose, short fibres cover the underlying weave. No displacement on the silhouette.
    size = 512
    rng = np.random.default_rng(1928)
    def field(sigma):
        a = gaussian_filter(rng.normal(size=(size,size)),sigma,mode="wrap")
        return (a-a.mean())/a.std()
    nap = .51*field((1.05,2.4))+.34*field((1.9,.72))+.15*field(.55)
    heather = np.clip(.52+.095*field(7)+.084*nap+.024*field(22),0,1)
    dx = (np.roll(nap,-1,1)-np.roll(nap,1,1))*.5
    dy = (np.roll(nap,-1,0)-np.roll(nap,1,0))*.5
    channels = np.stack((heather,np.clip(.5+.16*dx,0,1),np.clip(.5+.16*dy,0,1)),axis=2)
    Image.fromarray(np.uint8(channels*255+.5)).save(path)


def bake_skin(path, pos, faces, uv, corners, skin, pigments, color_path, neck_patch):
    size = 2048
    tex = uv[corners]
    ids = np.flatnonzero(skin)
    image = Image.new("I",(size,size),-1)
    draw = ImageDraw.Draw(image)
    for face in ids:
        draw.polygon([tuple(p) for p in tex[face]*size-.5],fill=int(face))
    atlas = np.asarray(image)
    row,col = np.nonzero(atlas>=0)
    f = atlas[row,col]
    ab,ac = tex[f,1]-tex[f,0],tex[f,2]-tex[f,0]
    delta = np.stack(((col+.5)/size,(row+.5)/size),axis=1)-tex[f,0]
    det = ab[:,0]*ac[:,1]-ab[:,1]*ac[:,0]
    det = np.where(abs(det)>1.e-12,det,1)
    b = (delta[:,0]*ac[:,1]-delta[:,1]*ac[:,0])/det
    c = (ab[:,0]*delta[:,1]-ab[:,1]*delta[:,0])/det
    weights = np.clip(np.stack((1-b-c,b,c),axis=1),0,1)
    weights /= np.maximum(1.e-12,weights.sum(axis=1,keepdims=True))
    xyz = np.einsum("ni,nij->nj",weights,pos[faces[f]])
    rgb = np.asarray(Image.open(color_path).resize((size,size),Image.Resampling.LANCZOS))[row,col].astype(float)
    hand,side = skin_regions(xyz)
    r,g,blue = rgb.T
    # Estimate clean local pigment on the *same anatomical surface*. Search in
    # 3D so atlas seams cannot drag in hat, lip, hair, remote or lining colours.
    centers = pos[faces].mean(axis=1)
    pr,pg,pb = pigments.T
    healthy = (pr>137) & (pr-pg>12) & (pr-pg<68) & (pg-pb>4) & (pg-pb<45)
    recovered = np.zeros_like(rgb)
    for is_hand in (True,False):
        sel = hand>.001 if is_hand else hand<=.001
        if not np.any(sel):
            continue
        donor = healthy & ((centers[:,0]>.18) if is_hand else ((centers[:,0]<-.023)&(centers[:,1]>-.060)))
        donor &= ((centers[:,2]>1.30)&(centers[:,2]<1.46) if is_hand
                  else (centers[:,2]>1.38)&(centers[:,2]<1.548))
        distances, matches = cKDTree(centers[donor]).query(xyz[sel],k=22,workers=4)
        colors = pigments[donor][matches]
        w = np.exp(-.5*(distances/(.006 if is_hand else .009))**2)+1.e-12
        if is_hand:
            difference = abs(colors-rgb[sel,None,:]).mean(axis=2)
            w *= .04+.96*np.exp(-.5*(difference/19)**2)
        recovered[sel] = np.einsum("ni,nic->nc",w,colors)/w.sum(axis=1,keepdims=True)
    # Dark/light scan artefacts get fuller repair. Healthy finger folds and the
    # cartilage of the ear keep a portion of the original high-resolution colour.
    deviation = abs(rgb-recovered).mean(axis=1)
    strength = np.maximum(hand*(.27+.21*ramp(11,38,deviation)),
                          side*(.72+.28*ramp(6,22,deviation))*(1-.40*cartilage(xyz)))
    inside = np.bincount(faces[skin].ravel(),minlength=len(pos))
    all_faces = np.bincount(faces.ravel(),minlength=len(pos))
    border = (inside>0)&(inside<all_faces)
    dist = cKDTree(pos[border]).query(pos,k=1,workers=4)[0]
    seam_dist = np.einsum("ij,ij->i",weights,dist[faces[f]])
    # Match the unaltered scan at the patch edge; blue knit and dark hair can
    # cross an ear triangle between vertices and must retain their own pigment.
    strength *= ramp(0,.0029,seam_dist)
    skin_tone = ramp(49,144,r)*ramp(0,15,r-g)*ramp(7,27,r-blue)
    strength *= 1-side*(1-skin_tone)*(1-ramp(.003,.009,seam_dist))
    retouch = neck_patch[f]
    if np.any(retouch):
        x,y,z = centers.T
        donors = (healthy & (z>1.242)&(z<1.477)&(x>-.072)&(x<.071)&(y>-.031)&(y<.076)
                  & (neck_edge(centers)>.008)&(pr>151))
        # Sample neighbouring exposed skin at the same height. This removes the
        # captured brown fringe without baking the current sun direction into skin.
        scale = np.array([.74,.80,1.45])
        distance,match = cKDTree(centers[donors]*scale).query(xyz[retouch]*scale,k=32,workers=4)
        w = 1/(.004+distance)**2
        local = np.einsum("ni,nic->nc",w,pigments[donors][match])/w.sum(1,keepdims=True)
        difference = (local-rgb[retouch]).mean(1)
        blend = .12+.88*ramp(4,41,difference)
        # Retain the original tone at the upper and lower ends of the restoration.
        fade = ramp(1.251,1.265,xyz[retouch,2])*(1-ramp(1.433,1.453,xyz[retouch,2]))
        strength[retouch] = np.maximum(strength[retouch],blend*fade)
        recovered[retouch] = local
    rgba = np.zeros((size,size,4),dtype=np.uint8)
    rgba[row,col,:3] = np.clip(recovered+.5,0,255).astype(np.uint8)
    rgba[row,col,3] = np.uint8(np.clip(strength,0,1)*255+.5)
    # Only the dedicated skin material reads this atlas. Extend across its UV gutters.
    empty = atlas<0
    distance,near = distance_transform_edt(empty,return_indices=True)
    gutter = empty & (distance<=12)
    rgba[gutter] = rgba[tuple(near[:,gutter])]
    Image.fromarray(rgba).save(path)
