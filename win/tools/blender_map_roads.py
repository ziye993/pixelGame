"""Generate Hangzhou-map-based terrain + road ribbons in Blender."""
import bpy
import bmesh
import math
import random
from mathutils import Vector
from mathutils.bvhtree import BVHTree

OUT_DIR = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\neon-street-block"
BLEND_PATH = OUT_DIR + r"\map_hangzhou_roads.blend"
PREVIEW_PATH = OUT_DIR + r"\map_hangzhou_roads.png"

# Map extent from ~300m scale bar: ~3.6 km E-W, ~2.4 km N-S
WORLD_W = 3600.0
WORLD_H = 2400.0
TERRAIN_RES_X = 220
TERRAIN_RES_Y = 150
RELIEF = 48.0  # meters peak-ish undulation
SEED = 56
ROAD_LIFT = 1.15  # keep ribbons clearly above terrain

# UV: (0,0)=SW bottom-left of map image, (1,1)=NE top-right
# Digitized from user satellite/map screenshot (Hangzhou Xixi / Tianmushan West area).


def uv(u, v):
    return (u * WORLD_W - WORLD_W * 0.5, v * WORLD_H - WORLD_H * 0.5)


def densify(pts, step=18.0):
    if len(pts) < 2:
        return list(pts)
    out = [pts[0]]
    for i in range(1, len(pts)):
        a = Vector((pts[i - 1][0], pts[i - 1][1], 0))
        b = Vector((pts[i][0], pts[i][1], 0))
        d = (b - a).length
        n = max(1, int(math.ceil(d / step)))
        for k in range(1, n + 1):
            t = k / n
            p = a.lerp(b, t)
            out.append((p.x, p.y))
    return out


# Major (highway / arterial) — yellow on map
MAJOR = {
    # G56 / Tianmushan West — long E-W corridor through north-central band
    "HW_G56_Tianmushan": [
        uv(0.00, 0.62), uv(0.08, 0.60), uv(0.16, 0.58), uv(0.24, 0.57),
        uv(0.32, 0.58), uv(0.40, 0.60), uv(0.48, 0.62), uv(0.56, 0.63),
        uv(0.64, 0.62), uv(0.72, 0.60), uv(0.80, 0.58), uv(0.88, 0.56),
        uv(0.96, 0.54), uv(1.00, 0.53),
    ],
    # West N-S expressway with interchange near G56
    "HW_West_NS": [
        uv(0.16, 0.02), uv(0.165, 0.12), uv(0.17, 0.22), uv(0.175, 0.32),
        uv(0.18, 0.42), uv(0.185, 0.52), uv(0.19, 0.58), uv(0.195, 0.68),
        uv(0.20, 0.78), uv(0.205, 0.88), uv(0.21, 0.98),
    ],
    # Xianfu Middle Road — central N-S arterial
    "HW_Xianfu_Middle": [
        uv(0.52, 0.02), uv(0.525, 0.12), uv(0.53, 0.22), uv(0.535, 0.32),
        uv(0.54, 0.42), uv(0.545, 0.52), uv(0.55, 0.62), uv(0.555, 0.72),
        uv(0.56, 0.82), uv(0.565, 0.92), uv(0.57, 0.99),
    ],
    # East N-S connector near right side
    "HW_East_NS": [
        uv(0.78, 0.08), uv(0.785, 0.18), uv(0.79, 0.30), uv(0.795, 0.42),
        uv(0.80, 0.54), uv(0.805, 0.66), uv(0.81, 0.78), uv(0.815, 0.90),
    ],
    # South E-W arterial
    "HW_South_EW": [
        uv(0.05, 0.22), uv(0.15, 0.21), uv(0.25, 0.20), uv(0.35, 0.205),
        uv(0.45, 0.22), uv(0.55, 0.24), uv(0.65, 0.25), uv(0.75, 0.24),
        uv(0.85, 0.22), uv(0.95, 0.20),
    ],
}

