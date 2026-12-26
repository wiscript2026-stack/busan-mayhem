"""Pose the photographer's right hand around a remote. Local design units are millimetres."""
from pathlib import Path

import numpy as np
from scipy.spatial.transform import Rotation

from hand import wrist_center, wrist_top


def unit(v):
    return v / np.maximum(1.e-12, np.linalg.norm(v, axis=-1, keepdims=True))


# Radial (towards the thumb), dorsal (out of the back of the hand), and longitudinal.
# The forearm rises out of the knit and the palm turns in to cradle the release.
LONG = unit(np.array([.18,.71,.68]))
RADIAL = unit(np.array([-.74,-.34,.62])-LONG*(np.array([-.74,-.34,.62])@LONG))
DORSAL = np.cross(LONG,RADIAL)
FRAME = np.column_stack((RADIAL,DORSAL,LONG))
WRIST = np.array([.244, .099, 1.328])
FLEXION = ((32.4,84,120.8),(45.7,123.2,166.6),(52.6,118,172.9),(56.9,87.6,124.7))
ADDUCTION = ((-.06,-.04,-.02),(-.02,.015,.07),(.025,.07,.13),(.09,.14,.19))
THUMB_PATH = ((.559,-.619,.551),(.180,-.618,.766),(-.141,.137,.981))
THUMB_ROLL = (-32.,-18.,0.)
REMOTE_CENTER = np.array([0.,-27.,74.])
REMOTE_AXIS = unit(np.array([1.,-.13,.33]))
REMOTE_ACROSS = unit(np.cross(REMOTE_AXIS,[0.,1.,0.]))
REMOTE_FRAME = np.column_stack((REMOTE_AXIS,REMOTE_ACROSS,np.cross(REMOTE_AXIS,REMOTE_ACROSS)))
CASE_EDGE = ((-8.0,2.5),(-7.6,1.4),(-6.6,.5),(-5.0,0),(2.7,0),(3.2,.28),
             (3.5,.32),(3.9,0),(5.65,.18),(6.9,.75),(7.7,1.65),(8.0,2.6))
BUTTONS = ((39.,-3.,6.6,1.3),(-8.,-2.4,3.,.70))


def world(p):
    return WRIST + p @ FRAME.T * .001


def quaternion_product(a,b):
    xyz = a[...,3:]*b[...,:3]+b[...,3:]*a[...,:3]+np.cross(a[...,:3],b[...,:3])
    return np.concatenate((xyz, a[...,3:]*b[...,3:]-(a[...,:3]*b[...,:3]).sum(axis=-1,keepdims=True)),axis=-1)


def pose_vertices(points, weights, joints):
    # Each phalanx keeps its measured length. The index arches over the top edge,
    # the middle and ring fingers cradle the side, and the little finger sits lower.
    rotations = [np.eye(3)]
    offsets = [np.zeros(3)]
    for digit,chain in enumerate(joints):
        rotation = np.eye(3)
        pivot = chain[0].copy()
        for part,vector in enumerate(np.diff(chain,axis=0)):
            if digit == 0:
                aim = unit(np.array(THUMB_PATH[part]))
            else:
                theta = np.deg2rad(FLEXION[digit-1][part])
                aim = unit(np.array([ADDUCTION[digit-1][part],-np.sin(theta),np.cos(theta)]))
            before = unit(rotation@vector)
            axis = np.cross(before,aim)
            change = np.arctan2(np.linalg.norm(axis),np.dot(before,aim))
            rotation = Rotation.from_rotvec(unit(axis)*change).as_matrix() @ rotation
            if digit==0:
                rotation = Rotation.from_rotvec(aim*np.deg2rad(THUMB_ROLL[part])).as_matrix() @ rotation
            rotations.append(rotation)
            offsets.append(pivot-rotation@chain[part])
            pivot = pivot + aim*np.linalg.norm(vector)
    # Dual-quaternion blending preserves the volume around the proximal knuckles.
    real = Rotation.from_matrix(rotations).as_quat()
    translations = np.column_stack((offsets,np.zeros(len(offsets))))
    dual = .5*quaternion_product(translations,real)
    sign = np.sign(real[weights.argmax(1)] @ real.T)
    signed = weights*sign
    q, qd = signed@real, signed@dual
    length = np.linalg.norm(q,axis=1,keepdims=True)
    q /= length
    qd /= length
    displacement = 2*quaternion_product(qd,q*np.array([-1,-1,-1,1]))[:,:3]
    return Rotation.from_quat(q).apply(points)+displacement


