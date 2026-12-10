"""Build a neon voxel street-combat block in Blender (facades only, no interiors)."""
import bpy
import bmesh
import math
from mathutils import Vector, Euler

SCENE_NAME = "NeonStreetBlock"
UNIT = 1.0  # metres


def _purge():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.lights, bpy.data.cameras):
        for item in list(block):
            block.remove(item)


def _mat(name, color, emission=None, emission_strength=0.0, roughness=0.55, metallic=0.05):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*color[:3], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    if "Metallic" in bsdf.inputs:
        bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None:
        # Blender 4+/5 Principled uses Emission Color + Strength
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission[:3], 1.0)
            bsdf.inputs["Emission Strength"].default_value = emission_strength
        elif "Emission" in bsdf.inputs:
            bsdf.inputs["Emission"].default_value = (*emission[:3], 1.0)
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emission_strength
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    mat.diffuse_color = (*color[:3], 1.0)
    return mat


def _box(name, size, location, rotation=(0, 0, 0), mat=None, collection=None):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bm.to_mesh(mesh)
    bm.free()
    obj.scale = Vector(size)
    obj.location = Vector(location)
    obj.rotation_euler = Euler(rotation)
    if mat is not None:
        obj.data.materials.append(mat)
    if collection is None:
        bpy.context.collection.objects.link(obj)
    else:
        collection.objects.link(obj)
    return obj


def _cyl(name, radius, depth, location, rotation=(0, 0, 0), mat=None, collection=None, verts=12):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts, radius1=radius, radius2=radius, depth=depth)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(location)
    obj.rotation_euler = Euler(rotation)
    if mat is not None:
        obj.data.materials.append(mat)
    if collection is None:
        bpy.context.collection.objects.link(obj)
    else:
        collection.objects.link(obj)
    return obj


def _ensure_collection(name):
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col


def _parent_empty(name, location, collection):
    empty = bpy.data.objects.new(name, None)
    empty.empty_display_size = 0.4
    empty.location = Vector(location)
    collection.objects.link(empty)
    return empty


def make_materials():
    return {
        "asphalt": _mat("Neon_Asphalt", (0.07, 0.08, 0.10), roughness=0.9),
        "sidewalk": _mat("Neon_Sidewalk", (0.18, 0.19, 0.22), roughness=0.85),
        "curb": _mat("Neon_Curb", (0.35, 0.36, 0.38), roughness=0.7),
        "lane": _mat("Neon_Lane", (0.85, 0.85, 0.75), emission=(0.9, 0.85, 0.5), emission_strength=0.15, roughness=0.4),
        "building_a": _mat("Neon_BuildA", (0.12, 0.14, 0.18), roughness=0.65, metallic=0.15),
        "building_b": _mat("Neon_BuildB", (0.16, 0.12, 0.18), roughness=0.6, metallic=0.1),
        "building_c": _mat("Neon_BuildC", (0.10, 0.13, 0.12), roughness=0.7),
        "window": _mat("Neon_Window", (0.05, 0.08, 0.12), emission=(0.35, 0.85, 1.0), emission_strength=2.2, roughness=0.2),
        "window_pink": _mat("Neon_WindowPink", (0.08, 0.05, 0.08), emission=(1.0, 0.25, 0.7), emission_strength=1.8, roughness=0.25),
        "window_amber": _mat("Neon_WindowAmber", (0.08, 0.06, 0.03), emission=(1.0, 0.65, 0.2), emission_strength=1.6, roughness=0.25),
        "sign_cyan": _mat("Neon_SignCyan", (0.05, 0.2, 0.25), emission=(0.2, 1.0, 0.95), emission_strength=6.0),
        "sign_pink": _mat("Neon_SignPink", (0.2, 0.05, 0.15), emission=(1.0, 0.2, 0.75), emission_strength=6.0),
        "sign_amber": _mat("Neon_SignAmber", (0.2, 0.12, 0.03), emission=(1.0, 0.7, 0.15), emission_strength=5.0),
        "metal": _mat("Neon_Metal", (0.25, 0.27, 0.30), roughness=0.35, metallic=0.85),
        "rust": _mat("Neon_Rust", (0.28, 0.12, 0.06), roughness=0.8, metallic=0.3),
        "car_body": _mat("Neon_CarBody", (0.08, 0.35, 0.42), roughness=0.4, metallic=0.55),
        "car_body2": _mat("Neon_CarBody2", (0.35, 0.08, 0.18), roughness=0.45, metallic=0.5),
        "car_body3": _mat("Neon_CarBody3", (0.18, 0.18, 0.18), roughness=0.55, metallic=0.4),
        "glass_dark": _mat("Neon_GlassDark", (0.02, 0.03, 0.04), roughness=0.15, metallic=0.0),
        "tire": _mat("Neon_Tire", (0.03, 0.03, 0.03), roughness=0.95),
        "concrete": _mat("Neon_Concrete", (0.32, 0.32, 0.30), roughness=0.9),
        "cone": _mat("Neon_Cone", (0.85, 0.35, 0.05), emission=(1.0, 0.4, 0.05), emission_strength=0.4, roughness=0.5),
        "bin": _mat("Neon_Bin", (0.12, 0.35, 0.18), roughness=0.55, metallic=0.2),
        "barrier": _mat("Neon_Barrier", (0.75, 0.12, 0.08), roughness=0.55),
        "hydrant": _mat("Neon_Hydrant", (0.7, 0.1, 0.08), roughness=0.45, metallic=0.25),
        "lamp": _mat("Neon_Lamp", (0.2, 0.22, 0.24), roughness=0.4, metallic=0.7),
        "lamp_glow": _mat("Neon_LampGlow", (0.9, 0.85, 0.6), emission=(1.0, 0.92, 0.65), emission_strength=12.0),
        "crate": _mat("Neon_Crate", (0.35, 0.22, 0.1), roughness=0.75),
        "rubble": _mat("Neon_Rubble", (0.25, 0.24, 0.22), roughness=0.95),
    }


