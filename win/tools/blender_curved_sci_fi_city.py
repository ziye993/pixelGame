"""Curved sci-fi fallen city: terrain relief, ground roads from Bezier, elevated skyways."""
import bpy
import bmesh
import math
import random
from mathutils import Vector, Euler, noise

RNG = random.Random(91)
CITY_R = 210.0


def purge():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.lights, bpy.data.cameras):
        for item in list(block):
            block.remove(item)


def mat(name, color, emission=None, strength=0.0, roughness=0.65, metallic=0.05):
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
    o.empty_display_size = 0.4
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


def cyl(name, radius, depth, loc, rot=(0, 0, 0), material=None, col=None, parent=None, verts=8):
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
        "ground": mat("SF_Ground", (0.08, 0.12, 0.14), roughness=0.95),
        "ground_hi": mat("SF_GroundHi", (0.12, 0.18, 0.16), roughness=0.9),
        "asphalt": mat("SF_Asphalt", (0.09, 0.10, 0.13), roughness=0.92),
        "sidewalk": mat("SF_Sidewalk", (0.28, 0.32, 0.38), roughness=0.88),
        "lane": mat("SF_Lane", (0.85, 0.78, 0.28), roughness=0.5),
        "deck": mat("SF_Deck", (0.18, 0.22, 0.28), roughness=0.45, metallic=0.55),
        "deck_edge": mat("SF_DeckEdge", (0.08, 0.45, 0.55), emission=(0.15, 0.85, 0.95), strength=0.45, roughness=0.35, metallic=0.4),
        "pillar": mat("SF_Pillar", (0.25, 0.28, 0.34), roughness=0.4, metallic=0.65),
        "rail": mat("SF_Rail", (0.55, 0.15, 0.45), emission=(0.9, 0.25, 0.75), strength=0.35, roughness=0.4, metallic=0.5),
        "build_a": mat("SF_BuildA", (0.20, 0.28, 0.40), roughness=0.55, metallic=0.25),
        "build_b": mat("SF_BuildB", (0.32, 0.18, 0.36), roughness=0.55, metallic=0.2),
        "build_c": mat("SF_BuildC", (0.14, 0.30, 0.30), roughness=0.6, metallic=0.22),
        "build_d": mat("SF_BuildD", (0.24, 0.26, 0.30), roughness=0.58, metallic=0.3),
        "build_ruin": mat("SF_BuildRuin", (0.24, 0.22, 0.22), roughness=0.88),
        "concrete": mat("SF_Concrete", (0.38, 0.40, 0.44), roughness=0.88),
        "metal": mat("SF_Metal", (0.40, 0.45, 0.52), roughness=0.32, metallic=0.8),
        "rust": mat("SF_Rust", (0.42, 0.18, 0.08), roughness=0.85, metallic=0.25),
        "glass": mat("SF_Glass", (0.18, 0.42, 0.58), roughness=0.18, metallic=0.15),
        "glass_lit": mat("SF_GlassLit", (0.28, 0.55, 0.68), emission=(0.35, 0.75, 0.95), strength=0.22, roughness=0.25),
        "glass_dead": mat("SF_GlassDead", (0.07, 0.08, 0.1), roughness=0.4),
        "sign_cyan": mat("SF_SignCyan", (0.08, 0.48, 0.55), emission=(0.15, 0.9, 0.95), strength=0.4),
        "sign_pink": mat("SF_SignPink", (0.48, 0.1, 0.38), emission=(0.95, 0.2, 0.7), strength=0.4),
        "sign_amber": mat("SF_SignAmber", (0.48, 0.32, 0.08), emission=(0.95, 0.7, 0.15), strength=0.35),
        "canopy": mat("SF_Canopy", (0.7, 0.25, 0.6), roughness=0.55, metallic=0.15),
        "canopy_torn": mat("SF_CanopyTorn", (0.4, 0.15, 0.3), roughness=0.8),
        "car_cyan": mat("SF_CarCyan", (0.1, 0.55, 0.7), roughness=0.35, metallic=0.55),
        "car_pink": mat("SF_CarPink", (0.6, 0.12, 0.35), roughness=0.35, metallic=0.5),
        "car_grey": mat("SF_CarGrey", (0.28, 0.32, 0.36), roughness=0.4, metallic=0.45),
        "tire": mat("SF_Tire", (0.05, 0.05, 0.06), roughness=0.95),
        "glass_dark": mat("SF_GlassDark", (0.05, 0.07, 0.09), roughness=0.15),
        "barrier": mat("SF_Barrier", (0.85, 0.15, 0.12), roughness=0.55),
        "crate": mat("SF_Crate", (0.4, 0.28, 0.14), roughness=0.75),
        "rubble": mat("SF_Rubble", (0.28, 0.26, 0.24), roughness=0.95),
        "lamp": mat("SF_Lamp", (0.22, 0.26, 0.32), roughness=0.35, metallic=0.7),
        "lamp_glow": mat("SF_LampGlow", (0.7, 0.9, 1.0), emission=(0.6, 0.9, 1.0), strength=0.7),
        "lamp_dead": mat("SF_LampDead", (0.1, 0.1, 0.12), roughness=0.7),
        "moon": mat("SF_Moon", (0.72, 0.76, 0.88), emission=(0.75, 0.8, 0.92), strength=0.55, roughness=0.95),
        "holo": mat("SF_Holo", (0.1, 0.6, 0.7), emission=(0.2, 0.95, 1.0), strength=0.55, roughness=0.3),
    }