# Secondary / local streets
SECONDARY = {
    # Interchange ramps near west NS x G56
    "Ramp_W_NE": [uv(0.15, 0.50), uv(0.18, 0.54), uv(0.22, 0.57), uv(0.28, 0.58)],
    "Ramp_W_SE": [uv(0.15, 0.66), uv(0.18, 0.62), uv(0.22, 0.59), uv(0.28, 0.58)],
    "Ramp_W_NW": [uv(0.22, 0.58), uv(0.20, 0.62), uv(0.19, 0.68), uv(0.19, 0.74)],
    "Ramp_W_SW": [uv(0.22, 0.58), uv(0.20, 0.54), uv(0.185, 0.48), uv(0.18, 0.42)],
    # Grid around school / Xixi Sea west-central
    "Loc_W_Grid_N": [uv(0.28, 0.72), uv(0.34, 0.73), uv(0.40, 0.74), uv(0.46, 0.73), uv(0.50, 0.72)],
    "Loc_W_Grid_M": [uv(0.28, 0.48), uv(0.34, 0.49), uv(0.40, 0.50), uv(0.46, 0.49), uv(0.50, 0.48)],
    "Loc_W_Grid_S": [uv(0.28, 0.34), uv(0.34, 0.35), uv(0.40, 0.36), uv(0.46, 0.35), uv(0.50, 0.34)],
    "Loc_W_NS1": [uv(0.32, 0.28), uv(0.32, 0.38), uv(0.325, 0.48), uv(0.33, 0.58), uv(0.335, 0.68), uv(0.34, 0.78)],
    "Loc_W_NS2": [uv(0.40, 0.26), uv(0.40, 0.36), uv(0.405, 0.46), uv(0.41, 0.56), uv(0.415, 0.66), uv(0.42, 0.76)],
    "Loc_W_NS3": [uv(0.46, 0.24), uv(0.46, 0.34), uv(0.465, 0.44), uv(0.47, 0.54), uv(0.475, 0.64), uv(0.48, 0.74)],
    # Ring around central lake / park
    "Loc_Lake_Ring": [
        uv(0.58, 0.48), uv(0.62, 0.52), uv(0.66, 0.54), uv(0.70, 0.52),
        uv(0.72, 0.48), uv(0.70, 0.44), uv(0.66, 0.42), uv(0.62, 0.44), uv(0.58, 0.48),
    ],
    # East residential fabric
    "Loc_E_EW1": [uv(0.58, 0.70), uv(0.64, 0.71), uv(0.70, 0.72), uv(0.76, 0.71), uv(0.82, 0.70)],
    "Loc_E_EW2": [uv(0.58, 0.40), uv(0.64, 0.41), uv(0.70, 0.42), uv(0.76, 0.41), uv(0.82, 0.40)],
    "Loc_E_EW3": [uv(0.60, 0.30), uv(0.66, 0.31), uv(0.72, 0.32), uv(0.78, 0.31), uv(0.86, 0.28)],
    "Loc_E_NS1": [uv(0.64, 0.20), uv(0.645, 0.30), uv(0.65, 0.40), uv(0.655, 0.50), uv(0.66, 0.60), uv(0.665, 0.72)],
    "Loc_E_NS2": [uv(0.72, 0.18), uv(0.725, 0.28), uv(0.73, 0.38), uv(0.735, 0.48), uv(0.74, 0.58), uv(0.745, 0.70)],
    # North band connectors
    "Loc_N_EW": [uv(0.22, 0.84), uv(0.32, 0.85), uv(0.42, 0.86), uv(0.52, 0.86), uv(0.62, 0.85), uv(0.72, 0.84)],
    "Loc_N_Diag": [uv(0.30, 0.78), uv(0.38, 0.80), uv(0.46, 0.82), uv(0.54, 0.84)],
    # SW open / lower density
    "Loc_SW_Curve": [uv(0.06, 0.18), uv(0.10, 0.28), uv(0.12, 0.38), uv(0.14, 0.48)],
    "Loc_SW_EW": [uv(0.04, 0.12), uv(0.12, 0.125), uv(0.20, 0.13), uv(0.28, 0.14)],
    # SE connectors
    "Loc_SE_Curve": [uv(0.82, 0.16), uv(0.88, 0.22), uv(0.92, 0.30), uv(0.94, 0.40)],
    # Cross links to Xianfu
    "Loc_Cross_Mid": [uv(0.40, 0.58), uv(0.46, 0.59), uv(0.52, 0.60), uv(0.58, 0.59), uv(0.64, 0.58)],
    "Loc_Cross_Low": [uv(0.36, 0.28), uv(0.44, 0.29), uv(0.52, 0.30), uv(0.60, 0.29), uv(0.68, 0.28)],
}

