"""Street block v3: first-pass readable shapes + PixDog palette, restrained neon."""
import bpy
import bmesh
import math
from mathutils import Vector, Euler


def purge():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.lights, bpy.data.cameras):
        for item in list(block):
            block.remove(item)


def mat(name, color, emission=None, strength=0.0, roughness=0.6, metallic=0.05):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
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
    o.empty_display_size = 0.35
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
    (col or bpy.context.collection).objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def cyl(name, radius, depth, loc, rot=(0, 0, 0), material=None, col=None, parent=None, verts=12):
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
    (col or bpy.context.collection).objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def make_mats():
    # Saturated PixDog colors, almost no emission except tiny neon accents
    return {
        "asphalt": mat("S3_Asphalt", (0.10, 0.12, 0.16), roughness=0.92),
        "sidewalk": mat("S3_Sidewalk", (0.32, 0.36, 0.42), roughness=0.85),
        "curb": mat("S3_Curb", (0.48, 0.52, 0.58), roughness=0.7),
        "lane": mat("S3_Lane", (0.95, 0.88, 0.35), roughness=0.45),
        "teal": mat("S3_Teal", (0.12, 0.48, 0.55), roughness=0.55),
        "build_a": mat("S3_BuildA", (0.22, 0.28, 0.38), roughness=0.65, metallic=0.08),
        "build_b": mat("S3_BuildB", (0.34, 0.22, 0.36), roughness=0.6),
        "build_c": mat("S3_BuildC", (0.18, 0.30, 0.28), roughness=0.7),
        "concrete": mat("S3_Concrete", (0.40, 0.42, 0.44), roughness=0.88),
        "metal": mat("S3_Metal", (0.45, 0.48, 0.52), roughness=0.35, metallic=0.8),
        "rust": mat("S3_Rust", (0.42, 0.18, 0.08), roughness=0.82, metallic=0.25),
        "glass": mat("S3_Glass", (0.25, 0.45, 0.58), roughness=0.2),  # NO emission
        "glass_lit": mat("S3_GlassLit", (0.35, 0.55, 0.65), emission=(0.45, 0.75, 0.95), strength=0.35, roughness=0.25),
        "sign_cyan": mat("S3_SignCyan", (0.10, 0.55, 0.60), emission=(0.20, 0.95, 0.95), strength=1.8),
        "sign_pink": mat("S3_SignPink", (0.55, 0.12, 0.40), emission=(0.95, 0.25, 0.70), strength=1.8),
        "sign_amber": mat("S3_SignAmber", (0.55, 0.35, 0.08), emission=(0.95, 0.70, 0.20), strength=1.5),
        "canopy": mat("S3_Canopy", (0.85, 0.35, 0.65), roughness=0.55),  # pink cloth, no glow
        "car_cyan": mat("S3_CarCyan", (0.12, 0.58, 0.68), roughness=0.4, metallic=0.45),
        "car_pink": mat("S3_CarPink", (0.62, 0.14, 0.32), roughness=0.42, metallic=0.4),
        "car_grey": mat("S3_CarGrey", (0.28, 0.30, 0.34), roughness=0.5, metallic=0.35),
        "tire": mat("S3_Tire", (0.05, 0.05, 0.06), roughness=0.95),
        "glass_dark": mat("S3_GlassDark", (0.06, 0.08, 0.10), roughness=0.15),
        "cone": mat("S3_Cone", (0.95, 0.42, 0.08), roughness=0.5),
        "bin": mat("S3_Bin", (0.16, 0.48, 0.28), roughness=0.55),
        "barrier": mat("S3_Barrier", (0.88, 0.16, 0.12), roughness=0.55),
        "hydrant": mat("S3_Hydrant", (0.82, 0.14, 0.12), roughness=0.45, metallic=0.2),
        "lamp": mat("S3_Lamp", (0.28, 0.30, 0.34), roughness=0.4, metallic=0.65),
        "lamp_glow": mat("S3_LampGlow", (0.95, 0.88, 0.55), emission=(1.0, 0.92, 0.65), strength=2.5),
        "crate": mat("S3_Crate", (0.48, 0.30, 0.14), roughness=0.75),
        "rubble": mat("S3_Rubble", (0.32, 0.30, 0.28), roughness=0.95),
        "paint_c": mat("S3_PaintC", (0.20, 0.85, 0.90), roughness=0.55),
        "paint_p": mat("S3_PaintP", (0.90, 0.25, 0.70), roughness=0.55),
        "paint_y": mat("S3_PaintY", (0.95, 0.85, 0.25), roughness=0.55),
    }


