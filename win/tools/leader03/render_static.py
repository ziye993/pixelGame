# Static renders of a (multi-part) GLB, random colour per part unless textured.
#   blender -b --factory-startup --python render_static.py -- <glb> <outdir> [parts|tex]
import bpy, sys, os, random, math
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
src, outd = a[0], a[1]; mode = a[2] if len(a) > 2 else "parts"
hide = [h for h in a[3:]]  # part names to remove before rendering
os.makedirs(outd, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=src)
for h in hide:
    if h in bpy.data.objects: bpy.data.objects.remove(bpy.data.objects[h])
meshes = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]
random.seed(3)
if mode == "parts":
    for o in meshes:
        m = bpy.data.materials.new(o.name); m.use_nodes = True
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value = (*[random.uniform(0.25, 0.95) for _ in range(3)], 1); b.inputs["Roughness"].default_value = 0.6
        o.data.materials.clear(); o.data.materials.append(m)
pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
lo = Vector([min(p[i] for p in pts) for i in range(3)]); hi = Vector([max(p[i] for p in pts) for i in range(3)])
H = hi.z - lo.z; print("BOUNDS", lo[:], hi[:])
sc = bpy.context.scene
try: sc.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError: sc.render.engine = "BLENDER_EEVEE"
sc.render.resolution_x = sc.render.resolution_y = 900; sc.render.film_transparent = False
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.11, 0.12, 0.16, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 1.2
for rot, e in (((50, 0, 30), 3.5), ((60, 0, 200), 1.5)):
    ld = bpy.data.lights.new("l", "SUN"); ld.energy = e; lo_ = bpy.data.objects.new("l", ld); lo_.rotation_euler = [math.radians(r) for r in rot]; sc.collection.objects.link(lo_)
cd = bpy.data.cameras.new("c"); cam = bpy.data.objects.new("c", cd); sc.collection.objects.link(cam); sc.camera = cam
cd.type = "ORTHO"
# front of character assumed -Y (glTF +Z forward -> Blender -Y)
views = {"front": ((0, -1, 0), (0, 0, 0.5), 1.15), "back": ((0, 1, 0), (0, 0, 0.5), 1.15),
         "three_q": ((0.7, -1, 0.25), (0, 0, 0.5), 1.15),
         "head": ((0.35, -1, 0.1), (0, 0, 0.86), 0.36), "hand_r": ((0.0, -1, 0.35), (-0.30, 0, 0.66), 0.22),
         "hand_l": ((0.0, -1, 0.35), (0.30, 0, 0.66), 0.22), "belt": ((0.4, -1, 0.1), (0, 0, 0.56), 0.42)}
for n, (d, tgt, size) in views.items():
    t = Vector((lo.x + (hi.x - lo.x) * (0.5 + tgt[0]) if False else tgt[0] * H + (lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z + tgt[2] * H))
    dv = Vector(d).normalized()
    cam.location = t + dv * 5
    cam.rotation_euler = (-dv).to_track_quat("-Z", "Y").to_euler()
    cd.ortho_scale = size * H
    sc.render.filepath = os.path.join(outd, n + ".png"); bpy.ops.render.render(write_still=True)
print("STATIC_OK")