def build_ground(mats, col):
    # road slab
    _box("Road", (24, 8, 0.2), (0, 0, -0.1), mat=mats["asphalt"], collection=col)
    # sidewalks
    _box("Sidewalk_N", (24, 3.2, 0.25), (0, 5.6, -0.05), mat=mats["sidewalk"], collection=col)
    _box("Sidewalk_S", (24, 3.2, 0.25), (0, -5.6, -0.05), mat=mats["sidewalk"], collection=col)
    # curbs
    _box("Curb_N", (24, 0.25, 0.35), (0, 4.05, 0.05), mat=mats["curb"], collection=col)
    _box("Curb_S", (24, 0.25, 0.35), (0, -4.05, 0.05), mat=mats["curb"], collection=col)
    # lane dashes
    for i, x in enumerate(range(-10, 11, 3)):
        _box(f"LaneDash_{i}", (1.4, 0.18, 0.03), (x, 0, 0.02), mat=mats["lane"], collection=col)
    # crosswalk at west end
    for i, y in enumerate([-2.4, -1.2, 0, 1.2, 2.4]):
        _box(f"Crosswalk_{i}", (0.4, 0.9, 0.03), (-10.5, y, 0.02), mat=mats["lane"], collection=col)


def add_windows(parent, facade_center, facing, width, height, floors, cols, mats, window_mat, collection, tag):
    """Place emissive window panes on a facade. facing: +Y or -Y as (0,1,0)/(0,-1,0)."""
    fx, fy, fz = facade_center
    nx, ny = facing
    # offset slightly out of wall
    ox, oy = nx * 0.06, ny * 0.06
    margin_x = 0.55
    margin_z = 0.7
    usable_w = width - 2 * margin_x
    usable_h = height - 2 * margin_z - 0.8
    if usable_w <= 0.4 or usable_h <= 0.4:
        return
    cell_w = usable_w / cols
    cell_h = usable_h / floors
    win_w = cell_w * 0.55
    win_h = cell_h * 0.55
    start_x = -usable_w / 2 + cell_w / 2
    start_z = 1.1 + cell_h / 2
    for r in range(floors):
        for c in range(cols):
            # skip some for broken/dark look
            if (r + c + hash(tag)) % 7 == 0:
                continue
            lx = start_x + c * cell_w
            lz = start_z + r * cell_h
            # local along facade: X along street, Y out
            wx = fx + lx if abs(ny) > 0.5 else fx
            wy = fy
            if abs(ny) > 0.5:
                wx = fx + lx
                wy = fy + oy
            else:
                wx = fx + ox
                wy = fy + lx
            win = _box(
                f"{tag}_Win_{r}_{c}",
                (win_w if abs(ny) > 0.5 else 0.08, 0.08 if abs(ny) > 0.5 else win_w, win_h),
                (wx, wy, lz),
                mat=window_mat,
                collection=collection,
            )
            win.parent = parent


