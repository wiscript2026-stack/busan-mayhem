"""Check the exported hair against the skinned coat, knit and camera straps."""
import json

import numpy as np

from check_coat import fractional, intersecting_pairs, sample_world, skin_data
from motion_mesh import SIDES, WORK, coat_arm, skeleton
from roster import Outfit
from street_tailoring import photographer, walking_coat


def bounds(tris,size):
    # These blocks follow the bind-pose spatial ordering, but all bounds
    # are recomputed on deformed triangles to include moving sleeves.
    offset=np.arange(0,len(tris),size)*3
    flat=tris.reshape(-1,3)
    return np.minimum.reduceat(flat,offset),np.maximum.reduceat(flat,offset)


def patches(parts,bind):
    # Each strand runs from crown to tips and each ring around the entire
    # collar. Group nearby triangles so a patch doesn't span the whole body.
    chunks=[]
    for points,*attrs,faces in parts:
        x,y,z=points[faces].mean(1).T
        order=np.lexsort((x,np.floor(y/3),np.floor(z/3)))
        chunks.append((points,*attrs,faces[order]))
    return skin_data(chunks,bind)


def contact(hair,cloth):
    # Axis-aligned broad phase in the upper spine's moving frame, followed
    # by exact triangle tests. Only visit overlapping patches at each level.
    i,j=np.array([0]),np.array([0])
    for size in (128,32,8,2):
        a,b=bounds(hair,size)
        c,d=bounds(cloth,size)
        if size==128:
            i,j=np.indices((len(a),len(c))).reshape(2,-1)
        else:
            i,j=children(i,j,4,len(a),len(c))
        keep=((a[i]<=d[j])&(c[j]<=b[i])).all(1)
        i,j=i[keep],j[keep]
        if not len(i):
            return np.empty((0,3))
    i,j=children(i,j,2,len(hair),len(cloth))
    return intersecting_pairs(hair[i],cloth[j])


def children(i,j,branch,n,m):
    a,b=np.indices((branch,branch)).reshape(2,-1)
    p=(i[:,None]*branch+a).ravel()
    q=(j[:,None]*branch+b).ravel()
    ok=(p<n)&(q<m)
    return p[ok],q[ok]


def check(actions,substeps=2,stride=1):
    rig=skeleton()
    mesh=Outfit(rig)
    photographer(mesh)
    walking_coat(mesh)
    for suffix,side in SIDES:
        coat_arm(mesh,suffix,side,compact=True)
    bind=np.array([origin for _,origin in rig.values()])
    strands=patches(mesh.parts["GaeunHair"],bind)
    items=mesh.parts["MeltonWool"]+mesh.parts["StreetFabric"]
    # Exclude only the facial features (mouth/teeth) in StreetFabric.
    cloth=patches([chunk for chunk in items if chunk[0][:,2].min()<140],bind)
    failures=0
    for name,clip in actions.items():
        p,r=sample_world(rig,fractional(clip,substeps))
        inv=r["spine_02"].inv()
        def local(key):
            origin=inv.apply(p[key]-p["spine_02"])+rig["spine_02"][1]
            return np.concatenate(((inv*r[key]).as_matrix(),origin[:,:,None]),axis=2)
        poses=np.stack([local(key) for key in rig],axis=1)[:-1:stride]
        bad=[]
        for i,pose in enumerate(poses):
            points=contact(strands(pose),cloth(pose))
            if len(points):
                bad.append((i*stride/substeps,len(points),points.mean(0).round(1).tolist()))
        print(name,len(poses),"poses,",len(bad),"with hair contact",bad[:4],flush=True)
        failures+=len(bad)
    return failures


if __name__=="__main__":
    clips=json.loads((WORK/"GaeunClips.json").read_text(encoding="utf-8"))
    if check(clips):
        raise SystemExit("Hair intersects clothing")
