"""Bake the 1.13 map into independently loadable UE meshes. Python 3, standard library."""
import argparse
import array
import json
import math
from pathlib import Path
import re
import shutil
import struct
import sys
import zlib

PROJECT = Path(__file__).resolve().parents[1]
NATIVE = PROJECT.parent / "native"
MAP = NATIVE / "map"
VERTEX = struct.Struct("<8f4BH")
WHITE = (255, 255, 255, 255)


def ue(x, height, south):
    """North, east, up in UE centimetres from east, up, south in Godot metres."""
    return (-south * 100, x * 100, height * 100)


def packed(name):
    source = (MAP / name).read_bytes()
    data = zlib.decompress(source[4:])
    if len(data) != struct.unpack_from("<I", source)[0]:
        raise ValueError(f"Invalid expanded length in {name}")
    return data


def numbers(raw, code):
    values = array.array(code)
    values.frombytes(raw)
    if sys.byteorder != "little":
        values.byteswap()
    return values


class Tile:
    def __init__(self, name, material, origin):
        self.name, self.material, self.origin = name, material, origin
        self.vertices = bytearray()
        self.indices = array.array("I")
        self.extent = 0.0

    def vertex(self, point, normal, uv=(0, 0), color=WHITE, owner=0):
        x, y, z = (value - offset for value, offset in zip(point, self.origin))
        self.extent = max(self.extent, x*x + y*y + z*z)
        self.vertices.extend(VERTEX.pack(x, y, z, *normal, *uv, *color, owner))
        return len(self.vertices) // VERTEX.size - 1

    def quad(self, a, b, c, d, color):
        # The four positions are clockwise as seen from outside in UE.
        u, v = [b[i]-a[i] for i in range(3)], [d[i]-a[i] for i in range(3)]
        n = (v[1]*u[2]-v[2]*u[1], v[2]*u[0]-v[0]*u[2], v[0]*u[1]-v[1]*u[0])
        length = math.hypot(*n)
        if length < .001:
            return
        n = tuple(value/length for value in n)
        start = self.vertex(a, n, (0, 0), color)
        self.vertex(b, n, (1, 0), color)
        self.vertex(c, n, (1, 1), color)
        self.vertex(d, n, (0, 1), color)
        self.indices.extend((start, start+1, start+2, start, start+2, start+3))

    def save(self, out):
        n, m = len(self.vertices)//VERTEX.size, len(self.indices)
        if not n or m % 3 or max(self.indices) >= n:
            raise ValueError(f"Invalid geometry in {self.name}")
        if sys.byteorder != "little":
            self.indices.byteswap()
        raw = struct.pack("<4sII", b"BMU1", n, m) + self.vertices + self.indices.tobytes()
        dest = out / (self.name + ".bmt")
        payload = struct.pack("<I", len(raw)) + zlib.compress(raw, 4)
        if not dest.exists() or dest.read_bytes() != payload:
            temporary = dest.with_suffix(".tmp")
            temporary.write_bytes(payload)
            temporary.replace(dest)
        return dict(name=self.name, material=self.material, origin=self.origin,
                    radius=math.ceil(math.sqrt(self.extent)), vertices=n, triangles=m//3)


def buildings(out):
    data = memoryview(packed("blocks.bin"))
    count, = struct.unpack_from("<I", data)
    offset = 4
    tiles, used = [], set()
    for index in range(count):
        n, m = struct.unpack_from("<II", data, offset)
        offset += 8
        streams = []
        for width, code in ((3*n, "f"), (3*n, "f"), (2*n, "f"), (2*n, "f"), (m, "I")):
            stop = offset + 4*width
            streams.append(numbers(data[offset:stop], code))
            offset = stop
        positions, normals, uvs, metadata, indices = streams
        east = (min(positions[0::3]) + max(positions[0::3])) * .5
        south = (min(positions[2::3]) + max(positions[2::3])) * .5
        mesh = Tile(f"B{index:03d}", "Facade", ue(east, 0, south))
        for i in range(n):
            x, y, z = positions[3*i:3*i+3]
            nx, ny, nz = normals[3*i:3*i+3]
            identifier, style = metadata[2*i:2*i+2]
            owner = int(identifier)
            used.add(owner)
            tint = (int(style)*64, round((style % 1)*255), 255 if ny > .5 else 0, 255)
            mesh.vertex(ue(x, y, z), (-nz, nx, ny), uvs[2*i:2*i+2], tint, owner)
        # Both engines use clockwise faces. The basis conversion changes handedness.
        for k in range(0, m, 3):
            a, b, c = indices[k:k+3]
            mesh.indices.extend((a, c, b))
        tiles.append(mesh.save(out))
    stats = json.loads((MAP/"stats.json").read_bytes())
    if offset != len(data) or sum(t["vertices"] for t in tiles) != stats["vertices"]:
        raise ValueError("Building geometry does not match the 1.13 map statistics")
    if used != set(range(stats["total"]+1)):
        raise ValueError("Building IDs no longer agree with the footprint records")
    return tiles


def profiles():
    data = packed("footprints.bin")
    offset, records = 0, []
    while offset < len(data):
        x, z, base, height, _, n, floors, _, _ = struct.unpack_from("<5f4I", data, offset)
        offset += 36
        offset += 8*n
        # The tile mesh already carries the actual outline and its owning building ID.
        records.append([round(x, 2), round(z, 2), round(base, 3), round(height, 2), floors])
    if offset != len(data):
        raise ValueError("Incomplete footprint record")
    return records


def terrain(out, outer=False):
    nx, nz, step = (221, 181, 60) if outer else (561, 431, 10)
    heights = numbers((MAP / ("hills.bin" if outer else "elevation.bin")).read_bytes(), "f")
    if len(heights) != nx*nz:
        raise ValueError("Unexpected terrain grid dimensions")
    tiles = []
    for row in range(0, nz-1, 64):
        for col in range(0, nx-1, 64):
            last_x, last_z = min(col+64, nx-1), min(row+64, nz-1)
            east = ((col+last_x)*.5-(nx-1)*.5)*step
            south = ((row+last_z)*.5-(nz-1)*.5)*step
            mesh = Tile(f"{'H' if outer else 'T'}{row//64:02d}_{col//64:02d}",
                        "Ground", ue(east, 0, south))
            width = last_x-col+1
            for j in range(row, last_z+1):
                for i in range(col, last_x+1):
                    x, z = (i-(nx-1)*.5)*step, (j-(nz-1)*.5)*step
                    h = heights[j*nx+i]
                    dx = heights[j*nx+max(0,i-1)] - heights[j*nx+min(nx-1,i+1)]
                    dz = heights[max(0,j-1)*nx+i] - heights[min(nz-1,j+1)*nx+i]
                    length = math.hypot(dx, dz, 2*step)
                    mesh.vertex(ue(x, -6 if outer and h < 1 else h, z),
                                (-dz/length, dx/length, 2*step/length),
                                (x/5600+.5, z/4300+.5))
                    if i == col or j == row:
                        continue
                    if outer and abs(x-step*.5)<2800-32 and abs(z-step*.5)<2150-32:
                        continue
                    d = (j-row)*width+i-col
                    mesh.indices.extend((d-width-1, d, d-width, d-width-1, d-1, d))
            if mesh.indices:
                tiles.append(mesh.save(out))
    return tiles


def girder(mesh, a, b, width, depth, color):
    a, b = ue(*a), ue(*b)
    forward = tuple(y-x for x,y in zip(a,b))
    length = math.hypot(*forward)
    if length < .01:
        return
    f = tuple(c/length for c in forward)
    horizontal = math.hypot(f[0], f[1])
    side = (-f[1]/horizontal, f[0]/horizontal, 0) if horizontal>.001 else (0, 1, 0)
    up = (f[1]*side[2]-f[2]*side[1], f[2]*side[0]-f[0]*side[2], f[0]*side[1]-f[1]*side[0])
    def corner(p, s, h):
        return tuple(p[i]+s*side[i]*width*50+h*up[i]*depth*50 for i in range(3))
    ends = [[corner(p,s,h) for s,h in ((-1,-1),(1,-1),(1,1),(-1,1))] for p in (a,b)]
    for i in range(4):
        k = (i+1)%4
        mesh.quad(ends[0][i], ends[1][i], ends[1][k], ends[0][k], color)
    mesh.quad(*ends[0], color)
    mesh.quad(*reversed(ends[1]), color)


def bridge(out, streets):
    stations, center = streets["bridge"], streets["center"]
    steel, asphalt, white, lamp = (125,147,160,255), (47,53,59,255), (200,213,215,255), (63,185,241,255)
    tiles = []
    for first in range(0, len(stations)-1, 12):
        mesh = Tile(f"Bridge{first:03d}", "Bridge", ue(*stations[first]))
        for i in range(first, min(first+12, len(stations)-1)):
            a, b = stations[i:i+2]
            dx, dz = b[0]-a[0], b[2]-a[2]
            length = math.hypot(dx,dz)
            sx, sz = -dz/length, dx/length
            def at(p, side, height):
                return p[0]+side*sx, height, p[2]+side*sz
            def cable(d):
                return 53+56*(d/250)**2 if abs(d)<=250 else 42+67*((450-abs(d))/200)**2
            d = (i-center)*25
            girder(mesh, at(a,0,a[1]-.52), at(b,0,b[1]-.52), 21.5, 1.04, asphalt)
            girder(mesh, at(a,0,a[1]-8.53), at(b,0,b[1]-8.53), 21.5, 1.34, steel)
            for side in (-1,1):
                rail = side*10.53
                for offset in (.45,-.9,-8):
                    girder(mesh,at(a,rail,a[1]+offset),at(b,rail,b[1]+offset),.55,.7,white)
                for j in range(3):
                    p,q = [tuple(x+(y-x)*t for x,y in zip(a,b)) for t in (j/3,(j+1)/3)]
                    mid = tuple((x+y)*.5 for x,y in zip(p,q))
                    girder(mesh,at(p,rail,p[1]-.9),at(mid,rail,mid[1]-8),.45,.45,steel)
                    girder(mesh,at(mid,rail,mid[1]-8),at(q,rail,q[1]-.9),.45,.45,steel)
                    if -450<=d<450:
                        h, k = cable(d+j*25/3), cable(d+(j+1)*25/3)
                        girder(mesh,at(p,rail,h),at(q,rail,k),.82,.82,white)
                        girder(mesh,at(p,rail,p[1]+.4),at(p,rail,h),.25,.25,lamp)
                if abs(d)==250:
                    girder(mesh,at(a,13.9*side,1),at(a,11.7*side,109),6.4,6.4,white)
            if abs(d)==250:
                girder(mesh,at(a,-12,100),at(a,12,100),7,8,white)
            elif abs(d)>=450 and i%3==0 and a[1]>10:
                girder(mesh,at(a,0,-2),at(a,0,a[1]-8),7,14,steel)
        tiles.append(mesh.save(out))
    return tiles


def gd_const(source, name):
    return re.search(r"^const "+name+r"\s*:=\s*(.+)$", source, re.MULTILINE)[1]


def vectors(text):
    return [[float(x) for x in point.split(",")] for point in re.findall(r"Vector[23]\(([^)]+)\)", text)]


def quests():
    skills=(NATIVE/"game/skills.gd").read_text(encoding="utf-8")
    goals=(NATIVE/"game/objectives.gd").read_text(encoding="utf-8")
    values={k.lower(): json.loads(gd_const(skills, k)) for k in ("CLIENTS","TITLES","STEPS","ORDER","NAMES")}
    for key in ("BRIEFS","THANKS"):
        start=re.search(r"^const "+key+r"\s*:=\s*",skills,re.MULTILINE).end()
        values[key.lower()]=json.JSONDecoder().raw_decode(skills[start:])[0]
    values["sites"]=vectors(gd_const(skills,"SITES"))
    for k in ("FILMS","LIGHTS","GATES","STAR"):
        values[k.lower()]=vectors(gd_const(goals,k))
    values["radius"]=float(gd_const(goals,"RADIUS"))
    dialogue=(NATIVE/"game/conversation.gd").read_text(encoding="utf-8")
    for key in ("NAMES","OPENING","BEACH","TOWN"):
        start=re.search(r"^const "+key+r"\s*:=\s*",dialogue,re.MULTILINE).end()
        values["chat_"+key.lower()]=json.JSONDecoder().raw_decode(dialogue[start:])[0]
    return values


def write_json(path, data):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data,ensure_ascii=False,separators=(",",":"),allow_nan=False),encoding="utf-8")
    tmp.replace(path)