def build_ground(m, col):
    box("Road", (24, 8, 0.2), (0, 0, -0.1), material=m["asphalt"], col=col)
    box("Sidewalk_N", (24, 3.2, 0.25), (0, 5.6, -0.05), material=m["sidewalk"], col=col)
    box("Sidewalk_S", (24, 3.2, 0.25), (0, -5.6, -0.05), material=m["sidewalk"], col=col)
    box("Curb_N", (24, 0.25, 0.35), (0, 4.05, 0.05), material=m["curb"], col=col)
    box("Curb_S", (24, 0.25, 0.35), (0, -4.05, 0.05), material=m["curb"], col=col)
    # teal edge strip like arena (non-emissive)
    box("TealEdge_N", (24, 0.18, 0.04), (0, 4.25, 0.18), material=m["teal"], col=col)
    box("TealEdge_S", (24, 0.18, 0.04), (0, -4.25, 0.18), material=m["teal"], col=col)
    for i, x in enumerate(range(-10, 11, 3)):
        box(f"Lane_{i}", (1.4, 0.18, 0.03), (x, 0, 0.02), material=m["lane"], col=col)
    for i, y in enumerate([-2.4, -1.2, 0, 1.2, 2.4]):
        box(f"XW_{i}", (0.4, 0.9, 0.03), (-10.5, y, 0.02), material=m["lane"], col=col)
    # paint splatters as flat colored plates (no emission)
    for i, (x, y, mm) in enumerate([
        (-6, 1.5, m["paint_p"]), (2, -1.8, m["paint_c"]), (8, 2.0, m["paint_y"]), (-2, -2.5, m["paint_p"]),
    ]):
        box(f"Paint_{i}", (1.6, 1.1, 0.02), (x, y, 0.03), rot=(0, 0, 0.4 * i), material=mm, col=col)


def build_building(name, loc, size, m, body, sign, col, floors=4, cols=4):
    root = empty(name, loc, col)
    sx, sy, sz = size
    box(f"{name}_Body", (sx, sy, sz), (0, 0, sz / 2), material=body, col=col, parent=root)
    box(f"{name}_Ledge", (sx + 0.25, sy + 0.25, 0.22), (0, 0, sz + 0.08), material=m["concrete"], col=col, parent=root)
    box(f"{name}_AC", (1.1, 0.85, 0.65), (sx * 0.18, -sy * 0.12, sz + 0.5), material=m["metal"], col=col, parent=root)
    cyl(f"{name}_Ant", 0.045, 2.0, (-sx * 0.22, sy * 0.15, sz + 1.15), material=m["metal"], col=col, parent=root, verts=8)

    # street face outward — offset so no Z-fight
    face_y = -sy / 2 - 0.08 if loc[1] > 0 else sy / 2 + 0.08
    sign_y = face_y - 0.12 if loc[1] > 0 else face_y + 0.12
    canopy_y = face_y - 0.55 if loc[1] > 0 else face_y + 0.55

    usable_w = sx - 1.0
    cell_w = usable_w / cols
    cell_h = (sz - 1.8) / floors
    for r in range(floors):
        for c in range(cols):
            if (r + c + len(name)) % 5 == 0:
                continue
            lx = -usable_w / 2 + cell_w / 2 + c * cell_w
            lz = 1.3 + cell_h / 2 + r * cell_h
            # mostly non-emissive glass; sparse soft lit panes
            gm = m["glass_lit"] if (r + c) % 4 == 0 else m["glass"]
            box(f"{name}_Win_{r}_{c}", (cell_w * 0.5, 0.08, cell_h * 0.48), (lx, face_y, lz), material=gm, col=col, parent=root)

    box(f"{name}_Door", (1.35, 0.1, 2.15), (0, face_y, 1.12), material=m["metal"], col=col, parent=root)
    # pink canopy (cloth color, not glowing)
    box(f"{name}_Canopy", (min(sx * 0.7, 4.2), 0.9, 0.12), (0, canopy_y, 2.85), material=m["canopy"], col=col, parent=root)
    # one neon sign only — low emission
    box(f"{name}_Sign", (min(3.2, sx * 0.45), 0.12, 0.7), (0, sign_y, 3.55), material=sign, col=col, parent=root)
    return root


