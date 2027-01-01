"""Fit the CC0 head to Minjun's runner rig. Source is kept in its original GLB."""
import hashlib
import json
import struct
from pathlib import Path

import numpy as np
from scipy.interpolate import CubicSpline
from scipy.spatial import cKDTree

from motion_mesh import WORK, smooth, surface_normals, unit

SOURCE = Path(__file__).with_name("PortraitSource") / "east-asian-man-head.glb"


def portrait_source():
    # Mint, East Asian Man Head. A single primitive with uncompressed buffers.
    data = SOURCE.read_bytes()
    if hashlib.sha256(data).hexdigest() != "deb1173369cd5b089fa4403ae03342167f7b3c27352eed7f974bb93742766341":
        raise ValueError("Expected the original CC0 East Asian Man Head GLB")
    size, = struct.unpack_from("<I", data, 12)
    doc = json.loads(data[20:20+size])
    primitive = doc["meshes"][0]["primitives"][0]

    def view(index):
        buf = doc["bufferViews"][index]
        start = 28 + size + buf.get("byteOffset", 0)
        return data[start:start+buf["byteLength"]]

    def array(index):
        item = doc["accessors"][index]
        dtype = {5126: "<f4", 5125: "<u4"}[item["componentType"]]
        return np.frombuffer(view(item["bufferView"]), dtype).reshape(item["count"], -1)

    # Copy the embedded JPEG streams verbatim. The skin and hair response is
    # defined in the material so it follows time of day and camera distance.
    for slot, target in [(0, "Portrait"), (2, "Normal")]:
        (WORK / ("T_Minjun" + target + ".jpg")).write_bytes(view(doc["images"][slot]["bufferView"]))
    attrs = primitive["attributes"]
    return (array(attrs["POSITION"]).astype(float), array(attrs["TEXCOORD_0"]),
            array(primitive["indices"]).reshape(-1, 3)[:, ::-1])


def swept_hair(mesh, positions, normals):
    """Layer tapered locks over the solid scalp. Bake them into the head section."""
    # Project comb guides onto the actual sculpt in head space. No per-frame
    # groom simulation or transparency sorting for street-level bystanders.
    pivot=np.array([-2.4,0,167.3])
    offsets=positions-pivot
    tree=cKDTree(unit(offsets))
    radius=np.linalg.norm(offsets,axis=1)
    rng=np.random.default_rng(2387)
    # Paired guides bound each flow, starting at the parting and finishing
    # at the fringe, temples and nape. Coordinates in cm from the pivot.
    flows=[
        (39,[[7.3,-2.4,7.3],[9.,-.7,6.75],[9.4,1.4,5.65],[9.,3.6,4.35],[8.2,4.8,2.2]],
            [[-2,-1.7,13],[1,3,13],[2,7,10],[.2,9,6],[-2,8,1.7]]),
        (24,[[7.4,-2.3,7.8],[8.6,-3.5,6.6],[7.1,-4.8,5.25],[5.7,-6,3.15],[4.1,-7.3,-1.1]],
            [[-2,-2.1,13],[0,-5,12],[0,-8,8],[-1,-9,4.7],[-3,-8,1.2]]),
        (20,[[-1,-2,12],[-1,3,12],[-2.2,7,8.5],[-3,8,4],[-4.4,8,-1]],
            [[-2,-2,12],[-3,-5,11],[-3.6,-7,6],[-4,-8,3],[-5,-7,-1.2]]),
        (28,[[-1,3,12],[-3,7,9],[-4,8,5],[-4.7,7,0],[-5.4,6,-4.3]],
            [[-2,-5,12],[-4,-7,8.5],[-5,-8,5],[-5,-7,0],[-6,-6,-4.2]])]
    pts=[]; ns=[]; faces=[]; masks=[]
    steps=17
    t=np.linspace(0,1,steps)[:,None]
    lift=np.sin(np.pi*t)
    start=0
    for count,left,right in flows:
        for j in range(count):
            w=(j+.1+rng.uniform(-.23,.23))/count
            guide=(1-w)*np.array(left)+w*np.array(right)
            guide+=rng.normal(0,.235,guide.shape)
            if w>.42 and guide[0,0]<0:
                guide[1:4,0]-=3.2*np.sin(np.pi*w)
            centre=CubicSpline(np.linspace(0,1,5),guide)(t.ravel())
            amplitude=rng.uniform(.265,.535)
            size=rng.uniform(.079,.209)
            # One shallow arched ribbon with a few finer strands at its edges.
            for k in range(4):
                fine=k>0
                width=rng.uniform(.013,.034) if fine else size
                u=np.linspace(-1,1,2 if fine else 4)
                strand=centre.copy()
                if fine:
                    strand+=rng.normal(0,.18,3)+rng.normal(0,.25,3)*t*t
                d=unit(strand)
                dist,idx=tree.query(d,k=14)
                mix=np.exp(-dist**2/.007)
                mix/=mix.sum(1,keepdims=True)
                axis=unit(np.sum(normals[idx]*mix[:,:,None],axis=1))
                r=np.sum(mix*radius[idx],axis=1,keepdims=True)
                track=pivot+r*d
                tangent=unit(np.gradient(track,axis=0))
                across=unit(np.cross(tangent,axis))
                axis=unit(np.cross(across,tangent))
                rise=(amplitude+(.067 if fine else 0))*lift**.57-.163
                taper=(1-t**2.1)*.9+.014
                lateral=(width*taper*u)[:,:,None]
                points=(track+axis*rise)[:,None,:]+lateral*across[:,None,:]
                points+=axis[:,None,:]*(.28*width*taper*(1-u*u))[:,:,None]
                normal=unit(axis[:,None,:]+(.18*u)[None,:,None]*across[:,None,:])
                grid=np.arange(steps*len(u)).reshape(steps,-1)
                q=grid[:-1,:-1].ravel()
                f=q[:,None]+np.array([0,1,1+len(u),0,1+len(u),len(u)])+start
                flow=rng.uniform(0,4)+np.broadcast_to(width*u,(steps,len(u)))+.022*np.sin(6*t)
                pigment=rng.uniform(.73,1.39)*(.72+.32*lift)
                pts.append(points.reshape(-1,3))
                ns.append(normal.reshape(-1,3))
                faces.append(f.reshape(-1,3))
                masks.append(np.column_stack((flow.ravel(),np.repeat(pigment,len(u)),
                                              np.tile(u,steps),np.repeat(t,len(u)))))
                start+=len(normal)*len(u)
    uv=np.concatenate(masks)
    # Comb.y > 1 tags these ribbons. Reuse the scalp material and head joint.
    mesh.add("MinjunPortrait",np.concatenate(pts),np.concatenate(faces),"head",
             [uv[:,2:]*.003+[.3197,.3228],np.column_stack((uv[:,0],1.6+uv[:,1]))],
             np.concatenate(ns))


