# Leader 03 hole investigation: where is the body solid, where is it a hollow shell or a single open sheet?
#   blender -b <file.blend|--factory-startup> --python p4_hollow_probe.py -- <label> <out.json> [glb-to-import] [--rest]
# Uses the rig's rest bone heads (from leader03_rigged.blend coordinates: feet z=0, front -Y, 1.67 m) to place probe lines:
#   torso lines along X and along Y at shoulder / chest / abdomen height, and upper-arm lines across each arm near the shoulder.
# For every line it lists each surface crossing (position along the line, object, and whether the surface faces the ray),
# which tells a solid section (enter ... exit) from a double-walled thin shell (enter, exit 4 mm later, ..., empty middle)
# from a single open sheet (one crossing, nothing behind it).
import bpy, sys, json, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
a = sys.argv[sys.argv.index("--") + 1:]
label, out = a[0], a[1]
if len(a) > 2 and a[2].endswith(".glb"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=a[2])
dg = bpy.context.evaluated_depsgraph_get()
# rest pose: freeze armatures in rest so skinned meshes are evaluated undeformed
for o in bpy.data.objects:
    if o.type == "ARMATURE":
        o.data.pose_position = "REST"
dg.update()
meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.name != "Icosphere" and not o.hide_render
          and (o.name.startswith(("HP_", "LP_")) or len(sys.argv) > 0)]
# one BVH per object, world space, evaluated
trees = {}
info = {}
for o in meshes:
    ev = o.evaluated_get(dg)
    me = ev.to_mesh()
    bm = bmesh.new(); bm.from_mesh(me); bm.transform(o.matrix_world)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    nb = sum(1 for e in bm.edges if e.is_boundary)
    info[o.name] = {"faces": len(bm.faces), "boundary_edges": nb}
    trees[o.name] = BVHTree.FromBMesh(bm)
    ev.to_mesh_clear()
# probe heights and extents come from the game rig (same space for every file)
P = {
    "shoulder": 1.13, "chest": 1.03, "abdomen": 0.88, "waist": 0.80,
}
lines = []
for k, z in P.items():
    lines.append(("torso_x_" + k, Vector((-0.6, -0.02, z)), Vector((1, 0, 0)), 1.2))
    lines.append(("torso_y_" + k, Vector((0.0, -0.6, z)), Vector((0, 1, 0)), 1.2))
# upper arms (T-pose rig): arm runs along +-X from the shoulder at ~x 0.17, z ~1.13; probe across it vertically and front-back
for side, sx in (("L", 1), ("R", -1)):
    for xo in (0.17, 0.22, 0.28, 0.35, 0.42, 0.47):
        lines.append(("arm%s_z_x%.2f" % (side, xo), Vector((sx * xo, -0.02, 1.45)), Vector((0, 0, -1)), 0.7))
        lines.append(("arm%s_y_x%.2f" % (side, xo), Vector((sx * xo, -0.4, 1.13)), Vector((0, 1, 0)), 0.8))
res = {"label": label, "objects": info, "lines": {}}
for name, o, d, L in lines:
    hits = []
    for on, t in trees.items():
        start = o.copy(); travelled = 0.0
        while travelled < L:
            loc, nrm, idx, dist = t.ray_cast(start, d, L - travelled)
            if loc is None:
                break
            s = travelled + dist
            hits.append((round(s, 4), on, "in" if nrm.dot(d) < 0 else "out"))
            travelled = s + 1e-4; start = o + d * travelled
    hits.sort()
    res["lines"][name] = hits
json.dump(res, open(out, "w"), indent=1)
for name in res["lines"]:
    h = res["lines"][name]
    print("PROBE %-7s %-18s n=%2d  %s" % (label, name, len(h), " ".join("%.3f%s:%s" % (s, "+" if f == "in" else "-", on.replace("LP_", "").replace("HP_", "")) for s, on, f in h)))
print("PROBE_OK")
