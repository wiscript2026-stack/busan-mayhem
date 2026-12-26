"""Check the converted 1.13 data against the Godot sources without starting UE."""
import base64
from collections import Counter
import json
import math
from pathlib import Path
import re
import struct
import unittest
import zlib


PROJECT = Path(__file__).resolve().parents[1]
NATIVE = PROJECT.parent / "native"
DATA = PROJECT / "Content/CityData"
VERTEX = struct.Struct("<8f4BH")
DETAIL = struct.Struct("<7fHBB")
INSTANCE = struct.Struct("<12f3B")


def read_json(path):
    return json.loads(path.read_bytes())


def expanded(path):
    packed = path.read_bytes()
    data = zlib.decompress(packed[4:])
    if len(data) != struct.unpack_from("<I", packed)[0]:
        raise ValueError(f"Incorrect expanded length in {path.name}")
    return memoryview(data)


class PortInventoryTests(unittest.TestCase):
    def test_original_sources_and_regression_scenarios_are_accounted_for(self):
        inventory = (PROJECT / "GODOT_PORTING.md").read_text(encoding="utf-8")
        links = re.findall(r"\]\((\.\.?/[^)#]+)\)", inventory)
        linked = {(PROJECT / name).resolve() for name in links}
        self.assertFalse([path for path in linked if not path.exists()], "Broken inventory links")
        native_sources = {
            path for path in NATIVE.rglob("*")
            if path.suffix in {".gd", ".gdshader", ".gdshaderinc", ".tscn", ".godot"}
            and not any(part.startswith(".") for part in path.relative_to(NATIVE).parts)
        }
        oracle_tests = set((PROJECT.parent / "tools").glob("test-*.gd"))
        self.assertEqual((native_sources | oracle_tests) - linked, set())
        original = (NATIVE / "game/verification.gd").read_text(encoding="utf-8")
        scenarios = set(re.findall(r"^func (check_\w+)\(", original, flags=re.MULTILINE))
        self.assertEqual(scenarios - set(re.findall(r"`(check_\w+)`", inventory)), set())
        status_counts = Counter(re.findall(r"\| \*\*(실행 확인|자료 확인|부분 이식|미이식)\*\* ·", inventory))
        summary = {state: int(count) for state, count in
                   re.findall(r"^\| (실행 확인|자료 확인|부분 이식|미이식) \| (\d+) \|", inventory, flags=re.MULTILINE)}
        self.assertEqual(dict(status_counts), summary)


class CityTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.world = read_json(DATA / "world.json")
        cls.tiles = {tile["name"]: tile for tile in cls.world["tiles"]}
        cls.art = json.loads(zlib.decompress((PROJECT / "SourceArt/models.json.z").read_bytes()))

    def mesh(self, name):
        meta = self.tiles[name]
        data = expanded(DATA / (name + ".bmt"))
        magic, count, corners = struct.unpack_from("<4sII", data)
        self.assertEqual((magic, count, corners), (b"BMU1", meta["vertices"], meta["triangles"] * 3))
        end = 12 + count * VERTEX.size
        self.assertEqual(len(data), end + 4 * corners)
        indices = data[end:].cast("I")
        self.assertLess(max(indices), count)
        return data[12:end], indices

    def test_building_geometry_and_ownership(self):
        stats = read_json(NATIVE / "map/stats.json")
        source = expanded(NATIVE / "map/blocks.bin")
        count, = struct.unpack_from("<I", source)
        self.assertEqual(count, sum(tile["material"] == "Facade" for tile in self.tiles.values()))
        offset, total, owners = 4, 0, set()
        for tile_id in range(count):
            name = f"B{tile_id:03d}"
            with self.subTest(tile=name):
                vertices, indices = self.mesh(name)
                n, m = struct.unpack_from("<II", source, offset)
                offset += 8
                self.assertEqual((len(vertices), len(indices)), (n * VERTEX.size, m))
                streams = source[offset:offset + 40 * n].cast("f")
                corners = source[offset + 40 * n:offset + 40 * n + 4 * m].cast("I")
                origin = self.tiles[name]["origin"]
                for i in range(n):
                    owner, = struct.unpack_from("<H", vertices, i * VERTEX.size + 36)
                    if owner != streams[8 * n + 2 * i]:
                        self.fail(f"{name} vertex {i} is assigned to the wrong building")
                    owners.add(owner)
                for i in set(range(0, n, 31)) | {n - 1}:
                    v = VERTEX.unpack_from(vertices, i * VERTEX.size)
                    x, y, z = streams[3*i:3*i+3]
                    nx, ny, nz = streams[3*n+3*i:3*n+3*i+3]
                    self.assertLess(math.dist([v[j]+origin[j] for j in range(3)], (-100*z, 100*x, 100*y)), .05)
                    self.assertEqual(v[3:6], (-nz, nx, ny))
                    self.assertEqual(v[6:8], tuple(streams[6*n+2*i:6*n+2*i+2]))
                for i in range(0, m, 3):
                    if (indices[i], indices[i+2], indices[i+1]) != (corners[i], corners[i+1], corners[i+2]):
                        self.fail(f"{name} triangle {i//3} changed winding or connectivity")
                offset += 40 * n + 4 * m
                total += n
        self.assertEqual(offset, len(source))
        self.assertEqual(total, stats["vertices"])
        self.assertEqual(owners, set(range(stats["total"] + 1)))
        self.assertEqual(self.world["buildings"], stats["total"])

    def test_footprint_order_and_floors(self):
        source = expanded(NATIVE / "map/footprints.bin")
        profiles = read_json(DATA / "buildings.json")
        offset = 0
        for profile in profiles:
            x, z, base, height, _, n, floors, _, _ = struct.unpack_from("<5f4I", source, offset)
            self.assertEqual(profile, [round(x, 2), round(z, 2), round(base, 3), round(height, 2), floors])
            offset += 36 + 8 * n
        self.assertEqual((len(profiles), offset), (18569, len(source)))

    def test_terrain_bridge_and_models(self):
        world = [t for t in self.tiles.values() if not t.get("model")]
        self.assertEqual(len(self.tiles), len(self.world["tiles"]))
        self.assertEqual((len(world), sum(t["triangles"] for t in world)), (477, 1079048))
        grids = {}
        for prefix, nx, nz, step, filename in (("T", 561, 431, 10, "elevation.bin"), ("H", 221, 181, 60, "hills.bin")):
            grid = memoryview((NATIVE / "map" / filename).read_bytes()).cast("f")
            self.assertEqual(len(grid), nx*nz)
            grids[prefix] = (nx, nz, step, grid)
        bridge = read_json(NATIVE / "map/streets.json")["bridge"]
        self.assertEqual({t["name"] for t in world if t["material"] == "Bridge"},
                         {f"Bridge{i:03d}" for i in range(0, len(bridge)-1, 12)})
        models = {name for name, tile in self.tiles.items() if tile.get("model")}
        self.assertEqual(models, set(self.art["models"]))
        suit = {"SuitChest", "SuitHead", "SuitJet"} | {
            "Suit"+part+side for part in ("Shoulder","Forearm","Thigh","Shin","Boot","Glove") for side in "LR"}
        self.assertTrue(suit.issubset(models))
        props = {"Film","BuoyOff","BuoyOn","GateNext","GateLater","StarDay","StarNight","CoreDay","CoreNight",
                 "DoorFrame","DoorPanel","DistantPerson"}
        signs = {row[0] for row in self.art["signs"]}
        self.assertEqual(len(self.art["signs"]), 716)
        self.assertGreater(len(self.art["fixtures"]), 30)
        self.assertTrue((props | signs).issubset(models))
        self.assertEqual(len(models - suit - props - signs), 14)
        for name, tile in self.tiles.items():
            if tile["material"] == "Facade":
                continue
            with self.subTest(mesh=name):
                v, indices = self.mesh(name)
                origin = tile["origin"]
                if name in models:
                    src = self.art["models"][name]
                    self.assertEqual(len(src["v"]), tile["vertices"])
                    for i in range(0, len(src["v"]), 19):
                        x, y, z = src["v"][i][:3]
                        self.assertLess(math.dist(VERTEX.unpack_from(v, i*VERTEX.size)[:3], (-z*100, x*100, y*100)), .01)
                    for i in range(0, len(indices), 3):
                        self.assertEqual((indices[i], indices[i+2], indices[i+1]), tuple(src["i"][i:i+3]))
                elif name.startswith("Bridge"):
                    x, y, z = bridge[int(name[6:])]
                    self.assertLess(math.dist(origin, (-z*100, x*100, y*100)), .01)
                else:
                    nx, nz, step, grid = grids[name[0]]
                    for i in range(0, tile["vertices"], 37):
                        x, y, z, _, _, up = VERTEX.unpack_from(v, i*VERTEX.size)[:6]
                        col = round((y+origin[1])/(100*step) + (nx-1)/2)
                        row = round(-(x+origin[0])/(100*step) + (nz-1)/2)
                        h = grid[row*nx+col]
                        if name.startswith("H") and h < 1:
                            h = -6
                        self.assertAlmostEqual(z + origin[2], 100*h, delta=.02)
                        self.assertGreater(up, 0)

    def test_scenery_transforms(self):
        data = (DATA / "scenery.bin").read_bytes()
        magic, groups = struct.unpack_from("<4sI", data)
        self.assertEqual(magic, b"BMI1")
        shapes = ("Box", "Cylinder", "Tree", "Parasol")
        expected = {}
        for row in self.art["scenery"]:
            kind, x, _, z = row[:4]
            key = (shapes.index(kind), math.floor(-z/250)*25000, math.floor(x/250)*25000)
            expected.setdefault(key, []).append(row)
        self.assertEqual(groups, len(expected))
        self.assertEqual(len(self.art["scenery"]), 80170)
        offset = 8
        for _ in range(groups):
            kind, ox, oy, size = struct.unpack_from("<IffI", data, offset)
            offset += 16
            group = expected.pop((kind, ox, oy))
            self.assertEqual(size, len(group))
            for i, row in enumerate(group):
                _, x, y, z, rx, ry, rz, ux, uy, uz, bx, by, bz, r, g, b = row
                instance = INSTANCE.unpack_from(data, offset + i * INSTANCE.size)
                axes = (bz, -bx, -by, -rz, rx, ry, -uz, ux, uy)
                if math.dist(instance[:3], (-100*z-ox, 100*x-oy, 100*y)) > .05 or math.dist(instance[3:12], axes) > .001:
                    self.fail(f"Misplaced {shapes[kind]} in group at {ox},{oy}")
                self.assertEqual(instance[12:], tuple(max(0, min(255, round(c*255))) for c in (r, g, b)))
            offset += size * INSTANCE.size
        self.assertFalse(expected)
        self.assertEqual(offset, len(data))

    def test_architectural_details(self):
        data = (DATA / "details.bmd").read_bytes()
        groups = read_json(DATA / "details.json")
        source = expanded(NATIVE / "map/fittings.bin")
        self.assertEqual(len(groups), struct.unpack_from("<I", source)[0])
        sizes = Counter()
        src, pos = 4, 0
        for tier, n, center_x, center_y, radius, begin, length in groups:
            self.assertEqual((tier, n), struct.unpack_from("<II", source, src))
            src += 8
            self.assertEqual(begin, pos)
            block = zlib.decompress(data[begin:begin+length])
            self.assertEqual(len(block), n * DETAIL.size)
            for i, (x, y, z, sx, sy, sz, yaw, owner, mat, tint) in enumerate(DETAIL.iter_unpack(block)):
                if not (1 <= owner <= 18569 and mat < 8 and min(sx, sy, sz) > 0):
                    self.fail(f"Invalid ownership or shape in detail group at {begin}")
                if math.hypot(x-center_x, y-center_y) > radius + .05:
                    self.fail(f"Streaming bounds omit detail {i} in group at {begin}")
                if i % 43 == 0 or i == n-1:
                    rx, _, bx, px, _, h, _, py, rz, _, bz, pz, own, palette, shade, _ = struct.unpack_from("<16f", source, src + 64*i)
                    self.assertLess(math.dist((x, y, z), (-pz*100, px*100, py*100)), .05)
                    self.assertLess(math.dist((sx, sy, sz, yaw), (math.hypot(bx,bz), math.hypot(rx,rz), h, math.degrees(math.atan2(-bx,bz)))), .001)
                    self.assertEqual((owner, mat, tint), (own, palette, min(255, round(shade*128))))
            sizes[tier] += n
            src += n*64
            pos += length
        self.assertEqual((src, pos), (len(source), len(data)))
        self.assertEqual(sizes, {0: 609138, 1: 103560, 2: 7917})

    def test_routes_objectives_and_sound(self):
        traffic = read_json(DATA / "traffic.json")
        for key in ("routes", "vehicles"):
            self.assertEqual(traffic[key], self.art[key])
        shops = read_json(DATA/"shops.json")
        self.assertEqual(shops, {key:self.art[key] for key in ("signs","fixtures")})
        self.assertEqual(Counter(row[4] for row in shops["fixtures"]), {False:398, True:199})
        self.assertEqual(sum(len(row[2]) for row in read_json(DATA/"walkways.json")), 3334)
        self.assertEqual(len(traffic["routes"]), 186)
        self.assertEqual(Counter(v[0] for v in traffic["vehicles"]), {"Car":345, "Bus":76, "Boat":16})
        for vehicle in traffic["vehicles"]:
            route = traffic["routes"][vehicle[1]]
            self.assertGreater(sum(math.dist(a, b) for a, b in zip(route, route[1:])), 1)
        for name in ("elevation.bin", "walkways.json", "streets.json"):
            self.assertEqual((DATA/name).read_bytes(), (NATIVE/"map"/name).read_bytes())
        goals = read_json(DATA / "quests.json")
        self.assertEqual(goals["order"], [1, 3, 0, 2])
        self.assertEqual([len(goals[key]) for key in ("sites", "films", "lights", "gates", "star")], [4, 2, 3, 4, 1])
        original = (NATIVE / "game/skills.gd").read_text(encoding="utf-8")
        for key in ("briefs", "thanks"):
            self.assertEqual(len(goals[key]), 4)
            for line in goals[key]:
                self.assertIn(line, original)
        for name in ("Korean.ttf", "ofl-kr.txt", "GIS-NOTICES.txt"):
            self.assertEqual((DATA/name).read_bytes(), (NATIVE/"art"/name).read_bytes())
        sounds = self.art["sounds"]
        durations = dict(re.findall(r'\["(\w+)",([\d.]+),', (NATIVE/"game/sound.gd").read_text(encoding="utf-8")))
        self.assertEqual(set(sounds), set(durations))
        for key, value in sounds.items():
            pcm = base64.b64decode(value, validate=True)
            self.assertEqual(len(pcm), 2 * int(float(durations[key]) * 22050), key)
            self.assertGreater(max(sample[0] for sample in struct.iter_unpack("<h", pcm)), 0, key)


if __name__ == "__main__":
    unittest.main(verbosity=2)