def subdivide(pos,quads):
    """Catmull-Clark on the joined control cage, with the open cuff boundary preserved."""
    ends = np.stack((quads,np.roll(quads,-1,axis=1)),axis=2).reshape(-1,2)
    edges, ids, count = np.unique(np.sort(ends,axis=1),axis=0,return_inverse=True,return_counts=True)
    ids = ids.reshape(quads.shape)
    center = pos[quads].mean(1)
    mid = pos[edges].mean(1)
    faces_at_edge = np.zeros_like(mid)
    for col in ids.T:
        np.add.at(faces_at_edge,col,center)
    edge_pos = np.where((count==2)[:,None],(2*mid+faces_at_edge)*.25,mid)
    face_sum, middle_sum = np.zeros_like(pos), np.zeros_like(pos)
    for col in quads.T:
        np.add.at(face_sum,col,center)
    for col in edges.T:
        np.add.at(middle_sum,col,mid)
    degree = np.bincount(quads.ravel(),minlength=len(pos))[:,None].clip(1)
    old = (face_sum/degree+2*middle_sum/degree+(degree-3)*pos)/degree
    border = edges[count==1]
    neighbors = np.zeros_like(pos)
    np.add.at(neighbors,border[:,0],pos[border[:,1]])
    np.add.at(neighbors,border[:,1],pos[border[:,0]])
    rim = np.unique(border)
    old[rim] = .75*pos[rim]+.125*neighbors[rim]
    face_ids = len(pos)+len(edges)+np.arange(len(quads))
    edge_ids = len(pos)+ids
    children = np.stack((quads,edge_ids,np.broadcast_to(face_ids[:,None],quads.shape),
                         np.roll(edge_ids,1,axis=1)),axis=2).reshape(-1,4)
    return np.vstack((old,edge_pos,center)), children


def primitive(pos,faces,uv,corners):
    tri = pos[faces]
    face = np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
    normals = np.zeros_like(pos)
    for col in faces.T:
        np.add.at(normals,col,face)
    pairs, idx = np.unique(np.stack((faces,corners),axis=-1).reshape(-1,2),axis=0,return_inverse=True)
    return pos[pairs[:,0]],unit(normals)[pairs[:,0]],uv[pairs[:,1]],idx.reshape(-1,3)


def panel_distance(radial,depth,profile):
    """Distance and outward direction to a bevelled profile in (radial, depth) space."""
    profile=np.asarray(profile)
    points=np.column_stack((radial,depth))
    nearest=np.zeros_like(points)
    squared=np.full(len(points),np.inf)
    # Flat caps extend inwards past the centre of both the handle and the keys.
    rim=np.vstack(([-300,profile[0,1]],profile,[-300,profile[-1,1]]))
    for a,b in zip(rim,rim[1:]):
        edge=b-a
        t=np.clip(((points-a)@edge)/(edge@edge),0,1)
        delta=points-(a+t[:,None]*edge)
        d2=(delta*delta).sum(1)
        take=d2<squared
        nearest[take]=delta[take]
        squared[take]=d2[take]
    inside=(depth>profile[0,1])&(depth<profile[-1,1])&(radial<np.interp(depth,profile[:,1],profile[:,0]))
    sign=np.where(inside,-1.,1.)
    return np.sqrt(squared)*sign,unit(nearest)*sign[:,None]


def remote_contact(points):
    local=(points-REMOTE_CENTER)@REMOTE_FRAME
    xy=local[:,:2]-[7.5,0]
    corner=abs(xy)-[45.5-8.8,14.8-8.8]
    planar=np.linalg.norm(corner.clip(0),axis=1)+np.minimum(corner.max(1),0)-8.8
    direction=unit(corner.clip(0))*np.sign(xy)
    inner=corner.max(1)<0
    direction[inner]=np.eye(2)[corner[inner].argmax(1)]*np.sign(xy[inner])
    dist,n=panel_distance(planar,local[:,2],[(-inset,z) for z,inset in CASE_EDGE])
    normal=np.column_stack((n[:,:1]*direction,n[:,1]))
    for u,v,r,h in BUTTONS:
        delta=local[:,:2]-[u,v]
        key,n=panel_distance(np.linalg.norm(delta,axis=1),local[:,2],
                             [(r,7.85),(r+.2,8.10),(r-.05,7.85+h*.77),(r-.7,7.85+h)])
        use=key<dist
        normal[use]=np.column_stack((n[use,:1]*unit(delta[use]),n[use,1]))
        dist[use]=key[use]
    return dist,normal@REMOTE_FRAME.T


