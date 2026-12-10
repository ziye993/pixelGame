import bpy, math, os, random
from mathutils import Vector, Euler

OUT = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\neon-street-block"
BLEND = os.path.join(OUT, "sketch_roads.blend")
PREVIEW = os.path.join(OUT, "sketch_city_placed.png")
PREVIEW_TOP = os.path.join(OUT, "sketch_city_top.png")
RNG = random.Random(42)

GROUND_ROADS = [
    "Road_H_Main_Asphalt",
    "Road_H_MidBridge_Asphalt",
    "Road_H_UpperLink_Asphalt",
    "Road_L_Curve_Asphalt",
    "Road_V_FarRight_Asphalt",
    "Road_V_MidLower_Link_Asphalt",
    "Road_V_Right_Asphalt",
]
TEMPLATES = ["Kit_Bld_A", "Kit_Bld_B", "Kit_Bld_C", "Kit_Bld_D"]
TARGET = 100
ROAD_HALF = 5.0
WALK = 2.2
SETBACK = 4.0
SPACING = 13.5

def ensure_col(name):
    c = bpy.data.collections.get(name)
    if not c:
        c = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(c)
    return c

def clear_city(col):
    for o in list(bpy.data.objects):
        if o.name.startswith("City_"):
            bpy.data.objects.remove(o, do_unlink=True)

def extract_centerline(obj):
    faces = []
    for f in obj.data.polygons:
        c = obj.matrix_world @ f.center
        n = obj.matrix_world.to_3x3() @ f.normal
        if abs(n.z) > 0.55:
            faces.append(Vector((c.x, c.y, 0.0)))
    if len(faces) < 3:
        faces = [Vector(((obj.matrix_world @ f.center).x, (obj.matrix_world @ f.center).y, 0.0)) for f in obj.data.polygons]
    xs = [p.x for p in faces]
    ys = [p.y for p in faces]
    if (max(ys) - min(ys)) >= (max(xs) - min(xs)):
        start = min(faces, key=lambda p: p.y)
    else:
        start = min(faces, key=lambda p: p.x)
    rem = list(faces)
    path = [start]
    rem.remove(start)
    while rem:
        last = path[-1]
        nxt = min(rem, key=lambda p: (p - last).length_squared)
        if (nxt - last).length > 25:
            break
        path.append(nxt)
        rem.remove(nxt)
    out = [path[0]]
    for i in range(1, len(path)):
        a, b = path[i - 1], path[i]
        n = max(1, int(math.ceil((b - a).length / 2.0)))
        for k in range(1, n + 1):
            out.append(a.lerp(b, k / n))
    return out

def frame_at(path, i):
    p = path[i]
    if i == 0:
        t = path[1] - p
    elif i == len(path) - 1:
        t = p - path[i - 1]
    else:
        t = path[i + 1] - path[i - 1]
    t.z = 0
    if t.length < 1e-8:
        t = Vector((1, 0, 0))
    t.normalize()
    n = Vector((-t.y, t.x, 0))
    return t, n

def template_footprint(root):
    xs, ys, zs = [], [], []
    for o in [root] + list(root.children_recursive):
        if o.type != "MESH":
            continue
        inv = root.matrix_world.inverted()
        for c in o.bound_box:
            loc = inv @ (o.matrix_world @ Vector(c))
            xs.append(loc.x); ys.append(loc.y); zs.append(loc.z)
    if not xs:
        return 8.0, 8.0, 10.0
    return max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)

def deep_duplicate(root, name, col):
    mapping = {}
    order = [root] + list(root.children_recursive)
    new_root = None
    for src in order:
        if src.data is None:
            dst = bpy.data.objects.new(name if src is root else f"{name}_{src.name}", None)
            dst.empty_display_size = getattr(src, "empty_display_size", 0.5)
        else:
            dst = bpy.data.objects.new(name if src is root else f"{name}_{src.name}", src.data.copy())
        dst.location = src.location.copy()
        dst.rotation_euler = src.rotation_euler.copy()
        dst.scale = src.scale.copy()
        col.objects.link(dst)
        mapping[src] = dst
        if src is root:
            new_root = dst
    for src, dst in mapping.items():
        if src.parent and src.parent in mapping:
            dst.parent = mapping[src.parent]
            dst.matrix_parent_inverse = src.matrix_parent_inverse.copy()
    return new_root

def overlaps(pos, placed, min_dist):
    for p, d in placed:
        if (pos - p).length < min_dist:
            return True
    return False

def near_elevated_deck(pos, elev_pts, radius=10.0):
    r2 = radius * radius
    for x, y, z in elev_pts:
        if z > 3.0 and (pos.x - x) ** 2 + (pos.y - y) ** 2 < r2:
            return True
    return False

city_col = ensure_col("07_CityBuildings")
clear_city(city_col)

tmpl_info = {}
for tname in TEMPLATES:
    root = bpy.data.objects.get(tname)
    if not root:
        continue
    w, d, h = template_footprint(root)
    tmpl_info[tname] = {"root": root, "w": w, "d": d, "h": h, "span": max(w, d)}
    print("TMPL", tname, round(w, 2), round(d, 2), round(h, 2))