def build_building(name, location, size, mats, body_mat, window_mat, collection, sign_mat=None, floors=4, cols=5):
    """Solid facade block; not enterable."""
    root = _parent_empty(name, location, collection)
    sx, sy, sz = size
    body = _box(f"{name}_Body", (sx, sy, sz), (0, 0, sz / 2), mat=body_mat, collection=collection)
    body.parent = root
    # roof ledge
    ledge = _box(f"{name}_Ledge", (sx + 0.3, sy + 0.3, 0.25), (0, 0, sz + 0.1), mat=mats["concrete"], collection=collection)
    ledge.parent = root
    # rooftop AC / antenna
    ac = _box(f"{name}_AC", (1.2, 0.9, 0.7), (sx * 0.2, -sy * 0.15, sz + 0.55), mat=mats["metal"], collection=collection)
    ac.parent = root
    ant = _cyl(f"{name}_Antenna", 0.05, 2.2, (-sx * 0.25, sy * 0.2, sz + 1.3), mat=mats["metal"], collection=collection, verts=8)
    ant.parent = root
    # front facade windows (assume front is -Y toward street if building is on +Y side)
    # determine street-facing side from location.y
    if location[1] > 0:
        facing = (0, -1)
        facade = (location[0], location[1] - sy / 2, 0)
    else:
        facing = (0, 1)
        facade = (location[0], location[1] + sy / 2, 0)
    # windows parented to root but world coords — rebuild relative
    fx = 0
    fy = -sy / 2 - 0.05 if location[1] > 0 else sy / 2 + 0.05
    margin_x = 0.55
    usable_w = sx - 2 * margin_x
    cell_w = usable_w / cols
    cell_h = (sz - 1.6) / floors
    win_w = cell_w * 0.55
    win_h = max(0.45, cell_h * 0.5)
    for r in range(floors):
        for c in range(cols):
            if (r * 3 + c + len(name)) % 6 == 0:
                continue
            lx = -usable_w / 2 + cell_w / 2 + c * cell_w
            lz = 1.2 + cell_h / 2 + r * cell_h
            wmat = window_mat if (r + c) % 5 else mats["window_amber"]
            win = _box(
                f"{name}_Win_{r}_{c}",
                (win_w, 0.1, win_h),
                (lx, fy, lz),
                mat=wmat,
                collection=collection,
            )
            win.parent = root
    # neon sign board
    if sign_mat is not None:
        sign = _box(
            f"{name}_Sign",
            (min(3.5, sx * 0.55), 0.15, 0.9),
            (0, fy - 0.12 * (1 if location[1] > 0 else -1), 3.2),
            mat=sign_mat,
            collection=collection,
        )
        sign.parent = root
    # ground floor shutter / sealed door (non-enterable)
    door = _box(
        f"{name}_DoorSeal",
        (1.4, 0.12, 2.2),
        (0, fy - 0.02 * (1 if location[1] > 0 else -1), 1.15),
        mat=mats["metal"],
        collection=collection,
    )
    door.parent = root
    return root


