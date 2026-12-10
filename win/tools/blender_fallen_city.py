"""Fallen megacity: hundreds of buildings from street-v3 parts, PUBG-like blocks, ruined."""
import bpy
import bmesh
import math
import random
from mathutils import Vector, Euler

RNG = random.Random(42)
VOX_HINT = 1.0  # metres feel


def purge_keep_none():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.lights, bpy.data.cameras):
        for item in list(block):
            block.remove(item)


def mat(name, color, emission=None, strength=0.0, roughness=0.6, metallic=0.05):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*color[:3], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    if "Metallic" in bsdf.inputs:
        bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and strength > 0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission[:3], 1.0)
            bsdf.inputs["Emission Strength"].default_value = strength
        elif "Emission" in bsdf.inputs:
            bsdf.inputs["Emission"].default_value = (*emission[:3], 1.0)
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = strength
    else:
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = 0.0
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    m.diffuse_color = (*color[:3], 1.0)
    return m


def collection(name):
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(c)
    return c


def empty(name, loc, col):
    o = bpy.data.objects.new(name, None)
    o.empty_display_size = 0.5
    o.location = Vector(loc)
    col.objects.link(o)
    return o


def box(name, size, loc, rot=(0, 0, 0), material=None, col=None, parent=None):
    mesh = bpy.data.meshes.new(name + "_M")
    obj = bpy.data.objects.new(name, mesh)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bm.to_mesh(mesh)
    bm.free()
    obj.scale = Vector(size)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot)
    if material is not None:
        obj.data.materials.append(material)
    col.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def cyl(name, radius, depth, loc, rot=(0, 0, 0), material=None, col=None, parent=None, verts=10):
    mesh = bpy.data.meshes.new(name + "_M")
    obj = bpy.data.objects.new(name, mesh)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts, radius1=radius, radius2=radius, depth=depth)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot)
    if material is not None:
        obj.data.materials.append(material)
    col.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def make_mats():
    return {
        "asphalt": mat("FC_Asphalt", (0.09, 0.10, 0.13), roughness=0.95),
        "sidewalk": mat("FC_Sidewalk", (0.30, 0.33, 0.38), roughness=0.88),
        "curb": mat("FC_Curb", (0.45, 0.48, 0.52), roughness=0.75),
        "lane": mat("FC_Lane", (0.85, 0.78, 0.30), roughness=0.5),
        "teal": mat("FC_Teal", (0.10, 0.42, 0.48), roughness=0.6),
        "build_a": mat("FC_BuildA", (0.22, 0.28, 0.38), roughness=0.68, metallic=0.08),
        "build_b": mat("FC_BuildB", (0.34, 0.22, 0.34), roughness=0.65),
        "build_c": mat("FC_BuildC", (0.18, 0.30, 0.28), roughness=0.72),
        "build_d": mat("FC_BuildD", (0.28, 0.26, 0.24), roughness=0.7),
        "build_ruin": mat("FC_BuildRuin", (0.26, 0.24, 0.22), roughness=0.9),
        "concrete": mat("FC_Concrete", (0.40, 0.41, 0.43), roughness=0.9),
        "metal": mat("FC_Metal", (0.42, 0.45, 0.48), roughness=0.38, metallic=0.75),
        "rust": mat("FC_Rust", (0.42, 0.18, 0.08), roughness=0.85, metallic=0.2),
        "glass": mat("FC_Glass", (0.22, 0.40, 0.52), roughness=0.22),
        "glass_lit": mat("FC_GlassLit", (0.32, 0.50, 0.60), emission=(0.4, 0.7, 0.9), strength=0.2, roughness=0.28),
        "glass_dead": mat("FC_GlassDead", (0.08, 0.09, 0.10), roughness=0.35),
        "sign_cyan": mat("FC_SignCyan", (0.08, 0.50, 0.55), emission=(0.15, 0.85, 0.9), strength=0.4),
        "sign_pink": mat("FC_SignPink", (0.50, 0.12, 0.36), emission=(0.9, 0.2, 0.65), strength=0.4),
        "sign_amber": mat("FC_SignAmber", (0.50, 0.32, 0.08), emission=(0.9, 0.65, 0.15), strength=0.35),
        "canopy": mat("FC_Canopy", (0.78, 0.30, 0.58), roughness=0.6),
        "canopy_torn": mat("FC_CanopyTorn", (0.45, 0.18, 0.32), roughness=0.8),
        "car_cyan": mat("FC_CarCyan", (0.12, 0.55, 0.65), roughness=0.45, metallic=0.4),
        "car_pink": mat("FC_CarPink", (0.58, 0.14, 0.30), roughness=0.45, metallic=0.35),
        "car_grey": mat("FC_CarGrey", (0.26, 0.28, 0.30), roughness=0.55, metallic=0.3),
        "tire": mat("FC_Tire", (0.05, 0.05, 0.06), roughness=0.95),
        "glass_dark": mat("FC_GlassDark", (0.06, 0.07, 0.08), roughness=0.18),
        "cone": mat("FC_Cone", (0.92, 0.40, 0.08), roughness=0.55),
        "bin": mat("FC_Bin", (0.16, 0.45, 0.26), roughness=0.6),
        "barrier": mat("FC_Barrier", (0.85, 0.15, 0.12), roughness=0.55),
        "hydrant": mat("FC_Hydrant", (0.8, 0.14, 0.12), roughness=0.5, metallic=0.2),
        "lamp": mat("FC_Lamp", (0.26, 0.28, 0.32), roughness=0.42, metallic=0.6),
        "lamp_glow": mat("FC_LampGlow", (0.9, 0.82, 0.5), emission=(1.0, 0.9, 0.6), strength=0.7),
        "lamp_dead": mat("FC_LampDead", (0.12, 0.12, 0.13), roughness=0.7),
        "crate": mat("FC_Crate", (0.45, 0.28, 0.12), roughness=0.78),
        "rubble": mat("FC_Rubble", (0.30, 0.28, 0.26), roughness=0.95),
        "paint_c": mat("FC_PaintC", (0.18, 0.75, 0.82), roughness=0.6),
        "paint_p": mat("FC_PaintP", (0.82, 0.22, 0.62), roughness=0.6),
        "paint_y": mat("FC_PaintY", (0.9, 0.8, 0.22), roughness=0.6),
        "moon": mat("FC_Moon", (0.72, 0.76, 0.88), emission=(0.75, 0.8, 0.92), strength=0.65, roughness=0.95),
        "halo": mat("FC_Halo", (0.35, 0.45, 0.7), emission=(0.4, 0.5, 0.8), strength=0.12, roughness=1.0),
    }