def minjun_head(mesh):
    source, uv, faces = portrait_source()
    # GLB +Z forward, Y up to our +X forward, Z up. Weld UV splits for the
    # sculpt and normal calculation only. Keep UV indices for export.
    pts, weld = np.unique(source, axis=0, return_inverse=True)
    weld = weld.ravel()
    side, h, front = pts.T
    facial = smooth(.12, .51, front)
    nape = (1 - smooth(-.55, -.25, h)) * (1 - smooth(.22, .42, front))
    x = 16.4 * front - 2.08 - 1.18 * nape
    y = -16.63 * side
    z = 164.74 + 16.35 * h - 4.3 * nape
    # Keep the open bottom of the neck inside the lined collar during yaw.
    z -= (1 - smooth(-.5, -.29, h)) * smooth(.15, .41, -front) * 2.6
    # Subtle individual features, with a softer jaw angle and an asymmetric
    # swept fringe. Distances below are centimetres in the neutral pose.
    cheek = np.exp(-((h+.023)/.162)**2 - ((abs(side)-.273)/.152)**2)
    brow = np.exp(-((h-.242)/.072)**2 - ((abs(side)-.211)/.163)**2)
    x += facial * (.16 * cheek + .215 * brow - .09 * side)
    eyelids = np.exp(-((h-.166)/.066)**2-((abs(side)-.202)/.117)**2)*facial
    z += (h-.166)*eyelids*(3.9-5*side)
    y *= 1 - .061 * np.exp(-((h+.33)/.17)**2) * smooth(-.06, .35, front)
    x += .17 * facial * np.exp(-((h+.405)/.09)**2)
    # Shape the part and wave in the silhouette instead of painting shadows.
    part = side - .129 + .142 * (h-.5)
    crown = smooth(.395, .57, h) * smooth(-.52, .31, front)
    lock = np.exp(-((part+.216)/.235)**2) * np.exp(-((h-.625)/.33)**2)
    root = np.exp(-(part/.069)**2)
    x += crown*(.53 * lock - .325 * root)
    z += crown*(.32 * lock - .36 * root - .12 * side)
    y += .51*crown*smooth(.58,.93,h)
    positions = np.column_stack([x,y,z])
    normals = surface_normals(positions, weld[faces])

    # UV1 controls the direction of combed strands through the fringe and
    # temple. Dark brows, irises and the mouth stay on the skin shader.
    temple = smooth(.26,.47,abs(side)) * smooth(-.13,.24,h)
    hair = np.maximum.reduce([smooth(.327,.431,h),temple,1-smooth(-.27,-.04,front)])
    hair *= smooth(-.39,-.22,h)
    band = np.sqrt((part*.88)**2 + (.79-h-.39*abs(part))**2 + .0004)
    flow = np.where(part<0,1,-1)*band*16. + .37 * front
    back = 1-smooth(.09,.43,front)
    flow = flow*(1-back)+(side*15.+1.32*h+.28*np.sin(8*h))*back
    eye = facial * np.exp(-((h-.164)/.048)**2-((abs(side)-.194)/.091)**2)
    # Suppress remnants of the source shirt behind the standing collar.
    edge = np.maximum(1-smooth(-.86,-.75,h),
                      (1-smooth(-.505,-.41,h))*smooth(.17,.3,-front))
    head = smooth(150,156,z)
    jaw = smooth(2,6.5,x)*(1-smooth(160.44,161.32,z))*smooth(153,155.8,z)
    neck = smooth(146,150,z)
    weights = {"head":head*(1-jaw), "jaw":head*jaw,
               "neck_01":neck*(1-head), "spine_02":(1-neck)*(1-head)}
    # Never split or collapse the runner's existing torso and phone skeleton.
    mesh.add("MinjunPortrait", positions[weld], faces,
             {joint:w[weld] for joint,w in weights.items()},
             [uv, np.column_stack([flow,hair])[weld], np.column_stack([eye,edge])[weld]],
             normals[weld])
    swept_hair(mesh,positions,normals)
