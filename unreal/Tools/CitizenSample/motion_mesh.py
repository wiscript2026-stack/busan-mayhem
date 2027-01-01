"""Build the photographer's deformable mesh in the Citizen reference pose.

Coordinates here and in the movement templates are UE centimetres, facing +X.
The scan, authored camera and skinned model all share the same origin.
"""
import json
import struct

import numpy as np

from grasp import subdivide, unit
from motion_rig import DIGITS, HAND, SIDES, hand_basis, skeleton
from prepare import WORK, smooth, surface_normals


def sections():
    data = (WORK / "SM_ShorePhotographer.glb").read_bytes()
    size, = struct.unpack_from("<I", data, 12)
    glb = json.loads(data[20:20+size])

    def read(index):
        a = glb["accessors"][index]
        view = glb["bufferViews"][a["bufferView"]]
        dtype = "<u4" if a["type"] == "SCALAR" else "<f4"
        return np.frombuffer(data, dtype, view["byteLength"]//4,
                             28+size+view["byteOffset"]).reshape(a["count"], -1)

    for primitive in glb["meshes"][0]["primitives"]:
        attrs = primitive["attributes"]
        name = glb["materials"][primitive["material"]]["name"]
        p = read(attrs["POSITION"])[:, [0, 2, 1]] * 100.
        n = read(attrs["NORMAL"])[:, [0, 2, 1]]
        uv = [read(attrs[f"TEXCOORD_{i}"]) for i in range(3)]
        faces = read(primitive["indices"]).reshape(-1, 3)[:, ::-1]
        yield name, p, n, uv, faces


class CitizenMesh:
    def __init__(self, bones):
        self.bones = bones
        self.parts = {}
        self.indices = {name: i for i, name in enumerate(bones)}

    def add(self, name, points, faces, weights, channels=None, normals=None):
        if normals is None:
            normals = surface_normals(points, faces)
        used, remap = np.unique(faces, return_inverse=True)
        layers = np.zeros((len(used), 3, 2))
        for i, data in enumerate(channels or []):
            layers[:, i] = data[used]
        if isinstance(weights, str):
            weights = {weights: 1.}
        values = np.column_stack([np.broadcast_to(w, len(points))[used] for w in weights.values()])
        joint_indices = [self.indices[k] for k in weights]
        values = np.pad(values, ((0, 0), (0, max(0, 4-len(joint_indices)))))
        top = np.argsort(-values, axis=1)[:, :4]
        blend = np.take_along_axis(values, top, axis=1).clip(0)
        if blend.sum(axis=1).min() < .001:
            raise ValueError(f"Missing skin weight on {name}")
        blend /= blend.sum(axis=1, keepdims=True)
        joints = np.array(joint_indices + [0]*4)[top]
        self.parts.setdefault(name, []).append((points[used], normals[used], layers, joints, blend,
                                               remap.reshape(-1, 3)))

    def write(self, asset="SK_Photographer"):
        views, accessors, materials, primitives = [], [], [], []
        binary = bytearray()

        def field(values, kind, dtype="<f4"):
            values = np.ascontiguousarray(values, dtype=dtype)
            binary.extend(bytes(-len(binary) % 4))
            views.append(dict(buffer=0, byteOffset=len(binary), byteLength=values.nbytes))
            binary.extend(values.tobytes())
            component = {"<f4": 5126, "<u4": 5125, "<u2": 5123}[dtype]
            attr = dict(bufferView=len(views)-1, type=kind, componentType=component, count=len(values))
            if kind == "VEC3":
                attr.update(min=values.min(0).tolist(), max=values.max(0).tolist())
            accessors.append(attr)
            return len(accessors)-1

        for name, chunks in self.parts.items():
            indices = []
            count = 0
            for chunk in chunks:
                indices.append(chunk[-1] + count)
                count += len(chunk[0])
            p, n, uv, joints, weights = [np.concatenate(column) for column in list(zip(*chunks))[:-1]]
            attrs = {"POSITION": field(p[:, [0,2,1]]/100, "VEC3"),
                     "NORMAL": field(n[:, [0,2,1]], "VEC3"),
                     "JOINTS_0": field(joints, "VEC4", "<u2"),
                     "WEIGHTS_0": field(weights, "VEC4")}
            for i in range(3):
                attrs[f"TEXCOORD_{i}"] = field(uv[:, i], "VEC2")
            faces = np.concatenate(indices)[:, ::-1]
            primitives.append(dict(attributes=attrs, indices=field(faces.ravel(), "SCALAR", "<u4"),
                                   material=len(materials)))
            materials.append(dict(name=name))

        nodes, inverse = [], []
        for name, (parent, origin) in self.bones.items():
            shift = origin - self.bones[parent][1] if parent else origin
            nodes.append(dict(name=name, translation=(shift[[0,2,1]]/100).tolist()))
            if parent:
                nodes[self.indices[parent]].setdefault("children", []).append(self.indices[name])
            matrix = np.eye(4)
            matrix[3, :3] = -origin[[0,2,1]] / 100
            inverse.append(matrix.ravel())
        skin = dict(joints=list(range(len(nodes))), skeleton=0, inverseBindMatrices=field(inverse, "MAT4"))
        nodes.append(dict(mesh=0, skin=0, name=asset))
        header = dict(asset={"version":"2.0"}, scene=0, scenes=[dict(nodes=[0, len(nodes)-1])],
                      nodes=nodes, meshes=[dict(name=asset, primitives=primitives)], skins=[skin],
                      materials=materials, buffers=[dict(byteLength=len(binary))], bufferViews=views, accessors=accessors)
        raw = json.dumps(header, separators=(",", ":")).encode()
        raw += b" " * (-len(raw) % 4)
        with (WORK / (asset+".glb")).open("wb") as out:
            out.write(struct.pack("<4sIII4s", b"glTF", 2, 28+len(raw)+len(binary), len(raw), b"JSON"))
            out.write(raw)
            out.write(struct.pack("<I4s", len(binary), b"BIN\0"))
            out.write(binary)
        print("Bound", len(self.parts), "sections to", len(self.bones), "bones")