def posed_hand(cuff):
    with np.load(Path(__file__).parent/"HandSource/RightHand.npz") as data:
        posed = pose_vertices(data["points"],data["weights"],data["joints"])
        pos = np.column_stack((posed,data["points"][:,2]))
        uv, quads, corners = data["uv"],data["quads"].astype(int),data["uvquads"].astype(int)
    for _ in range(2):
        pos,quads = subdivide(pos,quads)
        uv,corners = subdivide(uv,corners)
    rest_length=pos[:,3].copy()
    pos=pos[:,:3].copy()
    # The flesh settles on the casing and the actual top of the shutter key.
    # Project only the fraction of a millimetre remaining after posing the joints.
    for _ in range(2):
        distance,outward=remote_contact(pos)
        pos+=np.maximum(0,.045-distance)[:,None]*outward
    pos = world(pos)
    # Seat the single wrist surface in the actual scanned sleeve opening.
    z = pos[:,2]
    center = wrist_center(z)
    delta = pos[:,:2]-center
    a = np.arctan2(delta[:,1],delta[:,0])
    above = z-wrist_top(a)
    r = np.linalg.norm(delta,axis=1)
    if cuff is not None:
        rim = np.interp(a,cuff.angle,cuff.radius,period=2*np.pi)
        taper = np.interp(a,cuff.angle,cuff.taper,period=2*np.pi)
        blend = np.clip((above-.003)/.033,0,1)
        blend = blend*blend*(3-2*blend)
        target = rim+np.clip(above,-.030,.027)*taper-.00032
        carpals=np.clip((47-rest_length)/27,0,1)
        carpals=carpals*carpals*(3-2*carpals)
        pos[:,:2] += unit(delta)*((target-r)*(1-blend)*carpals)[:,None]
    # The submerged end is hidden by the folded knit, including from below.
    keep = (above[quads].max(1)>-.023)|(rest_length[quads].min(1)>28)
    faces = quads[keep][:,[0,1,2,0,2,3]].reshape(-1,3)
    charts = corners[keep][:,[0,1,2,0,2,3]].reshape(-1,3)
    return primitive(pos,faces,uv,charts)


def scanned_grip(points,cuff):
    """Remove the old scan, including its fused prop; terminate the skin inside the knit."""
    x,y,z = points.T
    delta = points[:,:2]-wrist_center(z)
    angle = np.arctan2(delta[:,1],delta[:,0])
    above = z-wrist_top(angle)
    aperture = np.interp(angle,cuff.angle,cuff.radius,period=2*np.pi)
    near = (x>.159)&(x<.302)&(y>.028)&(y<.194)&(z<1.482)
    return near & (above>-.008) & ((z>1.351)|(np.linalg.norm(delta,axis=1)<aperture+.002+np.maximum(above,0)*.93))


def shutter_remote():
    # A rounded body lies diagonally across the palm. The button sits under
    # the opposing thumb on its outer face; both controls are actual geometry.
    axis,across,out = REMOTE_FRAME.T
    center = REMOTE_CENTER
    parts, uv, faces = [], [], []
    angle = np.arange(64)*2*np.pi/64

    def loops(rings):
        start = sum(map(len,parts))
        n = len(rings[0])
        for ring in rings:
            parts.append(ring)
            uv.append(ring[:,:2]*.48)
        for j in range(len(rings)-1):
            a = start+j*n+np.arange(n)
            b = start+j*n+np.roll(np.arange(n),-1)
            faces.extend(np.stack((a,b,b+n,a,b+n,a+n),axis=1).reshape(-1,3))
        for i,reverse in ((0,True),(len(rings)-1,False)):
            ring=rings[i]
            cap=sum(map(len,parts))
            middle=ring.mean(0)
            inset=middle+(ring-middle)*.94
            parts.extend((inset,middle[None,:]))
            uv.extend((inset[:,:2]*.48,middle[None,:2]*.48))
            for k in range(n):
                j=(k+1)%n
                band=((start+i*n+k,start+i*n+j,cap+j),(start+i*n+k,cap+j,cap+k),(cap+k,cap+j,cap+n))
                faces.extend(tuple(reversed(t)) if reverse else t for t in band)

    # Counterclockwise outlines in the plane seen from the button side.
    def outline(length,width,radius):
        bits=[]
        for sx,sy,base in ((1,1,0),(-1,1,90),(-1,-1,180),(1,-1,270)):
            a=np.deg2rad(base+np.linspace(0,90,16))
            bits.append(np.column_stack((sx*(length-radius)+radius*np.cos(a),
                                         sy*(width-radius)+radius*np.sin(a))))
        return np.vstack(bits)

    rings=[]
    for depth,inset in CASE_EDGE:
        profile=outline(45.5-inset,14.8-inset,8.8-inset)
        profile[:,0]+=7.5
        rings.append(center+profile[:,0,None]*axis+profile[:,1,None]*across+depth*out)
    loops(rings)
    body_faces=len(faces)
    for length,width,radius,height in BUTTONS:
        base=center+length*axis+width*across+7.85*out
        rings=[base+rad*(np.cos(angle)[:,None]*axis+np.sin(angle)[:,None]*across)+h*out
               for h,rad in ((0,radius),(.25,radius+.2),(height*.77,radius-.05),(height,radius-.7))]
        loops(rings)
    p,tex=world(np.vstack(parts)),np.vstack(uv)
    return [primitive(p,tri,tex,tri) for tri in (np.asarray(faces[:body_faces]),np.asarray(faces[body_faces:]))]
