"""PixDog-style neon voxel street block (cube grid, high-sat cyan/pink/amber)."""
import bpy
import bmesh
import math
import random
from mathutils import Vector, Euler

VOX = 0.5  # voxel size in metres
RNG = random.Random(7)


def purge():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.lights, bpy.data.cameras):
        for item in list(coll):
            coll.remove(item)


def mat(name, color, emission=None, strength=0.0, roughness=0.75):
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
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.15
    if emission is not None:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission[:3], 1.0)
            bsdf.inputs["Emission Strength"].default_value = strength
        elif "Emission" in bsdf.inputs:
            bsdf.inputs["Emission"].default_value = (*emission[:3], 1.0)
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = strength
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
    o.empty_display_size = 0.3
    o.location = Vector(loc)
    col.objects.link(o)
    return o


def voxel(name, ix, iy, iz, mat_ref, col, parent=None, sx=1, sy=1, sz=1):
    """Place a voxel-aligned box. ix/iy/iz are voxel indices; size in voxels."""
    mesh = bpy.data.meshes.new(name + "_M")
    obj = bpy.data.objects.new(name, mesh)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bm.to_mesh(mesh)
    bm.free()
    obj.scale = Vector((sx * VOX, sy * VOX, sz * VOX))
    # center of voxel block
    obj.location = Vector((
        (ix + sx * 0.5) * VOX,
        (iy + sy * 0.5) * VOX,
        (iz + sz * 0.5) * VOX,
    ))
    if mat_ref is not None:
        obj.data.materials.append(mat_ref)
    col.objects.link(obj)
    if parent is not None:
        obj.parent = parent
        # keep world position after parenting: convert to local
        obj.matrix_parent_inverse = parent.matrix_world.inverted()
    return obj


def fill_box(tag, x0, y0, z0, sx, sy, sz, mat_ref, col, parent=None, hollow=False, wall=1):
    """Fill a region with voxels. If hollow, only shell."""
    objs = []
    n = 0
    for z in range(z0, z0 + sz):
        for y in range(y0, y0 + sy):
            for x in range(x0, x0 + sx):
                if hollow:
                    edge = (
                        x < x0 + wall or x >= x0 + sx - wall
                        or y < y0 + wall or y >= y0 + sy - wall
                        or z >= z0 + sz - wall  # keep roof
                        or z < z0 + wall  # floor shell optional
                    )
                    # for buildings: solid exterior walls, no interior, sealed
                    is_shell = (
                        x == x0 or x == x0 + sx - 1
                        or y == y0 or y == y0 + sy - 1
                        or z == z0 + sz - 1
                        or z == z0
                    )
                    if not is_shell:
                        continue
                voxel(f"{tag}_{n}", x, y, z, mat_ref, col, parent)
                n += 1
                objs.append(n)
    return n