# Approximate water basins (u,v,radius_u,radius_v) — terrain will be sunk here
WATER_BASINS = [
    (0.66, 0.48, 0.055, 0.045),  # central circular lake
    (0.70, 0.62, 0.04, 0.03),
    (0.42, 0.55, 0.035, 0.025),
    (0.35, 0.40, 0.03, 0.04),
    (0.75, 0.35, 0.045, 0.03),
    (0.88, 0.70, 0.04, 0.05),
    (0.25, 0.75, 0.03, 0.025),
]


def clear_generated():
    # Full clean map scene — kit shelf can be re-linked later.
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for col in list(bpy.data.collections):
        if col == bpy.context.scene.collection:
            continue
        bpy.data.collections.remove(col)
    for block in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.lights, bpy.data.cameras):
        for item in list(block):
            if item.users == 0:
                block.remove(item)


def ensure_col(name):
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col


def mat(name, color, emission=None, strength=0.0, roughness=0.7):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.15
    elif "Specular" in bsdf.inputs:
        bsdf.inputs["Specular"].default_value = 0.15
    if emission and strength > 0:
        emit = nt.nodes.new("ShaderNodeEmission")
        emit.inputs["Color"].default_value = (*emission, 1.0)
        emit.inputs["Strength"].default_value = strength
        mix = nt.nodes.new("ShaderNodeAddShader")
        nt.links.new(bsdf.outputs["BSDF"], mix.inputs[0])
        nt.links.new(emit.outputs["Emission"], mix.inputs[1])
        nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])
    else:
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def noise2(x, y, seed=SEED):
    # layered value noise via hash — deterministic, no deps
    def h(ix, iy):
        n = int(ix * 374761393 + iy * 668265263 + seed * 982451653) & 0x7FFFFFFF
        n = (n ^ (n >> 13)) * 1274126177
        return ((n ^ (n >> 16)) & 0x7FFFFFFF) / 0x7FFFFFFF

    def value(px, py):
        x0 = math.floor(px)
        y0 = math.floor(py)
        fx = px - x0
        fy = py - y0
        fx = fx * fx * (3 - 2 * fx)
        fy = fy * fy * (3 - 2 * fy)
        a = h(x0, y0)
        b = h(x0 + 1, y0)
        c = h(x0, y0 + 1)
        d = h(x0 + 1, y0 + 1)
        return a + (b - a) * fx + (c - a) * fy + (a - b - c + d) * fx * fy

    n = 0.0
    amp = 1.0
    freq = 1.0
    total = 0.0
    for _ in range(5):
        n += amp * value(x * freq * 0.0018 + 10.0, y * freq * 0.0018 + 20.0)
        total += amp
        amp *= 0.5
        freq *= 2.05
    return n / total


def water_sink(x, y):
    u = (x + WORLD_W * 0.5) / WORLD_W
    v = (y + WORLD_H * 0.5) / WORLD_H
    sink = 0.0
    for cu, cv, ru, rv in WATER_BASINS:
        du = (u - cu) / ru
        dv = (v - cv) / rv
        d2 = du * du + dv * dv
        if d2 < 2.5:
            sink = max(sink, math.exp(-d2) * 1.0)
    return sink