def build_lamp(name, loc, m, col, yaw=0.0):
    root = empty(name, loc, col)
    cyl(f"{name}_Pole", 0.07, 4.0, (0, 0, 2.0), material=m["lamp"], col=col, parent=root, verts=10)
    box(f"{name}_Arm", (1.1, 0.1, 0.1), (0.45, 0, 3.95), material=m["lamp"], col=col, parent=root)
    box(f"{name}_Head", (0.5, 0.32, 0.16), (0.95, 0, 3.85), material=m["metal"], col=col, parent=root)
    box(f"{name}_Glow", (0.4, 0.24, 0.05), (0.95, 0, 3.76), material=m["lamp_glow"], col=col, parent=root)
    data = bpy.data.lights.new(f"{name}_LD", type="POINT")
    data.energy = 40  # soft, not blown out
    data.color = (1.0, 0.9, 0.7)
    data.shadow_soft_size = 0.35
    light = bpy.data.objects.new(f"{name}_Light", data)
    light.location = (0.95, 0, 3.7)
    col.objects.link(light)
    light.parent = root
    root.rotation_euler = Euler((0, 0, yaw))
    return root


def build_car(name, loc, m, body, col, yaw=0.0, crushed=False):
    root = empty(name, loc, col)
    h = 0.55 if crushed else 0.85
    box(f"{name}_Body", (4.1, 1.75, h), (0, 0, 0.5 if crushed else 0.55), material=body, col=col, parent=root)
    box(f"{name}_Cabin", (1.95, 1.65, 0.35 if crushed else 0.68), (-0.15, 0, 0.78 if crushed else 1.12), material=m["glass_dark"], col=col, parent=root)
    if crushed:
        box(f"{name}_Dent", (1.15, 1.55, 0.32), (1.25, 0.12, 0.52), rot=(0.18, 0.12, 0.08), material=m["rust"], col=col, parent=root)
    else:
        box(f"{name}_Door", (1.05, 0.08, 0.65), (0.15, -1.0, 0.68), rot=(0.35, 0, 0.25), material=m["rust"], col=col, parent=root)
    for i, (wx, side) in enumerate([(-1.25, -0.92), (1.05, -0.92), (-1.25, 0.92), (1.05, 0.92)]):
        wh = cyl(f"{name}_W_{i}", 0.3, 0.26, (wx, side, 0.3), rot=(math.pi / 2, 0, 0), material=m["tire"], col=col, parent=root, verts=12)
        if crushed and i == 1:
            wh.location.z = 0.12
            wh.rotation_euler = Euler((math.pi / 2, 0.45, 0.35))
    box(f"{name}_Bump", (0.32, 1.55, 0.22), (2.15, 0.15, 0.32), rot=(0, 0.25, 0.15), material=m["metal"], col=col, parent=root)
    root.rotation_euler = Euler((0, 0, yaw))
    return root


