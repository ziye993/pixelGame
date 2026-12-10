# Welded-topology audit (merges glTF seam splits) + extra-bone and joint-weight analysis.
#   blender -b --factory-startup --python audit_topology_welded.py -- <glb> <out.json>
import bpy, bmesh, sys, json
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
src, out = argv[0], argv[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
pre = set(bpy.data.objects.keys())
bpy.ops.import_scene.gltf(filepath=src)
rep = {"objects_before_import": sorted(pre), "objects": []}
for ob in bpy.data.objects:
    rep["objects"].append({"name": ob.name, "type": ob.type, "parent": ob.parent.name if ob.parent else None,
                           "hidden": ob.hide_get() if ob.name in bpy.context.view_layer.objects else None})
mesh = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
arm = mesh.parent
bm = bmesh.new(); bm.from_mesh(mesh.data)
before = len(bm.verts)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
after = len(bm.verts)
bm.verts.ensure_lookup_table()
nonman = [e for e in bm.edges if not e.is_manifold]
boundary = [e for e in bm.edges if e.is_boundary]
# islands
seen = set(); islands = []
for v in bm.verts:
    if v.index in seen: continue
    st = [v]; seen.add(v.index); members = []
    while st:
        c = st.pop(); members.append(c)
        for e in c.link_edges:
            o = e.other_vert(c)
            if o.index not in seen: seen.add(o.index); st.append(o)
    zs = [m.co.z for m in members]; xs = [m.co.x for m in members]; ys = [m.co.y for m in members]
    islands.append({"verts": len(members), "z": [round(min(zs), 3), round(max(zs), 3)],
                    "x": [round(min(xs), 3), round(max(xs), 3)], "y": [round(min(ys), 3), round(max(ys), 3)]})
islands.sort(key=lambda i: -i["verts"])
# vertex valence (poles)
val = {}
for v in bm.verts:
    k = len(v.link_edges); val[k] = val.get(k, 0) + 1
# degenerate / sliver faces
areas = [f.calc_area() for f in bm.faces]
tiny = sum(1 for a in areas if a < 1e-8)
# edge length stats
el = sorted(e.calc_length() for e in bm.edges)
# self-overlap proxy: faces whose centers are within 2mm of another face with opposite-ish normal
from mathutils.kdtree import KDTree
kd = KDTree(len(bm.faces))
for i, f in enumerate(bm.faces): kd.insert(f.calc_center_median(), i)
kd.balance()
bm.faces.ensure_lookup_table()
inner = 0
for f in bm.faces:
    c = f.calc_center_median()
    for (co, j, d) in kd.find_range(c, 0.003):
        if j != f.index and f.normal.dot(bm.faces[j].normal) < -0.5:
            inner += 1; break
rep["topology_welded"] = {"verts_raw": before, "verts_welded": after, "faces": len(bm.faces),
    "nonmanifold_edges": len(nonman), "boundary_edges": len(boundary), "islands": len(islands),
    "islands_top": islands[:25], "valence_hist": dict(sorted(val.items())), "degenerate_faces": tiny,
    "edge_len_p5_p50_p95_mm": [round(el[int(len(el) * q)] * 1000, 2) for q in (0.05, 0.5, 0.95)],
    "faces_with_backfacing_neighbor_within_3mm": inner}
bm.free()

# weights near joints: for each major joint, how many verts within 6cm and their dominant bones
groups = {g.index: g.name for g in mesh.vertex_groups}
mw = mesh.matrix_world
joints = {}
for jn in ["LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand", "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot", "Neck", "Spine1"]:
    b = arm.data.bones.get("mixamorig:" + jn)
    if not b: continue
    p = arm.matrix_world @ b.head_local
    cnt = 0; dom = {}; mixed = 0
    for v in mesh.data.vertices:
        if (mw @ v.co - p).length < 0.06:
            cnt += 1
            ws = sorted(((groups[g.group], g.weight) for g in v.groups), key=lambda x: -x[1])
            if ws:
                dom[ws[0][0]] = dom.get(ws[0][0], 0) + 1
                if len(ws) > 1 and ws[1][1] > 0.2: mixed += 1
    joints[jn] = {"verts_r6cm": cnt, "blended_share": round(mixed / max(cnt, 1), 3),
                  "dominant": dict(sorted(dom.items(), key=lambda x: -x[1])[:5])}
rep["joint_weights"] = joints

# extra bones: where are their verts
extra = {}
for g in mesh.vertex_groups:
    if g.name.startswith("mixamorig"): continue
    pts = [mw @ v.co for v in mesh.data.vertices for gg in v.groups if gg.group == g.index and gg.weight > 0.3]
    if pts:
        extra[g.name] = {"n": len(pts), "z": [round(min(p.z for p in pts), 3), round(max(p.z for p in pts), 3)],
                         "x": [round(min(p.x for p in pts), 3), round(max(p.x for p in pts), 3)],
                         "y": [round(min(p.y for p in pts), 3), round(max(p.y for p in pts), 3)]}
rep["extra_bone_regions_w>0.3"] = extra

# leakage: verts strongly weighted to a bone but far from it
leaks = {}
for v in mesh.data.vertices:
    wp = mw @ v.co
    for g in v.groups:
        if g.weight < 0.25: continue
        bn = groups[g.group]; b = arm.data.bones.get(bn)
        if not b: continue
        h = arm.matrix_world @ b.head_local; t = arm.matrix_world @ b.tail_local
        # distance to bone segment
        d = t - h; L = d.length
        s = max(0, min(1, (wp - h).dot(d) / (L * L))) if L > 0 else 0
        dist = (wp - (h + d * s)).length
        lim = 0.25 if bn.endswith(("Head", "Hips", "Spine", "Spine1", "Spine2")) else 0.16
        if dist > lim:
            leaks[bn] = leaks.get(bn, 0) + 1
rep["weight_leak_verts(w>0.25, far from bone)"] = dict(sorted(leaks.items(), key=lambda x: -x[1]))

json.dump(rep, open(out, "w", encoding="utf-8"), indent=1)
print("AUDIT2_OK")
