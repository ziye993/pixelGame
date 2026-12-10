# Phase 3: build the low-poly BODY skin.  blender -b <highpoly.blend> --python p3_body.py -- <out_build.blend> <voxel_m> <quad_faces>
import bpy, sys, os
sys.path.insert(0, os.path.dirname(__file__))
from p3_groups import GROUPS
a = sys.argv[sys.argv.index("--") + 1:]
out, voxel, faces = a[0], float(a[1]), int(a[2])
bpy.ops.object.select_all(action="DESELECT")
dups = []
for i in GROUPS["BODY"]:
    o = bpy.data.objects["HP_%d" % i]
    d = o.copy(); d.data = o.data.copy(); bpy.context.scene.collection.objects.link(d); dups.append(d)
for d in dups: d.select_set(True)
bpy.context.view_layer.objects.active = dups[0]
bpy.ops.object.join()
body = bpy.context.view_layer.objects.active; body.name = "LP_body"
body.data.remesh_voxel_size = voxel
body.data.use_remesh_fix_poles = True
bpy.ops.object.voxel_remesh()
print("VOXEL", len(body.data.polygons))
# QuadriFlow runs as a UI job; done in a live Blender session (see p3_quadriflow_live.py)

body.data.materials.clear()
lp = bpy.data.collections.get("LOWPOLY") or bpy.data.collections.new("LOWPOLY")
if lp.name not in bpy.context.scene.collection.children: bpy.context.scene.collection.children.link(lp)
for c in body.users_collection: c.objects.unlink(body)
lp.objects.link(body)
bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)
print("BODY_OK")