def build_props(m, col):
    for i, (x, y) in enumerate([(-8.5, 2.8), (-7.8, 3.2), (-6.9, 2.6), (6.5, -2.9), (7.4, -3.1)]):
        cyl(f"Cone_{i}", 0.17, 0.68, (x, y, 0.34), material=m["cone"], col=col, verts=8)
        box(f"ConeBase_{i}", (0.34, 0.34, 0.05), (x, y, 0.03), material=m["concrete"], col=col)
    for i, (x, y) in enumerate([(-4.5, 4.7), (3.2, 4.6), (-2.0, -4.7), (8.0, -4.8)]):
        cyl(f"Bin_{i}", 0.27, 0.88, (x, y, 0.48), material=m["bin"], col=col, verts=10)
        box(f"BinLid_{i}", (0.52, 0.52, 0.05), (x, y, 0.95), material=m["metal"], col=col)
    for i, x in enumerate([-9.0, -7.5, -6.0]):
        box(f"Barrier_{i}", (1.15, 0.42, 0.82), (x, 2.2, 0.42), material=m["barrier"], col=col)
        box(f"BarrierW_{i}", (1.1, 0.08, 0.18), (x, 2.0, 0.52), material=m["lane"], col=col)
    for i, (x, y) in enumerate([(5.5, 4.5), (-11.0, -4.5)]):
        cyl(f"Hydrant_{i}", 0.17, 0.52, (x, y, 0.32), material=m["hydrant"], col=col, verts=8)
        box(f"HydrantCap_{i}", (0.32, 0.1, 0.1), (x, y, 0.52), material=m["metal"], col=col)
    for i, (x, y, yaw) in enumerate([(9.5, 4.4, 0.3), (10.3, 4.0, -0.4), (-10.8, 4.5, 0.2)]):
        box(f"Crate_{i}", (0.68, 0.68, 0.68), (x, y, 0.38), rot=(0, 0, yaw), material=m["crate"], col=col)
    for i, (x, y) in enumerate([(7.8, 3.5), (-5.5, -3.6)]):
        box(f"RubbleA_{i}", (1.35, 0.85, 0.32), (x, y, 0.18), rot=(0.1, 0.05, 0.35), material=m["rubble"], col=col)
        box(f"RubbleB_{i}", (0.55, 0.48, 0.38), (x + 0.45, y - 0.18, 0.32), rot=(0.25, 0.15, -0.2), material=m["concrete"], col=col)
    cyl("BillPole", 0.1, 5.2, (0.5, 6.8, 2.7), material=m["metal"], col=col, verts=8)
    box("BillBoard", (4.2, 0.16, 2.2), (0.5, 6.8, 5.0), material=m["sign_pink"], col=col)
    box("BillFrame", (4.4, 0.1, 2.4), (0.5, 6.92, 5.0), material=m["metal"], col=col)
    box("Kiosk", (1.05, 1.05, 2.3), (-1.8, -4.6, 1.2), material=m["build_c"], col=col)
    box("KioskSign", (0.85, 0.08, 0.22), (-1.8, -5.15, 2.15), material=m["sign_cyan"], col=col)
    box("Dumpster", (2.1, 1.15, 1.15), (11.0, -4.5, 0.62), material=m["metal"], col=col)
    box("DumpLid", (2.15, 1.2, 0.08), (11.0, -4.5, 1.25), rot=(0.12, 0, 0), material=m["rust"], col=col)


def setup_world_cam():
    world = bpy.context.scene.world or bpy.data.worlds.new("S3World")
    bpy.context.scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (0.05, 0.07, 0.14, 1.0)
    bg.inputs["Strength"].default_value = 0.45
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

    # soft fill only — no white blast
    for name, loc, color, energy in [
        ("FillCyan", (-7, 3, 8), (0.45, 0.75, 0.95), 180),
        ("FillPink", (7, -2, 7), (0.9, 0.45, 0.7), 140),
        ("FillKey", (0, -8, 6), (0.85, 0.8, 0.7), 120),
    ]:
        data = bpy.data.lights.new(name + "D", type="AREA")
        data.energy = energy
        data.color = color
        data.size = 5.0
        o = bpy.data.objects.new(name, data)
        o.location = loc
        o.rotation_euler = Euler((math.radians(55), 0, 0))
        bpy.context.collection.objects.link(o)

    cam_data = bpy.data.cameras.new("S3Cam")
    cam_data.lens = 28
    cam = bpy.data.objects.new("S3Cam", cam_data)
    bpy.context.collection.objects.link(cam)
    bpy.context.scene.camera = cam

    scene = bpy.context.scene
    for engine in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE", "CYCLES"):
        try:
            scene.render.engine = engine
            break
        except TypeError:
            continue
    # kill bloom if available
    ee = getattr(scene, "eevee", None)
    if ee is not None:
        if hasattr(ee, "use_bloom"):
            ee.use_bloom = False
        if hasattr(ee, "bloom_intensity"):
            ee.bloom_intensity = 0.0
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.render.image_settings.file_format = "PNG"
    try:
        scene.view_settings.view_transform = "Standard"
    except Exception:
        pass
    scene.view_settings.exposure = 0.0
    scene.view_settings.gamma = 1.0
    return cam


