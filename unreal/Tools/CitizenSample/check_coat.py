"""Check the actual skinned cloth against the trousers and boots, including between keys."""
import json
import numpy as np
from scipy.spatial import cKDTree

from check_motions import sample_world
from motion_mesh import CitizenMesh, WORK, SIDES, boot, coat, limbs, skeleton


def skin_data(parts, bind):
    # Keep the exported four largest influences. UE quantizes weights to bytes.
    start = 0
    vertices, faces, joint, weight = [],[],[],[]
    for p,_,_,j,w,f in parts:
        faces.append(f+start)
        vertices.append(p)
        weight.append(w)
        joint.append(j)
        start += len(p)
    p,j,w = map(np.concatenate,(vertices,joint,weight))
    w = np.rint(w*255)
    w /= w.sum(1,keepdims=True)
    local = np.concatenate((p[:,None]-bind[j],np.ones((*w.shape,1))),axis=2)
    def deform(transform):
        points = np.einsum("nkij,nkj,nk->ni",transform[j],local,w)
        return points[triangles]
    triangles = np.concatenate(faces)
    return deform


def intersections(cloth,body):
    # Broad phase with triangle bounds, then exact separating axes for each pair.
    cloth = cloth[cloth[:,:,2].min(1)<=body[:,:,2].max()]
    body = body[body[:,:,2].max(1)>=cloth[:,:,2].min()]
    a,b = cloth.mean(1),body.mean(1)
    ra = np.linalg.norm(cloth-a[:,None],axis=2).max()
    rb = np.linalg.norm(body-b[:,None],axis=2).max(1)
    hits = cKDTree(a).query_ball_point(b,ra+rb)
    indexes = np.flatnonzero([len(group)>0 for group in hits])
    if not len(indexes):
        return np.empty((0,3))
    i = np.concatenate(hits[indexes])
    j = np.repeat(indexes,[len(group) for group in hits[indexes]])
    return intersecting_pairs(cloth[i],body[j])


def intersecting_pairs(p,q):
    close = ((p.min(1)<=q.max(1))&(q.min(1)<=p.max(1))).all(1)
    p,q = p[close],q[close]
    if not len(p):
        return np.empty((0,3))
    e,f = (t-np.roll(t,1,axis=1) for t in (p,q))
    axes = np.concatenate([np.cross(e[:,0],e[:,1])[:,None],
                           np.cross(f[:,0],f[:,1])[:,None],
                           np.cross(e[:,:,None],f[:,None]).reshape(-1,9,3)],axis=1)
    x,y = (np.einsum('nki,nji->nkj',t,axes) for t in (p,q))
    touching = ((x.max(1)>=y.min(1)-1e-7)&(y.max(1)>=x.min(1)-1e-7)).all(1)
    return p[touching].mean(1)


def fractional(clip,substeps):
    tracks = {}
    for joint,keys in clip["tracks"].items():
        k = np.asarray(keys)
        # Interpolate local rotations by the shortest arc, including the wrap.
        flips = ((k[1:,3:]*k[:-1,3:]).sum(1)<0)
        k[1:,3:] *= np.cumprod(np.where(flips,-1,1))[:,None]
        t = np.arange(substeps)[None,:,None]/substeps
        keys = ((1-t)*k[:-1,None]+t*k[1:,None]).reshape(-1,7)
        keys[:,3:] /= np.linalg.norm(keys[:,3:],axis=1,keepdims=True)
        tracks[joint] = np.vstack([keys,keys[0]])
    return dict(clip,tracks=tracks,frames=clip["frames"]*substeps)


def check(actions,substeps=4,compact=False):
    rig = skeleton()
    mesh = CitizenMesh(rig)
    if compact:
        from street_tailoring import shoulder_shell
        coat(mesh,compact=True,upper=shoulder_shell)
    else:
        coat(mesh)
    for suffix,side in SIDES:
        limbs(mesh,suffix,side,compact=compact)
        boot(mesh,suffix,side)
    bind = np.array([origin for _,origin in rig.values()])
    drape = skin_data([mesh.parts["MeltonWool"][0]],bind)
    legs = skin_data(mesh.parts["Grip"]+mesh.parts["Enamel"]+mesh.parts["Webbing"],bind)
    failures = 0
    for name,clip in actions.items():
        p,r = sample_world(rig,fractional(clip,substeps))
        poses = np.stack([np.concatenate((r[key].as_matrix(),p[key][:,:,None]),axis=-1)
                          for key in rig],axis=1)
        bad = []
        for i,transform in enumerate(poses[:-1]):
            points = intersections(drape(transform),legs(transform))
            if len(points):
                bad.append((i/substeps,len(points),points.mean(0).round(1).tolist()))
        print(name,len(poses)-1,"sampled poses,",len(bad),"poses with intersections",bad[:12],flush=True)
        failures += len(bad)
    return failures


if __name__=="__main__":
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument("--compact",action="store_true",help="Check the in-game photographer")
    compact=parser.parse_args().compact
    clips = json.loads((WORK/("GaeunClips.json" if compact else "CitizenClips.json")).read_text(encoding="utf-8"))
    if check({k:clips[k] for k in ("Walk","Run","Flee")},compact=compact):
        raise SystemExit("Coat intersects a trouser leg or boot")
