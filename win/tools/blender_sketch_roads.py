"""Flat ground + clean roads traced from user's hand sketch (for ~100 buildings)."""
import bpy
import bmesh
import math
import os
from mathutils import Vector

OUT_DIR = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\neon-street-block"
SKETCH = r"C:\Users\ziye\.grok\agent-host-daemon\projects\C-Users-ziye-Desktop-project-pixelGame\assets\image-c2d72328-ea7e-43e9-9752-0d5ddb30d9c4.png"
BLEND = os.path.join(OUT_DIR, "sketch_roads.blend")
PREVIEW = os.path.join(OUT_DIR, "sketch_roads.png")
PREVIEW_TOP = os.path.join(OUT_DIR, "sketch_roads_top.png")

# ~100 buildings: blocks ~40-70m, overall compact city
WORLD_W = 480.0
WORLD_H = 400.0
ROAD_W = 9.0
WALK = 2.0
Z_ROAD = 0.08


def uv(u, v):
    return (u * WORLD_W - WORLD_W * 0.5, v * WORLD_H - WORLD_H * 0.5)


# Digitized from sketch ASCII (u,v with v=0 bottom). Continuous strokes only.
ROADS = {
    # Main center vertical — top to bottom
    "V_Mid": [
        uv(0.450, 0.98), uv(0.452, 0.88), uv(0.455, 0.78), uv(0.450, 0.68),
        uv(0.448, 0.58), uv(0.450, 0.50), uv(0.452, 0.40), uv(0.450, 0.28),
        uv(0.448, 0.16), uv(0.450, 0.06), uv(0.455, 0.01),
    ],
    # Upper-right vertical — top down to main cross, then continues lower-right
    "V_Right": [
        uv(0.700, 0.95), uv(0.698, 0.85), uv(0.695, 0.75), uv(0.690, 0.65),
        uv(0.685, 0.58), uv(0.680, 0.52), uv(0.675, 0.42), uv(0.670, 0.32),
        uv(0.675, 0.22), uv(0.700, 0.12), uv(0.740, 0.04), uv(0.780, 0.01),
    ],
    # Far-right vertical drop from east tip of horizontal
    "V_FarRight": [
        uv(0.875, 0.60), uv(0.878, 0.52), uv(0.880, 0.42), uv(0.882, 0.32),
        uv(0.890, 0.22), uv(0.910, 0.12), uv(0.940, 0.05), uv(0.970, 0.01),
    ],
    # Main horizontal / diagonal spine — left-center to right edge
    "H_Main": [
        uv(0.02, 0.42), uv(0.08, 0.44), uv(0.14, 0.46), uv(0.20, 0.48),
        uv(0.28, 0.52), uv(0.34, 0.55), uv(0.40, 0.57), uv(0.45, 0.58),
        uv(0.52, 0.59), uv(0.58, 0.60), uv(0.65, 0.605), uv(0.72, 0.60),
        uv(0.80, 0.60), uv(0.88, 0.60), uv(0.96, 0.60), uv(0.995, 0.60),
    ],
    # Left descending curve — from mid-left of H_Main toward bottom-left
    "L_Curve": [
        uv(0.28, 0.52), uv(0.24, 0.46), uv(0.20, 0.40), uv(0.16, 0.34),
        uv(0.12, 0.28), uv(0.08, 0.22), uv(0.05, 0.16), uv(0.03, 0.10), uv(0.02, 0.04),
    ],
    # Mid-lower vertical under the center junction
    "V_MidLower_Link": [
        # already covered by V_Mid; keep a west lower spur from sketch
        uv(0.30, 0.28), uv(0.30, 0.22), uv(0.295, 0.14), uv(0.290, 0.06), uv(0.288, 0.01),
    ],
    # Connector from mid vertical across to right vertical (upper band)
    "H_UpperLink": [
        uv(0.450, 0.72), uv(0.52, 0.70), uv(0.58, 0.68), uv(0.64, 0.66), uv(0.690, 0.65),
    ],
    # Soft diagonal in upper-left from sketch stroke
    "L_UpperDiag": [
        uv(0.12, 0.92), uv(0.16, 0.84), uv(0.20, 0.76), uv(0.24, 0.68),
        uv(0.30, 0.62), uv(0.36, 0.58), uv(0.42, 0.56), uv(0.450, 0.55),
    ],
    # Small mid connector (sketch had a short bridge near center-right)
    "H_MidBridge": [
        uv(0.450, 0.42), uv(0.52, 0.40), uv(0.58, 0.38), uv(0.64, 0.36), uv(0.670, 0.34),
    ],
}


def clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for col in list(bpy.data.collections):
        if col == bpy.context.scene.collection:
            continue
        try:
            bpy.data.collections.remove(col)
        except RuntimeError:
            pass
    for block in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.lights, bpy.data.cameras, bpy.data.images):
        for item in list(block):
            if getattr(item, "users", 1) == 0:
                block.remove(item)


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
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.18
    if emission and strength > 0:
        emit = nt.nodes.new("ShaderNodeEmission")
        emit.inputs["Color"].default_value = (*emission, 1.0)
        emit.inputs["Strength"].default_value = strength
        add = nt.nodes.new("ShaderNodeAddShader")
        nt.links.new(bsdf.outputs["BSDF"], add.inputs[0])
        nt.links.new(emit.outputs["Emission"], add.inputs[1])
        nt.links.new(add.outputs["Shader"], out.inputs["Surface"])
    else:
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def densify(pts, step=2.0):
    if len(pts) < 2:
        return list(pts)
    out = [pts[0]]
    for i in range(1, len(pts)):
        a = Vector((pts[i - 1][0], pts[i - 1][1], 0))
        b = Vector((pts[i][0], pts[i][1], 0))
        d = (b - a).length
        n = max(1, int(math.ceil(d / step)))
        for k in range(1, n + 1):
            p = a.lerp(b, k / n)
            out.append((p.x, p.y))
    return out


def smooth(pts, iters=2):
    pts = [Vector((p[0], p[1], 0.0)) for p in pts]
    for _ in range(iters):
        if len(pts) < 3:
            break
        nxt = [pts[0]]
        for i in range(1, len(pts) - 1):
            nxt.append(pts[i - 1] * 0.25 + pts[i] * 0.5 + pts[i + 1] * 0.25)
        nxt.append(pts[-1])
        pts = nxt
    return [(p.x, p.y) for p in pts]


def build_ground(col):
    pad = 24.0
    hw, hh = WORLD_W * 0.5 + pad, WORLD_H * 0.5 + pad
    bm = bmesh.new()
    vs = [
        bm.verts.new((-hw, -hh, 0)),
        bm.verts.new((hw, -hh, 0)),
        bm.verts.new((hw, hh, 0)),
        bm.verts.new((-hw, hh, 0)),
    ]
    bm.faces.new(vs)
    bmesh.ops.subdivide_edges(bm, edges=list(bm.edges), cuts=20)
    mesh = bpy.data.meshes.new("Ground")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("Ground", mesh)
    col.objects.link(obj)
    obj.data.materials.append(mat("Mat_Ground", (0.45, 0.49, 0.38), roughness=0.95))
    return obj


def add_sketch_ref(col):
    """Reference image on ground so user can compare."""
    img = bpy.data.images.load(SKETCH)
    mat_ref = bpy.data.materials.new("Mat_SketchRef")
    mat_ref.use_nodes = True
    mat_ref.blend_method = "BLEND"
    nt = mat_ref.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    bsdf.inputs["Roughness"].default_value = 1.0
    if "Alpha" in bsdf.inputs:
        bsdf.inputs["Alpha"].default_value = 0.35
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bm = bmesh.new()
    hw, hh = WORLD_W * 0.5, WORLD_H * 0.5
    # match image aspect roughly on ground, slightly below roads visually as ghost
    vs = [
        bm.verts.new((-hw, -hh, -0.02)),
        bm.verts.new((hw, -hh, -0.02)),
        bm.verts.new((hw, hh, -0.02)),
        bm.verts.new((-hw, hh, -0.02)),
    ]
    f = bm.faces.new(vs)
    bm.faces.ensure_lookup_table()
    uv_lay = bm.loops.layers.uv.new()
    # Blender image v=0 bottom; sketch top should map to +Y
    uvs = [(0, 0), (1, 0), (1, 1), (0, 1)]
    for loop, uv in zip(f.loops, uvs):
        loop[uv_lay].uv = uv
    mesh = bpy.data.meshes.new("SketchRef")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("SketchRef", mesh)
    col.objects.link(obj)
    obj.data.materials.append(mat_ref)
    obj.hide_render = True  # viewport only
    return obj