def height_at(x, y):
    n = noise2(x, y)
    # gentle regional tilt + multi-scale undulation
    regional = (n - 0.5) * 2.0
    mid = (noise2(x * 1.7 + 90, y * 1.7 - 40, seed=SEED + 3) - 0.5) * 2.0
    detail = (noise2(x * 4.2 - 20, y * 4.2 + 55, seed=SEED + 7) - 0.5) * 2.0
    h = regional * RELIEF * 0.72 + mid * RELIEF * 0.35 + detail * RELIEF * 0.12
    # parks / north slightly higher
    u = (x + WORLD_W * 0.5) / WORLD_W
    v = (y + WORLD_H * 0.5) / WORLD_H
    h += (v - 0.45) * 6.0
    h += math.sin(u * math.pi) * 3.0
    h -= water_sink(x, y) * (18.0 + RELIEF * 0.25)
    return h


def build_terrain(col):
    mesh = bpy.data.meshes.new("MapTerrain")
    obj = bpy.data.objects.new("MapTerrain", mesh)
    col.objects.link(obj)
    bm = bmesh.new()
    verts = []
    for j in range(TERRAIN_RES_Y + 1):
        v = j / TERRAIN_RES_Y
        y = v * WORLD_H - WORLD_H * 0.5
        row = []
        for i in range(TERRAIN_RES_X + 1):
            u = i / TERRAIN_RES_X
            x = u * WORLD_W - WORLD_W * 0.5
            z = height_at(x, y)
            row.append(bm.verts.new((x, y, z)))
        verts.append(row)
    bm.verts.ensure_lookup_table()
    for j in range(TERRAIN_RES_Y):
        for i in range(TERRAIN_RES_X):
            bm.faces.new((verts[j][i], verts[j][i + 1], verts[j + 1][i + 1], verts[j + 1][i]))
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    obj.data.materials.append(mat("Mat_Terrain", (0.34, 0.40, 0.30), roughness=0.92))
    return obj


def build_water(col):
    water_mat = mat("Mat_Water", (0.12, 0.28, 0.38), emission=(0.05, 0.18, 0.28), strength=0.15, roughness=0.2)
    for idx, (cu, cv, ru, rv) in enumerate(WATER_BASINS):
        cx, cy = uv(cu, cv)
        rx = ru * WORLD_W
        ry = rv * WORLD_H
        z = height_at(cx, cy) + 1.2  # slightly above sunk basin floor
        bm = bmesh.new()
        segs = 48
        ring = []
        for s in range(segs):
            a = (s / segs) * math.tau
            ring.append(bm.verts.new((cx + math.cos(a) * rx, cy + math.sin(a) * ry, z)))
        center = bm.verts.new((cx, cy, z))
        bm.verts.ensure_lookup_table()
        for s in range(segs):
            bm.faces.new((center, ring[s], ring[(s + 1) % segs]))
        mesh = bpy.data.meshes.new(f"Water_{idx}")
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(f"Water_{idx}", mesh)
        col.objects.link(obj)
        obj.data.materials.append(water_mat)