def build_street_lamp(name, location, mats, collection, yaw=0.0):
    root = _parent_empty(name, location, collection)
    pole = _cyl(f"{name}_Pole", 0.08, 4.2, (0, 0, 2.1), mat=mats["lamp"], collection=collection, verts=10)
    pole.parent = root
    arm = _box(f"{name}_Arm", (1.2, 0.12, 0.12), (0.5, 0, 4.1), mat=mats["lamp"], collection=collection)
    arm.parent = root
    head = _box(f"{name}_Head", (0.55, 0.35, 0.18), (1.05, 0, 4.0), mat=mats["metal"], collection=collection)
    head.parent = root
    glow = _box(f"{name}_Glow", (0.45, 0.28, 0.06), (1.05, 0, 3.9), mat=mats["lamp_glow"], collection=collection)
    glow.parent = root
    # real light
    light_data = bpy.data.lights.new(f"{name}_LightData", type="POINT")
    light_data.energy = 80
    light_data.color = (1.0, 0.92, 0.75)
    light_obj = bpy.data.objects.new(f"{name}_Light", light_data)
    light_obj.location = (1.05, 0, 3.85)
    collection.objects.link(light_obj)
    light_obj.parent = root
    root.rotation_euler = Euler((0, 0, yaw))
    return root


def build_damaged_car(name, location, mats, collection, body_mat, yaw=0.0, crushed=False):
    root = _parent_empty(name, location, collection)
    h = 0.85 if not crushed else 0.55
    body = _box(f"{name}_Body", (4.2, 1.8, h), (0, 0, 0.55 if not crushed else 0.4), mat=body_mat, collection=collection)
    body.parent = root
    cabin = _box(
        f"{name}_Cabin",
        (2.0, 1.7, 0.7 if not crushed else 0.35),
        (-0.2, 0, 1.15 if not crushed else 0.75),
        mat=mats["glass_dark"],
        collection=collection,
    )
    cabin.parent = root
    # hood crumple / missing door panel
    if crushed:
        dent = _box(f"{name}_Dent", (1.2, 1.6, 0.35), (1.3, 0.15, 0.55), rotation=(0.2, 0.15, 0.1), mat=mats["rust"], collection=collection)
        dent.parent = root
    else:
        panel = _box(f"{name}_DoorPanel", (1.1, 0.08, 0.7), (0.2, -1.05, 0.7), rotation=(0.4, 0, 0.3), mat=mats["rust"], collection=collection)
        panel.parent = root
    for i, (wx, wz) in enumerate([(-1.3, 0.32), (1.1, 0.32), (-1.3, 0.32), (1.1, 0.32)]):
        side = -0.95 if i < 2 else 0.95
        wheel = _cyl(f"{name}_Wheel_{i}", 0.32, 0.28, (wx, side, wz), rotation=(math.pi / 2, 0, 0), mat=mats["tire"], collection=collection, verts=12)
        wheel.parent = root
        if crushed and i == 1:
            wheel.location.z = 0.12
            wheel.rotation_euler = Euler((math.pi / 2, 0.5, 0.4))
    # broken bumper
    bump = _box(f"{name}_Bumper", (0.35, 1.6, 0.25), (2.2, 0.2, 0.35), rotation=(0, 0.3, 0.2), mat=mats["metal"], collection=collection)
    bump.parent = root
    root.rotation_euler = Euler((0, 0, yaw))
    return root


