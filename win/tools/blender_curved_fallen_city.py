"""Fallen city with curved roads: Bezier paths -> road ribbons -> roadside buildings."""
import bpy
import bmesh
import math
import random
from mathutils import Vector, Euler, Matrix

RNG = random.Random(77)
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
        "ground": mat("CV_Ground", (0.07, 0.09, 0.11), roughness=0.95),
        "asphalt": mat("CV_Asphalt", (0.10, 0.11, 0.14), roughness=0.92),
        "sidewalk": mat("CV_Sidewalk", (0.30, 0.33, 0.38), roughness=0.88),
        "lane": mat("CV_Lane", (0.85, 0.78, 0.28), roughness=0.5),
        "build_a": mat("CV_BuildA", (0.22, 0.28, 0.38), roughness=0.68, metallic=0.08),
        "build_b": mat("CV_BuildB", (0.34, 0.22, 0.34), roughness=0.65),
        "build_c": mat("CV_BuildC", (0.18, 0.30, 0.28), roughness=0.72),
        "build_d": mat("CV_BuildD", (0.28, 0.26, 0.24), roughness=0.7),
        "build_ruin": mat("CV_BuildRuin", (0.26, 0.24, 0.22), roughness=0.9),
        "concrete": mat("CV_Concrete", (0.40, 0.41, 0.43), roughness=0.9),
        "metal": mat("CV_Metal", (0.42, 0.45, 0.48), roughness=0.38, metallic=0.75),
        "rust": mat("CV_Rust", (0.42, 0.18, 0.08), roughness=0.85, metallic=0.2),
        "glass": mat("CV_Glass", (0.22, 0.40, 0.52), roughness=0.22),
        "glass_lit": mat("CV_GlassLit", (0.32, 0.50, 0.60), emission=(0.4, 0.7, 0.9), strength=0.18, roughness=0.28),
        "glass_dead": mat("CV_GlassDead", (0.08, 0.09, 0.10), roughness=0.35),
        "sign_cyan": mat("CV_SignCyan", (0.08, 0.50, 0.55), emission=(0.15, 0.85, 0.9), strength=0.35),
        "sign_pink": mat("CV_SignPink", (0.50, 0.12, 0.36), emission=(0.9, 0.2, 0.65), strength=0.35),
        "sign_amber": mat("CV_SignAmber", (0.50, 0.32, 0.08), emission=(0.9, 0.65, 0.15), strength=0.3),
        "canopy": mat("CV_Canopy", (0.78, 0.30, 0.58), roughness=0.6),
        "canopy_torn": mat("CV_CanopyTorn", (0.45, 0.18, 0.32), roughness=0.8),
        "car_cyan": mat("CV_CarCyan", (0.12, 0.55, 0.65), roughness=0.45, metallic=0.4),
        "car_pink": mat("CV_CarPink", (0.58, 0.14, 0.30), roughness=0.45, metallic=0.35),
        "car_grey": mat("CV_CarGrey", (0.26, 0.28, 0.30), roughness=0.55, metallic=0.3),
        "tire": mat("CV_Tire", (0.05, 0.05, 0.06), roughness=0.95),
        "glass_dark": mat("CV_GlassDark", (0.06, 0.07, 0.08), roughness=0.18),
        "barrier": mat("CV_Barrier", (0.85, 0.15, 0.12), roughness=0.55),
        "crate": mat("CV_Crate", (0.45, 0.28, 0.12), roughness=0.78),
        "rubble": mat("CV_Rubble", (0.30, 0.28, 0.26), roughness=0.95),
        "lamp": mat("CV_Lamp", (0.26, 0.28, 0.32), roughness=0.42, metallic=0.6),
        "lamp_glow": mat("CV_LampGlow", (0.9, 0.82, 0.5), emission=(1.0, 0.9, 0.6), strength=0.55),
        "lamp_dead": mat("CV_LampDead", (0.12, 0.12, 0.13), roughness=0.7),
        "paint_c": mat("CV_PaintC", (0.18, 0.75, 0.82), roughness=0.6),
        "paint_p": mat("CV_PaintP", (0.82, 0.22, 0.62), roughness=0.6),
        "moon": mat("CV_Moon", (0.72, 0.76, 0.88), emission=(0.75, 0.8, 0.92), strength=0.6, roughness=0.95),
        "halo": mat("CV_Halo", (0.35, 0.45, 0.7), emission=(0.4, 0.5, 0.8), strength=0.1, roughness=1.0),
    }