def make_curve(name, pts2, col, width_hint=1.0):
    curve = bpy.data.curves.new(name, type="CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = 2
    spline = curve.splines.new("POLY")
    dense = densify(pts2, step=14.0)
    spline.points.add(len(dense) - 1)
    for i, (x, y) in enumerate(dense):
        z = height_at(x, y) + ROAD_LIFT + 0.2
        spline.points[i].co = (x, y, z, 1.0)
    obj = bpy.data.objects.new(name, curve)
    col.objects.link(obj)
    obj.hide_render = True
    # thin viewport guide
    curve.bevel_depth = 0.35
    curve.bevel_resolution = 0
    obj.data.materials.append(mat("Mat_CurveGuide", (0.15, 0.75, 0.85), emission=(0.1, 0.7, 0.85), strength=0.4))
    obj["road_width"] = width_hint
    return obj


def project_points_on_terrain(pts2, terrain_obj, lift=ROAD_LIFT):
    deps = bpy.context.evaluated_depsgraph_get()
    eval_obj = terrain_obj.evaluated_get(deps)
    mesh = eval_obj.to_mesh()
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bvh = BVHTree.FromBMesh(bm)
    out = []
    for x, y in pts2:
        hit = bvh.ray_cast(Vector((x, y, 800.0)), Vector((0, 0, -1)))
        if hit[0] is not None:
            out.append((hit[0].x, hit[0].y, hit[0].z + lift))
        else:
            out.append((x, y, height_at(x, y) + lift))
    bm.free()
    eval_obj.to_mesh_clear()
    return out


def _tangents_normals(centerline):
    ts, ns = [], []
    for i, p in enumerate(centerline):
        p = Vector(p)
        if i == 0:
            t = Vector(centerline[1]) - p
        elif i == len(centerline) - 1:
            t = p - Vector(centerline[i - 1])
        else:
            t = Vector(centerline[i + 1]) - Vector(centerline[i - 1])
        t.z = 0
        if t.length < 1e-6:
            t = Vector((1, 0, 0))
        t.normalize()
        n = Vector((-t.y, t.x, 0))
        ts.append(t)
        ns.append(n)
    return ts, ns


def ribbon_mesh(name, centerline, half_w, mat_ref, col, z_bias=0.0):
    if len(centerline) < 2:
        return None
    bm = bmesh.new()
    _, ns = _tangents_normals(centerline)
    left, right = [], []
    for i, p in enumerate(centerline):
        p = Vector(p)
        n = ns[i]
        left.append(bm.verts.new(p + n * half_w + Vector((0, 0, z_bias))))
        right.append(bm.verts.new(p - n * half_w + Vector((0, 0, z_bias))))
    bm.verts.ensure_lookup_table()
    for i in range(len(centerline) - 1):
        bm.faces.new((left[i], right[i], right[i + 1], left[i + 1]))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    obj.data.materials.append(mat_ref)
    return obj


def side_strip_mesh(name, centerline, inner, outer, mat_ref, col, z_bias=0.0, side=1):
    """side=+1 left, -1 right relative to travel direction."""
    if len(centerline) < 2:
        return None
    bm = bmesh.new()
    _, ns = _tangents_normals(centerline)
    a_verts, b_verts = [], []
    for i, p in enumerate(centerline):
        p = Vector(p)
        n = ns[i] * side
        a_verts.append(bm.verts.new(p + n * inner + Vector((0, 0, z_bias))))
        b_verts.append(bm.verts.new(p + n * outer + Vector((0, 0, z_bias))))
    bm.verts.ensure_lookup_table()
    for i in range(len(centerline) - 1):
        bm.faces.new((a_verts[i], b_verts[i], b_verts[i + 1], a_verts[i + 1]))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    obj.data.materials.append(mat_ref)
    return obj


def dash_marks(name, centerline, col, mat_ref, dash=6.0, gap=5.0, half_w=0.12):
    # place short segments along path
    if len(centerline) < 2:
        return
    bm = bmesh.new()
    # accumulate length
    segs = []
    total = 0.0
    for i in range(len(centerline) - 1):
        a = Vector(centerline[i])
        b = Vector(centerline[i + 1])
        d = (b - a).length
        segs.append((a, b, d, total))
        total += d
    pos = 0.0
    on = True
    while pos < total:
        length = dash if on else gap
        if on:
            # sample start/end
            def sample(s):
                for a, b, d, start in segs:
                    if s <= start + d or abs(s - (start + d)) < 1e-6:
                        t = 0 if d < 1e-9 else (s - start) / d
                        t = max(0.0, min(1.0, t))
                        p = a.lerp(b, t)
                        tang = b - a
                        return p, tang
                a, b, d, start = segs[-1]
                return b, b - a

            p0, t0 = sample(pos)
            p1, t1 = sample(min(total, pos + length))
            t = (t0 + t1)
            t.z = 0
            if t.length < 1e-6:
                t = Vector((1, 0, 0))
            t.normalize()
            n = Vector((-t.y, t.x, 0))
            z = Vector((0, 0, 0.08))
            v0 = bm.verts.new(p0 + n * half_w + z)
            v1 = bm.verts.new(p0 - n * half_w + z)
            v2 = bm.verts.new(p1 - n * half_w + z)
            v3 = bm.verts.new(p1 + n * half_w + z)
            bm.faces.new((v0, v1, v2, v3))
        pos += length
        on = not on
    if len(bm.faces) == 0:
        bm.free()
        return
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    obj.data.materials.append(mat_ref)


def junction_spheres(curve_pts_map, col, terrain):
    # Endpoints that nearly meet another road, plus true crossings.
    samples = [(name, densify(pts, 16.0)) for name, pts in curve_pts_map.items()]
    junctions = []

    def near_other(pt, self_name, radius=42.0):
        r2 = radius * radius
        for name, dense in samples:
            if name == self_name:
                continue
            for q in dense:
                if (pt[0] - q[0]) ** 2 + (pt[1] - q[1]) ** 2 < r2:
                    return True
        return False

    for name, dense in samples:
        for end in (dense[0], dense[-1]):
            if near_other(end, name, 55.0):
                junctions.append(end)

    # Sparse crossing search (every ~N samples)
    for i, (n1, d1) in enumerate(samples):
        step1 = max(1, len(d1) // 24)
        for n2, d2 in samples[i + 1 :]:
            step2 = max(1, len(d2) // 24)
            for p in d1[::step1]:
                for q in d2[::step2]:
                    if (p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 < 22.0 ** 2:
                        junctions.append(((p[0] + q[0]) * 0.5, (p[1] + q[1]) * 0.5))

    kept = []
    for p in junctions:
        if all((p[0] - k[0]) ** 2 + (p[1] - k[1]) ** 2 > 70.0 ** 2 for k in kept):
            kept.append(p)

    jmat = mat("Mat_Junction", (0.95, 0.8, 0.15), emission=(1.0, 0.85, 0.2), strength=1.5)
    for i, (x, y) in enumerate(kept):
        z = height_at(x, y) + ROAD_LIFT + 5.0
        bpy.ops.mesh.primitive_uv_sphere_add(radius=6.0, location=(x, y, z), segments=16, ring_count=8)
        obj = bpy.context.active_object
        obj.name = f"Junction_{i:02d}"
        for c in list(obj.users_collection):
            c.objects.unlink(obj)
        col.objects.link(obj)
        if obj.data.materials:
            obj.data.materials[0] = jmat
        else:
            obj.data.materials.append(jmat)
    return len(kept)


def setup_world_light():
    world = bpy.context.scene.world
    if world is None:
        world = bpy.data.worlds.new("MapWorld")
        bpy.context.scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (0.22, 0.27, 0.34, 1.0)
    bg.inputs["Strength"].default_value = 1.2
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])
    # moon sun
    if "MoonKey" in bpy.data.objects:
        bpy.data.objects.remove(bpy.data.objects["MoonKey"], do_unlink=True)
    light_data = bpy.data.lights.new("MoonKey", type="SUN")
    light_data.energy = 4.0
    light_data.color = (0.78, 0.86, 1.0)
    light = bpy.data.objects.new("MoonKey", light_data)
    bpy.context.scene.collection.objects.link(light)
    light.rotation_euler = (math.radians(42), math.radians(15), math.radians(35))


def setup_camera():
    if "MapCam" in bpy.data.objects:
        bpy.data.objects.remove(bpy.data.objects["MapCam"], do_unlink=True)
    cam_data = bpy.data.cameras.new("MapCam")
    cam_data.lens = 28
    cam_data.clip_start = 1.0
    cam_data.clip_end = 25000.0
    cam = bpy.data.objects.new("MapCam", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    cam.location = (1700, -2300, 1500)
    direction = Vector((0, 150, 0)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam
    return cam


def build_roads(terrain, curve_col, road_col, junction_col):
    asphalt = mat("Mat_Asphalt", (0.12, 0.12, 0.13), roughness=0.85)
    sidewalk = mat("Mat_Sidewalk", (0.45, 0.44, 0.40), roughness=0.9)
    edge = mat("Mat_EdgeNeon", (0.05, 0.35, 0.4), emission=(0.2, 0.95, 1.0), strength=0.9)
    dash = mat("Mat_Dash", (0.9, 0.82, 0.25), emission=(1.0, 0.9, 0.3), strength=0.55)

    all_specs = []
    for name, pts in MAJOR.items():
        all_specs.append((name, pts, 16.0, True))
    for name, pts in SECONDARY.items():
        all_specs.append((name, pts, 8.0, False))

    curve_pts = {}
    count = 0
    for name, pts, width, is_major in all_specs:
        dense2 = densify(pts, 12.0)
        curve_pts[name] = dense2
        make_curve(f"RoadCurve_{name}", dense2, curve_col, width_hint=width)
        cl = project_points_on_terrain(dense2, terrain, lift=ROAD_LIFT)
        half = width * 0.5
        walk = 2.4 if is_major else 1.8
        ribbon_mesh(f"Road_{name}_Asphalt", cl, half, asphalt, road_col, z_bias=0.05)
        side_strip_mesh(f"Road_{name}_WalkL", cl, half, half + walk, sidewalk, road_col, z_bias=0.0, side=1)
        side_strip_mesh(f"Road_{name}_WalkR", cl, half, half + walk, sidewalk, road_col, z_bias=0.0, side=-1)
        side_strip_mesh(f"Road_{name}_EdgeL", cl, half - 0.15, half + 0.45, edge, road_col, z_bias=0.12, side=1)
        side_strip_mesh(f"Road_{name}_EdgeR", cl, half - 0.15, half + 0.45, edge, road_col, z_bias=0.12, side=-1)
        if is_major:
            dash_marks(f"Road_{name}_Dash", cl, road_col, dash)
        count += 1
    n_j = junction_spheres(curve_pts, junction_col, terrain)
    return count, n_j


def render_preview(path):
    scene = bpy.context.scene
    try:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        try:
            scene.render.engine = "BLENDER_EEVEE"
        except TypeError:
            scene.render.engine = "BLENDER_WORKBENCH"
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 1000
    scene.render.filepath = path
    if hasattr(scene, "eevee") and hasattr(scene.eevee, "use_bloom"):
        scene.eevee.use_bloom = True
        scene.eevee.bloom_intensity = 0.04
    bpy.ops.render.render(write_still=True)


def main():
    clear_generated()
    setup_world_light()
    terrain_col = ensure_col("01_Terrain")
    water_col = ensure_col("01b_Water")
    curve_col = ensure_col("02_RoadCurves")
    road_col = ensure_col("03_Roads")
    junction_col = ensure_col("04_Junctions")
    terrain = build_terrain(terrain_col)
    build_water(water_col)
    n_roads, n_junc = build_roads(terrain, curve_col, road_col, junction_col)
    setup_camera()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    render_preview(PREVIEW_PATH)
    # also top-down
    cam = bpy.data.objects["MapCam"]
    cam.location = (0, 0, WORLD_H * 1.15)
    cam.rotation_euler = (0, 0, 0)
    top_path = OUT_DIR + r"\map_hangzhou_roads_top.png"
    render_preview(top_path)
    # restore oblique
    cam.location = (0, -WORLD_H * 0.95, WORLD_H * 0.55)
    cam.rotation_euler = (math.radians(52), 0, 0)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    zs = [v.co.z for v in terrain.data.vertices]
    return {
        "MAP_ROADS_READY": True,
        "roads": n_roads,
        "junctions": n_junc,
        "terrain_z": (min(zs), max(zs)),
        "extent_m": (WORLD_W, WORLD_H),
        "blend": BLEND_PATH,
        "preview": PREVIEW_PATH,
        "preview_top": top_path,
        "objects": len(bpy.data.objects),
    }


RESULT = main()
print("RESULT", RESULT)