# precompute elevated deck samples
elev_pts = []
for elev_name in ("Road_V_Mid_Asphalt", "Road_L_UpperDiag_Asphalt"):
    e = bpy.data.objects.get(elev_name)
    if not e:
        continue
    verts = e.data.vertices
    for i in range(0, len(verts), 8):
        w = e.matrix_world @ verts[i].co
        elev_pts.append((w.x, w.y, w.z))

slots = []
for rname in GROUND_ROADS:
    obj = bpy.data.objects.get(rname)
    if not obj:
        continue
    path = extract_centerline(obj)
    if len(path) < 3:
        continue
    acc = 0.0
    next_s = RNG.uniform(5.0, 10.0)
    for i in range(len(path) - 1):
        a, b = path[i], path[i + 1]
        seg = (b - a).length
        while acc + seg >= next_s:
            tfrac = (next_s - acc) / seg if seg > 1e-8 else 0.0
            p = a.lerp(b, tfrac)
            t, n = frame_at(path, i)
            for side in (-1, 1):
                depth = 6.0
                offset = ROAD_HALF + WALK + SETBACK + depth
                pos = p + n * (side * offset)
                face = math.atan2((-n * side).y, (-n * side).x)
                slots.append({"pos": Vector((pos.x, pos.y, 0.0)), "face": face, "road": rname})
            next_s += SPACING * RNG.uniform(0.85, 1.15)
        acc += seg

RNG.shuffle(slots)
print("SLOTS", len(slots))

placed = []
count = 0
for slot in slots:
    if count >= TARGET:
        break
    tname = TEMPLATES[count % len(TEMPLATES)]
    info = tmpl_info.get(tname)
    if not info:
        continue
    pos = slot["pos"] + Vector((RNG.uniform(-1.0, 1.0), RNG.uniform(-1.0, 1.0), 0.0))
    min_dist = max(11.5, info["span"] * 0.9)
    if overlaps(pos, placed, min_dist):
        continue
    if near_elevated_deck(pos, elev_pts, 9.0):
        continue
    name = f"City_Bld_{count:03d}"
    new_root = deep_duplicate(info["root"], name, city_col)
    sxy = RNG.uniform(0.95, 1.2)
    sz = RNG.uniform(0.9, 1.3)
    new_root.scale = Vector((sxy, sxy, sz))
    new_root.rotation_euler = Euler((0.0, 0.0, slot["face"] + math.pi))
    new_root.location = Vector((pos.x, pos.y, 0.0))
    placed.append((pos, min_dist))
    count += 1

# cars on ground roads
car_roots = [o for o in bpy.data.objects if o.type == "EMPTY" and o.name.startswith("Kit_Car_")]
prop_count = 0
for rname in GROUND_ROADS:
    if prop_count >= 16 or not car_roots:
        break
    obj = bpy.data.objects.get(rname)
    if not obj:
        continue
    path = extract_centerline(obj)
    s = 25.0
    acc = 0.0
    for i in range(len(path) - 1):
        if prop_count >= 16:
            break
        seg = (path[i + 1] - path[i]).length
        while acc + seg >= s and prop_count < 16:
            tfrac = (s - acc) / seg if seg > 1e-8 else 0.0
            p = path[i].lerp(path[i + 1], tfrac)
            t, n = frame_at(path, i)
            lane = n * RNG.choice([-1.8, 1.8])
            src = car_roots[prop_count % len(car_roots)]
            new = deep_duplicate(src, f"City_Car_{prop_count:03d}", city_col)
            new.location = Vector((p.x + lane.x, p.y + lane.y, 0.05))
            new.rotation_euler = Euler((0.0, 0.0, math.atan2(t.y, t.x)))
            prop_count += 1
            s += RNG.uniform(38.0, 58.0)
        acc += seg

cam = bpy.data.objects.get("SketchCam")
if cam is None:
    cd = bpy.data.cameras.new("SketchCam")
    cam = bpy.data.objects.new("SketchCam", cd)
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
cam.data.clip_end = 8000
scene = bpy.context.scene
try:
    scene.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 1600
scene.render.resolution_y = 1000

cam.location = (0, 0, 620)
cam.rotation_euler = (0, 0, 0)
scene.render.filepath = PREVIEW_TOP
bpy.ops.render.render(write_still=True)

cam.location = (260, -380, 160)
cam.rotation_euler = (Vector((0, 20, 10)) - cam.location).to_track_quat("-Z", "Y").to_euler()
scene.render.filepath = PREVIEW
bpy.ops.render.render(write_still=True)

street = os.path.join(OUT, "sketch_city_street.png")
cam.location = (-40, -120, 18)
cam.rotation_euler = (Vector((40, 40, 8)) - cam.location).to_track_quat("-Z", "Y").to_euler()
scene.render.filepath = street
bpy.ops.render.render(write_still=True)

bpy.ops.wm.save_as_mainfile(filepath=BLEND)
RESULT = {"buildings": count, "cars": prop_count, "slots": len(slots), "preview": PREVIEW, "top": PREVIEW_TOP, "street": street}
print("CITY_PLACED", RESULT)
