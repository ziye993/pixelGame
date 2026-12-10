# One thumbnail per part (part red, rest grey), front+back, for identification.
#   blender -b --factory-startup --python part_id_sheet.py -- <glb> <outdir>
import bpy, sys, os, math
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
src, outd = a[0], a[1]; os.makedirs(outd, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=src)
parts = sorted([o for o in bpy.data.objects if o.type == "MESH"], key=lambda o: int(o.name.split("_")[-1]) if o.name.split("_")[-1].isdigit() else 999)
for o in parts:
    m = o.modifiers.new("d", "DECIMATE"); m.ratio = 0.04
def mat(n, c):
    m = bpy.data.materials.new(n); m.use_nodes = True
    b = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED"); b.inputs["Base Color"].default_value = c; return m
grey, red = mat("g", (0.55, 0.57, 0.62, 1)), mat("r", (0.95, 0.08, 0.05, 1))
for o in parts: o.data.materials.clear(); o.data.materials.append(grey)
sc = bpy.context.scene
try: sc.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError: sc.render.engine = "BLENDER_EEVEE"
sc.render.resolution_x, sc.render.resolution_y = 260, 300
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (0.12, 0.13, 0.17, 1)
ld = bpy.data.lights.new("l", "SUN"); ld.energy = 3; lo = bpy.data.objects.new("l", ld); lo.rotation_euler = (math.radians(40), 0, math.radians(20)); sc.collection.objects.link(lo)
cd = bpy.data.cameras.new("c"); cd.type = "ORTHO"; cd.ortho_scale = 1.08; cam = bpy.data.objects.new("c", cd); sc.collection.objects.link(cam); sc.camera = cam
for o in parts:
    o.data.materials[0] = red
    for v, y in (("f", -1), ("b", 1)):
        cam.location = (0, 4 * y, 0.5); cam.rotation_euler = (math.radians(90), 0, 0 if y < 0 else math.radians(180))
        sc.render.filepath = os.path.join(outd, "%s_%s.png" % (o.name, v)); bpy.ops.render.render(write_still=True)
    o.data.materials[0] = grey
print("IDS_OK", len(parts))
