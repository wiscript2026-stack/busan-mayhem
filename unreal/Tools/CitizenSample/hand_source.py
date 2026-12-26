"""Extract the right-hand control cage and its UV islands from the CC0 MakeHuman hm08 assets."""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

SOURCE = Path(__file__).resolve().parents[2] / "Intermediate/CitizenSample/HandReference"
DEST = Path(__file__).parent / "HandSource"


def unit(a):
    return a / np.linalg.norm(a)


def main():
    rig = json.loads((SOURCE / "default.mhskel").read_text(encoding="utf-8"))
    weights = json.loads((SOURCE / "default_weights.mhw").read_text(encoding="utf-8"))["weights"]
    pos, tex, polygons, corners = [], [], [], []
    group = ""
    for line in (SOURCE / "base.obj").read_text(encoding="utf-8").splitlines():
        if line.startswith("v "):
            pos.append(list(map(float, line.split()[1:4])))
        elif line.startswith("vt "):
            tex.append(list(map(float, line.split()[1:3])))
        elif line.startswith("g "):
            group = line[2:].strip()
        elif line.startswith("f ") and group == "body":
            pairs = [s.split("/") for s in line.split()[1:]]
            if len(pairs) == 4:
                polygons.append([int(i[0])-1 for i in pairs])
                corners.append([int(i[1])-1 for i in pairs])
    pos, tex = np.asarray(pos), np.asarray(tex)
    tex[:, 1] = 1 - tex[:, 1]
    faces, corners = np.asarray(polygons), np.asarray(corners)

    def joint(bone, end="head"):
        return pos[rig["joints"][rig["bones"][bone][end]]].mean(0)

    names = [[f"finger{digit}-{part}.R" for part in (1, 2, 3)] for digit in range(1, 6)]
    joints = np.asarray([[joint(n) for n in chain]+[joint(chain[-1], "tail")] for chain in names])
    wrist = joint("wrist.R")
    knuckles = joints[1:, 0]
    forward = unit(knuckles.mean(0)-wrist)
    radial = knuckles[0]-knuckles[-1]
    radial = unit(radial-forward*(forward@radial))
    frame = np.column_stack((radial, np.cross(forward, radial), forward))
    # hm08 uses decimetres. Keep the topology and the source's relative bone lengths.
    rest = (pos-wrist) @ frame * 92
    joints = (joints-wrist) @ frame * 92
    keep = (rest[:, 2] > -48) & (np.linalg.norm(rest, axis=1) < 214)
    chosen = keep[faces].all(1)
    vertices, quads = np.unique(faces[chosen], return_inverse=True)
    charts, uvquads = np.unique(corners[chosen], return_inverse=True)
    quads, uvquads = quads.reshape(-1, 4), uvquads.reshape(-1, 4)
    influence = np.zeros((len(pos), 16))
    for i, name in enumerate(sum(names, []), 1):
        ids, w = np.array(weights[name]).T
        influence[ids.astype(int), i] = w
    influence = influence[vertices]
    influence[:, 0] = np.maximum(0, 1-influence.sum(1))
    influence /= influence.sum(1, keepdims=True)

    # Keep only hand texels. The skin atlas may place the nails on distant islands.
    # Pack those islands without reducing their native sampling density.
    skin = Image.open(SOURCE/"Skin.png").convert("RGB")
    px = tex[charts]*skin.size
    a, b = uvquads.ravel(), np.roll(uvquads,-1,axis=1).ravel()
    graph = coo_matrix((np.ones(len(a)),(a,b)),shape=(len(px),len(px)))
    count, label = connected_components(graph,directed=False)
    atlas = Image.new("RGB",(512,512))
    remapped = np.zeros_like(px)
    origin_x = origin_y = row_height = 0
    islands = sorted(range(count),key=lambda k: -np.ptp(px[label==k,1]))
    for index in islands:
        select = label==index
        low = np.floor(px[select].min(0)).astype(int)-8
        high = np.ceil(px[select].max(0)).astype(int)+8
        width, height = high-low
        if origin_x+width > atlas.width:
            origin_y += row_height
            origin_x = row_height = 0
        if origin_y+height > atlas.height or width > atlas.width:
            raise ValueError("Hand UV islands exceed atlas")
        crop = np.asarray(skin.crop((*low,*high)))
        local = px-low
        mask = Image.new("L",(width,height))
        draw = ImageDraw.Draw(mask)
        for q in uvquads[select[uvquads[:,0]]]:
            draw.polygon([tuple(v) for v in local[q]],fill=255)
        outside = np.asarray(mask)==0
        fill = distance_transform_edt(outside,return_distances=False,return_indices=True)
        atlas.paste(Image.fromarray(crop[tuple(fill)]),(origin_x,origin_y))
        remapped[select] = local[select]+[origin_x,origin_y]
        origin_x += width
        row_height = max(row_height,height)
    DEST.mkdir(exist_ok=True)
    atlas.save(DEST/"HandColor.png",optimize=True)
    np.savez_compressed(DEST/"RightHand.npz",points=rest[vertices].astype("f4"),quads=quads.astype("u2"),
                        uv=(remapped/atlas.size).astype("f4"), uvquads=uvquads.astype("u2"),
                        weights=influence.astype("f4"), joints=joints.astype("f4"))
    print("Control cage",len(vertices),len(quads),"UV islands",count,"source",skin.size)
    print("Local joints in millimetres",np.round(joints).astype(int).tolist())


if __name__ == "__main__":
    main()
