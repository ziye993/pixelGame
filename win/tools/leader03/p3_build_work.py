# Phase 3 step 1: assemble the working source.
#   blender -b --factory-startup --python p3_build_work.py -- <tripo_textured.glb> <old engineer-meshy.glb> <out_highpoly.blend> <out_work.blend>
# highpoly.blend: Tripo parts at game scale (1.67 m, feet at z=0, front -Y), full resolution, textured.
# work.blend: decimated proxies of the same parts + the existing 75-bone skeleton (for fitting).
import bpy, sys
from mathutils import Vector, Matrix
a = sys.argv[sys.argv.index("--") + 1:]
tripo, old, out_hi, out_work = a
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=tripo)
parts = [o for o in bpy.data.objects if o.type == "MESH"]
for o in bpy.data.objects:
    if o.type != "MESH" and o.parent is None and o.children:
        pass
# apply parent transforms so every part is in world space
bpy.ops.object.select_all(action="DESELECT")
for o in parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
for o in [x for x in bpy.data.objects if x.type == "EMPTY"]:
    bpy.data.objects.remove(o)
pts = [o.matrix_world @ Vector(c) for o in parts for c in o.bound_box]
lo = Vector([min(p[i] for p in pts) for i in range(3)]); hi = Vector([max(p[i] for p in pts) for i in range(3)])
s = 1.67 / (hi.z - lo.z)
T = Matrix.Translation((0, 0, 0)) @ Matrix.Scale(s, 4) @ Matrix.Translation((-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -lo.z))
for o in parts:
    o.matrix_world = T @ o.matrix_world
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
coll = bpy.data.collections.new("HIGHPOLY"); bpy.context.scene.collection.children.link(coll)
for o in parts:
    for c in o.users_collection: c.objects.unlink(o)
    coll.objects.link(o)
    o.name = o.name.replace("tripo_part_", "HP_")
print("SCALE", s, "LOHI", lo[:], hi[:])
bpy.ops.wm.save_as_mainfile(filepath=out_hi, compress=True)
# work file: proxies
for o in parts:
    m = o.modifiers.new("dec", "DECIMATE"); m.ratio = min(1.0, 6000 / max(len(o.data.polygons), 1))
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="dec")
    o.name = o.name.replace("HP_", "PX_")
coll.name = "PROXY"
pre = set(bpy.data.objects.keys())
bpy.ops.import_scene.gltf(filepath=old)
newo = [bpy.data.objects[n] for n in bpy.data.objects.keys() if n not in pre]
oc = bpy.data.collections.new("OLD_RIG"); bpy.context.scene.collection.children.link(oc)
for o in newo:
    for c in o.users_collection: c.objects.unlink(o)
    oc.objects.link(o)
    if o.type == "MESH" and o.name.startswith("Icosphere"): o.hide_set(True); o.hide_render = True
    if o.type == "MESH" and not o.name.startswith("Icosphere"): o.name = "OLD_mesh"; o.hide_render = True
    if o.type == "ARMATURE": o.name = "OLD_armature"
bpy.ops.wm.save_as_mainfile(filepath=out_work, compress=True)
print("WORK_OK", len(parts), sum(len(o.data.polygons) for o in parts))