def torso_weights(p):
    x, y, z = p.T
    neck = smooth(131, 140, z)
    head = smooth(137.5, 144, z)
    jaw = smooth(-2,5,x)*smooth(140,143,z)*(1-smooth(145,147,z))*(1-smooth(2,6,abs(y+.5)))
    low = smooth(89, 105, z)
    high = smooth(102, 121, z)
    return {"pelvis": 1-low, "spine_01": low*(1-high), "spine_02": high*(1-neck),
            "neck_01": neck*(1-head), "head": head*(1-jaw), "jaw": head*jaw}


def lips(mesh, p, n, uv, faces):
    # Split the fused scan along the closed mouth. Keep coincident cut vertices
    # with separate weights so the upper lip stays still when the jaw drops.
    x,y,z = p.T
    line = np.interp(y,[-2.6,-2,-1.1,-.5,.4,1,1.7],[146.8,146.95,147.15,147.1,147.25,147.15,146.94])
    height = z-line
    crossing = ((height[faces].min(1)<0)&(height[faces].max(1)>=0)&
                (x[faces].min(1)>2)&(abs(y[faces]+.3).min(1)<3.6))
    if not crossing.any():
        return p,n,uv,faces,torso_weights(p)
    vertices = np.column_stack((p,n,*uv))
    extra,lower,triangles,lining = [],[],[],[]
    for tri in faces[crossing]:
        for below in (False,True):
            border,poly = [],[]
            for a,b in zip(tri,np.roll(tri,-1)):
                if (height[a]<0)==below:
                    poly.append(a)
                if (height[a]<0)!=(height[b]<0):
                    fraction = height[a]/(height[a]-height[b])
                    edge = vertices[a]+fraction*(vertices[b]-vertices[a])
                    poly.append(len(vertices)+len(extra))
                    extra.append(edge)
                    lower.append(below)
                    border.append(edge[:3])
            for j in range(1,len(poly)-1):
                triangles.append((poly[0],poly[j],poly[j+1]))
            if below and abs(np.mean(border,axis=0)[1]+.29)<2.7:
                left,right = sorted(border,key=lambda pt:pt[1])
                lining.extend([left,right])
    both = np.vstack((vertices,extra))
    is_lower = np.r_[height<0,lower]
    p = both[:,:3]
    x,y,z = p.T
    w = torso_weights(p)
    centre = smooth(2,4,x)*smooth(144.5,146.8,z)*(1-smooth(1.35,2.13,abs(y+.29)))
    jaw = np.maximum(w["jaw"],centre*is_lower)
    w["head"] += w["jaw"]-jaw
    w["jaw"] = jaw
    # A recessed lining becomes visible only in the opening.
    top = np.asarray(lining)+[-.34,0,.2]
    bottom = np.asarray(lining)+[-.4,0,-.23]
    wall = np.stack([top,bottom],axis=1).reshape(-1,3)
    f = np.arange(0,len(wall),4)[:,None]+[0,1,2,2,1,3]
    drop = (np.arange(len(wall))%2)*(1-smooth(1.35,2.13,abs(wall[:,1]+.29)))
    mesh.add("Grip",wall,f.reshape(-1,3),{"jaw":drop,"head":1-drop})
    return p,unit(both[:,3:6]),np.hsplit(both[:,6:],3),np.vstack([faces[~crossing],triangles]),w