def frame_normals(centerline):
    ns = []
    for i, p in enumerate(centerline):
        p = Vector((p[0], p[1], 0))
        if i == 0:
            t = Vector((centerline[1][0], centerline[1][1], 0)) - p
        elif i == len(centerline) - 1:
            t = p - Vector((centerline[i - 1][0], centerline[i - 1][1], 0))
        else:
            t = Vector((centerline[i + 1][0], centerline[i + 1][1], 0)) - Vector(
                (centerline[i - 1][0], centerline[i - 1][1], 0)
            )
        if t.length < 1e-8:
            t = Vector((1, 0, 0))
        t.normalize()
        ns.append(Vector((-t.y, t.x, 0)))
    return ns


def ribbon(name, pts, half, mat_ref, col, z=Z_ROAD):
    bm = bmesh.new()
    ns = frame_normals(pts)
    L, R = [], []
    for p, n in zip(pts, ns):
        c = Vector((p[0], p[1], z))
        L.append(bm.verts.new(c + n * half))
        R.append(bm.verts.new(c - n * half))
    bm.verts.ensure_lookup_table()
    for i in range(len(pts) - 1):
        bm.faces.new((L[i], R[i], R[i + 1], L[i + 1]))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    obj.data.materials.append(mat_ref)
    return obj


def strip(name, pts, inner, outer, mat_ref, col, z, side):
    bm = bmesh.new()
    ns = frame_normals(pts)
    A, B = [], []
    for p, n in zip(pts, ns):
        c = Vector((p[0], p[1], z))
        nn = n * side
        A.append(bm.verts.new(c + nn * inner))
        B.append(bm.verts.new(c + nn * outer))
    bm.verts.ensure_lookup_table()
    for i in range(len(pts) - 1):
        bm.faces.new((A[i], B[i], B[i + 1], A[i + 1]))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    obj.data.materials.append(mat_ref)
    return obj


def dashes(name, pts, mat_ref, col):
    bm = bmesh.new()
    acc = 0.0
    for i in range(1, len(pts)):
        a = Vector((pts[i - 1][0], pts[i - 1][1], Z_ROAD + 0.04))
        b = Vector((pts[i][0], pts[i][1], Z_ROAD + 0.04))
        seg = (b - a).length
        if seg < 1e-6:
            continue
        if int(acc / 6.5) % 2 == 0:
            t = (b - a).normalized()
            n = Vector((-t.y, t.x, 0))
            v0 = bm.verts.new(a + n * 0.14)
            v1 = bm.verts.new(a - n * 0.14)
            v2 = bm.verts.new(b - n * 0.14)
            v3 = bm.verts.new(b + n * 0.14)
            bm.faces.new((v0, v1, v2, v3))
        acc += seg
    if not bm.faces:
        bm.free()
        return None
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    obj.data.materials.append(mat_ref)
    return obj


def make_curve(name, pts, col):
    curve = bpy.data.curves.new(name, type="CURVE")
    curve.dimensions = "3D"
    sp = curve.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for i, (x, y) in enumerate(pts):
        sp.points[i].co = (x, y, Z_ROAD + 0.15, 1.0)
    curve.bevel_depth = 0.12
    obj = bpy.data.objects.new(name, curve)
    col.objects.link(obj)
    obj.hide_render = True
    obj.data.materials.append(mat("Mat_Curve", (0.2, 0.85, 0.95), emission=(0.2, 0.9, 1.0), strength=0.35))
    return obj