def mats():
    return {
        "indigo": mat("VX_Indigo", (0.08, 0.10, 0.22)),
        "night": mat("VX_NightSky", (0.05, 0.06, 0.16)),
        "stone": mat("VX_Stone", (0.35, 0.38, 0.42)),
        "stone_dk": mat("VX_StoneDk", (0.22, 0.24, 0.28)),
        "brick": mat("VX_Brick", (0.45, 0.28, 0.22)),
        "teal_tile": mat("VX_TealTile", (0.12, 0.42, 0.48)),
        "teal_dk": mat("VX_TealDk", (0.08, 0.28, 0.34)),
        "grass": mat("VX_Grass", (0.18, 0.55, 0.28)),
        "wood": mat("VX_Wood", (0.42, 0.28, 0.14)),
        "metal": mat("VX_Metal", (0.55, 0.58, 0.62), roughness=0.4),
        "metal_dk": mat("VX_MetalDk", (0.18, 0.20, 0.24), roughness=0.45),
        "cyan": mat("VX_Cyan", (0.15, 0.85, 0.95), emission=(0.2, 1.0, 1.0), strength=10.0),
        "pink": mat("VX_Pink", (0.95, 0.25, 0.75), emission=(1.0, 0.25, 0.8), strength=10.0),
        "amber": mat("VX_Amber", (1.0, 0.72, 0.18), emission=(1.0, 0.75, 0.2), strength=9.0),
        "yellow": mat("VX_Yellow", (1.0, 0.9, 0.25), emission=(1.0, 0.92, 0.3), strength=8.0),
        "green_gem": mat("VX_GreenGem", (0.15, 0.95, 0.35), emission=(0.2, 1.0, 0.4), strength=7.0),
        "white": mat("VX_White", (0.92, 0.95, 1.0), emission=(0.85, 0.9, 1.0), strength=3.0),
        "sakura": mat("VX_Sakura", (1.0, 0.55, 0.78), emission=(1.0, 0.45, 0.7), strength=1.5),
        "water": mat("VX_Water", (0.1, 0.35, 0.85), emission=(0.15, 0.45, 1.0), strength=2.0, roughness=0.2),
        "car_cyan": mat("VX_CarCyan", (0.1, 0.7, 0.85)),
        "car_pink": mat("VX_CarPink", (0.85, 0.15, 0.45)),
        "car_amber": mat("VX_CarAmber", (0.85, 0.55, 0.1)),
        "tire": mat("VX_Tire", (0.08, 0.08, 0.1)),
        "glass": mat("VX_Glass", (0.2, 0.35, 0.5), emission=(0.35, 0.7, 1.0), strength=2.5, roughness=0.15),
        "paint_c": mat("VX_PaintC", (0.2, 1.0, 1.0), emission=(0.2, 1.0, 1.0), strength=6.0),
        "paint_p": mat("VX_PaintP", (1.0, 0.3, 0.8), emission=(1.0, 0.3, 0.8), strength=6.0),
        "paint_y": mat("VX_PaintY", (1.0, 0.9, 0.2), emission=(1.0, 0.9, 0.2), strength=6.0),
        "cone": mat("VX_Cone", (1.0, 0.45, 0.08), emission=(1.0, 0.5, 0.1), strength=2.0),
        "barrier_r": mat("VX_Barrier", (0.95, 0.15, 0.12)),
        "barrier_w": mat("VX_BarrierW", (0.95, 0.95, 0.95)),
    }


def build_ground(m, col):
    # teal checker road like arena
    for x in range(-24, 25):
        for y in range(-8, 9):
            checker = (x + y) % 2 == 0
            mm = m["teal_tile"] if checker else m["teal_dk"]
            if abs(y) >= 6:
                mm = m["stone"] if (x + y) % 2 == 0 else m["stone_dk"]
            voxel(f"Gnd_{x}_{y}", x, y, -1, mm, col)
    # neon lane dashes
    for x in range(-20, 21, 3):
        voxel(f"Lane_{x}", x, 0, 0, m["yellow"], col, sx=2, sy=1, sz=1)
    # sidewalk neon edge trim
    for x in range(-24, 25):
        voxel(f"EdgeN_{x}", x, 6, 0, m["cyan"], col)
        voxel(f"EdgeS_{x}", x, -6, 0, m["pink"], col)
    # paint splats on road
    for i, (x, y, mm) in enumerate([
        (-8, 2, m["paint_p"]), (-3, -1, m["paint_c"]), (2, 3, m["paint_y"]),
        (7, -2, m["paint_p"]), (12, 1, m["paint_c"]), (-14, -3, m["paint_y"]),
        (0, 4, m["paint_p"]), (5, -4, m["paint_c"]),
    ]):
        for dx, dy in [(0, 0), (1, 0), (0, 1), (1, 1), (-1, 0)]:
            if RNG.random() < 0.7:
                voxel(f"Paint_{i}_{dx}_{dy}", x + dx, y + dy, 0, mm, col)