def body(mesh, *, hair=True, equipment=True, portrait_only=False, strap_fit=None):
    for name, p, normals, uv, f in sections():
        if name in ("InnerCuff","ShutterRemote","ShutterKeys","PhotographerHand"):
            continue
        if name in ("HairFoundation", "HairLocks", "LooseHair", "NeckHair"):
            # The same rigid root drives both the hair cards and UE Groom.
            if not hair:
                continue
            weights = "head"
        elif name in ("Enamel","Grip","Alloy","Webbing","Stitch","Print","CoatedGlass"):
            if not equipment:
                continue
            if strap_fit and name in ("Webbing","Stitch"):
                p=strap_fit(p)
            strap = smooth(103, 121, p[:,2])
            weights = {"camera": 1-strap, "spine_02": strap}
        else:
            if portrait_only and name not in ("ResidentSurface","RestoredSkin"):
                continue
            x, y, z = p[f].mean(1).T
            # Remove the original folded arms and the fabric that fused the legs.
            # Keep the scanned lapels, upper back, scarf, neck and face intact.
            limit = np.interp(z, [87,100,114,124,133,140], [18,16,15.7,16.7,16,14])
            keep = (z > 90) & ((abs(y)<limit) | (z>137))
            keep &= (x>0) | (z>120)
            keep &= ~((x>7)&(z>116)&(y>14))
            if portrait_only:
                # The street outfit has a new continuous throat, knit and
                # collar. Do not keep stray scan triangles under these layers.
                keep &= (z>138.9)&((z>144.4)|(abs(y+1.6)<5.35))
                blend=1-smooth(140,143.3,p[:,2])
                p[:,0] -= 1.31*blend
                p[:,1] -= (.22*blend+.16*(1-smooth(143,145.9,p[:,2])))*(p[:,1]+1.6)
                # Roll the reverse side of the scanned jaw under the new
                # neck before it reaches the earlobe, including on head turns.
                tuck=(1-smooth(-3.12,-1.17,p[:,0]))*(1-smooth(145.26,146.83,p[:,2]))
                p[:,1] -= .215*tuck*(p[:,1]+1.6)
            f = f[keep]
            # Feather the perimeter of the lapels into the moving fabric, including
            # the edges where the arms used to touch the torso in the original scan.
            px,py,pz = p.T
            wing = smooth(11.8,15.6,abs(py))*(1-smooth(126,135,pz))
            back = (1-smooth(119,128,pz))*(1-smooth(-10,0,px))
            edge = np.maximum.reduce((wing,back,1-smooth(90,100,pz)))
            p[:,:2] *= (1-.39*edge[:,None])
            p,normals,uv,f,weights = lips(mesh,p,normals,uv,f)
        mesh.add(name, p, f, weights, uv, normals)


def rings(levels, count=80):
    # Ascending rows, circumferential columns. The duplicated seam has independent UVs.
    a, z = np.meshgrid(np.linspace(0,2*np.pi,count+1),levels)
    q = np.arange(a.size).reshape(a.shape)[:-1,:-1].ravel()
    f = q[:,None]+np.array([0,1,count+2,0,count+2,count+1])
    return a.ravel(),z.ravel(),f.reshape(-1,3)