# ---------- curve network ----------

def make_bezier(name, points, col, resolution=24):
    """points: list of Vector (x,y,z). Auto-handle for smooth curves."""
    curve = bpy.data.curves.new(name, type="CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = resolution
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for i, p in enumerate(points):
        bp = spline.bezier_points[i]
        bp.co = Vector(p)
        bp.handle_left_type = "AUTO"
        bp.handle_right_type = "AUTO"
    obj = bpy.data.objects.new(name, curve)
    col.objects.link(obj)
    return obj


def sample_curve(curve_obj, step=4.0):
    """Return list of (pos, tangent) along curve in world space, approx every step metres."""
    mw = curve_obj.matrix_world
    curve = curve_obj.data
    samples = []
    for spline in curve.splines:
        # denser eval via Blender length estimate
        res = max(8, int(spline.calc_length() / max(0.5, step)) + 1) if hasattr(spline, "calc_length") else 40
        # Bezier: use evaluated points
        # Fallback: sample bezier analytically
        pts = spline.bezier_points
        nseg = len(pts) - 1
        if nseg < 1:
            continue
        # approximate total length
        total = 0.0
        seglens = []
        for i in range(nseg):
            a, b = pts[i].co, pts[i + 1].co
            d = (b - a).length
            seglens.append(max(d, 0.01))
            total += seglens[-1]
        count = max(2, int(total / step) + 1)
        for k in range(count + 1):
            t = k / count
            # find segment
            dist = t * total
            acc = 0.0
            seg = nseg - 1
            local = 1.0
            for i, sl in enumerate(seglens):
                if acc + sl >= dist:
                    seg = i
                    local = (dist - acc) / sl
                    break
                acc += sl
            p0 = pts[seg].co
            h0 = pts[seg].handle_right
            h1 = pts[seg + 1].handle_left
            p1 = pts[seg + 1].co
            u = local
            # cubic bezier
            pos = (
                (1 - u) ** 3 * p0
                + 3 * (1 - u) ** 2 * u * h0
                + 3 * (1 - u) * u ** 2 * h1
                + u ** 3 * p1
            )
            # derivative for tangent
            tan = (
                3 * (1 - u) ** 2 * (h0 - p0)
                + 6 * (1 - u) * u * (h1 - h0)
                + 3 * u ** 2 * (p1 - h1)
            )
            if tan.length < 1e-6:
                tan = p1 - p0
            tan.normalize()
            samples.append((mw @ pos, (mw.to_3x3() @ tan).normalized()))
    return samples


def ribbon_mesh(name, samples, half_width, z, material, col):
    """Build a flat road ribbon from (pos, tangent) samples."""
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
        left.z = z
        right.z = z
        verts.append(left)
        verts.append(right)
        if i > 0:
            a = (i - 1) * 2
            b = a + 1
            c = i * 2 + 1
            d = i * 2
            faces.append((a, b, c, d))
    mesh = bpy.data.meshes.new(name + "_M")
    mesh.from_pydata([(v.x, v.y, v.z) for v in verts], [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    if material is not None:
        obj.data.materials.append(material)
    col.objects.link(obj)
    return obj


def lane_dashes(samples, m, col, tag, spacing=10.0):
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
            box(f"{tag}_Lane_{n}", (2.0, 0.22, 0.03), (pos.x, pos.y, 0.09), rot=(0, 0, yaw), material=m["lane"], col=col)
            n += 1


def build_road_network(m, col_curves, col_roads):
    """Author curved arterials + connectors; expand to asphalt + sidewalk ribbons."""
    roads = []  # list of dicts: samples, width, name

    # Main winding arterial A: west-east S-curve
    a_pts = [
        Vector((-CITY_R, -40, 0)),
        Vector((-120, -90, 0)),
        Vector((-40, -20, 0)),
        Vector((30, 50, 0)),
        Vector((110, 20, 0)),
        Vector((CITY_R, 60, 0)),
    ]
    # Arterial B: south-north with bends
    b_pts = [
        Vector((-30, -CITY_R, 0)),
        Vector((40, -130, 0)),
        Vector((-20, -40, 0)),
        Vector((25, 50, 0)),
        Vector((-35, 130, 0)),
        Vector((20, CITY_R, 0)),
    ]
    # Arterial C: diagonal arc
    c_pts = [
        Vector((-CITY_R, 120, 0)),
        Vector((-80, 40, 0)),
        Vector((0, -10, 0)),
        Vector((90, -70, 0)),
        Vector((CITY_R, -130, 0)),
    ]
    # Ring-ish oval (broken)
    ring = []
    for i in range(10):
        ang = i / 10 * math.tau
        rx = 95 + 18 * math.sin(ang * 2)
        ry = 70 + 12 * math.cos(ang * 3)
        ring.append(Vector((rx * math.cos(ang), ry * math.sin(ang), 0)))
    ring.append(ring[0].copy())

    # Secondary connectors (shorter curves)
    connectors = [
        [Vector((-150, 80, 0)), Vector((-90, 30, 0)), Vector((-50, -40, 0)), Vector((-10, -90, 0))],
        [Vector((60, 140, 0)), Vector((100, 80, 0)), Vector((140, 10, 0)), Vector((160, -60, 0))],
        [Vector((-160, -100, 0)), Vector((-100, -60, 0)), Vector((-60, 10, 0)), Vector((-20, 70, 0))],
        [Vector((40, -160, 0)), Vector((0, -100, 0)), Vector((-50, -50, 0)), Vector((-100, 0, 0))],
        [Vector((120, 100, 0)), Vector((60, 60, 0)), Vector((10, 20, 0)), Vector((-40, -30, 0))],
        [Vector((-70, 160, 0)), Vector((-20, 100, 0)), Vector((40, 40, 0)), Vector((80, -20, 0))],
        [Vector((150, -40, 0)), Vector((90, 0, 0)), Vector((30, 60, 0)), Vector((-20, 110, 0))],
        [Vector((-130, 0, 0)), Vector((-80, -50, 0)), Vector((-20, -80, 0)), Vector((50, -120, 0))],
    ]

    specs = [
        ("Arterial_A", a_pts, 11.0),
        ("Arterial_B", b_pts, 11.0),
        ("Arterial_C", c_pts, 10.0),
        ("Ring", ring, 9.0),
    ]
    for i, pts in enumerate(connectors):
        specs.append((f"Conn_{i}", pts, 7.5))

    for name, pts, width in specs:
        curve = make_bezier(name, pts, col_curves)
        samples = sample_curve(curve, step=3.5)
        if len(samples) < 3:
            continue
        # asphalt
        ribbon_mesh(f"{name}_Road", samples, width * 0.5, 0.04, m["asphalt"], col_roads)
        # sidewalks as slightly raised wider ribbons offset? simpler: wider ribbon underneath sidewalk color edges via two thin ribbons
        # left / right sidewalk strips
        sw = 2.8
        left_samples = []
        right_samples = []
        for pos, tan in samples:
            side = Vector((-tan.y, tan.x, 0.0))
            if side.length < 1e-6:
                side = Vector((1, 0, 0))
            side.normalize()
            # sidewalk centerline offset
            left_samples.append((pos + side * (width * 0.5 + sw * 0.5), tan))
            right_samples.append((pos - side * (width * 0.5 + sw * 0.5), tan))
        ribbon_mesh(f"{name}_SW_L", left_samples, sw * 0.5, 0.07, m["sidewalk"], col_roads)
        ribbon_mesh(f"{name}_SW_R", right_samples, sw * 0.5, 0.07, m["sidewalk"], col_roads)
        if width >= 9.0:
            lane_dashes(samples, m, col_roads, name, spacing=12.0)
        roads.append({"name": name, "samples": samples, "width": width, "sw": sw})

    # hide curves (keep for edit) — or leave visible as thin guides
    for obj in col_curves.objects:
        obj.hide_render = True
        obj.hide_viewport = True
    return roads


# ---------- buildings along roads ----------

def build_building(name, loc, yaw, footprint, height, m, col, ruin=0.0, detail=True):
    root = empty(name, loc, col)
    root.rotation_euler = Euler((0, 0, yaw))
    sx, sy = footprint
    live_h = height * (1.0 - 0.35 * ruin)
    body = m["build_ruin"] if ruin > 0.55 else RNG.choice([m["build_a"], m["build_b"], m["build_c"], m["build_d"]])
    box(f"{name}_Body", (sx, sy, live_h), (0, 0, live_h * 0.5), material=body, col=col, parent=root)
    if ruin < 0.75:
        box(f"{name}_Ledge", (sx + 0.2, sy + 0.2, 0.18), (0, 0, live_h + 0.05), material=m["concrete"], col=col, parent=root)
    if ruin > 0.25:
        box(
            f"{name}_RuinTop",
            (sx * RNG.uniform(0.35, 0.7), sy * RNG.uniform(0.35, 0.7), max(1.0, height * 0.12)),
            (RNG.uniform(-sx * 0.15, sx * 0.15), RNG.uniform(-sy * 0.15, sy * 0.15), live_h + 0.6),
            rot=(RNG.uniform(-0.25, 0.25), RNG.uniform(-0.2, 0.2), RNG.uniform(-0.4, 0.4)),
            material=m["rubble"],
            col=col,
            parent=root,
        )
    if ruin > 0.4:
        box(f"{name}_Scar", (sx * 0.3, sy * 0.18, live_h * 0.4), (sx * 0.3, -sy * 0.4, live_h * 0.3), material=m["rust"], col=col, parent=root)

    if detail:
        face_y = -sy / 2 - 0.1
        floors = max(2, int(live_h / 3.2))
        cols = max(2, int(sx / 2.4))
        usable_w = sx - 1.0
        cell_w = usable_w / cols
        cell_h = max(1.3, (live_h - 1.5) / floors)
        for r in range(floors):
            for c in range(cols):
                if RNG.random() < 0.38 + ruin * 0.35:
                    continue
                lx = -usable_w / 2 + cell_w / 2 + c * cell_w
                lz = 1.15 + cell_h / 2 + r * cell_h
                if lz > live_h - 0.35:
                    continue
                gm = m["glass_dead"] if (ruin > 0.5 and RNG.random() < 0.5) else (m["glass_lit"] if RNG.random() < 0.1 else m["glass"])
                box(f"{name}_W_{r}_{c}", (cell_w * 0.42, 0.07, cell_h * 0.4), (lx, face_y, lz), material=gm, col=col, parent=root)
        box(f"{name}_Door", (1.15, 0.1, 1.95), (0, face_y, 1.0), material=m["metal"], col=col, parent=root)
        if ruin < 0.7:
            cm = m["canopy_torn"] if ruin > 0.3 else m["canopy"]
            box(f"{name}_Canopy", (min(sx * 0.6, 4.2), 0.8, 0.1), (0, face_y - 0.45, 2.65), material=cm, col=col, parent=root)
        if RNG.random() < 0.18 and ruin < 0.6:
            sm = RNG.choice([m["sign_cyan"], m["sign_pink"], m["sign_amber"]])
            box(f"{name}_Sign", (min(2.6, sx * 0.38), 0.1, 0.5), (0, face_y - 0.12, 3.3), material=sm, col=col, parent=root)
        elif RNG.random() < 0.3:
            box(f"{name}_SignDead", (min(2.2, sx * 0.32), 0.08, 0.4), (0, face_y - 0.12, 3.2), rot=(0.05, 0, RNG.uniform(-0.3, 0.3)), material=m["rust"], col=col, parent=root)
    return root


def occupied_too_close(pos, occupied, min_dist):
    x, y = pos.x, pos.y
    cell = (int(x // min_dist), int(y // min_dist))
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for ox, oy in occupied.get((cell[0] + dx, cell[1] + dy), ()):
                if (x - ox) ** 2 + (y - oy) ** 2 < min_dist * min_dist:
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
        samples = road["samples"]
        half = road["width"] * 0.5
        sw = road["sw"]
        # spacing along road depends on road size
        spacing = 13.0 if road["width"] >= 9 else 11.0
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
            yaw = math.atan2(tan.y, tan.x) + math.pi / 2  # face road

            for sign in (1.0, -1.0):
                if RNG.random() < 0.16:
                    # empty ruined lot
                    lot = pos + side * sign * (half + sw + RNG.uniform(4, 8))
                    if abs(lot.x) > CITY_R - 8 or abs(lot.y) > CITY_R - 8:
                        continue
                    if occupied_too_close(lot, occupied, min_dist):
                        continue
                    box(f"LotRubble_{count}", (RNG.uniform(3, 7), RNG.uniform(3, 6), RNG.uniform(0.4, 1.6)), (lot.x, lot.y, 0.35), rot=(0.05, 0, RNG.uniform(0, 3)), material=m["rubble"], col=col)
                    register_occ(lot, occupied, min_dist)
                    count += 1
                    continue

                depth = RNG.uniform(6, 14)
                lot = pos + side * sign * (half + sw + depth * 0.55 + RNG.uniform(0.5, 2.0))
                # jitter along tangent
                lot = lot + tan * RNG.uniform(-3.0, 3.0)
                if abs(lot.x) > CITY_R - 10 or abs(lot.y) > CITY_R - 10:
                    continue
                if occupied_too_close(lot, occupied, min_dist):
                    continue

                if RNG.random() < 0.22:
                    sx, sy, h = RNG.uniform(10, 16), RNG.uniform(9, 14), RNG.uniform(18, 40)
                elif RNG.random() < 0.5:
                    sx, sy, h = RNG.uniform(7, 11), RNG.uniform(6, 10), RNG.uniform(10, 20)
                else:
                    sx, sy, h = RNG.uniform(5, 8), RNG.uniform(5, 8), RNG.uniform(6, 13)

                dist = lot.length
                ruin = min(0.92, RNG.uniform(0.12, 0.5) + max(0.0, 1.0 - dist / (CITY_R * 0.95)) * 0.4)
                face_yaw = math.atan2((-side * sign).y, (-side * sign).x)  # face toward road
                # building local -Y is facade; root yaw should orient -Y toward road
                # local -Y in world after yaw: (sin(yaw), -cos(yaw)) roughly...
                # Easier: yaw so local -Y aligns with -sign*side (toward road)
                toward = -side * sign
                yaw_b = math.atan2(toward.x, -toward.y)  # maps local -Y to toward
                if ruin > 0.55 and RNG.random() < 0.2:
                    yaw_b += RNG.uniform(-0.12, 0.12)

                detail = dist < CITY_R * 0.8 and h > 7
                build_building(f"Bld_{count}", (lot.x, lot.y, 0), yaw_b, (sx, sy), h, m, col, ruin=ruin, detail=detail)
                register_occ(lot, occupied, min_dist)
                count += 1

                # occasional second row further back
                if RNG.random() < 0.35:
                    lot2 = pos + side * sign * (half + sw + depth + RNG.uniform(8, 14))
                    lot2 = lot2 + tan * RNG.uniform(-2, 2)
                    if abs(lot2.x) < CITY_R - 12 and abs(lot2.y) < CITY_R - 12 and not occupied_too_close(lot2, occupied, min_dist):
                        sx2, sy2, h2 = RNG.uniform(5, 10), RNG.uniform(5, 9), RNG.uniform(6, 16)
                        ruin2 = min(0.9, ruin + RNG.uniform(0, 0.2))
                        build_building(f"Bld_{count}", (lot2.x, lot2.y, 0), yaw_b, (sx2, sy2), h2, m, col, ruin=ruin2, detail=False)
                        register_occ(lot2, occupied, min_dist)
                        count += 1
    return count


def scatter_along_roads(roads, m, col_cars, col_lamps, col_props):
    cars = lamps = props = 0
    for road in roads:
        samples = road["samples"]
        half = road["width"] * 0.5
        acc = 0.0
        last = None
        for pos, tan in samples:
            if last is None:
                last = pos
                continue
            acc += (pos - last).length
            last = pos
            side = Vector((-tan.y, tan.x, 0.0))
            if side.length < 1e-6:
                continue
            side.normalize()
            yaw = math.atan2(tan.y, tan.x)

            if acc >= 26:
                # lamp pair
                for s in (1, -1):
                    if RNG.random() < 0.7:
                        lit = RNG.random() < 0.3
                        lp = pos + side * s * (half + 1.3)
                        root = empty(f"Lamp_{lamps}", (lp.x, lp.y, 0), col_lamps)
                        root.rotation_euler = Euler((0, 0, yaw + (0 if s > 0 else math.pi)))
                        cyl(f"Lamp_{lamps}_P", 0.07, 4.0, (0, 0, 2), material=m["lamp"], col=col_lamps, parent=root)
                        box(f"Lamp_{lamps}_A", (1.0, 0.1, 0.1), (0.4, 0, 3.95), material=m["lamp"], col=col_lamps, parent=root)
                        box(f"Lamp_{lamps}_H", (0.45, 0.28, 0.14), (0.9, 0, 3.85), material=m["metal"], col=col_lamps, parent=root)
                        box(f"Lamp_{lamps}_G", (0.35, 0.2, 0.05), (0.9, 0, 3.76), material=m["lamp_glow"] if lit else m["lamp_dead"], col=col_lamps, parent=root)
                        lamps += 1
                acc = 0.0

            if RNG.random() < 0.04:
                # wreck on road
                cp = pos + side * RNG.uniform(-half * 0.35, half * 0.35)
                root = empty(f"Car_{cars}", (cp.x, cp.y, 0), col_cars)
                body = RNG.choice([m["car_cyan"], m["car_pink"], m["car_grey"]])
                crushed = RNG.random() < 0.6
                box(f"Car_{cars}_B", (3.9, 1.65, 0.5 if crushed else 0.78), (0, 0, 0.45), material=body, col=col_cars, parent=root)
                box(f"Car_{cars}_C", (1.85, 1.55, 0.3 if crushed else 0.58), (-0.15, 0, 0.85 if crushed else 1.0), material=m["glass_dark"], col=col_cars, parent=root)
                if crushed:
                    box(f"Car_{cars}_D", (1.0, 1.4, 0.28), (1.1, 0.1, 0.48), rot=(0.2, 0.1, 0.1), material=m["rust"], col=col_cars, parent=root)
                root.rotation_euler = Euler((0, 0, yaw + RNG.uniform(-0.5, 0.5)))
                cars += 1

            if RNG.random() < 0.025:
                rp = pos + side * RNG.choice([-1, 1]) * (half + RNG.uniform(2, 5))
                box(f"Rubble_{props}", (RNG.uniform(1.2, 2.4), RNG.uniform(0.8, 1.6), RNG.uniform(0.4, 1.1)), (rp.x, rp.y, 0.3), rot=(0.1, 0, RNG.uniform(0, 3)), material=m["rubble"], col=col_props)
                props += 1
                if RNG.random() < 0.4:
                    box(f"Barrier_{props}", (1.15, 0.4, 0.75), (rp.x + 1.5, rp.y, 0.38), material=m["barrier"], col=col_props)
                    props += 1
    return cars, lamps, props


def setup_world_moon_cam(m, col_sky):
    box("Terrain", (CITY_R * 2.4, CITY_R * 2.4, 0.5), (0, 0, -0.3), material=m["ground"], col=collection("01_Ground"))

    moon_loc = Vector((130, -170, 115))
    mesh = bpy.data.meshes.new("Moon_M")
    moon = bpy.data.objects.new("Moon", mesh)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=8)
    bm.to_mesh(mesh)
    bm.free()
    moon.location = moon_loc
    moon.data.materials.append(m["moon"])
    moon.visible_shadow = False
    col_sky.objects.link(moon)

    sun = bpy.data.lights.new("MoonlightData", type="SUN")
    sun.energy = 2.8
    sun.color = (0.58, 0.70, 0.95)
    if hasattr(sun, "angle"):
        sun.angle = 0.04
    moonlight = bpy.data.objects.new("Moonlight", sun)
    moonlight.location = moon_loc
    moonlight.rotation_euler = (Vector((0, 0, 10)) - moon_loc).to_track_quat("-Z", "Y").to_euler()
    col_sky.objects.link(moonlight)

    world = bpy.context.scene.world or bpy.data.worlds.new("CVWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (0.03, 0.04, 0.09, 1.0)
    bg.inputs["Strength"].default_value = 0.4
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

    for name, loc, color, energy in [
        ("FillCool", (-50, 40, 55), (0.5, 0.65, 0.9), 110),
        ("FillWarm", (40, -50, 40), (0.7, 0.55, 0.45), 50),
    ]:
        data = bpy.data.lights.new(name + "D", type="AREA")
        data.energy = energy
        data.color = color
        data.size = 22
        o = bpy.data.objects.new(name, data)
        o.location = loc
        o.rotation_euler = Euler((math.radians(50), 0, 0))
        bpy.context.collection.objects.link(o)

    cam_data = bpy.data.cameras.new("CVCam")
    cam_data.lens = 28
    cam = bpy.data.objects.new("CVCam", cam_data)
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
    scene.view_settings.exposure = 0.25
    return cam


def aim(cam, loc, target):
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def build():
    purge()
    m = make_mats()
    col_g = collection("01_Ground")
    col_roads = collection("02_Roads")
    col_curves = collection("02b_Curves")
    col_b = collection("03_Buildings")
    col_p = collection("04_Props")
    col_c = collection("05_Cars")
    col_l = collection("06_Lamps")
    col_s = collection("07_Sky")

    print("curves -> roads...")
    roads = build_road_network(m, col_curves, col_roads)
    print("roads", len(roads))
    print("buildings along roads...")
    n_b = place_buildings_along_roads(roads, m, col_b)
    print("buildings", n_b)
    cars, lamps, props = scatter_along_roads(roads, m, col_c, col_l, col_p)
    cam = setup_world_moon_cam(m, col_s)

    out = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\neon-street-block"
    scene = bpy.context.scene
    for name, loc, target in [
        ("curve_aerial", (-200, -170, 150), (10, 0, 5)),
        ("curve_street", (-40, -30, 6), (40, 20, 5)),
        ("curve_follow", (0, -90, 35), (20, 40, 5)),
        ("curve_moon", (-70, 90, 45), (120, -150, 100)),
    ]:
        aim(cam, loc, target)
        scene.camera = cam
        scene.render.filepath = out + "\\" + name
        bpy.ops.render.render(write_still=True)
        print("SHOT", name)

    aim(cam, (-200, -170, 150), (10, 0, 5))
    blend = out + r"\fallen_city_curved.blend"
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    print("CURVED_CITY_READY", {
        "roads": len(roads),
        "buildings": n_b,
        "cars": cars,
        "lamps": lamps,
        "props": props,
        "objects": len(bpy.context.scene.objects),
        "blend": blend,
    })


if __name__ == "__main__":
    build()
