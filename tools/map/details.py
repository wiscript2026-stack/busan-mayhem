"""Compile instanced, breakable architectural details from the game's existing walls.

No source GIS is needed. Read the exact base/roof elevations and bay counts used in
blocks.bin so ledges meet the glazing even on slopes and non-rectangular lots.
Records use Godot's 3 x 4 MultiMesh transform + four custom floats. Distances and
colours are chosen for the game, not additional cadastral or architectural data.
"""
from collections import defaultdict
from pathlib import Path
import math
import struct
import zlib

import numpy as np

MAP = Path(__file__).resolve().parents[2] / "native" / "map"
# Keep the order in sync with fittings.gdshader and fittings.gd.
STONE, ALLOY, SLATE, BRONZE, ENAMEL, VENT, STRIP, BEACON = range(8)
CLOSE, ROOF, SKYLINE = range(3)
SIZES = (100., 150., 265.)
RECORD = struct.Struct("<16f")


def buildings():
    raw = (MAP / "blocks.bin").read_bytes()
    data = zlib.decompress(raw[4:])
    assert len(data) == struct.unpack_from("<I", raw)[0]
    offset = 4
    for _ in range(struct.unpack_from("<I", data)[0]):
        n, m = struct.unpack_from("<II", data, offset)
        offset += 8
        v = np.frombuffer(data, "<f4", n*3, offset).reshape(n, 3)
        uv = np.frombuffer(data, "<f4", n*2, offset + 24*n).reshape(n, 2)
        uv2 = np.frombuffer(data, "<f4", n*2, offset + 32*n).reshape(n, 2)
        offset += 40*n + 4*m
        starts = np.r_[0, 1 + np.nonzero(np.diff(uv2[:, 0]))[0], n]
        for i, j in zip(starts, starts[1:]):
            key = int(uv2[i, 0])
            if not key:
                continue
            # Roof access enclosures have 4 quads and a top before the main shell.
            cap = None
            if uv2[i, 1] >= 3 and j-i > 20 and uv2[i+20, 1] != uv2[i, 1]:
                cap = v[i:i+20]
                i += 20
            if uv2[i, 1] >= 3:
                continue
            # All wall quads have UV.y > 0 on their upper two vertices. The
            # polygon roof at the end can contain short, unextruded edges.
            stop = i
            while stop + 3 < j and uv[stop+2, 1] > 0:
                stop += 4
            if stop > i:
                yield key, float(uv2[i, 1]), v[i:stop:4], v[i+2:stop:4], uv[i+2:stop:4], cap
    assert offset == len(data)