def fabric(mesh, p, faces, weights, u, v, seam, facing=0., stitching=1.):
    pattern = np.column_stack((seam,u))
    finish = np.column_stack((np.broadcast_to(facing,len(p)), stitching*(1-smooth(.4,1.3,abs(seam)))))
    mesh.add("MeltonWool",p,faces,weights,[np.column_stack((u,v))/6.4,pattern,finish])


def coat(mesh, compact=False, upper=None):
    # One continuous hem. Four drape bones give each front panel independent knee
    # clearance while the back vents trail the kicking foot.
    heights=np.r_[47,47.25,47.7,np.linspace(48,133,41 if compact else 86)]
    if upper is not None:
        heights=np.r_[heights[heights<98],np.linspace(98,136,45)]
    a, z, f = rings(heights,80 if compact else 144)
    front, side = np.cos(a), np.sin(a)
    amount = 1-smooth(47,93,z)
    radius = np.interp(z,[47,47.25,48,72,88,96,108,122,128,133],[21.2,21.6,21.6,20.4,19.4,17,16,17,16.8,11])
    depth = np.interp(z,[47,47.25,48,70,86,94,99,110,123,130,133],[17.3,17.7,17.8,16.2,16,14.8,13,12,10.8,8,5])
    vertical = (.52*np.sin(9*a+.04*z)+.32*np.sin(15*a-.027*z)+.18*np.cos(22*a+.02*z))*(.24+.76*amount)
    vertical += amount**1.6*(.66*np.cos(7*a+.02*z)+.43*np.sin(13*a-.08*z))
    seam = ((a-.18+np.pi)%(2*np.pi)-np.pi)*18
    flap = .64*smooth(-.5,.3,seam)*(1-smooth(0,4.2,seam))
    x = (depth+vertical+flap)*front - 2*smooth(87,116,z)
    x -= 9.4*smooth(105,124,z)*smooth(.55,.97,front)
    x -= 1.65*smooth(95,116,z)*smooth(.15,.89,-front)
    y = (radius+vertical)*side
    if upper is not None:
        x,y=upper(a,z,x,y)
    z0 = z+amount*(.8*np.sin(a+.2)+.5*np.cos(5*a)+1.4*front)
    p = np.column_stack((x,y,z0))
    w = smooth(0,32,98-z)
    right = smooth(-10,10,y)
    forward = smooth(-12,12,x)
    weights = {k:v*(1-w) for k,v in torso_weights(p).items()}
    for suffix, weight in (("l",1-right),("r",right)):
        weights["coat_front_"+suffix] = w*weight*forward
        weights["coat_back_"+suffix] = w*weight*(1-forward)
    hem = z-47.45
    fabric(mesh,p,f,weights,a*18,z,np.where(hem<abs(seam),hem,seam))


def sleeve(mesh,suffix,side,compact=False):
    # A raglan sleeve curves over the shoulder into the neckline. Each
    # generator ends at a different height, from the axilla to the collar.
    a,h,f = rings(np.r_[np.arange(77,109,1. if compact else .65),109+np.linspace(0,1,24 if compact else 53)*23],40 if compact else 96)
    c,s = np.cos(a),side*np.sin(a)
    z = np.minimum(h,109.)
    r = np.interp(z,[77,85,91,100,109],[6.34,6.46,6.3,6.42,6.65])
    fold = np.exp(-((z-98)/8.8)**2)
    r += fold*(.41*np.sin(1.22*z+2.1*c)+.24*np.sin(2.3*z+2*s))
    r += .16*np.cos(4*a+z*.23)+.1*np.sin(7*a-z*.12)
    start = np.column_stack((-2+r*c,19+.93*r*s,z))
    t = np.maximum(h-109.,0)/23
    # The highest point is at the collar, with the end tucked under the
    # chest and back panels of the original coat.
    first = np.column_stack((-2+7.42*c,19.4+6.9*s,119.2+5.8*s))
    second = np.column_stack((-2.6+9.34*c,19.1+4.3*s,126+5.1*s))
    end = np.column_stack((-3+5.5*c,10-3.7*s,122.1+12.7*s))
    u = t[:,None]
    p = (1-u)**3*start+3*u*(1-u)**2*first+3*u*u*(1-u)*second+u**3*end
    # A shallow diagonal seam and short tension folds towards the underarm.
    lateral = p[:,1]
    armhole = 17.25-.54*(p[:,2]-120)-6.4*(1-smooth(111,122,p[:,2]))
    seam = (lateral-armhole)*.88
    stitched = smooth(111,117,p[:,2])*.78
    ripple = .18*np.sin(.94*(p[:,2]-.46*lateral)+c)*np.exp(-((p[:,2]-114)/5.2)**2)
    p[:,0] += c*(ripple-.088*stitched*np.exp(-(seam/.39)**2))
    p[:,1] *= side
    # Distribute the arc between spine, collarbone and humerus. The top
    # stays draped even with both elbows raised for the phone.
    elbow = 1-smooth(93,107,h)
    fixed = smooth(.24,.96,t)
    shoulder = (1-fixed)*smooth(.04,.82,t)*.87
    weights = {"spine_02":fixed,"clavicle_"+suffix:shoulder,
               "upperarm_"+suffix:1-fixed-shoulder-elbow,"lowerarm_"+suffix:elbow}
    fabric(mesh,p,f,weights,a*7,h+7*s*t,seam,stitching=stitched)


