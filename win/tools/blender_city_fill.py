"""Fill the empty lots of the styled sketch city (run after blender_style_city.py).

Adds a central neon plaza, an under-highway night market, small lots (parks,
courts, parking, construction sites), a perimeter wall with ruins, plus street
lamps, tower signs and sidewalk clutter. Everything lives in 09_CityFill.
"""
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Matrix
from mathutils.kdtree import KDTree

OUT = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\neon-street-block"
BLEND = os.path.join(OUT, "sketch_roads.blend")
RNG = random.Random(77)

HALF_X = 240.0
HALF_Y = 200.0
ROAD_HALF = 5.0
WALK = 2.0
ROAD_CLEAR = ROAD_HALF + WALK + 1.2
WALL_X = 255.0
WALL_Y = 215.0
GRID = 5.0
MAX_LOTS = 26
MAX_RUINS = 14


def ensure_col(name):
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col


def mat(name, color, emission=None, strength=0.0, roughness=0.8):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None and strength > 0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    m.diffuse_color = (*(emission if emission is not None and strength > 0 else color), 1.0)
    return m


M = {
    "pad_dark": mat("Fill_PadDark", (0.05, 0.06, 0.12)),
    "pad_park": mat("Fill_PadPark", (0.05, 0.13, 0.12)),
    "path": mat("Fill_Path", (0.14, 0.15, 0.24)),
    "court": mat("Fill_Court", (0.13, 0.1, 0.28)),
    "asphalt": mat("Fill_Lot", (0.04, 0.045, 0.07)),
    "dirt": mat("Fill_Dirt", (0.13, 0.1, 0.08), roughness=0.95),
    "cyan": mat("Fill_NeonCyan", (0.1, 0.7, 1.0), emission=(0.1, 0.7, 1.0), strength=1.6),
    "pink": mat("Fill_NeonPink", (1.0, 0.25, 0.65), emission=(1.0, 0.2, 0.6), strength=1.6),
    "purple": mat("Fill_NeonPurple", (0.6, 0.3, 1.0), emission=(0.55, 0.25, 1.0), strength=1.6),
    "amber": mat("Fill_NeonAmber", (1.0, 0.5, 0.08), emission=(1.0, 0.45, 0.05), strength=1.2),
    "line": mat("Fill_Line", (0.7, 0.75, 0.9), emission=(0.6, 0.7, 1.0), strength=0.6),
    "monument": mat("Fill_Monument", (0.32, 0.24, 0.55)),
    "concrete": mat("Fill_Concrete", (0.22, 0.23, 0.32)),
    "wall": mat("Fill_Wall", (0.11, 0.12, 0.2)),
    "ruin": mat("Fill_Ruin", (0.17, 0.17, 0.23), roughness=0.95),
    "steel": mat("Fill_Steel", (0.9, 0.42, 0.08)),
    "metal": mat("Fill_Metal", (0.25, 0.27, 0.35), roughness=0.5),
    "crate": mat("Fill_Crate", (0.45, 0.32, 0.18)),
    "trunk": mat("Fill_Trunk", (0.12, 0.08, 0.1)),
    "leaf": mat("Fill_Leaf", (0.95, 0.3, 0.65), emission=(1.0, 0.25, 0.6), strength=0.6),
    "lamp": mat("Fill_LampHead", (0.7, 0.9, 1.0), emission=(0.6, 0.85, 1.0), strength=3.0),
    "car_a": mat("Fill_CarA", (0.85, 0.3, 0.6), roughness=0.5),
    "car_b": mat("Fill_CarB", (0.2, 0.65, 0.9), roughness=0.5),
    "car_c": mat("Fill_CarC", (0.8, 0.8, 0.88), roughness=0.5),
    "container_a": mat("Fill_ContainerA", (0.2, 0.35, 0.6)),
    "container_b": mat("Fill_ContainerB", (0.55, 0.25, 0.45)),
}