def aim(cam, loc, target):
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def build():
    purge()
    m = make_mats()
    g = collection("01_Ground")
    b = collection("02_Buildings")
    p = collection("03_Props")
    c = collection("04_Cars")
    l = collection("05_StreetLights")

    build_ground(m, g)
    build_building("Bld_N1", (-8.5, 8.2, 0), (6.5, 4.5, 9.5), m, m["build_a"], m["sign_cyan"], b, floors=5, cols=4)
    build_building("Bld_N2", (-1.5, 8.0, 0), (5.5, 4.0, 7.0), m, m["build_b"], m["sign_pink"], b, floors=4, cols=4)
    build_building("Bld_N3", (5.5, 8.3, 0), (7.0, 4.8, 11.0), m, m["build_c"], m["sign_amber"], b, floors=6, cols=5)
    build_building("Bld_N4", (12.0, 8.1, 0), (5.0, 4.2, 6.5), m, m["build_a"], m["sign_cyan"], b, floors=3, cols=3)
    build_building("Bld_S1", (-9.0, -8.2, 0), (6.0, 4.2, 8.0), m, m["build_b"], m["sign_pink"], b, floors=4, cols=4)
    build_building("Bld_S2", (-2.5, -8.0, 0), (5.5, 4.0, 10.0), m, m["build_a"], m["sign_cyan"], b, floors=5, cols=4)
    build_building("Bld_S3", (4.5, -8.3, 0), (6.5, 4.5, 7.5), m, m["build_c"], m["sign_amber"], b, floors=4, cols=4)
    build_building("Bld_S4", (11.5, -8.1, 0), (5.5, 4.0, 9.0), m, m["build_b"], m["sign_pink"], b, floors=5, cols=3)

    for i, x in enumerate([-10, -5, 0, 5, 10]):
        build_lamp(f"Lamp_N_{i}", (x, 3.7, 0), m, l, yaw=math.pi)
        build_lamp(f"Lamp_S_{i}", (x + 1.5, -3.7, 0), m, l, yaw=0.0)

    build_car("Car_Wreck_1", (-3.5, 1.2, 0), m, m["car_cyan"], c, yaw=0.15, crushed=True)
    build_car("Car_Wreck_2", (4.0, -1.4, 0), m, m["car_pink"], c, yaw=math.pi + 0.25, crushed=False)
    build_car("Car_Wreck_3", (9.5, 1.6, 0), m, m["car_grey"], c, yaw=-0.6, crushed=True)
    build_props(m, p)

    cam = setup_world_cam()
    out = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\neon-street-block"
    scene = bpy.context.scene
    for name, loc, target in [
        ("v3_iso", (-16, -14, 12), (0, 0, 2)),
        ("v3_street", (-14, -2.5, 4.5), (4, 0, 1.5)),
        ("v3_top", (0, 0, 30), (0, 0.001, 0)),
    ]:
        if "top" in name:
            cam.location = Vector(loc)
            cam.rotation_euler = Euler((0, 0, 0))
        else:
            aim(cam, loc, target)
        scene.camera = cam
        scene.render.filepath = out + "\\" + name
        bpy.ops.render.render(write_still=True)
        print("SHOT", name)

    aim(cam, (-16, -14, 12), (0, 0, 2))
    blend = out + r"\neon_street_v3.blend"
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    print("V3_READY", len(bpy.context.scene.objects), blend)


if __name__ == "__main__":
    build()