def limbs(mesh,suffix,side,compact=False):
    leggings(mesh,suffix,side,compact)
    coat_arm(mesh,suffix,side,compact)


def leggings(mesh,suffix,side,compact=False):
    # Dark leggings continue from the ankle boots up to the hips.
    a,z,f = rings(np.linspace(13,88,42 if compact else 84),28 if compact else 48)
    r = np.interp(z,[13,22,31,36,45,50,68,82,88],[3.6,4.3,5.8,6.1,5.35,5.55,7.75,8.6,7])
    r += .14*np.cos(2.3*z+1.9*np.sin(a))*np.exp(-((z-46)/6)**2)
    p = np.column_stack(((r+.36)*np.cos(a),side*8+r*np.sin(a),z))
    thigh = smooth(41,53,z)
    mesh.add("Grip",p,f,{"thigh_"+suffix:thigh,"calf_"+suffix:1-thigh},[np.column_stack((a*45,z*8))])

def coat_arm(mesh,suffix,side,compact=False):
    sleeve(mesh,suffix,side,compact)

    # A turned cuff with a rounded edge, a returning inside face and knit lining.
    h = [83.8,80,78,77,76.7,76.55,76.45,76.5,76.75,77.1,78,80,82,84,85.3,85.6,85.8,85.9]
    radii = [6.4,6.6,6.65,6.8,7,7.3,7.75,8.0,8.2,8.28,8.3,8.28,8.22,8.17,8.1,8,7.74,7.1]
    a,j,f = rings(np.arange(len(h)),36 if compact else 80)
    z = np.array(h)[j]+.43*np.sin(a+.6*side)
    r = .85*np.array(radii)[j]+.12*np.sin(a*5+z*.3)
    p = np.column_stack((-2+r*np.cos(a),side*19+r*.93*np.sin(a),z))
    fabric(mesh,p,f,"lowerarm_"+suffix,a*8,z,z-85-.43*np.sin(a+.6*side),1.)

    a,z,f = rings([73.9,74,74.3,75,76.5,77,77.6,78.2,79,80,82,84],32 if compact else 80)
    r = np.interp(z,[73.9,74.3,76.5,77.6,78.2,79,84],[1.92,3.12,3.34,3.62,3.89,5.9,6.1])
    p = np.column_stack((-2+r*np.cos(a),side*19+.91*r*np.sin(a),z))
    mesh.add("InnerCuff",p,f,"lowerarm_"+suffix,[np.column_stack((a*11,z*2.2))])