def scenery(out):
    source=json.loads(zlib.decompress((PROJECT/"SourceArt/models.json.z").read_bytes()))
    models=[]
    vehicle_colors=((.19,.39,.58),(.065,.115,.15),(.025,.027,.029),(.12,.13,.14),
                    (.54,.61,.65),(.82,.83,.78),(1,.93,.66),(.73,.047,.025),(.92,.39,.032))
    for name, model in source["models"].items():
        material="Suit" if name.startswith("Suit") else "Leaves" if name=="Tree" else "Props"
        if name in ("Film","BuoyOff","BuoyOn","GateNext","GateLater","StarDay","StarNight","CoreDay","CoreNight"):
            material="Quest"
        if name.startswith("Walker") or name=="DistantPerson":
            material="Crowd"
        if name.startswith("ShopSign"):
            material="ShopSign"
        mesh=Tile(name,material,(0,0,0))
        for x,y,z,nx,ny,nz,u,v,r,g,b,a in model["v"]:
            if name.startswith("ShopSign"):
                index=int(name[-2:])
                u,v=((index%4)+u)/4,((index//4)+v)/8
            if name in ("Car","Bus"):
                r,g,b=vehicle_colors[min(round(u),len(vehicle_colors)-1)]
            tint=[min(255,max(0,round(c*255))) for c in (r,g,b,1)]
            mesh.vertex(ue(x,y,z),(-nz,nx,ny),(u,v),tint)
        idx=model["i"]
        for i in range(0,len(idx),3):
            mesh.indices.extend((idx[i],idx[i+2],idx[i+1]))
        entry=mesh.save(out)
        entry["model"]=True
        models.append(entry)
    kinds=("Box","Cylinder","Tree","Parasol")
    groups={}
    for name,x,y,z,rx,ry,rz,ux,uy,uz,bx,by,bz,r,g,b in source["scenery"]:
        pos=ue(x,y,z)
        tile_x, tile_y=math.floor(pos[0]/25000),math.floor(pos[1]/25000)
        buf=groups.setdefault((kinds.index(name),tile_x,tile_y),bytearray())
        rgb=(min(255,max(0,round(c*255))) for c in (r,g,b))
        # Each row is one basis vector of the transform in UE coordinates.
        buf.extend(struct.pack("<12f3B",pos[0]-tile_x*25000,pos[1]-tile_y*25000,pos[2],
                               bz,-bx,-by,-rz,rx,ry,-uz,ux,uy,*rgb))
    scene=bytearray(struct.pack("<4sI",b"BMI1",len(groups)))
    for (k,x,y),buf in sorted(groups.items()):
        scene.extend(struct.pack("<IffI",k,x*25000,y*25000,len(buf)//51))
        scene.extend(buf)
    (out/"scenery.bin").write_bytes(scene)
    write_json(out/"traffic.json",{"routes":source["routes"],"vehicles":source["vehicles"]})
    write_json(out/"shops.json",{"signs":source["signs"],"fixtures":source["fixtures"]})
    return models


def fittings(out):
    data=packed("fittings.bin")
    offset=4
    index=[]
    tmp=out/"details.tmp"
    with tmp.open("wb") as target:
        for _ in range(struct.unpack_from("<I",data)[0]):
            tier,n=struct.unpack_from("<II",data,offset)
            offset+=8
            raw=bytearray()
            bounds=[math.inf,math.inf,-math.inf,-math.inf]
            for record in struct.iter_unpack("<16f",memoryview(data)[offset:offset+64*n]):
                rx,_,bx,x,_,height,_,y,rz,_,bz,z,owner,material,brightness,_=record
                a,b,c=ue(x,y,z)
                bounds=[min(bounds[0],a),min(bounds[1],b),max(bounds[2],a),max(bounds[3],b)]
                raw.extend(struct.pack("<7fHBB",a,b,c,math.hypot(bx,bz),math.hypot(rx,rz),height,
                    math.degrees(math.atan2(-bx,bz)),int(owner),int(material),min(255,round(brightness*128))))
            offset+=64*n
            block=zlib.compress(raw,4)
            index.append([tier,n,(bounds[0]+bounds[2])*.5,(bounds[1]+bounds[3])*.5,
                          math.hypot(bounds[2]-bounds[0],bounds[3]-bounds[1])*.5,target.tell(),len(block)])
            target.write(block)
    if offset!=len(data): raise ValueError("Architectural detail stream has trailing data")
    tmp.replace(out/"details.bmd")
    write_json(out/"details.json",index)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=PROJECT/"Content/CityData")
    out=parser.parse_args().output
    out.mkdir(parents=True,exist_ok=True)
    streets=json.loads((MAP/"streets.json").read_bytes())
    tiles=buildings(out)+terrain(out)+terrain(out,True)+bridge(out,streets)
    models=scenery(out)
    fittings(out)
    lots=profiles()
    if len(lots)!=json.loads((MAP/"stats.json").read_bytes())["total"]:
        raise ValueError("Building profile count differs from stats.json")
    write_json(out/"buildings.json",lots)
    write_json(out/"quests.json",quests())
    for source in (MAP/"elevation.bin",MAP/"streets.json",MAP/"walkways.json",NATIVE/"art/GIS-NOTICES.txt",
                   NATIVE/"art/Korean.ttf",NATIVE/"art/ofl-kr.txt",NATIVE/"art/ofl-barlow.txt",
                   NATIVE/"art/Barlow-Bold.ttf",PROJECT/"SourceArt/BusanUI650.ttf",PROJECT/"SourceArt/BusanUI900.ttf"):
        shutil.copyfile(source,out/source.name)
    write_json(out/"world.json",dict(format=1,tiles=tiles+models,buildings=len(lots)))
    print(f"{len(lots):,} buildings, {len(tiles)} tiles, {sum(t['triangles'] for t in tiles):,} triangles, {len(models)} models")


if __name__=="__main__":
    main()