def build_props(mats, col):
    # traffic cones
    for i, (x, y) in enumerate([(-8.5, 2.8), (-7.8, 3.2), (-6.9, 2.6), (6.5, -2.9), (7.4, -3.1)]):
        cone = _cyl(f"Cone_{i}", 0.18, 0.7, (x, y, 0.35), mat=mats["cone"], collection=col, verts=8)
        _box(f"ConeBase_{i}", (0.35, 0.35, 0.06), (x, y, 0.03), mat=mats["concrete"], collection=col)

    # trash bins
    for i, (x, y) in enumerate([(-4.5, 4.7), (3.2, 4.6), (-2.0, -4.7), (8.0, -4.8)]):
        _cyl(f"Bin_{i}", 0.28, 0.9, (x, y, 0.5), mat=mats["bin"], collection=col, verts=10)
        _box(f"BinLid_{i}", (0.55, 0.55, 0.06), (x, y, 0.98), mat=mats["metal"], collection=col)

    # jersey barriers
    for i, x in enumerate([-9.0, -7.5, -6.0]):
        _box(f"Barrier_{i}", (1.2, 0.45, 0.85), (x, 2.2, 0.45), mat=mats["barrier"], collection=col)
        _box(f"BarrierStripe_{i}", (1.15, 0.08, 0.2), (x, 2.0, 0.55), mat=mats["lane"], collection=col)

    # hydrants
    for i, (x, y) in enumerate([(5.5, 4.5), (-11.0, -4.5)]):
        _cyl(f"Hydrant_{i}", 0.18, 0.55, (x, y, 0.35), mat=mats["hydrant"], collection=col, verts=8)
        _box(f"HydrantCap_{i}", (0.35, 0.12, 0.12), (x, y, 0.55), mat=mats["metal"], collection=col)

    # crates / rubble piles
    for i, (x, y, yaw) in enumerate([(9.5, 4.4, 0.3), (10.3, 4.0, -0.4), (-10.8, 4.5, 0.2)]):
        c = _box(f"Crate_{i}", (0.7, 0.7, 0.7), (x, y, 0.4), rotation=(0, 0, yaw), mat=mats["crate"], collection=col)

    for i, (x, y) in enumerate([(7.8, 3.5), (-5.5, -3.6)]):
        _box(f"RubbleA_{i}", (1.4, 0.9, 0.35), (x, y, 0.2), rotation=(0.1, 0.05, 0.4), mat=mats["rubble"], collection=col)
        _box(f"RubbleB_{i}", (0.6, 0.5, 0.4), (x + 0.5, y - 0.2, 0.35), rotation=(0.3, 0.2, -0.2), mat=mats["concrete"], collection=col)

    # billboard pole mid-block
    _cyl("BillboardPole", 0.12, 5.5, (0.5, 6.8, 2.8), mat=mats["metal"], collection=col, verts=8)
    _box("BillboardPanel", (4.5, 0.2, 2.4), (0.5, 6.8, 5.2), mat=mats["sign_pink"], collection=col)
    _box("BillboardFrame", (4.7, 0.12, 2.6), (0.5, 6.95, 5.2), mat=mats["metal"], collection=col)

    # phone booth / kiosk sealed
    _box("Kiosk", (1.1, 1.1, 2.4), (-1.8, -4.6, 1.25), mat=mats["building_c"], collection=col)
    _box("KioskNeon", (0.9, 0.08, 0.25), (-1.8, -5.2, 2.2), mat=mats["sign_cyan"], collection=col)

    # dumpster
    _box("Dumpster", (2.2, 1.2, 1.2), (11.0, -4.5, 0.65), mat=mats["metal"], collection=col)
    _box("DumpsterLid", (2.25, 1.25, 0.08), (11.0, -4.5, 1.3), rotation=(0.15, 0, 0), mat=mats["rust"], collection=col)


def setup_world_and_camera():
    world = bpy.context.scene.world
    if world is None:
        world = bpy.data.worlds.new("NeonWorld")
        bpy.context.scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (0.02, 0.025, 0.06, 1.0)
    bg.inputs["Strength"].default_value = 0.35
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

    # key neon area lights
    for name, loc, color, energy in [
        ("FillCyan", (-6, 2, 6), (0.3, 0.9, 1.0), 250),
        ("FillPink", (6, -2, 5.5), (1.0, 0.25, 0.7), 200),
        ("FillAmber", (0, -6, 4), (1.0, 0.7, 0.25), 120),
    ]:
        data = bpy.data.lights.new(name + "Data", type="AREA")
        data.energy = energy
        data.color = color
        data.size = 4.0
        obj = bpy.data.objects.new(name, data)
        obj.location = loc
        obj.rotation_euler = Euler((math.radians(60), 0, 0))
        bpy.context.collection.objects.link(obj)

    cam_data = bpy.data.cameras.new("StreetCam")
    cam_data.lens = 28
    cam = bpy.data.objects.new("StreetCam", cam_data)
    cam.location = (-14.5, -11.0, 7.5)
    cam.rotation_euler = Euler((math.radians(62), 0, math.radians(-48)))
    bpy.context.collection.objects.link(cam)
    bpy.context.scene.camera = cam

    # render settings
    scene = bpy.context.scene
    # Prefer EEVEE if available; fall back gracefully
    for engine in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE", "CYCLES"):
        try:
            scene.render.engine = engine
            break
        except TypeError:
            continue
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.render.filepath = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\neon-street-block\street_preview"
    scene.render.image_settings.file_format = "PNG"


