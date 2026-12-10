# Leader 03: find where the hollow torso opens to the outside.
#   blender -b <file.blend> --python p4_cavity_mouths.py -- <label> [glb]
# From points inside the torso, cast ~4000 rays over the sphere. A ray that never meets LP_body leaves the cavity through
# an opening ("mouth"); it is reported by the point where it crosses the body's outer hull region. If it also misses every
# other mesh the opening is see-through from outside (the background shows through the character).
import bpy, sys, math, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
a = sys.argv[sys.argv.index("--") + 1:]
label = a[0]
if len(a) > 1 and a[1].endswith(".glb"):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=a[1])
for o in bpy.data.objects:
    if o.type == "ARMATURE": o.data.pose_position = "REST"
dg = bpy.context.evaluated_depsgraph_get(); dg.update()
def tree(objs):
    bm = bmesh.new()
    for o in objs:
        me = o.evaluated_get(dg).to_mesh(); t = bmesh.new(); t.from_mesh(me); t.transform(o.matrix_world)
        tm = bpy.data.meshes.new("t"); t.to_mesh(tm); bm.from_mesh(tm); bpy.data.meshes.remove(tm); t.free()
        o.evaluated_get(dg).to_mesh_clear()
    return BVHTree.FromBMesh(bm)
body_name = a[2] if len(a) > 2 else "LP_body"
meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.name != "Icosphere"]
if body_name.startswith("GROUP:"):
    sys.path.insert(0, __import__("os").path.dirname(__file__)); from p3_groups import GROUPS
    body = [o for o in meshes if o.name in {"HP_%d" % i for i in GROUPS[body_name[6:]]}]
else:
    body = [o for o in meshes if o.name == body_name] or [o for o in meshes if o.name.startswith(body_name)]
tb = tree(body); ta = tree(meshes)
N = 4000; ga = math.pi * (3 - math.sqrt(5))
dirs = [Vector((math.cos(ga*i) * math.sqrt(1-(1-2*(i+.5)/N)**2), math.sin(ga*i) * math.sqrt(1-(1-2*(i+.5)/N)**2), 1-2*(i+.5)/N)) for i in range(N)]
for pname, p in (("chest", Vector((0, -0.02, 1.03))), ("abdomen", Vector((0, -0.02, 0.88))), ("upper_chest", Vector((0, -0.02, 1.13)))):
    # inside test: first hit must be a back face (surface normal along the ray)
    loc, nrm, _, _ = tb.ray_cast(p, Vector((1, 0, 0)))
    inside = loc is not None and nrm.dot(Vector((1, 0, 0))) > 0
    esc = []; seethru = []
    for d in dirs:
        if tb.ray_cast(p, d)[0] is None:
            # where does it leave the body region? report the crossing of a 0.3 m sphere around the torso point
            q = p + d * 0.3
            esc.append(q)
            if ta.ray_cast(p, d)[0] is None:
                seethru.append(q)
    def clusters(pts):
        cl = {}
        for q in pts:
            k = ("L" if q.x > 0.08 else "R" if q.x < -0.08 else "C") + ("_up" if q.z > p.z + 0.12 else "_down" if q.z < p.z - 0.12 else "_mid") + ("_front" if q.y < -0.1 else "_back" if q.y > 0.1 else "_side")
            cl[k] = cl.get(k, 0) + 1
        return sorted(cl.items(), key=lambda kv: -kv[1])
    print("MOUTH %-10s %-11s inside_cavity=%s  rays escaping the body %4d/%d (%.1f%%): %s" % (label, pname, inside, len(esc), N, 100*len(esc)/N, clusters(esc)[:6]))
    print("MOUTH %-10s %-11s   ... and escaping the WHOLE character (see-through): %4d (%.1f%%): %s" % (label, pname, len(seethru), 100*len(seethru)/N, clusters(seethru)[:6]))