class Details:
    def __init__(self):
        self.groups = defaultdict(bytearray)
        self.count = [0, 0, 0]

    def place(self, tier, x, y, z, w, h, depth, material, factor=1., tx=1., tz=0.):
        # x points along the wall. Positive local z points into the building.
        assert min(w, h, depth) > 0
        tile = math.floor(x/SIZES[tier]), math.floor(z/SIZES[tier])
        self.groups[tier, tile] += RECORD.pack(
            w*tx, 0., -depth*tz, x, 0., h, 0., y, w*tz, 0., depth*tx, z,
            self.key, material, factor, self.seed)
        self.count[tier] += 1

    def building(self, key, style, starts, ends, windows, cap):
        self.key = key
        kind = int(style)
        self.seed = seed = style-kind
        bottom, top = float(starts[0, 1]), float(ends[0, 1])
        floors = int(windows[0, 1])
        height = top-bottom
        if height < 4 or floors < 1:
            return
        storey = height/floors
        tall = kind == 1 and height > 65
        crown = SKYLINE if tall else ROOF
        frame = (ALLOY if seed < .78 else STONE) if kind == 1 else (
            STONE if kind == 0 or seed > .58 else BRONZE if seed > .3 else SLATE)
        if cap is not None:
            self.roof_plant(cap, top, tall)
        for j, (a, b, uv) in enumerate(zip(starts, ends, windows)):
            x, z = float(a[0]), float(a[2])
            dx, dz = float(b[0])-x, float(b[2])-z
            length = math.hypot(dx, dz)
            if length < (1.6 if tall else 3.25):
                continue
            tx, tz = dx/length, dz/length
            bays = max(1, round(float(uv[0])))

            def band(tier, mid, y, offset, w, h, depth, mat, factor=1.):
                self.place(tier, x+tx*mid+tz*offset, y, z+tz*mid-tx*offset,
                           w, h, depth, mat, factor, tx, tz)

            # A coping and a darker recessed joint give roofs a visible edge.
            half = length*.5
            parapet = min(.54, height*.05)
            if cap is None:
                parapet = 0.
            band(crown, half, top+parapet*.5-.13, .015, length+.075,
                 parapet+.25, .32, frame, .88)
            if tall:
                band(SKYLINE, half, top-.66, .07, length+.1, .46, .44, STRIP, .78)
                for level in range(10, floors-3, 12):
                    band(SKYLINE, half, bottom+storey*level, .13, length+.03, .68, .54, ALLOY)
                if j % 2 == 0 or length > 6:
                    band(SKYLINE, .18, bottom+height*.5, .13, .61, height, .73, frame, 1.17)
            if length < 3.6:
                continue
            # Ground plinth, horizontal eyebrows and projecting apartment slabs.
            band(CLOSE, half, bottom+.45, .03, length, .84, .22, SLATE, .72)
            interval = 2 if tall else 1
            for level in range(1, floors, interval):
                y = bottom + storey*level
                wide = kind == 0 and seed < .57 or kind == 2 and level == 1
                if kind == 1 and level % 3:
                    band(CLOSE, half, y, .055, length, .085, .18, SLATE)
                else:
                    band(CLOSE, half, y, .21 if wide else .08, length, .18 if wide else .115,
                         .65 if wide else .31, frame, .98)
                if wide and kind == 0 and length > 6.:
                    band(CLOSE, half, y+.69, .47, length, .052, .068, ALLOY)
            # Piers are centred on complete bay boundaries. Vary the rhythm with
            # building use, without changing the window count or cadastral plan.
            spacing = 1 if kind == 1 and not tall else (2 if kind != 0 else 3)
            for k in range(0, bays+1, spacing):
                major = k in (0, bays) or (k + key) % 5 == 1
                w = .25 if major else (.19 if kind == 0 else .088)
                mid = max(w*.5, min(length-w*.5, length*k/bays))
                band(CLOSE, mid, (top+bottom)*.5, .086, w, height, .44 if major else .31,
                     frame if major or kind == 0 else SLATE)
            if kind != 1 and length > 5.4 and floors >= 2 and (key+j) % 3 == 0:
                for level in range(1, floors, 3):
                    y = bottom+(level+.24)*storey
                    mid = length-.84
                    band(CLOSE, mid, y, .28, 1.03, .67, .54, ENAMEL)
                    band(CLOSE, mid-.15, y, .565, .54, .52, .044, VENT)
                    band(CLOSE, mid, y-.38, .32, 1.14, .077, .66, SLATE)

    def roof_plant(self, cap, top, tall):
        low = cap.min(axis=0)
        high = cap.max(axis=0)
        x, y, z = map(float, (low+high)*.5)
        w, h, d = map(float, high-low)
        if h < .78:
            return
        self.place(ROOF, x, y, z+d*.5, w*.68, h*.62, .11, VENT)
        self.place(ROOF, x, float(high[1])-.07, z, w+.22, .14, d+.22, STONE)
        # Service ducts directly alongside the enclosure. Its maximum half
        # width is 0.66 of the available radius inside this footprint.
        if w >= 3.6 and h > 1.1:
            for side in (-1., 1.):
                z0 = z+side*.541*w
                self.place(ROOF, x, top+.14, z0, .79*w, .28, .23*w, SLATE)
                self.place(ROOF, x, top+.55, z0, .76*w, .68, .21*w, ENAMEL)
                for k in range(3):
                    self.place(ROOF, x+(k-1)*w*.25, top+.91, z0, .15*w, .065, .15*w, VENT)
        if tall:
            self.place(SKYLINE, x, float(high[1])-.12, z, w+.36, .25, d+.34, BEACON)

    def save(self):
        output = bytearray(struct.pack("<I", len(self.groups)))
        for (tier, _), buf in sorted(self.groups.items()):
            output += struct.pack("<II", tier, len(buf)//RECORD.size)
            output += buf
        packed = struct.pack("<I", len(output)) + zlib.compress(output, 5)
        (MAP/"fittings.bin").write_bytes(packed)
        print("Facade, roof, skyline instances", self.count, "tiles", len(self.groups),
              "compressed bytes", len(packed))


if __name__ == "__main__":
    detail = Details()
    for args in buildings():
        detail.building(*args)
    detail.save()
