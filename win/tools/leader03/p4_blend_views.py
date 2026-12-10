# Quick orthographic front / side / back views of every LP_* (or HP_*) mesh in a .blend, flat colour per object.
#   blender -b <file.blend> --python p4_blend_views.py -- <out_prefix> [LP_|HP_]
import bpy, sys, random, math
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
pref, kind = a[0], (a[1] if len(a) > 1 else "LP_")
sc = bpy.context.scene
for o in bpy.data.objects:
    if o.type == "ARMATURE": o.data.pose_position = "REST"
ms = [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(kind)]
for o in bpy.data.objects:
    if o.type in ("MESH", "LIGHT", "CAMERA") and o not in ms:
        o.hide_render = True
for o in ms:
    o.hide_render = False
    if o.name not in bpy.context.view_layer.objects:
        sc.collection.objects.link(o)
    random.seed(hash(o.name) % 9973)
    m = bpy.data.materials.new("flat_" + o.name); m.use_nodes = True
    bs = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bs.inputs["Base Color"].default_value = (0.35 + 0.5 * random.random(), 0.35 + 0.5 * random.random(), 0.35 + 0.5 * random.random(), 1)
    o.data.materials.clear(); o.data.materials.append(m)
pts = [o.matrix_world @ Vector(c) for o in ms for c in o.bound_box]
zmin = min(p.z for p in pts); zmax = max(p.z for p in pts); H = zmax - zmin
cam = bpy.data.objects.new("vcam", bpy.data.cameras.new("vcam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"; cam.data.ortho_scale = H * 1.15
sun = bpy.data.objects.new("vsun", bpy.data.lights.new("vsun", "SUN")); sc.collection.objects.link(sun); sun.rotation_euler = (0.7, 0.3, 0.6)
sun.data.energy = 3
sc.render.resolution_x = 700; sc.render.resolution_y = 800; sc.render.film_transparent = False
try: sc.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError: sc.render.engine = "BLENDER_EEVEE"
if sc.world is None: sc.world = bpy.data.worlds.new("w")
for name, loc, rot in (("front", (0, -6, zmin + H / 2), (math.pi / 2, 0, 0)), ("side", (6, 0, zmin + H / 2), (math.pi / 2, 0, math.pi / 2)),
                       ("back", (0, 6, zmin + H / 2), (math.pi / 2, 0, math.pi))):
    cam.location = loc; cam.rotation_euler = rot
    sc.render.filepath = "%s_%s.png" % (pref, name); bpy.ops.render.render(write_still=True)
print("VIEWS_OK", pref, "height %.3f" % H)