def build_building(name, x0, y0, sx, sy, floors, m, col, accent, body):
    """Sealed voxel building: hollow shell, neon trim, glowing windows, canopy."""
    root = empty(name, (0, 0, 0), col)
    h = floors * 3 + 2  # voxels tall
    # shell walls (one voxel thick) - place as bigger boxes per face for perf
    # floor
    voxel(f"{name}_Floor", x0, y0, 0, m["stone_dk"], col, root, sx, sy, 1)
    # roof
    voxel(f"{name}_Roof", x0, y0, h - 1, body, col, root, sx, sy, 1)
    # walls as solid slabs (sealed, no entry)
    voxel(f"{name}_WallN", x0, y0 + sy - 1, 1, body, col, root, sx, 1, h - 2)
    voxel(f"{name}_WallS", x0, y0, 1, body, col, root, sx, 1, h - 2)
    voxel(f"{name}_WallW", x0, y0 + 1, 1, body, col, root, 1, sy - 2, h - 2)
    voxel(f"{name}_WallE", x0 + sx - 1, y0 + 1, 1, body, col, root, 1, sy - 2, h - 2)

    # neon outline on roof edge
    for x in range(x0, x0 + sx):
        voxel(f"{name}_TrimN_{x}", x, y0 + sy - 1, h, accent, col, root)
        voxel(f"{name}_TrimS_{x}", x, y0, h, accent, col, root)
    for y in range(y0 + 1, y0 + sy - 1):
        voxel(f"{name}_TrimW_{y}", x0, y, h, accent, col, root)
        voxel(f"{name}_TrimE_{y}", x0 + sx - 1, y, h, accent, col, root)

    # Street face = outer wall. Put windows/door/neon ONE voxel outside the wall
    # so they never share a plane with the wall slab (avoids Z-fighting flicker).
    if y0 < 0:
        wall_y = y0
        face_y = y0 - 1
        canopy_y = y0 - 2
    else:
        wall_y = y0 + sy - 1
        face_y = y0 + sy
        canopy_y = y0 + sy + 1
    for f in range(floors):
        z = 2 + f * 3
        for i in range(1, sx - 1, 2):
            if RNG.random() < 0.2:
                continue
            win_m = m["glass"] if RNG.random() < 0.5 else (m["amber"] if RNG.random() < 0.5 else m["cyan"])
            voxel(f"{name}_Win_{f}_{i}", x0 + i, face_y, z, win_m, col, root, 1, 1, 2)

    # sealed door block
    mid = x0 + sx // 2
    voxel(f"{name}_Door", mid, face_y, 1, m["metal_dk"], col, root, 2, 1, 2)

    # pink canopy / awning over street face
    voxel(f"{name}_Canopy", x0 + 1, canopy_y, 3, m["sakura"], col, root, max(2, sx - 2), 1, 1)
    voxel(f"{name}_CanopyNeon", x0 + 1, canopy_y, 4, accent, col, root, max(2, sx - 2), 1, 1)

    # rooftop AC + antenna (sit ON roof, not in the roof plane)
    voxel(f"{name}_AC", x0 + 2, y0 + 2, h, m["metal"], col, root, 2, 2, 2)
    voxel(f"{name}_Ant", x0 + sx - 3, y0 + sy // 2, h, m["cyan"], col, root, 1, 1, 4)

    # vertical neon strip outside the wall
    voxel(f"{name}_VNeon", mid, face_y, 4, accent, col, root, 1, 1, max(3, h - 5))
    return root


def build_lamp(name, ix, iy, m, col, facing=1):
    root = empty(name, (0, 0, 0), col)
    voxel(f"{name}_Base", ix, iy, 0, m["metal"], col, root, 1, 1, 1)
    voxel(f"{name}_Pole", ix, iy, 1, m["metal_dk"], col, root, 1, 1, 7)
    voxel(f"{name}_Arm", ix, iy + facing, 7, m["metal"], col, root, 1, 2, 1)
    voxel(f"{name}_Head", ix, iy + facing * 2, 6, m["amber"], col, root, 1, 1, 1)
    # real light
    data = bpy.data.lights.new(f"{name}_L", type="POINT")
    data.energy = 350
    data.color = (1.0, 0.85, 0.55)
    light = bpy.data.objects.new(f"{name}_Light", data)
    light.location = ((ix + 0.5) * VOX, (iy + facing * 2 + 0.5) * VOX, 6.5 * VOX)
    col.objects.link(light)
    light.parent = root
    light.matrix_parent_inverse = root.matrix_world.inverted()
    return root


def build_car(name, ix, iy, m, col, body, yaw_steps=0, wreck=False):
    root = empty(name, (0, 0, 0), col)
    # yaw_steps: 0=+X, 1=+Y, 2=-X, 3=-Y — keep axis aligned for voxel look
    # body as voxel stack
    voxel(f"{name}_Body", ix, iy, 1, body, col, root, 5, 3, 2)
    voxel(f"{name}_Cabin", ix + 1, iy, 3, m["glass"], col, root, 3, 3, 2)
    # wheels
    for wx, wy in [(ix, iy - 1), (ix + 4, iy - 1), (ix, iy + 3), (ix + 4, iy + 3)]:
        voxel(f"{name}_W_{wx}_{wy}", wx, wy, 0, m["tire"], col, root)
    if wreck:
        voxel(f"{name}_Dent", ix + 4, iy, 2, m["metal_dk"], col, root, 2, 2, 1)
        voxel(f"{name}_Spark", ix + 5, iy + 1, 3, m["amber"], col, root)
        # tilted door panel as offset blocks
        voxel(f"{name}_Door", ix + 2, iy - 2, 1, body, col, root, 2, 1, 2)
    else:
        voxel(f"{name}_Stripe", ix + 1, iy, 2, m["cyan"] if body != m["car_cyan"] else m["pink"], col, root, 3, 1, 1)
    # rotate whole empty if needed
    root.rotation_euler = Euler((0, 0, yaw_steps * math.pi / 2))
    # move empty to car origin so rotation works around foot
    # actually voxels are in world indices already; for wrecks keep axis-aligned
    root.rotation_euler = Euler((0, 0, 0))
    return root


def build_props(m, col):
    # cones
    for i, (x, y) in enumerate([(-16, 4), (-14, 5), (-12, 4), (10, -5), (12, -4)]):
        voxel(f"Cone_{i}", x, y, 0, m["cone"], col)
        voxel(f"ConeTop_{i}", x, y, 1, m["cone"], col)

    # jersey barriers red/white
    for i, x in enumerate([-18, -15, -12]):
        voxel(f"Bar_{i}", x, 3, 0, m["barrier_r"], col, sx=2, sy=1, sz=2)
        voxel(f"BarW_{i}", x, 3, 1, m["barrier_w"], col, sx=2, sy=1, sz=1)

    # crates
    for i, (x, y) in enumerate([(16, 5), (18, 4), (17, 6), (-20, -5)]):
        voxel(f"Crate_{i}", x, y, 0, m["wood"], col, sx=2, sy=2, sz=2)

    # hydrant
    voxel("Hydrant", 8, 5, 0, m["barrier_r"], col)
    voxel("HydrantTop", 8, 5, 1, m["metal"], col)

    # dumpster
    voxel("Dumpster", 20, -5, 0, m["metal_dk"], col, sx=3, sy=2, sz=2)
    voxel("DumpLid", 20, -5, 2, m["green_gem"], col, sx=3, sy=2, sz=1)

    # billboard
    voxel("BillPole", 0, 10, 0, m["metal"], col, sx=1, sy=1, sz=10)
    voxel("BillBoard", -3, 10, 8, m["pink"], col, sx=7, sy=1, sz=4)
    voxel("BillSkull", -1, 10, 9, m["cyan"], col, sx=3, sy=1, sz=2)

    # sakura tree voxel clusters
    for ti, (tx, ty) in enumerate([(-22, 8), (22, 8), (-22, -8), (14, 9)]):
        voxel(f"Trunk_{ti}", tx, ty, 0, m["wood"], col, sx=1, sy=1, sz=4)
        for dx in range(-2, 3):
            for dy in range(-2, 3):
                for dz in range(4, 7):
                    if abs(dx) + abs(dy) + (dz - 5) <= 3 and RNG.random() < 0.75:
                        voxel(f"Sak_{ti}_{dx}_{dy}_{dz}", tx + dx, ty + dy, dz, m["sakura"], col)

    # gem pickups
    for i, (x, y) in enumerate([(-5, 2), (3, -3), (11, 3)]):
        voxel(f"Gem_{i}", x, y, 1, m["green_gem"], col)


def setup_world_cam():
    world = bpy.context.scene.world or bpy.data.worlds.new("VXWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    # indigo night like concept
    bg.inputs["Color"].default_value = (0.06, 0.08, 0.22, 1.0)
    bg.inputs["Strength"].default_value = 0.55
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

    for name, loc, color, energy in [
        ("KeyCyan", (-6, 4, 10), (0.3, 0.95, 1.0), 1200),
        ("KeyPink", (8, -4, 9), (1.0, 0.3, 0.8), 1000),
        ("KeyAmber", (0, -8, 7), (1.0, 0.75, 0.25), 700),
    ]:
        data = bpy.data.lights.new(name + "D", type="AREA")
        data.energy = energy
        data.color = color
        data.size = 6
        o = bpy.data.objects.new(name, data)
        o.location = loc
        o.rotation_euler = Euler((math.radians(55), 0, 0))
        bpy.context.collection.objects.link(o)

    cam_data = bpy.data.cameras.new("VXCam")
    cam_data.lens = 35
    cam = bpy.data.objects.new("VXCam", cam_data)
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
    scene.view_settings.exposure = 0.35
    return cam


def aim(cam, loc, target):
    cam.location = Vector(loc)
    direction = Vector(target) - Vector(loc)
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def build():
    purge()
    m = mats()
    g = collection("01_Ground")
    b = collection("02_Buildings")
    p = collection("03_Props")
    c = collection("04_Cars")
    l = collection("05_Lamps")

    build_ground(m, g)

    # north row (positive Y) — street faces south
    build_building("Bld_N1", -22, 8, 10, 8, 4, m, b, m["cyan"], m["stone"])
    build_building("Bld_N2", -10, 8, 8, 7, 3, m, b, m["pink"], m["brick"])
    build_building("Bld_N3", 0, 8, 10, 8, 5, m, b, m["amber"], m["stone_dk"])
    build_building("Bld_N4", 12, 8, 9, 7, 4, m, b, m["cyan"], m["brick"])

    # south row
    build_building("Bld_S1", -22, -15, 10, 8, 3, m, b, m["pink"], m["brick"])
    build_building("Bld_S2", -10, -15, 9, 8, 5, m, b, m["cyan"], m["stone"])
    build_building("Bld_S3", 1, -15, 10, 8, 4, m, b, m["amber"], m["stone_dk"])
    build_building("Bld_S4", 13, -14, 8, 7, 3, m, b, m["pink"], m["brick"])

    for i, x in enumerate([-18, -8, 2, 12, 20]):
        build_lamp(f"LampN_{i}", x, 5, m, l, facing=-1)
        build_lamp(f"LampS_{i}", x + 2, -5, m, l, facing=1)

    build_car("Car_Cyan", -6, 1, m, c, m["car_cyan"], wreck=True)
    build_car("Car_Pink", 4, -3, m, c, m["car_pink"], wreck=False)
    build_car("Car_Amber", 14, 0, m, c, m["car_amber"], wreck=True)

    build_props(m, p)
    cam = setup_world_cam()

    out = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\neon-street-block"
    shots = [
        ("voxel_iso", (-14, -14, 16), (0, 0, 3)),
        ("voxel_street", (-12, -2, 5), (6, 0, 2)),
        ("voxel_top", (0, 0, 28), (0, 0.001, 0)),
    ]
    scene = bpy.context.scene
    for name, loc, target in shots:
        if name == "voxel_top":
            cam.location = Vector(loc)
            cam.rotation_euler = Euler((0, 0, 0))
        else:
            aim(cam, loc, target)
        scene.render.filepath = out + "\\" + name
        bpy.ops.render.render(write_still=True)
        print("SHOT", name)

    aim(cam, (-14, -14, 16), (0, 0, 3))
    blend = out + r"\neon_voxel_street.blend"
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    print("VOXEL_STREET_READY", len(bpy.context.scene.objects), blend)


if __name__ == "__main__":
    build()