def junctions_from_roads(road_pts, col):
    # endpoints + near crossings
    ends = []
    samples = []
    for name, pts in road_pts.items():
        ends.append(pts[0])
        ends.append(pts[-1])
        samples.append(pts)

    cands = list(ends)
    for i, a in enumerate(samples):
        step_a = max(1, len(a) // 20)
        for b in samples[i + 1 :]:
            step_b = max(1, len(b) // 20)
            for p in a[::step_a]:
                for q in b[::step_b]:
                    if (p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 < 10.0 ** 2:
                        cands.append(((p[0] + q[0]) * 0.5, (p[1] + q[1]) * 0.5))

    kept = []
    for p in cands:
        if all((p[0] - k[0]) ** 2 + (p[1] - k[1]) ** 2 > 18.0 ** 2 for k in kept):
            # keep only if near at least two roads
            hit = 0
            for pts in samples:
                if any((p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 < 14.0 ** 2 for q in pts):
                    hit += 1
            if hit >= 2:
                kept.append(p)

    jmat = mat("Mat_Junction", (0.95, 0.82, 0.15), emission=(1.0, 0.9, 0.25), strength=1.3)
    for i, (x, y) in enumerate(kept):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=2.4, location=(x, y, 2.6), segments=14, ring_count=8)
        obj = bpy.context.active_object
        obj.name = f"Junction_{i:02d}"
        for c in list(obj.users_collection):
            c.objects.unlink(obj)
        col.objects.link(obj)
        obj.data.materials.clear()
        obj.data.materials.append(jmat)
    return len(kept)


def setup_light_cam():
    world = bpy.context.scene.world or bpy.data.worlds.new("World")
    bpy.context.scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (0.62, 0.66, 0.72, 1)
    bg.inputs["Strength"].default_value = 1.05
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

    sun = bpy.data.lights.new("KeySun", type="SUN")
    sun.energy = 3.2
    sun_obj = bpy.data.objects.new("KeySun", sun)
    bpy.context.scene.collection.objects.link(sun_obj)
    sun_obj.rotation_euler = (math.radians(48), math.radians(10), math.radians(25))

    cam_data = bpy.data.cameras.new("SketchCam")
    cam_data.lens = 35
    cam_data.clip_end = 5000
    cam = bpy.data.objects.new("SketchCam", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    return cam


def aim_cam(cam, top=False):
    if top:
        cam.location = (0, 0, 620)
        cam.rotation_euler = (0, 0, 0)
    else:
        cam.location = (260, -320, 260)
        direction = Vector((0, 10, 0)) - cam.location
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def render(path):
    scene = bpy.context.scene
    try:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1400
    scene.render.resolution_y = 1000
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    clear_scene()
    ground_col = ensure_col("01_Ground")
    curve_col = ensure_col("02_RoadCurves")
    road_col = ensure_col("03_Roads")
    junc_col = ensure_col("04_Junctions")
    build_ground(ground_col)
    add_sketch_ref(ground_col)

    asphalt = mat("Mat_Asphalt", (0.13, 0.13, 0.14), roughness=0.88)
    walk = mat("Mat_Walk", (0.50, 0.49, 0.45), roughness=0.92)
    edge = mat("Mat_Edge", (0.05, 0.4, 0.45), emission=(0.2, 0.95, 1.0), strength=0.75)
    dash_m = mat("Mat_Dash", (0.92, 0.84, 0.22), emission=(1.0, 0.9, 0.3), strength=0.45)

    half = ROAD_W * 0.5
    built = {}
    for name, raw in ROADS.items():
        pts = densify(smooth(raw, 2), 2.0)
        built[name] = pts
        make_curve(f"RoadCurve_{name}", pts, curve_col)
        ribbon(f"Road_{name}_Asphalt", pts, half, asphalt, road_col)
        strip(f"Road_{name}_WalkL", pts, half, half + WALK, walk, road_col, Z_ROAD - 0.02, 1)
        strip(f"Road_{name}_WalkR", pts, half, half + WALK, walk, road_col, Z_ROAD - 0.02, -1)
        strip(f"Road_{name}_EdgeL", pts, half - 0.12, half + 0.4, edge, road_col, Z_ROAD + 0.03, 1)
        strip(f"Road_{name}_EdgeR", pts, half - 0.12, half + 0.4, edge, road_col, Z_ROAD + 0.03, -1)
        dashes(f"Road_{name}_Dash", pts, dash_m, road_col)

    # No junction spheres — user treats them as temporary markers only.
    cam = setup_light_cam()
    os.makedirs(OUT_DIR, exist_ok=True)
    aim_cam(cam, top=True)
    render(PREVIEW_TOP)
    aim_cam(cam, top=False)
    render(PREVIEW)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    return {
        "SKETCH_ROADS_READY": True,
        "roads": len(built),
        "junctions": 0,
        "extent_m": (WORLD_W, WORLD_H),
        "blend": BLEND,
        "preview": PREVIEW,
        "preview_top": PREVIEW_TOP,
        "objects": len(bpy.data.objects),
    }


RESULT = main()
print("RESULT", RESULT)
