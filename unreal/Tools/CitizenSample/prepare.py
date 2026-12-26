"""Prepare the photographer study from the two unmodified HSRD-100 scan archives.

Run with Python, NumPy, SciPy and Pillow. Source, paths and attribution are in
unreal/CitizenSample/README.md. The GLB geometry is written alongside the baked maps.
"""
import argparse
import json
import struct
import zipfile
from pathlib import Path
from shutil import copyfile

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt
from scipy.spatial import cKDTree

from equipment import camera_mesh
from grasp import posed_hand, scanned_grip, shutter_remote
from hand import Undersleeve
from hand_surface import bake_hand_detail
from groom import HairSurface, isolate, make_atlas, make_cards, relax, underlayer, write_strands
from tailoring import (bake_skin, classify, face_pigments, fair_surface, inner_hair, make_melton, neck_edge,
                       neckline_selection, refine_skin_contours, split_neckline, wool_primitive)

WORK = Path(__file__).resolve().parents[2] / "Intermediate/CitizenSample"
SIZE = 2048


def save_color(image, grip_charts):
    # The clutched scan prop has a fluorescent green finish. Give that small
    # surface a charcoal finish like the remote release carried by the photographer.
    grip_mask = Image.new('L',image.size,0)
    pen = ImageDraw.Draw(grip_mask)
    for tri in grip_charts*np.array(image.size)-.5:
        points = [tuple(p) for p in tri]
        pen.polygon(points,fill=255)
        pen.line(points+[points[0]],fill=255,width=9)
    for row in range(0, image.height, 256):
        box = (0, row, image.width, min(image.height, row + 256))
        rgb = np.asarray(image.crop(box), dtype=np.float32) / 255
        r, g, b = rgb.transpose(2, 0, 1)
        mask = smooth(-.035, .025, g-r) * smooth(.17, .30, np.minimum(r, g)-b) * smooth(.37, .56, g)
        # The recessed parts of the remote are olive in the scan. Distinguish
        # their yellow-green chroma from naturally warmer knuckles and nails.
        grip = np.asarray(grip_mask.crop(box),dtype=np.float32)/255
        olive = smooth(.057,.126,(g-b)-.87*(r-g))*smooth(.052,.115,g-b)*smooth(-.012,.055,g-.82*r)
        mask = np.maximum(mask,grip*olive)
        graphite = np.array([.06,.075,.08]) + g[..., None] * .13
        rgb += (graphite-rgb)*mask[..., None]
        image.paste(Image.fromarray(np.uint8(np.clip(rgb,0,1)*255+.5)), box)
    image.save(WORK / "T_Photographer_Color.jpg", quality=96, subsampling=0)


def read_scan(path, use_uv, export_color=True):
    positions, texcoords, indices, corners = [], [], [], []
    with zipfile.ZipFile(path) as archive:
        obj = next(name for name in archive.namelist() if name.endswith(".obj"))
        with archive.open(obj) as stream:
            for line in stream:
                if line.startswith(b"v "):
                    positions.append(line.split()[1:4])
                elif use_uv and line.startswith(b"vt "):
                    texcoords.append(line.split()[1:3])
                elif line.startswith(b"f "):
                    face = [pair.split(b"/") for pair in line.split()[1:]]
                    if len(face) != 3:
                        raise ValueError("The source mesh must be triangulated")
                    indices.append([int(pair[0]) - 1 for pair in face])
                    if use_uv:
                        corners.append([int(pair[1]) - 1 for pair in face])
        pos = np.array(positions, dtype=np.float32)
        faces = np.array(indices, dtype=np.int32)
        uv = np.array(texcoords, dtype=np.float32).reshape(-1, 2)
        uv[:, 1] = 1 - uv[:, 1]
        corners = np.asarray(corners,dtype=np.int32)
        if use_uv and export_color:
            diffuse = next(name for name in archive.namelist() if name.endswith("_diffuse.png"))
            with archive.open(diffuse) as stream:
                color = Image.open(stream).convert("RGB")
                x,y,z=pos[faces].mean(1).T
                raised_hand = (x>.176)&(x<.279)&(y>.059)&(y<.168)&(z>1.354)&(z<1.457)
                save_color(color,uv[corners[raised_hand]])
    return pos, faces, uv, corners


