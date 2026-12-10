# Front silhouette comparison: the concept turnaround (front figure) against a GLB rendered orthographic from the front.
#   blender -b --factory-startup --python p4_silhouette.py -- <concept.png> <model.glb> <outdir> [label]
# Writes <outdir>/<label>_front.png (render) and prints silhouette widths at body landmarks as a fraction of height.
import bpy, sys, os, numpy as np
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
concept, glb, outd = a[0], a[1], a[2]; label = a[3] if len(a) > 3 else "model"
os.makedirs(outd, exist_ok=True)
def mask_from(path, x0, x1, bg_tol=0.10):
    im = bpy.data.images.load(path); w, h = im.size
    px = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]  # top row first
    sub = px[:, x0:x1, :3]
    bg = np.median(np.concatenate([sub[:, :8].reshape(-1, 3), sub[:, -8:].reshape(-1, 3)]), axis=0)
    m = np.abs(sub - bg).max(axis=2) > bg_tol
    if px.shape[2] == 4 and px[..., 3].min() < 0.5:
        m = px[:, x0:x1, 3] > 0.5
    return m
def profile(m, name):
    rows = np.where(m.any(axis=1))[0]; top, bot = rows.min(), rows.max(); H = bot - top
    out = {}
    for lab, f in (("head", 0.13), ("neck", 0.26), ("chest", 0.33), ("waist", 0.45), ("hip", 0.52), ("thigh", 0.60), ("knee", 0.70), ("calf", 0.80), ("boot", 0.93)):
        r = m[int(top + f * H)]
        cols = np.where(r)[0]
        # width of the central blob only (ignore arms in T-pose): walk out from the centre column
        c = (cols.min() + cols.max()) // 2 if len(cols) else 0
        if f >= 0.45:
            c = int(np.median(np.where(m[int(top + 0.5 * H)])[0]))
        if not r[c]:
            near = cols[np.argmin(np.abs(cols - c))] if len(cols) else c; c = near
        lft = c
        while lft > 0 and r[lft - 1]: lft -= 1
        rgt = c
        while rgt < len(r) - 1 and r[rgt + 1]: rgt += 1
        out[lab] = round((rgt - lft) / H, 3)
    # head height: rows from top down to the narrowest row between 0.15H and 0.35H (neck)
    widths = m.sum(axis=1)
    seg = range(int(top + 0.15 * H), int(top + 0.36 * H))
    neck_row = min(seg, key=lambda y: widths[y] if widths[y] > 0 else 1e9)
    out["head_frac(top..neck)"] = round((neck_row - top) / H, 3)
    print("SIL", name, out)
# concept: front figure occupies x 240..800 of the 1774 px sheet
profile(mask_from(concept, 240, 800), "concept")
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=glb)
for o in bpy.data.objects:
    if o.type == "ARMATURE": o.data.pose_position = "REST"
ms = [o for o in bpy.data.objects if o.type == "MESH" and o.name != "Icosphere"]
dg = bpy.context.evaluated_depsgraph_get(); dg.update()
pts = [o.matrix_world @ Vector(c) for o in ms for c in o.bound_box]
zmin = min(p.z for p in pts); zmax = max(p.z for p in pts); H = zmax - zmin
sc = bpy.context.scene
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"; cam.data.ortho_scale = H * 1.6
cam.location = (0, -5, zmin + H / 2); cam.rotation_euler = (1.5708, 0, 0)
sc.render.resolution_x = 900; sc.render.resolution_y = 900; sc.render.film_transparent = True
try: sc.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError: sc.render.engine = "BLENDER_EEVEE"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND"); bg.inputs[1].default_value = 1.0
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sc.collection.objects.link(sun); sun.rotation_euler = (0.6, 0.2, 0.3)
out = os.path.join(outd, label + "_front.png"); sc.render.filepath = out
bpy.ops.render.render(write_still=True)
profile(mask_from(out, 0, 900), label)