# --- City plan (rules) ---
# Block grid like PUBG: arterial every N, local streets, random parcels inside blocks.
CITY_HALF = 220.0          # ~440m square playable footprint
ARTERIAL_SPACING = 88.0    # main roads
LOCAL_SPACING = 44.0       # secondary
ROAD_W = 10.0
SIDEWALK = 3.0
LOT_GAP = 1.2


def is_road(x, y):
    """World XY on arterial or local street center strips."""
    ax = abs((abs(x) + ARTERIAL_SPACING * 0.5) % ARTERIAL_SPACING - ARTERIAL_SPACING * 0.5)
    ay = abs((abs(y) + ARTERIAL_SPACING * 0.5) % ARTERIAL_SPACING - ARTERIAL_SPACING * 0.5)
    lx = abs((abs(x) + LOCAL_SPACING * 0.5) % LOCAL_SPACING - LOCAL_SPACING * 0.5)
    ly = abs((abs(y) + LOCAL_SPACING * 0.5) % LOCAL_SPACING - LOCAL_SPACING * 0.5)
    half = ROAD_W * 0.5
    return ax < half or ay < half or lx < half or ly < half


def road_kind(x, y):
    ax = abs((abs(x) + ARTERIAL_SPACING * 0.5) % ARTERIAL_SPACING - ARTERIAL_SPACING * 0.5)
    ay = abs((abs(y) + ARTERIAL_SPACING * 0.5) % ARTERIAL_SPACING - ARTERIAL_SPACING * 0.5)
    half = ROAD_W * 0.5
    if ax < half or ay < half:
        return "arterial"
    return "local"