def unit(vector):
    return vector / np.maximum(1.e-12, np.linalg.norm(vector, axis=-1, keepdims=True))


def surface_normals(pos, faces):
    tri = pos[faces]
    area_normal = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    normals = np.zeros_like(pos)
    for corner in faces.T:
        np.add.at(normals, corner, area_normal)
    return unit(normals)


def smooth(lo, hi, value):
    t = np.clip((value - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def bake(pos, faces, uv, corners, normals, high_pos, high_normals):
    """Project high-resolution surface normals to the actual low mesh UV islands."""
    tri = pos[faces]
    tex = uv[corners]
    uv1, uv2 = tex[:, 1] - tex[:, 0], tex[:, 2] - tex[:, 0]
    det = uv1[:, 0] * uv2[:, 1] - uv2[:, 0] * uv1[:, 1]
    valid = np.abs(det) > 1.e-12
    safe_det = np.where(valid, det, 1)
    e1, e2 = tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    tangents = unit((e1 * uv2[:, 1, None] - e2 * uv1[:, 1, None]) / safe_det[:, None])
    handedness = np.sign(safe_det)
    index_image = Image.new("I", (SIZE, SIZE), -1)
    raster = ImageDraw.Draw(index_image)
    for face_id, points in enumerate(tex * SIZE - .5):
        if valid[face_id]:
            raster.polygon(tuple(map(tuple, points.tolist())), fill=face_id)
    index = np.asarray(index_image)
    rgb = np.asarray(Image.open(WORK / "T_Photographer_Color.jpg").resize((SIZE, SIZE), Image.Resampling.LANCZOS))
    normal_map = np.empty_like(rgb)
    surface = np.empty_like(rgb)
    tree = cKDTree(high_pos)
    for first in range(0, SIZE, 48):
        row, col = np.nonzero(index[first:first + 48] >= 0)
        row += first
        face = index[row, col]
        offset = np.column_stack(((col + .5) / SIZE, (row + .5) / SIZE)) - tex[face, 0]
        b = (offset[:, 0] * uv2[face, 1] - offset[:, 1] * uv2[face, 0]) / safe_det[face]
        c = (uv1[face, 0] * offset[:, 1] - uv1[face, 1] * offset[:, 0]) / safe_det[face]
        weights = np.clip(np.column_stack((1 - b - c, b, c)), 0, 1)
        weights /= np.maximum(weights.sum(axis=1, keepdims=True), 1.e-10)
        xyz = np.einsum("vi,vij->vj", weights, tri[face])
        n = unit(np.einsum("vi,vij->vj", weights, normals[faces[face]]))
        distances, sample = tree.query(xyz, k=4, workers=4)
        candidates = high_normals[sample]
        agreement = np.maximum(0, np.einsum("vij,vj->vi", candidates, n))
        influence = agreement ** 3 / np.maximum(distances, .00015) ** 2
        detail = unit(np.einsum("vi,vij->vj", influence, candidates) + n * .001)
        t = unit(tangents[face] - n * np.sum(tangents[face] * n, axis=1, keepdims=True))
        bit = np.cross(n, t) * handedness[face, None]
        nts = np.stack([np.sum(detail * axis, axis=1) for axis in (t, bit, n)], axis=1)
        normal_map[row, col] = np.uint8(np.clip(nts * .5 + .5, 0, 1) * 255 + .5)

        # Scanned colour supplies pigment. These continuous masks control light response
        # independently across the retained scan surfaces.
        r, g, blue = rgb[row, col].astype(np.float32).T / 255
        x, y, z = xyz.T
        exposed = ((z > 1.18) | ((x < -.12) & (z > .65) & (z < .84)))
        skin = exposed * smooth(.028, .13, r - g) * smooth(.26, .57, r) * (1 - smooth(1.57, 1.60, z))
        hair = (z > 1.14) * smooth(.025, .12, r - blue) * (1 - smooth(.25, .52, r)) * (1 - skin)
        boot = 1 - smooth(.15, .24, z)
        rough = .82 - .40 * boot - .30 * skin - .27 * hair
        rough += .045 * (g - .5)
        spec = .28 + .12 * skin + .13 * boot + .10 * hair
        surface[row, col] = np.uint8(np.clip(np.stack((spec, rough, skin), axis=1), 0, 1) * 255)
    # Extend real texels into atlas gutters before Unreal generates the mip chain.
    empty = index < 0
    near = distance_transform_edt(empty, return_distances=False, return_indices=True)
    for name, pixels in (("Normal", normal_map), ("Surface", surface)):
        pixels[empty] = pixels[tuple(near[:, empty])]
        Image.fromarray(pixels).save(WORK / f"T_Photographer_{name}.png")


def write_glb(path, primitives, shades):
    buffer = bytearray()
    views, accessors, nodes = [], [], []

    def accessor(array, kind, indices=False):
        value = np.ascontiguousarray(array, dtype="<u4" if indices else "<f4")
        while len(buffer) % 4:
            buffer.append(0)
        views.append(dict(buffer=0, byteOffset=len(buffer), byteLength=value.nbytes,
                          target=34963 if indices else 34962))
        buffer.extend(value.tobytes())
        accessors.append(dict(bufferView=len(views) - 1, componentType=5125 if indices else 5126,
                              type=kind, count=len(value), min=np.atleast_1d(value.min(axis=0)).tolist(),
                              max=np.atleast_1d(value.max(axis=0)).tolist()))
        return len(accessors) - 1

    for material, (pos, normals, uv, indices) in enumerate(primitives):
        # OBJ Z-up/+Y forward -> glTF Y-up -> UE +X forward, centimetres.
        attrs = {"POSITION": accessor(pos[:, [1, 2, 0]], "VEC3"),
                 "NORMAL": accessor(normals[:, [1, 2, 0]], "VEC3")}
        channels = list(uv if isinstance(uv,tuple) else (uv,)) if uv is not None else []
        # UE's reducer can drop entire small material sections. Carry a constant
        # identifier so the remaining triangles keep the same material as LOD0.
        blank = np.zeros((len(pos),2),dtype=np.float32)
        if len(channels)>3:
            raise ValueError("The fourth UV channel is reserved for the LOD material correspondence")
        channels.extend([blank]*(3-len(channels)))
        channels.append(np.broadcast_to([100+material,0],blank.shape))
        for number,channel in enumerate(channels):
            attrs[f"TEXCOORD_{number}"] = accessor(channel, "VEC2")
        nodes.append(dict(attributes=attrs, indices=accessor(indices.flatten(), "SCALAR", True),
                          material=material))
    materials = [dict(name=name, pbrMetallicRoughness=dict(baseColorFactor=[*color, 1],
                      roughnessFactor=rough, metallicFactor=metal)) for name, color, rough, metal in shades]
    doc = dict(asset={"version": "2.0", "generator": "Busan Mayhem character study"},
               scene=0, scenes=[{"nodes": [0]}], nodes=[dict(mesh=0, name=path.stem)],
               meshes=[dict(name=path.stem, primitives=nodes)], materials=materials,
               buffers=[dict(byteLength=len(buffer))], bufferViews=views, accessors=accessors)
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    buffer.extend(b"\0" * (-len(buffer) % 4))
    with path.open("wb") as dest:
        dest.write(struct.pack("<4sII", b"glTF", 2, 28 + len(header) + len(buffer)))
        dest.write(struct.pack("<I4s", len(header), b"JSON") + header)
        dest.write(struct.pack("<I4s", len(buffer), b"BIN\0"))
        dest.write(buffer)


def scanned_section(pos, normals, uv, faces, corners):
    pairs, indices = np.unique(np.stack((faces,corners),axis=-1).reshape(-1,2),axis=0,return_inverse=True)
    return pos[pairs[:,0]],normals[pairs[:,0]],uv[pairs[:,1]],indices.reshape(-1,3)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--geometry-only", "--equipment-only", dest="geometry_only", action="store_true",
                        help="Reuse the existing scan maps while adjusting the groom or equipment.")
    args = parser.parse_args()
    pos, faces, uv, corners = read_scan(WORK / "ResidentScan.zip", True, not args.geometry_only)
    normals = surface_normals(pos, faces)
    if not args.geometry_only:
        high, high_indices, _, _ = read_scan(WORK / "SurfaceReference.zip", False)
        high_normals = surface_normals(high, high_indices)
        print(f"Baking {len(high_indices):,} triangles onto {len(faces):,}.", flush=True)
        bake(pos, faces, uv, corners, normals, high, high_normals)
    color = WORK / "T_Photographer_Color.jpg"
    hair = isolate(pos, faces, uv, corners, color)
    pigments = face_pigments(uv,corners,color)
    coat,support,skin,lining = classify(pos,faces,pigments,hair)
    fitted = fair_surface(pos,faces,coat,skin,lining)
    fitted = relax(fitted,faces,support)
    cuff = Undersleeve(fitted,faces,skin)
    opening=cuff.old_opening(fitted[faces].mean(1))
    coat[opening],skin[opening],support[opening]=True,False,False
    fitted = cuff.tuck_old_cuff(fitted)
    boundary,neck_skin = neckline_selection(fitted,faces,pigments,coat,support)
    neck_patch = boundary|neck_skin
    bake_skin(WORK/"T_Photographer_SkinRepair.png",pos,faces,uv,corners,skin|neck_patch,pigments,color,neck_patch)
    make_melton(WORK/"T_Photographer_Melton.png")
    surface = HairSurface(pos,faces,hair,coat,fitted)
    layers = [make_cards(surface, levels) for levels in ((0,1),(2,3))]
    write_strands(WORK / "Photographer.strands", surface)
    make_atlas(WORK / "T_Photographer_Fibers.png")
    equipment, materials = camera_mesh(fitted, faces, faces[coat])
    other = ~(coat|support|skin)
    if not np.all(other.astype(int)+coat+support+skin==1):
        raise ValueError("Overlapping photographer material selections")
    refined,tris,tex,atlas_corners,parent = refine_skin_contours(fitted,surface_normals(fitted,faces),faces,uv,corners,skin)
    refined,tris,tex,atlas_corners,prev,skin_side = split_neckline(refined,tris,tex,atlas_corners,boundary[parent])
    parent = parent[prev]
    old_hand = scanned_grip(refined[tris].mean(1),cuff)
    use_skin = np.where(boundary[parent],skin_side,(skin|neck_skin)[parent])
    use_hair = support[parent]&~boundary[parent]
    use_body = ~(use_skin|use_hair|coat[parent]|boundary[parent]|old_hand)
    normals = surface_normals(refined,tris)
    body = scanned_section(refined,normals,tex,tris[use_body],atlas_corners[use_body])
    wool = wool_primitive(refined,normals,tris[coat[parent]&~old_hand])
    base = underlayer(refined,tris,normals,use_hair)
    soft_edge=boundary[parent] & (neck_edge(refined)[tris].min(1)<.0045)
    neckline=inner_hair(refined,normals,tris[soft_edge])
    use_skin &= ~old_hand
    repaired_skin = scanned_section(refined,normals,tex,tris[use_skin],atlas_corners[use_skin])
    copyfile(Path(__file__).parent / "HandSource/HandColor.png", WORK / "T_Photographer_Hand.png")
    bake_hand_detail(WORK/"T_Photographer_HandDetail.png")
    write_glb(WORK / "SM_ShorePhotographer.glb", [body] + equipment + [base] + layers + [repaired_skin,wool,cuff.mesh(),neckline] + shutter_remote() + [posed_hand(cuff)],
              [("ResidentSurface", [.5, .5, .5], .65, 0)] + materials
              + [(name, [.043,.025,.016], .46, 0) for name in ("HairFoundation","HairLocks","LooseHair")]
              + [("RestoredSkin",[.64,.38,.25],.50,0),("MeltonWool",[.32,.29,.24],.80,0),
                 ("InnerCuff",[.125,.177,.205],.83,0),("NeckHair",[.055,.031,.018],.53,0),
                 ("ShutterRemote",[.017,.019,.020],.61,0),("ShutterKeys",[.064,.066,.068],.55,0),
                 ("PhotographerHand",[.64,.39,.30],.52,0)])
    print(f"Scan {len(faces):,} triangles, skin repair {skin.sum():,}, cloth {coat.sum():,}, "
          f"recovered lining {lining.sum():,}, hair foundation {support.sum():,}, "
          f"equipment {sum(len(p[3]) for p in equipment):,}, new hair cards {sum(len(p[3]) for p in layers):,}.", flush=True)


if __name__ == "__main__":
    main()