def terrain_height(x, y):
    """Gentle hills + terraces, metres."""
    # Blender noise expects Vector; scale for city-sized features
    p1 = Vector((x * 0.008, y * 0.008, 0.2))
    p2 = Vector((x * 0.02 + 3.1, y * 0.02 - 1.7, 1.4))
    h = noise.noise(p1) * 7.5 + noise.noise(p2) * 2.8
    # soft bowl so edges rise a bit
    r = math.hypot(x, y) / CITY_R
    h += (r * r) * 3.5
    return h


def make_terrain(m, col):
    """Displaced grid mesh for visible relief."""
    res = 72
    size = CITY_R * 2.3
    step = size / res
    origin = -size * 0.5
    verts = []
    faces = []
    for j in range(res + 1):
        for i in range(res + 1):
            x = origin + i * step
            y = origin + j * step
            z = terrain_height(x, y) - 0.35
            verts.append((x, y, z))
    for j in range(res):
        for i in range(res):
            a = j * (res + 1) + i
            b = a + 1
            c = a + (res + 1) + 1
            d = a + (res + 1)
            faces.append((a, b, c, d))
    mesh = bpy.data.meshes.new("Terrain_M")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new("Terrain", mesh)
    obj.data.materials.append(m["ground"])
    col.objects.link(obj)
    return obj