def boot(mesh,suffix,side):
    # The feet in the standing scan share triangles along the inner soles.
    # Model independent boots with a flexible toe, rolled collar and crossed laces.
    def add(name,p,f,uv):
        calf = smooth(8,18,p[:,2])
        toe = smooth(9,15,p[:,0])*(1-calf)
        mesh.add(name,p,f,{"calf_"+suffix:calf,"ball_"+suffix:toe,
                           "foot_"+suffix:1-calf-toe},[uv])

    def shell(name,profile):
        a,j,f = rings(np.arange(len(profile)),64)
        z,back,front,width = np.array(profile)[j].T
        # A rounded rectangular last with a narrower heel and a gently lifted toe.
        c,s = np.cos(a),np.sin(a)
        x = .5*(front+back+(front-back)*np.sign(c)*abs(c)**.77)
        y = width*np.sign(s)*abs(s)**.78*(1-.12*smooth(5,13,11-x))
        y += side*8
        z += .62*smooth(12,18,x)+.17*smooth(4,7,-x)
        p = np.column_stack((x,y,z))
        add(name,p,f,np.column_stack((a*80,z*8)))

    shell("Grip",[(.07,4.5,4.51,.005),(.08,-6.5,17.4,4.85),(.25,-6.9,17.9,5.1),
                  (1.34,-6.9,17.9,5.1),(1.57,-6.67,17.72,4.94),(1.72,-6.86,17.84,5.1),
                  (2.31,-6.86,17.84,5.1),(2.55,-6.48,17.55,4.96)])
    shell("Enamel",[(2.38,-6.54,17.57,4.99),(2.87,-6.42,17.48,4.88),(3.3,-6.18,17.06,4.78),
                    (4.8,-6.06,16.32,4.58),(5.5,-6.06,15.1,4.58),(6.15,-6.03,11.84,4.63),
                    (7.9,-6.,8.7,4.57),(9.9,-6.03,6.37,4.55),(12,-6.22,5.45,4.78),
                    (13.8,-6.3,5.37,4.94),(16.1,-6.4,5.46,5.08),(17.5,-6.5,5.64,5.13)])
    shell("Webbing",[(16.3,-6.4,5.55,5.04),(16.65,-6.7,5.76,5.4),(17.9,-6.65,5.79,5.4),
                     (18.25,-6.49,5.55,5.19),(18.4,-6.24,5.38,4.97),(18.16,-2.9,3.1,2.86)])
    for ysign in [-1,1]:
        for x,z,x1,z1 in ((11.4,6.25,8.85,7.86),(8.85,7.86,6.7,9.6),(6.7,9.6,5.45,11.9),
                           (5.45,11.9,5.29,13.7),(5.29,13.7,5.42,15.8)):
            a,t,f = rings(np.linspace(0,1,13),8)
            bulge = .31*np.sin(t*np.pi)+.1*ysign
            p = np.column_stack((x+(x1-x)*t+bulge+.13*np.cos(a),side*8+ysign*(2.4-4.8*t),
                                 z+(z1-z)*t+bulge+.13*np.sin(a)))
            add("Webbing",p,f if ysign>0 else f[:,::-1],np.column_stack((t*45,a)))


def hand(mesh,suffix,side,subdivisions=2):
    with np.load(HAND) as data:
        channels=np.column_stack((data["points"]/10, data["weights"]))
        uv, polys, charts = data["uv"],data["quads"].astype(int),data["uvquads"].astype(int)
    for _ in range(subdivisions):
        channels,polys = subdivide(channels,polys)
        uv,charts = subdivide(uv,charts)
    wrist = mesh.bones["hand_"+suffix][1]
    p = channels[:,:3] @ hand_basis(side).T + wrist
    p[:,:2] -= (p[:,:2]-wrist[:2])*.15*smooth(-.1,2,p[:,2,None]-wrist[2])
    f = polys[:,[0,1,2,0,2,3]].reshape(-1,3)
    corners = charts[:,[0,1,2,0,2,3]].reshape(-1,3)
    if side>0:
        f, corners = f[:,::-1],corners[:,::-1]
    normals = surface_normals(p,f)
    pair, ids = np.unique(np.stack((f,corners),axis=-1).reshape(-1,2),axis=0,return_inverse=True)
    vertex = pair[:,0]
    names = ["hand_"+suffix]+[f"{digit}_0{i}_{suffix}" for digit in DIGITS for i in (1,2,3)]
    weights = dict(zip(names,channels[vertex,3:].T))
    blend = smooth(-.4,1.1,p[vertex,2]-wrist[2])
    weights["hand_"+suffix] *= 1-blend
    weights["lowerarm_"+suffix] = blend
    mesh.add("PhotographerHand",p[vertex],ids.reshape(-1,3),weights,[uv[pair[:,1]]],normals[vertex])


def build():
    mesh=CitizenMesh(skeleton())
    body(mesh)
    coat(mesh)
    for suffix,side in SIDES:
        limbs(mesh,suffix,side)
        boot(mesh,suffix,side)
        hand(mesh,suffix,side)
    mesh.write()


if __name__ == "__main__":
    build()
