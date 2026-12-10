# Isolated textured render of named proxy parts from the work file (3/4 front view).
#   blender -b <work.blend> --python part_iso.py -- <outdir> PX_a PX_b ...
import bpy, sys, os, math
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]; outd = a[0]; names = a[1:]; os.makedirs(outd, exist_ok=True)
sc = bpy.context.scene
try: sc.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError: sc.render.engine = "BLENDER_EEVEE"
sc.render.resolution_x = sc.render.resolution_y = 240
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND"); bg.inputs[0].default_value = (0.5, 0.5, 0.55, 1); bg.inputs[1].default_value = 1.5
cd = bpy.data.cameras.new("c"); cd.type = "ORTHO"; cam = bpy.data.objects.new("c", cd); sc.collection.objects.link(cam); sc.camera = cam
for o in bpy.data.objects:
    if o.type in ("MESH", "ARMATURE"): o.hide_render = True
for n in names:
    o = bpy.data.objects[n]; o.hide_render = False
    pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
    c = sum(pts, Vector()) / 8; size = max((max(p[i] for p in pts) - min(p[i] for p in pts)) for i in range(3))
    d = Vector((0.5, -1, 0.35)).normalized(); cam.location = c + d * 3; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler(); cd.ortho_scale = size * 1.3
    sc.render.filepath = os.path.join(outd, n + ".png"); bpy.ops.render.render(write_still=True); o.hide_render = True
print("ISO_OK")