def build_scene():
    _purge()
    mats = make_materials()
    ground = _ensure_collection("01_Ground")
    builds = _ensure_collection("02_Buildings")
    props = _ensure_collection("03_Props")
    cars = _ensure_collection("04_Cars")
    lights = _ensure_collection("05_StreetLights")

    build_ground(mats, ground)

    # North row buildings (facades face street)
    build_building("Bld_N1", (-8.5, 8.2, 0), (6.5, 4.5, 9.5), mats, mats["building_a"], mats["window"], builds, mats["sign_cyan"], floors=5, cols=4)
    build_building("Bld_N2", (-1.5, 8.0, 0), (5.5, 4.0, 7.0), mats, mats["building_b"], mats["window_pink"], builds, mats["sign_pink"], floors=4, cols=4)
    build_building("Bld_N3", (5.5, 8.3, 0), (7.0, 4.8, 11.0), mats, mats["building_c"], mats["window"], builds, mats["sign_amber"], floors=6, cols=5)
    build_building("Bld_N4", (12.0, 8.1, 0), (5.0, 4.2, 6.5), mats, mats["building_a"], mats["window_amber"], builds, mats["sign_cyan"], floors=3, cols=3)

    # South row
    build_building("Bld_S1", (-9.0, -8.2, 0), (6.0, 4.2, 8.0), mats, mats["building_b"], mats["window"], builds, mats["sign_pink"], floors=4, cols=4)
    build_building("Bld_S2", (-2.5, -8.0, 0), (5.5, 4.0, 10.0), mats, mats["building_a"], mats["window_pink"], builds, mats["sign_cyan"], floors=5, cols=4)
    build_building("Bld_S3", (4.5, -8.3, 0), (6.5, 4.5, 7.5), mats, mats["building_c"], mats["window"], builds, mats["sign_amber"], floors=4, cols=4)
    build_building("Bld_S4", (11.5, -8.1, 0), (5.5, 4.0, 9.0), mats, mats["building_b"], mats["window_amber"], builds, mats["sign_pink"], floors=5, cols=3)

    # street lights along both curbs
    for i, x in enumerate([-10, -5, 0, 5, 10]):
        build_street_lamp(f"Lamp_N_{i}", (x, 3.7, 0), mats, lights, yaw=math.pi)
        build_street_lamp(f"Lamp_S_{i}", (x + 1.5, -3.7, 0), mats, lights, yaw=0.0)

    # damaged cars
    build_damaged_car("Car_Wreck_1", (-3.5, 1.2, 0), mats, cars, mats["car_body"], yaw=0.15, crushed=True)
    build_damaged_car("Car_Wreck_2", (4.0, -1.4, 0), mats, cars, mats["car_body2"], yaw=math.pi + 0.25, crushed=False)
    build_damaged_car("Car_Wreck_3", (9.5, 1.6, 0), mats, cars, mats["car_body3"], yaw=-0.6, crushed=True)

    build_props(mats, props)
    setup_world_and_camera()

    # frame view for user
    for obj in bpy.context.scene.objects:
        obj.select_set(False)
    bpy.context.view_layer.update()

    counts = {
        "objects": len(bpy.context.scene.objects),
        "buildings": 8,
        "cars": 3,
        "street_lamps": 10,
    }
    print("NEON_STREET_READY", counts)


if __name__ == "__main__":
    build_scene()