class Builder:
    """Accumulates transformed boxes into one multi-material mesh object."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []

    def idx(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def box(self, frame, center, size, m, rot=0.0):
        res = bmesh.ops.create_cube(self.bm, size=1.0)
        local = Matrix.Translation(Vector(center)) @ Matrix.Rotation(rot, 4, "Z")
        world = frame @ local
        mi = self.idx(m)
        for v in res["verts"]:
            v.co = world @ Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        for f in {f for v in res["verts"] for f in v.link_faces}:
            f.material_index = mi

    def ring(self, frame, z, radius, width, height, m, sides=8):
        seg = 2 * radius * math.tan(math.pi / sides)
        for k in range(sides):
            a = k * 2 * math.pi / sides
            self.box(frame, (math.cos(a) * radius, math.sin(a) * radius, z), (width, seg + width, height), m, rot=a)

    def finish(self, col):
        if not self.bm.faces:
            self.bm.free()
            return None
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        obj = bpy.data.objects.new(self.name, mesh)
        col.objects.link(obj)
        for m in self.mats:
            obj.data.materials.append(m)
        return obj


def frame_at(x, y, yaw, z=0.0):
    return Matrix.Translation((x, y, z)) @ Matrix.Rotation(yaw, 4, "Z")


def road_paths():
    paths = {}
    for o in bpy.data.objects:
        if not (o.name.startswith("Road_") and o.name.endswith("_Asphalt")):
            continue
        rot = o.matrix_world.to_3x3()
        pts = [o.matrix_world @ f.center for f in o.data.polygons if (rot @ f.normal).z > 0.55]
        if len(pts) < 3:
            continue
        xs = [p.x for p in pts]
        ys = [p.y for p in pts]
        start = min(pts, key=lambda p: p.y) if (max(ys) - min(ys)) >= (max(xs) - min(xs)) else min(pts, key=lambda p: p.x)
        rem = list(pts)
        rem.remove(start)
        path = [start]
        while rem:
            last = path[-1]
            nxt = min(rem, key=lambda p: (p.xy - last.xy).length_squared)
            if (nxt.xy - last.xy).length > 25:
                break
            path.append(nxt)
            rem.remove(nxt)
        paths[o.name] = path
    return paths


def tangent(path, i):
    a = path[max(0, i - 1)]
    b = path[min(len(path) - 1, i + 1)]
    t = Vector((b.x - a.x, b.y - a.y, 0.0))
    return t.normalized() if t.length > 1e-8 else Vector((1, 0, 0))


def add_tree(b, frame, x, y, s=1.0):
    b.box(frame, (x, y, 1.0 * s), (0.4 * s, 0.4 * s, 2.0 * s), M["trunk"])
    b.box(frame, (x, y, 2.8 * s), (2.2 * s, 2.2 * s, 2.0 * s), M["leaf"])


def add_car(b, frame, x, y, rot, m):
    b.box(frame, (x, y, 0.55), (4.2, 1.9, 0.8), m, rot)
    off = Matrix.Rotation(rot, 3, "Z") @ Vector((-0.2, 0, 0))
    b.box(frame, (x + off.x, y + off.y, 1.25), (2.2, 1.7, 0.7), m, rot)


def add_stall(b, frame, x, y, rot, neon):
    b.box(frame, (x, y, 0.55), (3.0, 1.8, 1.1), M["concrete"], rot)
    for sx in (-1.4, 1.4):
        o = Matrix.Rotation(rot, 3, "Z") @ Vector((sx, -0.8, 0))
        b.box(frame, (x + o.x, y + o.y, 1.4), (0.12, 0.12, 2.8), M["metal"], rot)
    b.box(frame, (x, y - 0.2, 2.85), (3.4, 2.4, 0.15), neon, rot)


def main():
    for o in list(bpy.data.objects):
        if o.name.startswith("Fill_"):
            bpy.data.objects.remove(o, do_unlink=True)
    old = bpy.data.collections.get("09_CityFill")
    if old:
        bpy.data.collections.remove(old)
    for mesh in list(bpy.data.meshes):
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)
    col = ensure_col("09_CityFill")

    paths = road_paths()
    ground = {k: p for k, p in paths.items() if max(q.z for q in p) < 3.0}
    elevated = {k: p for k, p in paths.items() if max(q.z for q in p) >= 3.0}

    road_pts = [(p.x, p.y) for p in sum(paths.values(), [])]
    kd_road = KDTree(len(road_pts))
    for i, (x, y) in enumerate(road_pts):
        kd_road.insert((x, y, 0), i)
    kd_road.balance()
    ground_pts = [(p.x, p.y) for p in sum(ground.values(), [])]
    kd_ground = KDTree(len(ground_pts))
    for i, (x, y) in enumerate(ground_pts):
        kd_ground.insert((x, y, 0), i)
    kd_ground.balance()

    def road_dist(x, y):
        return kd_road.find((x, y, 0))[2]

    def nearest_road_yaw(x, y):
        co = kd_road.find((x, y, 0))[0]
        return math.atan2(co[0] - x, -(co[1] - y))

    towers = [o for o in bpy.data.objects if o.name.startswith(("Style_Tower_", "Style_Shop_"))]
    occupied = []
    for o in towers:
        xs = [v[0] for v in o.bound_box]
        ys = [v[1] for v in o.bound_box]
        r = math.hypot(max(xs) - min(xs), max(ys) - min(ys)) * 0.5 * max(o.scale.x, o.scale.y)
        occupied.append((o.location.copy().to_2d(), r))
    for o in bpy.data.objects:
        if o.name.startswith("Style_Tree_"):
            occupied.append((o.location.copy().to_2d(), 1.6))

    # clearance field over the ground
    grid = []
    y = -HALF_Y + GRID
    while y < HALF_Y - GRID:
        x = -HALF_X + GRID
        while x < HALF_X - GRID:
            grid.append(Vector((x, y)))
            x += GRID
        y += GRID
    clearance = []
    for p in grid:
        c = road_dist(p.x, p.y) - ROAD_CLEAR
        for q, r in occupied:
            d = (p - q).length - r
            if d < c:
                c = d
        c = min(c, HALF_X - abs(p.x), HALF_Y - abs(p.y))
        clearance.append(c)

    def occupy(center, r):
        occupied.append((center.copy(), r))
        for i, p in enumerate(grid):
            d = (p - center).length - r
            if d < clearance[i]:
                clearance[i] = d

    report = {}

    # 1. central plaza
    central = [i for i, p in enumerate(grid) if abs(p.x) < HALF_X * 0.45 and abs(p.y) < HALF_Y * 0.55]
    best = max(central, key=lambda i: clearance[i] - grid[i].length * 0.08)
    pc = grid[best]
    pr = max(14.0, min(clearance[best] - 1.0, 34.0))
    yaw = nearest_road_yaw(pc.x, pc.y)
    f = frame_at(pc.x, pc.y, yaw)
    b = Builder("Fill_Plaza")
    sides = 8
    seg = 2 * pr * math.tan(math.pi / sides)
    for k in range(sides):
        a = k * 2 * math.pi / sides
        b.box(f, (math.cos(a) * pr * 0.5, math.sin(a) * pr * 0.5, 0.08), (pr, seg, 0.16), M["pad_dark"], rot=a)
    b.box(f, (0, 0, 0.08), (pr * 0.9, pr * 0.9, 0.16), M["pad_dark"], rot=math.pi / 8)
    b.ring(f, 0.18, pr - 0.5, 0.4, 0.05, M["cyan"])
    b.ring(f, 0.18, pr * 0.45, 0.3, 0.05, M["pink"])
    b.box(f, (0, 0, 0.9), (7, 7, 1.6), M["concrete"])
    b.box(f, (0, 0, 8.5), (2.6, 2.6, 14), M["monument"])
    b.ring(f, 8.0, 3.6, 0.3, 0.3, M["cyan"])
    b.ring(f, 11.5, 2.8, 0.3, 0.3, M["pink"])
    b.box(f, (0, 0, 16.6), (2.2, 2.2, 2.2), M["purple"], rot=math.pi / 4)
    for k in range(8):
        a = k * math.pi / 4 + math.pi / 8
        rr = pr * 0.62
        b.box(f, (math.cos(a) * rr, math.sin(a) * rr, 0.75), (0.7, 4.5, 1.3), M["concrete"], rot=a)
    for k in range(6):
        a = k * math.pi / 3
        rr = pr * 0.82
        x, y = math.cos(a) * rr, math.sin(a) * rr
        b.box(f, (x, y, 0.5), (2.4, 2.4, 0.8), M["concrete"])
        add_tree(b, Matrix.Translation((0, 0, 0.8)) @ f, x, y, 0.9)
    for k, neon in enumerate((M["pink"], M["cyan"], M["purple"], M["amber"])):
        a = k * math.pi / 2 + math.pi / 4
        rr = pr * 0.82
        add_stall(b, f, math.cos(a) * rr, math.sin(a) * rr, a + math.pi / 2, neon)
    for sx in (-1, 1):
        x, y = sx * (pr - 2.5), pr * 0.3
        b.box(f, (x, y, 4.0), (0.4, 0.4, 8.0), M["metal"])
        b.box(f, (x, y, 9.5), (0.3, 6.0, 3.2), M["pink"] if sx < 0 else M["cyan"])
    b.finish(col)
    occupy(pc, pr)
    report["plaza"] = {"center": (round(pc.x, 1), round(pc.y, 1)), "radius": round(pr, 1)}

    # 2. under-highway night market / parking
    b = Builder("Fill_Underpass")
    stalls = parked = 0
    neon_cycle = [M["pink"], M["cyan"], M["purple"], M["amber"]]
    for path in elevated.values():
        acc = 0.0
        slot = 0
        for i in range(1, len(path)):
            acc += (path[i].xy - path[i - 1].xy).length
            if acc < 12.0:
                continue
            acc = 0.0
            p = path[i]
            if p.z < 6.0:
                continue
            if kd_ground.find((p.x, p.y, 0))[2] < 9.0:
                continue
            t = tangent(path, i)
            rot = math.atan2(t.y, t.x)
            f = frame_at(p.x, p.y, rot)
            deck_bottom = p.z - 0.6
            b.box(f, (0, 3.6, deck_bottom - 0.05), (11.0, 0.25, 0.1), M["pink"])
            b.box(f, (0, -3.6, deck_bottom - 0.05), (11.0, 0.25, 0.1), M["cyan"])
            kind = slot % 3
            slot += 1
            if kind == 0:
                add_stall(b, f, 0, 2.2, 0, neon_cycle[stalls % 4])
                add_stall(b, f, 0, -2.2, math.pi, neon_cycle[(stalls + 1) % 4])
                stalls += 2
            elif kind == 1:
                add_car(b, f, 0, 2.3, 0, RNG.choice([M["car_a"], M["car_b"], M["car_c"]]))
                b.box(f, (0, 0, 0.03), (8.0, 0.15, 0.04), M["line"])
                parked += 1
            else:
                b.box(f, (0, 2.0, 1.3), (6.0, 2.4, 2.6), RNG.choice([M["container_a"], M["container_b"]]))
                b.box(f, (1.5, -2.4, 0.5), (1.0, 1.0, 1.0), M["crate"])
                b.box(f, (-1.0, -2.6, 0.4), (0.8, 0.8, 0.8), M["crate"])
    b.finish(col)
    report["underpass"] = {"stalls": stalls, "parked": parked}

    # 3. small lots
    lot_counts = {"park": 0, "court": 0, "parking": 0, "construction": 0}
    kinds = ["park", "court", "parking", "construction"]
    for n in range(MAX_LOTS):
        best = max(range(len(grid)), key=lambda i: clearance[i])
        if clearance[best] < 7.0:
            break
        c = grid[best]
        r = min(clearance[best] - 0.5, 16.0)
        s = r * 1.3
        yaw = nearest_road_yaw(c.x, c.y)
        f = frame_at(c.x, c.y, yaw)
        kind = kinds[n % 4]
        b = Builder(f"Fill_Lot_{kind}_{n:02d}")
        if kind == "park":
            b.box(f, (0, 0, 0.05), (s, s, 0.1), M["pad_park"])
            b.box(f, (0, 0, 0.11), (s, 1.6, 0.02), M["path"])
            b.box(f, (0, 0, 0.11), (1.6, s, 0.02), M["path"])
            for _ in range(RNG.randint(3, 6)):
                x = RNG.uniform(1.5, s * 0.4) * RNG.choice([-1, 1])
                y = RNG.uniform(1.5, s * 0.4) * RNG.choice([-1, 1])
                add_tree(b, f, x, y, RNG.uniform(0.8, 1.3))
            b.box(f, (2.0, -1.6, 0.35), (2.0, 0.5, 0.5), M["crate"])
            b.box(f, (-2.0, 1.6, 0.35), (2.0, 0.5, 0.5), M["crate"])
        elif kind == "court":
            cw, cd = min(s, 15.0), min(s, 26.0) * 0.6
            b.box(f, (0, 0, 0.05), (cw, cd, 0.1), M["court"])
            for sx in (-1, 1):
                b.box(f, (sx * cw * 0.5, 0, 0.12), (0.15, cd, 0.02), M["amber"])
                b.box(f, (0, sx * cd * 0.5, 0.12), (cw, 0.15, 0.02), M["amber"])
                b.box(f, (0, sx * (cd * 0.5 - 0.6), 1.6), (0.15, 0.15, 3.2), M["metal"])
                b.box(f, (0, sx * (cd * 0.5 - 0.8), 3.3), (1.6, 0.1, 1.0), M["cyan"])
            b.box(f, (0, 0, 0.12), (cw, 0.12, 0.02), M["amber"])
            b.ring(f, 0.12, 1.8, 0.12, 0.02, M["amber"])
        elif kind == "parking":
            b.box(f, (0, 0, 0.05), (s, s, 0.1), M["asphalt"])
            stalls_n = max(2, int(s / 3.0))
            for row in (-1, 1):
                for k in range(stalls_n):
                    x = -s * 0.5 + 1.5 + k * 3.0
                    if x > s * 0.5 - 1.5:
                        break
                    b.box(f, (x, row * s * 0.25, 0.11), (0.12, s * 0.35, 0.02), M["line"])
                    if RNG.random() < 0.55:
                        add_car(b, f, x + 1.5, row * s * 0.25, math.pi / 2, RNG.choice([M["car_a"], M["car_b"], M["car_c"]]))
        else:
            b.box(f, (0, 0, 0.05), (s, s, 0.1), M["dirt"])
            step = 2.4
            k = 0
            edge = -s * 0.5
            while edge < s * 0.5:
                for side in range(4):
                    a = side * math.pi / 2
                    o = Matrix.Rotation(a, 3, "Z") @ Vector((edge + step * 0.5, -s * 0.5, 1.0))
                    if not (side == 0 and abs(edge) < 3.0):
                        b.box(f, tuple(o), (step - 0.2, 0.08, 2.0), M["amber"] if k % 2 else M["concrete"], rot=a)
                edge += step
                k += 1
            fw = s * 0.45
            floors = RNG.randint(2, 4)
            for fl in range(floors + 1):
                z = fl * 3.5
                for sx in (-1, 1):
                    b.box(f, (0, sx * fw * 0.5, z + 0.15), (fw, 0.3, 0.3), M["steel"])
                    b.box(f, (sx * fw * 0.5, 0, z + 0.15), (0.3, fw, 0.3), M["steel"])
            for sx in (-1, 1):
                for sy in (-1, 1):
                    b.box(f, (sx * fw * 0.5, sy * fw * 0.5, floors * 1.75), (0.35, 0.35, floors * 3.5), M["steel"])
            mx, my = s * 0.32, s * 0.32
            b.box(f, (mx, my, 9.0), (0.8, 0.8, 18.0), M["steel"])
            b.box(f, (mx - 5.0, my, 18.2), (14.0, 0.6, 0.6), M["steel"])
            b.box(f, (mx + 3.0, my, 17.6), (2.0, 1.2, 1.2), M["concrete"])
            b.box(f, (mx - 11.0, my, 16.0), (0.1, 0.1, 4.0), M["metal"])
            for _ in range(4):
                b.box(f, (RNG.uniform(-s * 0.35, -s * 0.1), RNG.uniform(-s * 0.35, s * 0.35), 0.5), (1.0, 1.0, 1.0), M["crate"])
        b.finish(col)
        occupy(c, r)
        lot_counts[kind] += 1
    report["lots"] = lot_counts

    # 4. perimeter wall + ruins
    b = Builder("Fill_PerimeterWall")
    segs = 0
    for axis, fixed, length in (("x", WALL_Y, WALL_X), ("x", -WALL_Y, WALL_X), ("y", WALL_X, WALL_Y), ("y", -WALL_X, WALL_Y)):
        t = -length
        while t < length:
            cx, cy = (t + 4.0, fixed) if axis == "x" else (fixed, t + 4.0)
            near_road = any(abs(px - cx) < 16 and abs(py - cy) < 30 for px, py in road_pts) if axis == "x" else \
                any(abs(py - cy) < 16 and abs(px - cx) < 30 for px, py in road_pts)
            if not near_road:
                h = RNG.uniform(3.5, 5.5) if RNG.random() > 0.15 else RNG.uniform(1.2, 2.5)
                rot = 0.0 if axis == "x" else math.pi / 2
                f = frame_at(cx, cy, rot)
                b.box(f, (0, 0, h * 0.5), (7.6, 1.0, h), M["wall"])
                b.box(f, (0, -0.55, h - 0.3), (7.6, 0.1, 0.25), M["amber"])
                segs += 1
            t += 8.0
    b.finish(col)

    ruins = 0
    b = Builder("Fill_Ruins")
    order = sorted(range(len(grid)), key=lambda i: -clearance[i])
    for i in order:
        if ruins >= MAX_RUINS:
            break
        p = grid[i]
        if clearance[i] < 5.0 or min(HALF_X - abs(p.x), HALF_Y - abs(p.y)) > 40.0:
            continue
        w, d = RNG.uniform(6, 10), RNG.uniform(6, 10)
        if clearance[i] < math.hypot(w, d) * 0.5:
            continue
        f = frame_at(p.x, p.y, RNG.uniform(0, math.pi))
        h = RNG.uniform(5, 14)
        b.box(f, (0, 0, h * 0.5), (w, d, h), M["ruin"])
        for _ in range(3):
            ph = RNG.uniform(1.0, 4.0)
            b.box(f, (RNG.uniform(-w * 0.3, w * 0.3), RNG.uniform(-d * 0.3, d * 0.3), h + ph * 0.5),
                  (w * RNG.uniform(0.2, 0.45), d * RNG.uniform(0.2, 0.45), ph), M["ruin"])
        for _ in range(6):
            sz = RNG.uniform(0.6, 2.2)
            b.box(f, (RNG.uniform(-w, w), RNG.uniform(-d, d), sz * 0.4), (sz, sz * 0.8, sz * 0.8), M["ruin"], rot=RNG.uniform(0, 3))
        occupy(p, math.hypot(w, d) * 0.5 + 2.0)
        ruins += 1
    b.finish(col)
    report["edge"] = {"wall_segments": segs, "ruins": ruins}

    def free_at(x, y, r=0.8):
        v = Vector((x, y))
        return all((v - q).length > qr + r for q, qr in occupied)

    # 5a. street lamps along ground roads
    b = Builder("Fill_StreetLamps")
    lamps = 0
    for path in ground.values():
        acc = 0.0
        side = 1
        for i in range(1, len(path)):
            acc += (path[i].xy - path[i - 1].xy).length
            if acc < 22.0:
                continue
            acc = 0.0
            t = tangent(path, i)
            n = Vector((-t.y, t.x, 0))
            base = path[i] + n * side * (ROAD_HALF + WALK - 0.3)
            if not free_at(base.x, base.y, 0.5) or abs(base.x) > HALF_X or abs(base.y) > HALF_Y:
                side = -side
                continue
            rot = math.atan2(-n.y * side, -n.x * side)
            f = frame_at(base.x, base.y, rot)
            b.box(f, (0, 0, 3.0), (0.22, 0.22, 6.0), M["metal"])
            b.box(f, (0.9, 0, 5.9), (1.9, 0.15, 0.15), M["metal"])
            b.box(f, (1.8, 0, 5.75), (0.7, 0.4, 0.2), M["lamp"])
            lamps += 1
            side = -side
    b.finish(col)

    # 5b. neon signs on towers
    b = Builder("Fill_TowerSigns")
    signs = 0
    sign_mats = [M["pink"], M["cyan"], M["purple"], M["amber"]]
    for o in towers:
        if not o.name.startswith("Style_Tower_") or RNG.random() > 0.4:
            continue
        xs = [v[0] for v in o.bound_box]
        ys = [v[1] for v in o.bound_box]
        zs = [v[2] for v in o.bound_box]
        w, dmin, h = max(xs) - min(xs), min(ys), max(zs)
        fm = o.matrix_world
        side = RNG.choice([-1, 1])
        sh = min(6.0, h * 0.3)
        b.box(fm, (side * (w * 0.5 - 0.8), dmin - 0.8, h * 0.55), (0.25, 1.4, sh), RNG.choice(sign_mats))
        if h > 30 and RNG.random() < 0.5:
            b.box(fm, (0, 0, h + 1.8), (w * 0.6, 0.25, 2.6), RNG.choice(sign_mats))
        signs += 1
    b.finish(col)

    # 5c. sidewalk clutter
    b = Builder("Fill_Clutter")
    clutter = 0
    for path in ground.values():
        for i in range(0, len(path), 4):
            if RNG.random() > 0.35:
                continue
            t = tangent(path, i)
            n = Vector((-t.y, t.x, 0))
            side = RNG.choice([-1, 1])
            base = path[i] + n * side * (ROAD_HALF + WALK + RNG.uniform(0.6, 1.8))
            if not free_at(base.x, base.y, 0.6) or abs(base.x) > HALF_X or abs(base.y) > HALF_Y:
                continue
            rot = math.atan2(t.y, t.x)
            f = frame_at(base.x, base.y, rot)
            kind = RNG.random()
            if kind < 0.35:
                b.box(f, (0, 0, 0.45), (0.9, 0.9, 0.9), M["crate"], rot=RNG.uniform(0, 1))
                if RNG.random() < 0.4:
                    b.box(f, (0.2, 0.1, 1.2), (0.6, 0.6, 0.6), M["crate"], rot=RNG.uniform(0, 1))
            elif kind < 0.6:
                b.box(f, (0, 0, 0.45), (2.0, 0.5, 0.9), M["amber"])
            elif kind < 0.8:
                b.box(f, (0, 0, 0.55), (0.7, 0.7, 1.1), M["concrete"])
                b.box(f, (0, 0, 1.12), (0.75, 0.75, 0.06), M["cyan"])
            else:
                b.box(f, (0, 0, 0.6), (0.5, 0.5, 1.2), M["metal"])
                b.box(f, (0, 0, 1.4), (0.35, 0.35, 0.35), M["pink"])
            clutter += 1
    b.finish(col)
    report["clutter"] = {"lamps": lamps, "signs": signs, "props": clutter}

    # renders
    scene = bpy.context.scene
    cam = bpy.data.objects["SketchCam"]
    shots = [("fill_aerial.png", (0, -330, 210), (0, -20, 0))]
    shots.append(("fill_plaza.png", (pc.x + pr * 1.4, pc.y - pr * 1.6, pr * 0.8 + 8), (pc.x, pc.y, 4)))
    for path in elevated.values():
        high = [p for p in path if p.z > 7.0]
        if high:
            p = high[len(high) // 2]
            shots.append(("fill_underpass.png", (p.x + 22, p.y - 14, 3.5), (p.x, p.y, 2.5)))
            break
    lot = next((o for o in bpy.data.objects if o.name.startswith("Fill_Lot_construction")), None)
    if lot:
        bb = [lot.matrix_world @ Vector(v) for v in lot.bound_box]
        c = sum(bb, Vector()) / 8
        shots.append(("fill_lots.png", (c.x + 30, c.y - 30, 22), (c.x, c.y, 3)))
    for fname, loc, target in shots:
        cam.location = loc
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT, fname)
        bpy.ops.render.render(write_still=True)
    cam.location = shots[0][1]
    cam.rotation_euler = (Vector(shots[0][2]) - Vector(shots[0][1])).to_track_quat("-Z", "Y").to_euler()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    report["shots"] = [s[0] for s in shots]
    return report


RESULT = main()
print("CITY_FILL", RESULT)