def build_ground(m, col):
    # Big slab + road overlays on a coarse grid (not every metre)
    extent = CITY_HALF + 20
    box("Terrain", (extent * 2, extent * 2, 0.4), (0, 0, -0.25), material=m["asphalt"], col=col)

    # Paint arterial / local as raised strips for readability
    step = LOCAL_SPACING
    n = int(CITY_HALF // step) + 1
    for i in range(-n, n + 1):
        c = i * step
        # vertical roads (along Y)
        kind = "arterial" if abs(c) % ARTERIAL_SPACING < 0.1 or abs(abs(c) % ARTERIAL_SPACING - ARTERIAL_SPACING) < 0.1 else "local"
        # simpler: check arterial alignment
        arterial = (abs(c) % ARTERIAL_SPACING) < 1.0 or (ARTERIAL_SPACING - abs(c) % ARTERIAL_SPACING) < 1.0
        w = ROAD_W if arterial else ROAD_W * 0.75
        mat_road = m["asphalt"]
        box(f"RoadV_{i}", (w, extent * 2 - 4, 0.08), (c, 0, 0.02), material=mat_road, col=col)
        box(f"RoadH_{i}", (extent * 2 - 4, w, 0.08), (0, c, 0.025), material=mat_road, col=col)
        # sidewalks
        sw = SIDEWALK
        box(f"SW_V_L_{i}", (sw, extent * 2 - 8, 0.12), (c - w * 0.5 - sw * 0.5, 0, 0.04), material=m["sidewalk"], col=col)
        box(f"SW_V_R_{i}", (sw, extent * 2 - 8, 0.12), (c + w * 0.5 + sw * 0.5, 0, 0.04), material=m["sidewalk"], col=col)
        box(f"SW_H_B_{i}", (extent * 2 - 8, sw, 0.12), (0, c - w * 0.5 - sw * 0.5, 0.045), material=m["sidewalk"], col=col)
        box(f"SW_H_T_{i}", (extent * 2 - 8, sw, 0.12), (0, c + w * 0.5 + sw * 0.5, 0.045), material=m["sidewalk"], col=col)
        # lane dashes on arterials only
        if arterial:
            for k, y in enumerate(range(int(-CITY_HALF), int(CITY_HALF), 8)):
                box(f"LaneV_{i}_{k}", (0.25, 2.2, 0.04), (c, y, 0.08), material=m["lane"], col=col)
                box(f"LaneH_{i}_{k}", (2.2, 0.25, 0.04), (y, c, 0.085), material=m["lane"], col=col)


def building_body_choice(m):
    return RNG.choice([m["build_a"], m["build_b"], m["build_c"], m["build_d"]])


def sign_choice(m):
    return RNG.choice([m["sign_cyan"], m["sign_pink"], m["sign_amber"]])


def build_building(name, loc, footprint, height, m, col, ruin=0.0, detail=True):
    """
    Base part from street v3.
    ruin 0..1: collapse amount. detail False = shell only (cheaper for far lots).
    """
    root = empty(name, loc, col)
    sx, sy = footprint
    sz = height
    body = m["build_ruin"] if ruin > 0.55 else building_body_choice(m)

    # Main volume — maybe truncated if ruined
    live_h = sz * (1.0 - 0.35 * ruin)
    box(f"{name}_Body", (sx, sy, live_h), (0, 0, live_h * 0.5), material=body, col=col, parent=root)

    if ruin < 0.75:
        box(f"{name}_Ledge", (sx + 0.2, sy + 0.2, 0.18), (0, 0, live_h + 0.05), material=m["concrete"], col=col, parent=root)

    # Broken top chunk
    if ruin > 0.25:
        chunk_h = max(1.2, sz * 0.15)
        ox = RNG.uniform(-sx * 0.15, sx * 0.15)
        oy = RNG.uniform(-sy * 0.15, sy * 0.15)
        box(
            f"{name}_RuinTop",
            (sx * RNG.uniform(0.35, 0.7), sy * RNG.uniform(0.35, 0.7), chunk_h),
            (ox, oy, live_h + chunk_h * 0.35),
            rot=(RNG.uniform(-0.25, 0.25), RNG.uniform(-0.2, 0.2), RNG.uniform(-0.4, 0.4)),
            material=m["rubble"],
            col=col,
            parent=root,
        )

    # Scar / missing corner
    if ruin > 0.4:
        box(
            f"{name}_Scar",
            (sx * 0.35, sy * 0.2, live_h * 0.45),
            (sx * 0.35, -sy * 0.45, live_h * 0.35),
            rot=(0.1, 0, 0.2),
            material=m["rust"],
            col=col,
            parent=root,
        )

    if not detail:
        return root

    # Windows — sparse, offset off facade (no Z-fight). Fewer when ruined.
    face_y = -sy / 2 - 0.1
    floors = max(2, int(live_h / 3.0))
    cols = max(2, int(sx / 2.2))
    usable_w = sx - 1.0
    cell_w = usable_w / cols
    cell_h = max(1.4, (live_h - 1.6) / floors)
    for r in range(floors):
        for c in range(cols):
            if RNG.random() < 0.35 + ruin * 0.4:
                continue
            lx = -usable_w / 2 + cell_w / 2 + c * cell_w
            lz = 1.2 + cell_h / 2 + r * cell_h
            if lz > live_h - 0.4:
                continue
            if ruin > 0.5 and RNG.random() < 0.45:
                gm = m["glass_dead"]
            elif RNG.random() < 0.12:
                gm = m["glass_lit"]
            else:
                gm = m["glass"]
            box(f"{name}_W_{r}_{c}", (cell_w * 0.45, 0.07, cell_h * 0.42), (lx, face_y, lz), material=gm, col=col, parent=root)

    # Door
    box(f"{name}_Door", (1.2, 0.1, 2.0), (0, face_y, 1.05), material=m["metal"], col=col, parent=root)

    # Canopy — torn if ruined
    if ruin < 0.7:
        canopy_mat = m["canopy_torn"] if ruin > 0.3 else m["canopy"]
        box(
            f"{name}_Canopy",
            (min(sx * 0.65, 4.5), 0.85, 0.1),
            (RNG.uniform(-0.3, 0.3), face_y - 0.5, 2.7),
            rot=(0, 0, RNG.uniform(-0.15, 0.15) if ruin > 0.2 else 0),
            material=canopy_mat,
            col=col,
            parent=root,
        )

    # Neon sign — rare in fallen city, many dead
    if RNG.random() < 0.22 and ruin < 0.65:
        box(
            f"{name}_Sign",
            (min(2.8, sx * 0.4), 0.1, 0.55),
            (RNG.uniform(-sx * 0.15, sx * 0.15), face_y - 0.12, 3.4),
            rot=(0, 0, RNG.uniform(-0.2, 0.2) if ruin > 0.25 else 0),
            material=sign_choice(m),
            col=col,
            parent=root,
        )
    elif RNG.random() < 0.35:
        box(
            f"{name}_SignDead",
            (min(2.4, sx * 0.35), 0.08, 0.45),
            (0, face_y - 0.12, 3.3),
            rot=(0.05, 0, RNG.uniform(-0.35, 0.35)),
            material=m["rust"],
            col=col,
            parent=root,
        )

    if RNG.random() < 0.4:
        box(f"{name}_AC", (1.0, 0.8, 0.55), (sx * 0.2, 0, live_h + 0.4), material=m["metal"], col=col, parent=root)

    # Random yaw so not all face -Y; snap to 90° for city feel, with rare skew if ruined
    yaw_steps = RNG.choice([0, 1, 2, 3])
    yaw = yaw_steps * math.pi / 2
    if ruin > 0.5 and RNG.random() < 0.25:
        yaw += RNG.uniform(-0.12, 0.12)
    root.rotation_euler = Euler((0, 0, yaw))
    return root


def build_car(name, loc, m, col):
    root = empty(name, loc, col)
    body = RNG.choice([m["car_cyan"], m["car_pink"], m["car_grey"]])
    crushed = RNG.random() < 0.55
    h = 0.5 if crushed else 0.8
    box(f"{name}_Body", (4.0, 1.7, h), (0, 0, 0.48), material=body, col=col, parent=root)
    box(f"{name}_Cabin", (1.9, 1.6, 0.32 if crushed else 0.62), (-0.2, 0, 0.85 if crushed else 1.05), material=m["glass_dark"], col=col, parent=root)
    if crushed:
        box(f"{name}_Dent", (1.1, 1.5, 0.3), (1.2, 0.1, 0.5), rot=(0.2, 0.1, 0.1), material=m["rust"], col=col, parent=root)
    for i, (wx, side) in enumerate([(-1.2, -0.9), (1.0, -0.9), (-1.2, 0.9), (1.0, 0.9)]):
        cyl(f"{name}_W_{i}", 0.28, 0.24, (wx, side, 0.28), rot=(math.pi / 2, 0, 0), material=m["tire"], col=col, parent=root, verts=8)
    root.rotation_euler = Euler((0, 0, RNG.uniform(0, math.tau)))
    if crushed and RNG.random() < 0.3:
        root.rotation_euler = Euler((RNG.uniform(0.1, 0.4), 0, RNG.uniform(0, math.tau)))
    return root


def build_lamp(name, loc, m, col, lit=True):
    root = empty(name, loc, col)
    cyl(f"{name}_Pole", 0.07, 4.0, (0, 0, 2.0), material=m["lamp"], col=col, parent=root, verts=8)
    box(f"{name}_Arm", (1.0, 0.1, 0.1), (0.4, 0, 3.95), material=m["lamp"], col=col, parent=root)
    box(f"{name}_Head", (0.45, 0.3, 0.14), (0.9, 0, 3.85), material=m["metal"], col=col, parent=root)
    glow_m = m["lamp_glow"] if lit else m["lamp_dead"]
    box(f"{name}_Glow", (0.36, 0.22, 0.05), (0.9, 0, 3.76), material=glow_m, col=col, parent=root)
    if lit and RNG.random() < 0.35:
        data = bpy.data.lights.new(f"{name}_LD", type="POINT")
        data.energy = 8
        data.color = (1.0, 0.88, 0.65)
        light = bpy.data.objects.new(f"{name}_Light", data)
        light.location = (0.9, 0, 3.7)
        col.objects.link(light)
        light.parent = root
    root.rotation_euler = Euler((0, 0, RNG.choice([0, math.pi / 2, math.pi, -math.pi / 2])))
    return root


def scatter_props(m, col_props, col_cars, col_lamps):
    # Roadside lamps along arterials / locals
    lamp_n = 0
    car_n = 0
    prop_n = 0
    step = LOCAL_SPACING
    n = int(CITY_HALF // step)
    for i in range(-n, n + 1):
        c = i * step
        for y in range(int(-CITY_HALF), int(CITY_HALF), 28):
            for side in (-1, 1):
                if RNG.random() < 0.55:
                    lit = RNG.random() < 0.35  # mostly dead lights
                    build_lamp(f"Lamp_{lamp_n}", (c + side * (ROAD_W * 0.5 + 1.2), float(y), 0), m, col_lamps, lit=lit)
                    lamp_n += 1
                if RNG.random() < 0.55:
                    lit = RNG.random() < 0.35
                    build_lamp(f"LampH_{lamp_n}", (float(y), c + side * (ROAD_W * 0.5 + 1.2), 0), m, col_lamps, lit=lit)
                    lamp_n += 1
        # wrecks on roads
        for y in range(int(-CITY_HALF + 10), int(CITY_HALF - 10), 36):
            if RNG.random() < 0.45:
                build_car(f"Car_{car_n}", (c + RNG.uniform(-2, 2), float(y) + RNG.uniform(-3, 3), 0), m, col_cars)
                car_n += 1
            if RNG.random() < 0.45:
                build_car(f"CarH_{car_n}", (float(y) + RNG.uniform(-3, 3), c + RNG.uniform(-2, 2), 0), m, col_cars)
                car_n += 1

    # rubble / barriers / crates near intersections
    for i in range(-n, n + 1):
        for j in range(-n, n + 1):
            if RNG.random() > 0.5:
                continue
            x = i * step + RNG.uniform(-6, 6)
            y = j * step + RNG.uniform(-6, 6)
            if not is_road(x, y) and RNG.random() < 0.4:
                continue
            box(f"Rubble_{prop_n}", (RNG.uniform(1.2, 2.5), RNG.uniform(0.8, 1.8), RNG.uniform(0.4, 1.2)), (x, y, 0.3), rot=(0.1, 0.05, RNG.uniform(0, 3)), material=m["rubble"], col=col_props)
            prop_n += 1
            if RNG.random() < 0.5:
                box(f"Barrier_{prop_n}", (1.2, 0.4, 0.8), (x + 2, y, 0.4), material=m["barrier"], col=col_props)
                prop_n += 1
            if RNG.random() < 0.4:
                box(f"Crate_{prop_n}", (0.7, 0.7, 0.7), (x - 1.5, y + 1, 0.35), material=m["crate"], col=col_props)
                prop_n += 1
            if RNG.random() < 0.25:
                box(f"Paint_{prop_n}", (1.8, 1.2, 0.03), (x, y + 3, 0.06), rot=(0, 0, RNG.uniform(0, 2)), material=RNG.choice([m["paint_c"], m["paint_p"], m["paint_y"]]), col=col_props)
                prop_n += 1
    return lamp_n, car_n, prop_n


def place_buildings(m, col):
    """Parcel fill inside blocks; target ~250-350 buildings."""
    buildings = 0
    # Walk candidate lot centers on a fine grid inside non-road cells
    lot_step = 14.0
    half = CITY_HALF - 12
    x = -half
    while x <= half:
        y = -half
        while y <= half:
            if is_road(x, y):
                y += lot_step
                continue
            # jitter within lot
            jx = x + RNG.uniform(-3.5, 3.5)
            jy = y + RNG.uniform(-3.5, 3.5)
            if is_road(jx, jy):
                y += lot_step
                continue
            # skip some lots for yards / rubble courtyards (fallen / empty)
            roll = RNG.random()
            if roll < 0.18:
                # empty ruined lot with rubble only
                if RNG.random() < 0.7:
                    box(f"LotRubble_{buildings}", (RNG.uniform(3, 8), RNG.uniform(3, 8), RNG.uniform(0.5, 2.0)), (jx, jy, 0.4), rot=(0.05, 0, RNG.uniform(0, 2)), material=m["rubble"], col=col)
                y += lot_step
                continue

            # footprint rules: street-facing parcels larger on arterials
            near_arterial = road_kind(jx, jy) if is_road(jx + 8, jy) or is_road(jx, jy + 8) else "local"
            if RNG.random() < 0.25:
                sx = RNG.uniform(10, 18)
                sy = RNG.uniform(10, 16)
                h = RNG.uniform(18, 42)  # towers
            elif RNG.random() < 0.45:
                sx = RNG.uniform(7, 12)
                sy = RNG.uniform(7, 11)
                h = RNG.uniform(10, 22)
            else:
                sx = RNG.uniform(5, 9)
                sy = RNG.uniform(5, 8)
                h = RNG.uniform(6, 14)

            # ruin stronger near center "combat zone", milder at edges
            dist = math.hypot(jx, jy)
            center_ruin = max(0.0, 1.0 - dist / (CITY_HALF * 0.9))
            ruin = min(0.95, RNG.uniform(0.15, 0.55) + center_ruin * 0.45)

            # detail only for closer / larger
            detail = dist < CITY_HALF * 0.75 and h > 8
            build_building(f"Bld_{buildings}", (jx, jy, 0), (sx, sy), h, m, col, ruin=ruin, detail=detail)
            buildings += 1
            y += lot_step * RNG.uniform(0.85, 1.25)
        x += lot_step * RNG.uniform(0.85, 1.2)
    return buildings


def setup_moon_and_world(m, col):
    moon_loc = Vector((120.0, -160.0, 110.0))
    mesh = bpy.data.meshes.new("Moon_M")
    moon = bpy.data.objects.new("Moon", mesh)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=8.0)
    bm.to_mesh(mesh)
    bm.free()
    moon.location = moon_loc
    moon.data.materials.append(m["moon"])
    moon.visible_shadow = False
    col.objects.link(moon)

    halo_mesh = bpy.data.meshes.new("MoonHalo_M")
    halo = bpy.data.objects.new("MoonHalo", halo_mesh)
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=40, radius=14.0)
    bm.to_mesh(halo_mesh)
    bm.free()
    halo.location = moon_loc + Vector((-2, 3, -1))
    halo.rotation_euler = (Vector((0, 0, 20)) - halo.location).to_track_quat("Z", "Y").to_euler()
    halo.data.materials.append(m["halo"])
    halo.visible_shadow = False
    col.objects.link(halo)

    sun = bpy.data.lights.new("MoonlightData", type="SUN")
    sun.energy = 2.8
    sun.color = (0.58, 0.70, 0.95)
    if hasattr(sun, "angle"):
        sun.angle = 0.04
    moonlight = bpy.data.objects.new("Moonlight", sun)
    moonlight.location = moon_loc
    moonlight.rotation_euler = (Vector((0, 0, 10)) - moon_loc).to_track_quat("-Z", "Y").to_euler()
    col.objects.link(moonlight)

    world = bpy.context.scene.world or bpy.data.worlds.new("FCWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (0.03, 0.04, 0.09, 1.0)
    bg.inputs["Strength"].default_value = 0.3
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

    # soft cool fill
    for name, loc, color, energy in [
        ("FillCool", (-40, 30, 50), (0.5, 0.65, 0.9), 120),
        ("FillWarm", (30, -40, 35), (0.7, 0.55, 0.45), 60),
    ]:
        data = bpy.data.lights.new(name + "D", type="AREA")
        data.energy = energy
        data.color = color
        data.size = 20
        o = bpy.data.objects.new(name, data)
        o.location = loc
        o.rotation_euler = Euler((math.radians(50), 0, 0))
        bpy.context.collection.objects.link(o)


def setup_camera():
    cam_data = bpy.data.cameras.new("FCCam")
    cam_data.lens = 28
    cam = bpy.data.objects.new("FCCam", cam_data)
    bpy.context.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    scene = bpy.context.scene
    for engine in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE", "CYCLES"):
        try:
            scene.render.engine = engine
            break
        except TypeError:
            continue
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.render.image_settings.file_format = "PNG"
    try:
        scene.view_settings.view_transform = "Standard"
    except Exception:
        pass
    scene.view_settings.exposure = 0.0
    return cam


def aim(cam, loc, target):
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def build():
    purge_keep_none()
    m = make_mats()
    g = collection("01_Ground")
    b = collection("02_Buildings")
    p = collection("03_Props")
    c = collection("04_Cars")
    l = collection("05_Lamps")
    s = collection("06_Sky")

    print("building ground...")
    build_ground(m, g)
    print("placing buildings...")
    n_b = place_buildings(m, b)
    print("scatter props...")
    n_lamp, n_car, n_prop = scatter_props(m, p, c, l)
    setup_moon_and_world(m, s)
    cam = setup_camera()

    out = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\neon-street-block"
    scene = bpy.context.scene
    for name, loc, target in [
        ("city_aerial", (-180, -160, 140), (20, 10, 10)),
        ("city_street", (-20, 8, 4), (40, -5, 8)),
        ("city_ruin_core", (15, -10, 25), (-5, 5, 5)),
        ("city_moon", (-60, 80, 40), (100, -140, 90)),
    ]:
        aim(cam, loc, target)
        scene.camera = cam
        scene.render.filepath = out + "\\" + name
        bpy.ops.render.render(write_still=True)
        print("SHOT", name)

    aim(cam, (-180, -160, 140), (20, 10, 10))
    blend = out + r"\fallen_city.blend"
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    print("CITY_READY", {"buildings": n_b, "lamps": n_lamp, "cars": n_car, "props": n_prop, "objects": len(bpy.context.scene.objects), "blend": blend})


if __name__ == "__main__":
    build()
