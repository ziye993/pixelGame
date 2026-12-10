"""Restyle the sketch-road city to the PixDog night block style and place buildings.

Style reference: dark navy ground with glowing blue grid, chunky pastel towers
(purple / blue / teal / grey) with stacked roof boxes, orange vertical door
panels and sparse cyan windows. Runs inside Blender against sketch_roads.blend.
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
RNG = random.Random(2026)

GROUND_HALF_X = 240.0
GROUND_HALF_Y = 200.0
ROAD_HALF = 5.0
WALK = 2.0
ROAD_CLEAR = ROAD_HALF + WALK + 1.2
TARGET_TOWERS = 95
TARGET_SHOPS = 25
CAR_COUNT = 22
TREE_COUNT = 28
GRID_STEP = 16.0

BODY_COLORS = [
    (0.42, 0.30, 0.66),  # purple
    (0.55, 0.44, 0.78),  # lavender
    (0.28, 0.40, 0.70),  # blue
    (0.36, 0.52, 0.78),  # light blue
    (0.22, 0.52, 0.55),  # teal
    (0.40, 0.42, 0.52),  # grey
    (0.48, 0.50, 0.58),  # light grey
    (0.34, 0.35, 0.44),  # slate
]


def ensure_col(name):
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col


def set_mat(name, color, emission=None, strength=0.0, roughness=0.8):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    if hasattr(m, "blend_method"):
        m.blend_method = "OPAQUE"
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.2
    if emission is not None and strength > 0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = strength
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    m.diffuse_color = (*(emission if emission and strength > 0 else color), 1.0)
    return m


def clear_previous():
    for obj in list(bpy.data.objects):
        if obj.name.startswith(("City_", "Style_")):
            bpy.data.objects.remove(obj, do_unlink=True)
    for name in ("07_CityBuildings", "08_StyleCity"):
        col = bpy.data.collections.get(name)
        if col:
            bpy.data.collections.remove(col)
    for mesh in list(bpy.data.meshes):
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)


def hide_kit():
    kit = bpy.data.collections.get("00_Kit_Library")
    if kit:
        kit.hide_viewport = True
        kit.hide_render = True
    root = bpy.data.objects.get("KitShelf_Root")
    if root:
        root.hide_viewport = True
        root.hide_render = True


def road_samples(obj):
    """Ordered (x, y, top_z) samples along an asphalt slab."""
    pts = []
    rot = obj.matrix_world.to_3x3()
    for f in obj.data.polygons:
        if (rot @ f.normal).z > 0.55:
            c = obj.matrix_world @ f.center
            pts.append(Vector((c.x, c.y, c.z)))
    if len(pts) < 3:
        return []
    xs = [p.x for p in pts]
    ys = [p.y for p in pts]
    if (max(ys) - min(ys)) >= (max(xs) - min(xs)):
        start = min(pts, key=lambda p: p.y)
    else:
        start = min(pts, key=lambda p: p.x)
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
    return path


def normals_xy(path):
    out = []
    for i in range(len(path)):
        if i == 0:
            t = path[1] - path[0]
        elif i == len(path) - 1:
            t = path[i] - path[i - 1]
        else:
            t = path[i + 1] - path[i - 1]
        t = Vector((t.x, t.y, 0.0))
        if t.length < 1e-8:
            t = Vector((1, 0, 0))
        t.normalize()
        out.append(Vector((-t.y, t.x, 0.0)))
    return out


def restyle_roads(col, roads):
    set_mat("Mat_Ground", (0.025, 0.035, 0.075), roughness=0.95)
    set_mat("Mat_Asphalt", (0.035, 0.04, 0.065), roughness=0.9)
    set_mat("Mat_Walk", (0.08, 0.09, 0.15), roughness=0.9)
    set_mat("Mat_Dash", (0.9, 0.75, 0.25), emission=(1.0, 0.8, 0.3), strength=1.2)
    set_mat("Mat_Pier", (0.18, 0.2, 0.28), roughness=0.85)
    set_mat("Mat_Rail", (0.12, 0.14, 0.22), roughness=0.6)
    glow = set_mat("Style_RoadGlow", (0.15, 0.35, 1.0), emission=(0.25, 0.5, 1.0), strength=2.2)

    bm = bmesh.new()
    for path in roads.values():
        ns = normals_xy(path)
        for side in (1, -1):
            for off, width in ((ROAD_HALF - 0.35, 0.22), (ROAD_HALF + WALK, 0.18)):
                prev = None
                for p, n in zip(path, ns):
                    base = Vector((p.x, p.y, p.z + 0.04)) + n * side * off
                    a = base + n * width
                    b = base - n * width
                    if prev:
                        va, vb = prev
                        bm.faces.new((bm.verts.new(va), bm.verts.new(vb), bm.verts.new(b), bm.verts.new(a)))
                    prev = (a, b)
    mesh = bpy.data.meshes.new("Style_RoadGlow")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("Style_RoadGlow", mesh)
    col.objects.link(obj)
    obj.data.materials.append(glow)


def ground_grid(col):
    mat = set_mat("Style_GridGlow", (0.04, 0.07, 0.2), emission=(0.1, 0.2, 0.7), strength=0.35)
    bm = bmesh.new()
    w = 0.12
    z = 0.015
    x = -GROUND_HALF_X
    while x <= GROUND_HALF_X + 0.01:
        v = [bm.verts.new((x - w, -GROUND_HALF_Y, z)), bm.verts.new((x + w, -GROUND_HALF_Y, z)),
             bm.verts.new((x + w, GROUND_HALF_Y, z)), bm.verts.new((x - w, GROUND_HALF_Y, z))]
        bm.faces.new(v)
        x += GRID_STEP
    y = -GROUND_HALF_Y
    while y <= GROUND_HALF_Y + 0.01:
        v = [bm.verts.new((-GROUND_HALF_X, y - w, z)), bm.verts.new((GROUND_HALF_X, y - w, z)),
             bm.verts.new((GROUND_HALF_X, y + w, z)), bm.verts.new((-GROUND_HALF_X, y + w, z))]
        bm.faces.new(v)
        y += GRID_STEP
    mesh = bpy.data.meshes.new("Style_Grid")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("Style_Grid", mesh)
    col.objects.link(obj)
    obj.data.materials.append(mat)


def add_box(bm, center, size, mat_index):
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    for v in verts:
        v.co = Vector((v.co.x * size[0] + center[0], v.co.y * size[1] + center[1], v.co.z * size[2] + center[2]))
    faces = {f for v in verts for f in v.link_faces}
    for f in faces:
        f.material_index = mat_index


def build_tower(name, w, d, h, body_mat, mats, col, shop=False):
    """Local frame: front faces -Y, origin at ground center."""
    bm = bmesh.new()
    add_box(bm, (0, 0, h * 0.5), (w, d, h), 0)

    # stacked roof boxes
    if not shop:
        rw, rd = w * RNG.uniform(0.45, 0.7), d * RNG.uniform(0.45, 0.7)
        rh = RNG.uniform(1.8, 4.5)
        ox, oy = RNG.uniform(-0.15, 0.15) * w, RNG.uniform(-0.15, 0.15) * d
        add_box(bm, (ox, oy, h + rh * 0.5), (rw, rd, rh), 1)
        if RNG.random() < 0.45:
            add_box(bm, (ox + rw * 0.2, oy, h + rh + 0.7), (rw * 0.45, rd * 0.45, 1.4), 1)
    else:
        add_box(bm, (0, 0, h + 0.3), (w * 1.04, d * 1.04, 0.6), 1)

    # orange vertical door panel on the front
    door_w = min(2.6, w * 0.28)
    door_h = min(h * (0.55 if shop else 0.35), 10.0)
    dx = RNG.choice([-1, 1]) * (w * 0.5 - door_w * 0.5 - 0.6)
    add_box(bm, (dx, -d * 0.5 - 0.12, door_h * 0.5), (door_w, 0.3, door_h), 2)

    # sparse cyan windows on front, back and sides
    win = 0.9
    floor_h = 3.2
    floors = max(1, int((h - 3.5) / floor_h))
    for face in ("front", "back", "left", "right"):
        span = w if face in ("front", "back") else d
        cols = max(1, int((span - 2.0) / 2.4))
        for fl in range(floors):
            z = 4.0 + fl * floor_h
            if z > h - 1.2:
                break
            for c in range(cols):
                if RNG.random() > 0.22:
                    continue
                u = -span * 0.5 + 1.4 + c * ((span - 2.8) / max(1, cols - 1) if cols > 1 else 0)
                if face == "front":
                    if abs(u - dx) < door_w:
                        continue
                    add_box(bm, (u, -d * 0.5 - 0.05, z), (win, 0.12, win * 1.15), 3)
                elif face == "back":
                    add_box(bm, (u, d * 0.5 + 0.05, z), (win, 0.12, win * 1.15), 3)
                elif face == "left":
                    add_box(bm, (-w * 0.5 - 0.05, u, z), (0.12, win, win * 1.15), 3)
                else:
                    add_box(bm, (w * 0.5 + 0.05, u, z), (0.12, win, win * 1.15), 3)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    for m in (body_mat, mats["roof"], mats["door"], mats["window"]):
        obj.data.materials.append(m)
    return obj


def main():
    clear_previous()
    hide_kit()
    col = ensure_col("08_StyleCity")

    road_objs = [o for o in bpy.data.objects if o.name.startswith("Road_") and o.name.endswith("_Asphalt")]
    roads = {}
    for o in road_objs:
        path = road_samples(o)
        if len(path) >= 3:
            roads[o.name] = path

    restyle_roads(col, roads)
    ground_grid(col)

    kd_pts = [(p.x, p.y) for path in roads.values() for p in path]
    kd = KDTree(len(kd_pts))
    for i, (x, y) in enumerate(kd_pts):
        kd.insert((x, y, 0.0), i)
    kd.balance()

    def road_dist(x, y):
        _, _, dist = kd.find((x, y, 0.0))
        return dist

    def nearest_road(x, y):
        co, _, _ = kd.find((x, y, 0.0))
        return co

    body_mats = [set_mat(f"Style_Body_{i}", c, roughness=0.75) for i, c in enumerate(BODY_COLORS)]
    mats = {
        "roof": set_mat("Style_Roof", (0.3, 0.32, 0.4), roughness=0.8),
        "door": set_mat("Style_Door", (0.9, 0.38, 0.06), emission=(0.95, 0.35, 0.04), strength=0.7),
        "window": set_mat("Style_Window", (0.2, 0.75, 1.0), emission=(0.15, 0.7, 1.0), strength=1.1),
    }

    # candidates: front row along ground roads, second row, then block fill
    candidates = []
    for name, path in roads.items():
        elevated = max(p.z for p in path) > 3.0
        ns = normals_xy(path)
        for i in range(0, len(path), 3):
            p, n = path[i], ns[i]
            if elevated and p.z > 2.0:
                continue
            for side in (1, -1):
                candidates.append((0, Vector((p.x, p.y, 0)) , n * side))
                candidates.append((1, Vector((p.x, p.y, 0)), n * side))
    RNG.shuffle(candidates)
    candidates.sort(key=lambda c: c[0])
    for _ in range(900):
        candidates.append((2, Vector((RNG.uniform(-GROUND_HALF_X, GROUND_HALF_X), RNG.uniform(-GROUND_HALF_Y, GROUND_HALF_Y), 0)), None))

    placed = []

    def fits(pos, yaw, w, d):
        if abs(pos.x) > GROUND_HALF_X - w or abs(pos.y) > GROUND_HALF_Y - d:
            return False
        rot = Matrix.Rotation(yaw, 3, "Z")
        for sx in (-0.5, 0.0, 0.5):
            for sy in (-0.5, 0.0, 0.5):
                c = pos + rot @ Vector((sx * w, sy * d, 0))
                if road_dist(c.x, c.y) < ROAD_CLEAR:
                    return False
        r = math.hypot(w, d) * 0.5
        for q, qr in placed:
            if (q - pos).length < (r + qr) * 0.92 + 1.5:
                return False
        return True

    towers = shops = 0
    for row, base, normal in candidates:
        if towers >= TARGET_TOWERS and shops >= TARGET_SHOPS:
            break
        shop = towers >= TARGET_TOWERS or (shops < TARGET_SHOPS and RNG.random() < 0.2)
        if shop:
            w, d, h = RNG.uniform(7, 11), RNG.uniform(6, 9), RNG.uniform(3.5, 6.5)
        else:
            w, d = RNG.uniform(11, 18), RNG.uniform(10, 16)
            r = math.hypot(base.x, base.y)
            centre = max(0.0, 1.0 - r / 280.0)
            h = (9 + 28 * centre) * RNG.uniform(0.6, 1.3)
            if RNG.random() < 0.08:
                h *= 1.5
            h = max(8.0, h)
        if normal is not None:
            offset = ROAD_CLEAR + d * 0.5 + RNG.uniform(0.5, 2.5)
            if row == 1:
                offset += RNG.uniform(14, 20)
            pos = base + normal * offset
        else:
            pos = base
        if road_dist(pos.x, pos.y) > 70:
            continue
        rp = nearest_road(pos.x, pos.y)
        dx, dy = rp[0] - pos.x, rp[1] - pos.y
        yaw = math.atan2(dx, -dy)
        if not fits(pos, yaw, w, d):
            continue
        name = f"Style_Shop_{shops:03d}" if shop else f"Style_Tower_{towers:03d}"
        obj = build_tower(name, w, d, h, RNG.choice(body_mats), mats, col, shop=shop)
        obj.location = (pos.x, pos.y, 0.0)
        obj.rotation_euler = (0.0, 0.0, yaw)
        placed.append((pos, math.hypot(w, d) * 0.5))
        if shop:
            shops += 1
        else:
            towers += 1

    # pink glowing trees in leftover gaps
    trunk = set_mat("Style_Trunk", (0.12, 0.08, 0.1))
    leaf = set_mat("Style_Leaf", (0.95, 0.3, 0.65), emission=(1.0, 0.25, 0.6), strength=0.6)
    trees = 0
    for _ in range(4000):
        if trees >= TREE_COUNT:
            break
        pos = Vector((RNG.uniform(-GROUND_HALF_X, GROUND_HALF_X), RNG.uniform(-GROUND_HALF_Y, GROUND_HALF_Y), 0))
        dist = road_dist(pos.x, pos.y)
        if dist < ROAD_HALF + WALK + 0.8 or dist > ROAD_HALF + WALK + 3.5:
            continue
        if any((q - pos).length < qr + 2.5 for q, qr in placed):
            continue
        bm = bmesh.new()
        add_box(bm, (0, 0, 1.0), (0.4, 0.4, 2.0), 0)
        add_box(bm, (0, 0, 2.8), (2.2, 2.2, 2.0), 1)
        mesh = bpy.data.meshes.new(f"Style_Tree_{trees:02d}")
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(mesh.name, mesh)
        col.objects.link(obj)
        obj.data.materials.append(trunk)
        obj.data.materials.append(leaf)
        obj.location = pos
        obj.rotation_euler = (0, 0, RNG.uniform(0, math.pi))
        placed.append((pos, 1.6))
        trees += 1

    # small cars on ground roads
    car_mats = [set_mat(f"Style_Car_{i}", c, roughness=0.5) for i, c in enumerate(
        [(0.9, 0.3, 0.6), (0.2, 0.7, 0.9), (0.85, 0.85, 0.9), (0.95, 0.55, 0.1)])]
    lamp = set_mat("Style_CarLight", (1.0, 0.9, 0.7), emission=(1.0, 0.85, 0.6), strength=4.0)
    cars = 0
    ground_paths = [p for p in roads.values() if max(q.z for q in p) < 3.0]
    for _ in range(400):
        if cars >= CAR_COUNT or not ground_paths:
            break
        path = RNG.choice(ground_paths)
        i = RNG.randrange(1, len(path) - 1)
        p = path[i]
        t = path[i + 1] - path[i - 1]
        t = Vector((t.x, t.y, 0)).normalized()
        n = Vector((-t.y, t.x, 0))
        lane = RNG.choice([-1, 1])
        pos = Vector((p.x, p.y, p.z)) + n * lane * 2.2
        bm = bmesh.new()
        add_box(bm, (0, 0, 0.55), (4.2, 1.9, 0.8), 0)
        add_box(bm, (-0.2, 0, 1.25), (2.2, 1.7, 0.7), 0)
        add_box(bm, (2.12, 0, 0.6), (0.06, 1.5, 0.25), 1)
        mesh = bpy.data.meshes.new(f"Style_Car_{cars:02d}")
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(mesh.name, mesh)
        col.objects.link(obj)
        obj.data.materials.append(RNG.choice(car_mats))
        obj.data.materials.append(lamp)
        obj.location = pos
        yaw = math.atan2(t.y, t.x) + (math.pi if lane < 0 else 0.0)
        obj.rotation_euler = (0, 0, yaw)
        cars += 1

    # night lighting
    scene = bpy.context.scene
    world = scene.world or bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    wout = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (0.03, 0.04, 0.1, 1.0)
    bg.inputs["Strength"].default_value = 1.0
    nt.links.new(bg.outputs["Background"], wout.inputs["Surface"])
    sun = bpy.data.objects.get("KeySun")
    if sun and sun.data:
        sun.data.energy = 2.2
        sun.data.color = (0.62, 0.7, 1.0)
        sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))

    cam = bpy.data.objects.get("SketchCam")
    cam.data.clip_end = 8000
    cam.data.lens = 30
    try:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    try:
        scene.view_settings.view_transform = "Standard"
    except TypeError:
        pass

    shots = {
        "style_city_aerial.png": ((0, -330, 210), (0, -20, 0)),
        "style_city_street.png": ((-60, -150, 35), (20, -40, 10)),
        "style_city_top.png": ((0, 0, 560), None),
    }
    for fname, (loc, target) in shots.items():
        cam.location = loc
        if target is None:
            cam.rotation_euler = (0, 0, 0)
        else:
            cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT, fname)
        bpy.ops.render.render(write_still=True)

    cam.location = shots["style_city_aerial.png"][0]
    cam.rotation_euler = (Vector((0, -20, 0)) - Vector(cam.location)).to_track_quat("-Z", "Y").to_euler()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    return {"towers": towers, "shops": shops, "trees": trees, "cars": cars, "roads": len(roads)}


RESULT = main()
print("STYLE_CITY", RESULT)
