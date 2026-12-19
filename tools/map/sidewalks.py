"""Bake walkable strips and two-way shop connections in Godot metres.

Uses only the compiled map and the city's own shop and prop layout. The
curbs and additional entrances are game geometry, not surveyed addresses.
"""
import json
import math
import struct
import zlib
from pathlib import Path

import numpy as np
from PIL import Image
import shapely as sh
from shapely.ops import substring

ROOT = Path(__file__).resolve().parents[2]
MAP = ROOT / 'native' / 'map'
WORLD = sh.box(-2794, -2144, 2794, 2144)
GRID = np.fromfile(MAP / 'elevation.bin', '<f4').reshape(431, 561)


def elevation(x, z):
    x, z = min(559.999, max(0., (x+2800)/10)), min(429.999, max(0., (z+2150)/10))
    i, j = int(x), int(z)
    return sum(GRID[j+n, i+m] * abs(1-m-x+i) * abs(1-n-z+j)
               for n in range(2) for m in range(2))


def footprints():
    data = zlib.decompress((MAP / 'footprints.bin').read_bytes()[4:])
    offset = 0
    while offset < len(data):
        _, _, base, height, _, count = struct.unpack_from('<5fI', data, offset)
        offset += 36
        xy = np.frombuffer(data, '<f4', count*2, offset).reshape((-1, 2))
        yield sh.Polygon(xy), base, height
        offset += count*8


def beach_paths():
    # Follow the open strip between parasols and the water at Gwangalli.
    sand = np.asarray(Image.open(MAP / 'surface.bin'))[:, :, 2]
    points = []
    for z in range(-215, 710, 4):
        row = np.where(sand[z+2150, 960:1870] > 160)[0]
        if len(row) >= 19:
            x = row[0]*.24 + row[-1]*.76 - 1840
            if not points or abs(x-points[-1][0]) < 10:
                points.append((x, z))
                continue
        if len(points) > 5:
            yield sh.LineString(points).simplify(.8)
        points = []
    if len(points) > 5:
        yield sh.LineString(points).simplify(.8)


def parts(geometry):
    if geometry.geom_type == 'LineString':
        yield geometry
    elif hasattr(geometry, 'geoms'):
        for component in geometry.geoms:
            yield from parts(component)


def compile_map():
    scene = json.loads((ROOT / '.qa' / 'street-layout.json').read_text(encoding='utf8'))
    shops = {row[0] for row in scene['doors']}
    buildings = list(footprints())
    roads = [(sh.LineString(np.reshape(r[5], (-1, 2))), r[1], r[4])
             for r in json.loads((MAP/'streets.json').read_text(encoding='utf8'))['roads']]
    obstacles = [sh.buffer(poly, 1.65 if i+1 in shops else .86, quad_segs=2)
                 for i, (poly, _, _) in enumerate(buildings)]
    obstacles += [sh.buffer(sh.Point(x, z), r+.24, quad_segs=3) for x, z, r in scene['props']]
    obstacles += [sh.buffer(line, width*.5+.08, quad_segs=2)
                  for line, width, name in roads if width >= 5.8]
    tree = sh.STRtree(obstacles)
    strips = []
    tiers = []

    def accept(line, tier):
        line = line.intersection(WORLD)
        ids = tree.query(line, predicate='intersects')
        if len(ids):
            line = line.difference(sh.union_all(tree.geometries[ids]))
        for piece in parts(line):
            if piece.length < (12 if tier > 1 else 18):
                continue
            for j in range(math.ceil(piece.length/112)):
                length = piece.length / math.ceil(piece.length/112)
                path = substring(piece, j*length, (j+1)*length).simplify(.06)
                samples = list(sh.segmentize(path, 5).coords)
                ys = [elevation(*p) for p in samples]
                if min(ys) < -.22 or any(abs(a-b) > 1.7 for a, b in zip(ys, ys[1:])):
                    continue
                strips.append(path)
                tiers.append(tier)

    for line, width, name in roads:
        if line.length < 14 or width > 19:
            continue
        promenade = name == '광안해변로' and sh.distance(line, sh.Point(-1510, 130)) < 500
        for side in (1, -1):
            extra = (3.16 if side > 0 else 1.97) if promenade else (2.04 if width > 8 else 1.02)
            walk = sh.offset_curve(line, (width*.5+extra)*side, quad_segs=3)
            accept(walk, 3 if promenade else int(width >= 6))
    for path in beach_paths():
        accept(path, 2)

    index = sh.STRtree(strips)
    entries = [[] for _ in strips]

    def connect(key, x, z, nx, nz, shop):
        # Take a straight approach to the threshold from a facing sidewalk.
        start = sh.Point(x, z)
        best = 12. if shop else 8.
        choice = None
        for r in index.query(start, predicate='dwithin', distance=best):
            if tiers[r] == 2:
                continue
            path = strips[r]
            dist = path.project(start)
            p = path.interpolate(dist)
            length = p.distance(start)
            if not 1.47 < length < best or (p.x-x)*nx+(p.y-z)*nz < .74*length:
                continue
            if min(dist, path.length-dist) < .55:
                continue
            if abs(elevation(x, z)-buildings[key-1][1])>.34 or abs(elevation(p.x,p.y)-elevation(x,z))>.64:
                continue
            approach = sh.LineString([start, p])
            if any(v != key-1 for v in tree.query(approach, predicate='intersects')):
                continue
            if any(abs(dist-d[1]) < 4 for d in entries[r]):
                continue
            best = length
            choice = r, dist
        if choice is None:
            return False
        r, dist = choice
        entries[r].append([key, round(dist, 3), round(x, 3), round(z, 3),
                           round(nx, 5), round(nz, 5), int(shop)])
        return True

    for row in scene['doors']:
        connect(*row, True)
    for key, (poly, floor, height) in enumerate(buildings, 1):
        if key in shops or height < 4.7 or floor < -.22 or poly.area < 35:
            continue
        coords = list(poly.exterior.coords)
        for a, b in sorted(zip(coords, coords[1:]), key=lambda pair: -math.dist(*pair)):
            width = math.dist(a, b)
            if width < 3.8:
                break
            nx, nz = (b[1]-a[1])/width, (a[0]-b[0])/width
            x, z = (a[0]+b[0])*.5+nx*.36, (a[1]+b[1])*.5+nz*.36
            if connect(key, x, z, nx, nz, False):
                break

    # Every row is [density class, flattened X/Z coordinates, entrances].
    routes = [[tier, np.round(np.asarray(path.coords).ravel(), 3).tolist(), sorted(doors, key=lambda d:d[1])]
              for tier, path, doors in zip(tiers, strips, entries)]
    (MAP/'walkways.json').write_text(json.dumps(routes, separators=(',', ':')), encoding='utf8')
    print('Routes', len(routes), 'metres', round(sum(s.length for s in strips)),
          'doors', sum(map(len, entries)), 'shops', sum(d[-1] for group in entries for d in group))
    for tier in range(4):
        print('Tier', tier, 'count', tiers.count(tier), 'length',
              round(sum(p.length for p, t in zip(strips, tiers) if t == tier)))


if __name__ == '__main__':
    compile_map()