def make_bezier(name, points, col, resolution=20):
    curve = bpy.data.curves.new(name, type="CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = resolution
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for i, p in enumerate(points):
        bp = spline.bezier_points[i]
        bp.co = Vector((p.x, p.y, p.z if len(p) > 2 else 0.0))
        bp.handle_left_type = "AUTO"
        bp.handle_right_type = "AUTO"
    obj = bpy.data.objects.new(name, curve)
    col.objects.link(obj)
    return obj


def sample_curve_xy(curve_obj, step=3.5):
    mw = curve_obj.matrix_world
    samples = []
    for spline in curve_obj.data.splines:
        pts = spline.bezier_points
        nseg = len(pts) - 1
        if nseg < 1:
            continue
        seglens = []
        total = 0.0
        for i in range(nseg):
            d = (pts[i + 1].co - pts[i].co).length
            seglens.append(max(d, 0.01))
            total += seglens[-1]
        count = max(2, int(total / step) + 1)
        for k in range(count + 1):
            dist = (k / count) * total
            acc = 0.0
            seg = nseg - 1
            local = 1.0
            for i, sl in enumerate(seglens):
                if acc + sl >= dist:
                    seg = i
                    local = (dist - acc) / sl
                    break
                acc += sl
            p0, h0 = pts[seg].co, pts[seg].handle_right
            h1, p1 = pts[seg + 1].handle_left, pts[seg + 1].co
            u = local
            pos = (1 - u) ** 3 * p0 + 3 * (1 - u) ** 2 * u * h0 + 3 * (1 - u) * u ** 2 * h1 + u ** 3 * p1
            tan = 3 * (1 - u) ** 2 * (h0 - p0) + 6 * (1 - u) * u * (h1 - h0) + 3 * u ** 2 * (p1 - h1)
            if tan.length < 1e-6:
                tan = p1 - p0
            tan.normalize()
            wpos = mw @ pos
            wtan = (mw.to_3x3() @ tan).normalized()
            samples.append((wpos, wtan))
    return samples


def apply_height_to_samples(samples, z_mode="terrain", z_base=0.0, follow_terrain=True):
    out = []
    for pos, tan in samples:
        p = pos.copy()
        if z_mode == "terrain":
            p.z = terrain_height(p.x, p.y) + z_base
        elif z_mode == "elevated":
            # float above terrain with gentle undulation
            p.z = terrain_height(p.x, p.y) + z_base + noise.noise(Vector((p.x * 0.01, p.y * 0.01, 4.0))) * 1.2
        else:
            p.z = z_base
        # flatten tangent to XY for ribbon sideways
        t = Vector((tan.x, tan.y, 0.0))
        if t.length < 1e-6:
            t = Vector((1, 0, 0))
        t.normalize()
        out.append((p, t))
    return out


def ribbon_mesh(name, samples, half_width, material, col, thickness=0.0):
    if len(samples) < 2:
        return None
    verts = []
    faces = []
    for i, (pos, tan) in enumerate(samples):
        side = Vector((-tan.y, tan.x, 0.0))
        if side.length < 1e-6:
            side = Vector((1, 0, 0))
        side.normalize()
        left = pos + side * half_width
        right = pos - side * half_width
        verts.append(left)
        verts.append(right)
        if i > 0:
            a = (i - 1) * 2
            faces.append((a, a + 1, i * 2 + 1, i * 2))
    mesh = bpy.data.meshes.new(name + "_M")
    mesh.from_pydata([(v.x, v.y, v.z) for v in verts], [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    if material is not None:
        obj.data.materials.append(material)
    col.objects.link(obj)
    return obj


def lane_dashes(samples, m, col, tag, spacing=12.0):
    dist = 0.0
    last = None
    n = 0
    for pos, tan in samples:
        if last is None:
            last = pos
            continue
        dist += (pos - last).length
        last = pos
        if dist >= spacing:
            dist = 0.0
            yaw = math.atan2(tan.y, tan.x)
            box(f"{tag}_Lane_{n}", (2.0, 0.22, 0.04), (pos.x, pos.y, pos.z + 0.05), rot=(0, 0, yaw), material=m["lane"], col=col)
            n += 1


def build_elevated_supports(samples, width, m, col, tag, spacing=22.0):
    dist = 0.0
    last = None
    n = 0
    for pos, tan in samples:
        if last is None:
            last = pos
            continue
        dist += (pos - last).length
        last = pos
        if dist < spacing:
            continue
        dist = 0.0
        ground_z = terrain_height(pos.x, pos.y)
        deck_z = pos.z
        h = max(2.0, deck_z - ground_z)
        # sci-fi pillar
        cyl(f"{tag}_Pillar_{n}", 0.55, h, (pos.x, pos.y, ground_z + h * 0.5), material=m["pillar"], col=col, verts=8)
        # neon collar
        cyl(f"{tag}_Collar_{n}", 0.75, 0.35, (pos.x, pos.y, deck_z - 0.4), material=m["deck_edge"], col=col, verts=10)
        # cross brace hint
        side = Vector((-tan.y, tan.x, 0.0)).normalized()
        box(
            f"{tag}_Brace_{n}",
            (width * 0.85, 0.25, 0.25),
            (pos.x, pos.y, deck_z - 1.2),
            rot=(0, 0, math.atan2(tan.y, tan.x)),
            material=m["metal"],
            col=col,
        )
        n += 1


def build_elevated_rails(samples, half_w, m, col, tag):
    left = []
    right = []
    for pos, tan in samples:
        side = Vector((-tan.y, tan.x, 0.0)).normalized()
        left.append((pos + side * (half_w + 0.15) + Vector((0, 0, 0.55)), tan))
        right.append((pos - side * (half_w + 0.15) + Vector((0, 0, 0.55)), tan))
    ribbon_mesh(f"{tag}_RailL", left, 0.12, m["rail"], col)
    ribbon_mesh(f"{tag}_RailR", right, 0.12, m["rail"], col)
    # underglow strip
    glow = [(Vector((p.x, p.y, p.z - 0.35)), t) for p, t in samples]
    ribbon_mesh(f"{tag}_Glow", glow, half_w * 0.9, m["deck_edge"], col)


def build_road_network(m, col_curves, col_roads, col_skyway):
    roads = []

    # Ground arterials (XY curves; Z from terrain)
    specs_ground = [
        ("G_A", [Vector((-CITY_R, -50, 0)), Vector((-110, -100, 0)), Vector((-30, -15, 0)), Vector((40, 55, 0)), Vector((120, 15, 0)), Vector((CITY_R, 70, 0))], 11.0),
        ("G_B", [Vector((-40, -CITY_R, 0)), Vector((50, -140, 0)), Vector((-15, -35, 0)), Vector((30, 55, 0)), Vector((-40, 140, 0)), Vector((25, CITY_R, 0))], 11.0),
        ("G_C", [Vector((-CITY_R, 130, 0)), Vector((-70, 35, 0)), Vector((5, -5, 0)), Vector((95, -80, 0)), Vector((CITY_R, -140, 0))], 10.0),
    ]
    for i, pts in enumerate([
        [Vector((-150, 90, 0)), Vector((-85, 25, 0)), Vector((-40, -55, 0)), Vector((5, -110, 0))],
        [Vector((70, 150, 0)), Vector((110, 75, 0)), Vector((150, 5, 0)), Vector((165, -70, 0))],
        [Vector((-155, -90, 0)), Vector((-95, -45, 0)), Vector((-45, 20, 0)), Vector((-5, 85, 0))],
        [Vector((45, -165, 0)), Vector((5, -95, 0)), Vector((-55, -40, 0)), Vector((-110, 10, 0))],
        [Vector((125, 95, 0)), Vector((55, 50, 0)), Vector((5, 10, 0)), Vector((-50, -35, 0))],
        [Vector((-75, 165, 0)), Vector((-15, 95, 0)), Vector((50, 35, 0)), Vector((90, -25, 0))],
    ]):
        specs_ground.append((f"G_Conn_{i}", pts, 7.5))

    # Elevated skyways — float 12~22m, futuristic loops / overpasses
    specs_elev = [
        ("E_Ring", [], 8.5, 16.0),  # filled below
        ("E_A", [Vector((-160, 40, 0)), Vector((-80, 90, 0)), Vector((10, 60, 0)), Vector((90, 100, 0)), Vector((170, 40, 0))], 8.0, 18.0),
        ("E_B", [Vector((-30, -170, 0)), Vector((40, -90, 0)), Vector((20, 0, 0)), Vector((-30, 80, 0)), Vector((20, 170, 0))], 7.5, 14.5),
        ("E_Diag", [Vector((-170, -120, 0)), Vector((-60, -40, 0)), Vector((40, 30, 0)), Vector((150, 110, 0))], 7.0, 20.0),
        ("E_Spur", [Vector((100, -150, 0)), Vector((60, -70, 0)), Vector((80, 10, 0)), Vector((40, 90, 0))], 6.5, 13.0),
    ]
    ring = []
    for i in range(12):
        ang = i / 12 * math.tau
        rx, ry = 105 + 12 * math.sin(ang * 2), 78 + 10 * math.cos(ang * 3)
        ring.append(Vector((rx * math.cos(ang), ry * math.sin(ang), 0)))
    ring.append(ring[0].copy())
    specs_elev[0] = ("E_Ring", ring, 8.5, 16.0)

    for name, pts, width in specs_ground:
        curve = make_bezier(name, pts, col_curves)
        raw = sample_curve_xy(curve, step=3.4)
        samples = apply_height_to_samples(raw, z_mode="terrain", z_base=0.12)
        ribbon_mesh(f"{name}_Road", samples, width * 0.5, m["asphalt"], col_roads)
        # sidewalks
        sw = 2.6
        left, right = [], []
        for pos, tan in samples:
            side = Vector((-tan.y, tan.x, 0.0)).normalized()
            left.append((pos + side * (width * 0.5 + sw * 0.5) + Vector((0, 0, 0.04)), tan))
            right.append((pos - side * (width * 0.5 + sw * 0.5) + Vector((0, 0, 0.04)), tan))
        ribbon_mesh(f"{name}_SW_L", left, sw * 0.5, m["sidewalk"], col_roads)
        ribbon_mesh(f"{name}_SW_R", right, sw * 0.5, m["sidewalk"], col_roads)
        if width >= 9:
            lane_dashes(samples, m, col_roads, name)
        roads.append({"name": name, "samples": samples, "width": width, "sw": sw, "kind": "ground"})

    for name, pts, width, elev in specs_elev:
        curve = make_bezier(name, pts, col_curves)
        raw = sample_curve_xy(curve, step=3.2)
        samples = apply_height_to_samples(raw, z_mode="elevated", z_base=elev)
        ribbon_mesh(f"{name}_Deck", samples, width * 0.5, m["deck"], col_skyway)
        # neon edge strips
        half = width * 0.5
        el, er = [], []
        for pos, tan in samples:
            side = Vector((-tan.y, tan.x, 0.0)).normalized()
            el.append((pos + side * half + Vector((0, 0, 0.06)), tan))
            er.append((pos - side * half + Vector((0, 0, 0.06)), tan))
        ribbon_mesh(f"{name}_EdgeL", el, 0.22, m["deck_edge"], col_skyway)
        ribbon_mesh(f"{name}_EdgeR", er, 0.22, m["deck_edge"], col_skyway)
        build_elevated_rails(samples, half, m, col_skyway, name)
        build_elevated_supports(samples, width, m, col_skyway, name, spacing=20.0 + RNG.random() * 6)
        # occasional holo billboard hanging under deck
        dist = 0.0
        last = None
        bi = 0
        for pos, tan in samples:
            if last is None:
                last = pos
                continue
            dist += (pos - last).length
            last = pos
            if dist > 55 and RNG.random() < 0.7:
                dist = 0.0
                side = Vector((-tan.y, tan.x, 0.0)).normalized()
                box(f"{name}_Holo_{bi}", (3.5, 0.12, 2.0), (pos.x + side.x * 2, pos.y + side.y * 2, pos.z - 2.2), rot=(0, 0, math.atan2(tan.y, tan.x)), material=m["holo"], col=col_skyway)
                bi += 1
        roads.append({"name": name, "samples": samples, "width": width, "sw": 1.5, "kind": "elevated"})

    for obj in col_curves.objects:
        obj.hide_render = True
        obj.hide_viewport = True
    return roads


def build_building(name, loc, yaw, footprint, height, m, col, ruin=0.0, detail=True):
    root = empty(name, loc, col)
    root.rotation_euler = Euler((0, 0, yaw))
    sx, sy = footprint
    live_h = height * (1.0 - 0.32 * ruin)
    body = m["build_ruin"] if ruin > 0.55 else RNG.choice([m["build_a"], m["build_b"], m["build_c"], m["build_d"]])
    box(f"{name}_Body", (sx, sy, live_h), (0, 0, live_h * 0.5), material=body, col=col, parent=root)
    # futuristic crown / antenna
    if ruin < 0.5 and RNG.random() < 0.45:
        box(f"{name}_Crown", (sx * 0.55, sy * 0.55, 0.35), (0, 0, live_h + 0.25), material=m["deck_edge"], col=col, parent=root)
        cyl(f"{name}_Ant", 0.08, RNG.uniform(2.0, 4.5), (sx * 0.2, 0, live_h + 2.0), material=m["metal"], col=col, parent=root, verts=6)
    elif ruin < 0.75:
        box(f"{name}_Ledge", (sx + 0.2, sy + 0.2, 0.18), (0, 0, live_h + 0.05), material=m["concrete"], col=col, parent=root)
    if ruin > 0.25:
        box(f"{name}_RuinTop", (sx * RNG.uniform(0.3, 0.65), sy * RNG.uniform(0.3, 0.65), max(1.0, height * 0.12)), (RNG.uniform(-0.2, 0.2) * sx, RNG.uniform(-0.2, 0.2) * sy, live_h + 0.55), rot=(RNG.uniform(-0.25, 0.25), RNG.uniform(-0.2, 0.2), RNG.uniform(-0.4, 0.4)), material=m["rubble"], col=col, parent=root)
    if ruin > 0.4:
        box(f"{name}_Scar", (sx * 0.28, sy * 0.16, live_h * 0.38), (sx * 0.28, -sy * 0.4, live_h * 0.28), material=m["rust"], col=col, parent=root)
    if detail:
        face_y = -sy / 2 - 0.1
        floors = max(2, int(live_h / 3.2))
        cols = max(2, int(sx / 2.4))
        usable_w = sx - 1.0
        cell_w = usable_w / cols
        cell_h = max(1.25, (live_h - 1.5) / floors)
        for r in range(floors):
            for c in range(cols):
                if RNG.random() < 0.36 + ruin * 0.35:
                    continue
                lx = -usable_w / 2 + cell_w / 2 + c * cell_w
                lz = 1.15 + cell_h / 2 + r * cell_h
                if lz > live_h - 0.35:
                    continue
                gm = m["glass_dead"] if (ruin > 0.5 and RNG.random() < 0.5) else (m["glass_lit"] if RNG.random() < 0.12 else m["glass"])
                box(f"{name}_W_{r}_{c}", (cell_w * 0.42, 0.07, cell_h * 0.4), (lx, face_y, lz), material=gm, col=col, parent=root)
        box(f"{name}_Door", (1.15, 0.1, 1.95), (0, face_y, 1.0), material=m["metal"], col=col, parent=root)
        if ruin < 0.7:
            cm = m["canopy_torn"] if ruin > 0.3 else m["canopy"]
            box(f"{name}_Canopy", (min(sx * 0.6, 4.0), 0.75, 0.1), (0, face_y - 0.42, 2.6), material=cm, col=col, parent=root)
        if RNG.random() < 0.2 and ruin < 0.55:
            sm = RNG.choice([m["sign_cyan"], m["sign_pink"], m["sign_amber"]])
            box(f"{name}_Sign", (min(2.5, sx * 0.36), 0.1, 0.48), (0, face_y - 0.12, 3.25), material=sm, col=col, parent=root)
    return root


def occupied_too_close(pos, occupied, min_dist):
    cell = (int(pos.x // min_dist), int(pos.y // min_dist))
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for ox, oy in occupied.get((cell[0] + dx, cell[1] + dy), ()):
                if (pos.x - ox) ** 2 + (pos.y - oy) ** 2 < min_dist * min_dist:
                    return True
    return False


def register_occ(pos, occupied, min_dist):
    cell = (int(pos.x // min_dist), int(pos.y // min_dist))
    occupied.setdefault(cell, []).append((pos.x, pos.y))


def place_buildings_along_roads(roads, m, col):
    occupied = {}
    count = 0
    min_dist = 12.0
    for road in roads:
        if road["kind"] != "ground":
            continue  # buildings sit on terrain beside ground roads
        samples = road["samples"]
        half = road["width"] * 0.5
        sw = road["sw"]
        spacing = 12.5 if road["width"] >= 9 else 11.0
        acc = 0.0
        last = None
        for pos, tan in samples:
            if last is None:
                last = pos
                continue
            acc += (pos - last).length
            last = pos
            if acc < spacing:
                continue
            acc = 0.0
            side = Vector((-tan.y, tan.x, 0.0))
            if side.length < 1e-6:
                continue
            side.normalize()
            for sign in (1.0, -1.0):
                if RNG.random() < 0.14:
                    lot = pos + side * sign * (half + sw + RNG.uniform(4, 8))
                    if abs(lot.x) > CITY_R - 8 or abs(lot.y) > CITY_R - 8:
                        continue
                    if occupied_too_close(lot, occupied, min_dist):
                        continue
                    gz = terrain_height(lot.x, lot.y)
                    box(f"LotRubble_{count}", (RNG.uniform(3, 7), RNG.uniform(3, 6), RNG.uniform(0.4, 1.5)), (lot.x, lot.y, gz + 0.4), rot=(0.05, 0, RNG.uniform(0, 3)), material=m["rubble"], col=col)
                    register_occ(lot, occupied, min_dist)
                    count += 1
                    continue
                depth = RNG.uniform(6, 13)
                lot = pos + side * sign * (half + sw + depth * 0.55 + RNG.uniform(0.4, 1.8))
                lot = lot + tan * RNG.uniform(-3.0, 3.0)
                if abs(lot.x) > CITY_R - 10 or abs(lot.y) > CITY_R - 10:
                    continue
                if occupied_too_close(lot, occupied, min_dist):
                    continue
                if RNG.random() < 0.22:
                    sx, sy, h = RNG.uniform(10, 16), RNG.uniform(9, 14), RNG.uniform(18, 42)
                elif RNG.random() < 0.5:
                    sx, sy, h = RNG.uniform(7, 11), RNG.uniform(6, 10), RNG.uniform(10, 22)
                else:
                    sx, sy, h = RNG.uniform(5, 8), RNG.uniform(5, 8), RNG.uniform(6, 14)
                dist = math.hypot(lot.x, lot.y)
                ruin = min(0.92, RNG.uniform(0.12, 0.5) + max(0.0, 1.0 - dist / (CITY_R * 0.95)) * 0.4)
                toward = -side * sign
                yaw_b = math.atan2(toward.x, -toward.y)
                if ruin > 0.55 and RNG.random() < 0.2:
                    yaw_b += RNG.uniform(-0.12, 0.12)
                gz = terrain_height(lot.x, lot.y)
                detail = dist < CITY_R * 0.8 and h > 7
                build_building(f"Bld_{count}", (lot.x, lot.y, gz), yaw_b, (sx, sy), h, m, col, ruin=ruin, detail=detail)
                register_occ(lot, occupied, min_dist)
                count += 1
                if RNG.random() < 0.32:
                    lot2 = pos + side * sign * (half + sw + depth + RNG.uniform(8, 13))
                    lot2 = lot2 + tan * RNG.uniform(-2, 2)
                    if abs(lot2.x) < CITY_R - 12 and abs(lot2.y) < CITY_R - 12 and not occupied_too_close(lot2, occupied, min_dist):
                        gz2 = terrain_height(lot2.x, lot2.y)
                        build_building(f"Bld_{count}", (lot2.x, lot2.y, gz2), yaw_b, (RNG.uniform(5, 10), RNG.uniform(5, 9)), RNG.uniform(6, 16), m, col, ruin=min(0.9, ruin + 0.1), detail=False)
                        register_occ(lot2, occupied, min_dist)
                        count += 1
    return count


def scatter_props(roads, m, col_cars, col_lamps, col_props):
    cars = lamps = props = 0
    for road in roads:
        samples = road["samples"]
        half = road["width"] * 0.5
        kind = road["kind"]
        acc = 0.0
        last = None
        for pos, tan in samples:
            if last is None:
                last = pos
                continue
            acc += (pos - last).length
            last = pos
            side = Vector((-tan.y, tan.x, 0.0)).normalized()
            yaw = math.atan2(tan.y, tan.x)
            if acc >= (30 if kind == "elevated" else 26):
                for s in (1, -1):
                    if RNG.random() < 0.65:
                        lit = RNG.random() < (0.45 if kind == "elevated" else 0.28)
                        lp = pos + side * s * (half + 1.2)
                        root = empty(f"Lamp_{lamps}", (lp.x, lp.y, pos.z), col_lamps)
                        root.rotation_euler = Euler((0, 0, yaw + (0 if s > 0 else math.pi)))
                        cyl(f"Lamp_{lamps}_P", 0.07, 3.6 if kind == "elevated" else 4.0, (0, 0, 1.8), material=m["lamp"], col=col_lamps, parent=root)
                        box(f"Lamp_{lamps}_A", (0.9, 0.1, 0.1), (0.35, 0, 3.5 if kind == "elevated" else 3.95), material=m["lamp"], col=col_lamps, parent=root)
                        box(f"Lamp_{lamps}_G", (0.35, 0.2, 0.05), (0.8, 0, 3.35 if kind == "elevated" else 3.76), material=m["lamp_glow"] if lit else m["lamp_dead"], col=col_lamps, parent=root)
                        lamps += 1
                acc = 0.0
            if kind == "ground" and RNG.random() < 0.035:
                cp = pos + side * RNG.uniform(-half * 0.3, half * 0.3)
                root = empty(f"Car_{cars}", (cp.x, cp.y, pos.z), col_cars)
                body = RNG.choice([m["car_cyan"], m["car_pink"], m["car_grey"]])
                crushed = RNG.random() < 0.55
                box(f"Car_{cars}_B", (3.8, 1.6, 0.48 if crushed else 0.75), (0, 0, 0.42), material=body, col=col_cars, parent=root)
                box(f"Car_{cars}_C", (1.8, 1.5, 0.28 if crushed else 0.55), (-0.15, 0, 0.8 if crushed else 0.95), material=m["glass_dark"], col=col_cars, parent=root)
                root.rotation_euler = Euler((0, 0, yaw + RNG.uniform(-0.5, 0.5)))
                cars += 1
            if kind == "elevated" and RNG.random() < 0.02:
                # abandoned hover wreck on skyway
                cp = pos + side * RNG.uniform(-half * 0.25, half * 0.25)
                root = empty(f"Hover_{cars}", (cp.x, cp.y, pos.z + 0.35), col_cars)
                box(f"Hover_{cars}_B", (3.2, 1.4, 0.55), (0, 0, 0.3), material=m["car_cyan"], col=col_cars, parent=root)
                box(f"Hover_{cars}_G", (1.6, 1.2, 0.2), (0.2, 0, 0.05), material=m["holo"], col=col_cars, parent=root)
                root.rotation_euler = Euler((0.05, 0, yaw + RNG.uniform(-0.3, 0.3)))
                cars += 1
            if kind == "ground" and RNG.random() < 0.02:
                rp = pos + side * RNG.choice([-1, 1]) * (half + RNG.uniform(2, 5))
                gz = terrain_height(rp.x, rp.y)
                box(f"Rubble_{props}", (RNG.uniform(1.2, 2.3), RNG.uniform(0.8, 1.5), RNG.uniform(0.4, 1.0)), (rp.x, rp.y, gz + 0.35), rot=(0.1, 0, RNG.uniform(0, 3)), material=m["rubble"], col=col_props)
                props += 1
    return cars, lamps, props


def setup_moon_lights_cam(m, col_sky):
    moon_loc = Vector((140, -175, 120))
    mesh = bpy.data.meshes.new("Moon_M")
    moon = bpy.data.objects.new("Moon", mesh)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=18, v_segments=12, radius=8)
    bm.to_mesh(mesh)
    bm.free()
    moon.location = moon_loc
    moon.data.materials.append(m["moon"])
    moon.visible_shadow = False
    col_sky.objects.link(moon)

    sun = bpy.data.lights.new("MoonlightData", type="SUN")
    sun.energy = 2.6
    sun.color = (0.58, 0.70, 0.95)
    if hasattr(sun, "angle"):
        sun.angle = 0.04
    moonlight = bpy.data.objects.new("Moonlight", sun)
    moonlight.location = moon_loc
    moonlight.rotation_euler = (Vector((0, 0, 15)) - moon_loc).to_track_quat("-Z", "Y").to_euler()
    col_sky.objects.link(moonlight)

    world = bpy.context.scene.world or bpy.data.worlds.new("SFWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (0.025, 0.035, 0.08, 1.0)
    bg.inputs["Strength"].default_value = 0.38
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

    for name, loc, color, energy in [
        ("FillCool", (-55, 45, 60), (0.45, 0.7, 0.95), 130),
        ("FillNeon", (50, -40, 45), (0.7, 0.35, 0.75), 70),
    ]:
        data = bpy.data.lights.new(name + "D", type="AREA")
        data.energy = energy
        data.color = color
        data.size = 24
        o = bpy.data.objects.new(name, data)
        o.location = loc
        o.rotation_euler = Euler((math.radians(50), 0, 0))
        bpy.context.collection.objects.link(o)

    cam_data = bpy.data.cameras.new("SFCam")
    cam_data.lens = 28
    cam = bpy.data.objects.new("SFCam", cam_data)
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
    scene.view_settings.exposure = 0.2
    return cam


def aim(cam, loc, target):
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def build():
    purge()
    m = make_mats()
    col_g = collection("01_Terrain")
    col_roads = collection("02_GroundRoads")
    col_curves = collection("02b_Curves")
    col_skyway = collection("03_Skyways")
    col_b = collection("04_Buildings")
    col_p = collection("05_Props")
    col_c = collection("06_Cars")
    col_l = collection("07_Lamps")
    col_s = collection("08_Sky")

    print("terrain...")
    make_terrain(m, col_g)
    print("curved roads + skyways...")
    roads = build_road_network(m, col_curves, col_roads, col_skyway)
    print("buildings...")
    n_b = place_buildings_along_roads(roads, m, col_b)
    cars, lamps, props = scatter_props(roads, m, col_c, col_l, col_p)
    cam = setup_moon_lights_cam(m, col_s)

    out = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\neon-street-block"
    scene = bpy.context.scene
    n_ground = sum(1 for r in roads if r["kind"] == "ground")
    n_elev = sum(1 for r in roads if r["kind"] == "elevated")
    for name, loc, target in [
        ("sf_aerial", (-210, -180, 160), (10, 10, 20)),
        ("sf_skyway", (-30, -40, 28), (60, 40, 22)),
        ("sf_street", (-50, -20, 8), (40, 30, 12)),
        ("sf_moon", (-80, 100, 55), (130, -160, 110)),
    ]:
        aim(cam, loc, target)
        scene.camera = cam
        scene.render.filepath = out + "\\" + name
        bpy.ops.render.render(write_still=True)
        print("SHOT", name)

    aim(cam, (-210, -180, 160), (10, 10, 20))
    blend = out + r"\fallen_city_scifi_curved.blend"
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    print("SCIFI_CURVED_READY", {
        "ground_roads": n_ground,
        "skyways": n_elev,
        "buildings": n_b,
        "cars": cars,
        "lamps": lamps,
        "props": props,
        "objects": len(bpy.context.scene.objects),
        "blend": blend,
    })


if __name__ == "__main__":
    build()
