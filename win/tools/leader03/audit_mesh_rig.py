# Leader 03 audit: run headless
#   blender -b --factory-startup --python audit_mesh_rig.py -- <glb> <out.json>
# Measures mesh topology, skeleton, skin weights and animation takes of a skinned glTF.
import bpy, bmesh, sys, json, math
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
src, out = argv[0], argv[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)

report = {"file": src, "meshes": [], "armatures": [], "actions": []}

for ob in bpy.data.objects:
    if ob.type != "MESH":
        continue
    me = ob.data
    bm = bmesh.new(); bm.from_mesh(me)
    tris = sum(len(f.verts) - 2 for f in bm.faces)
    quads = sum(1 for f in bm.faces if len(f.verts) == 4)
    ngons = sum(1 for f in bm.faces if len(f.verts) > 4)
    nonman = sum(1 for e in bm.edges if not e.is_manifold)
    boundary = sum(1 for e in bm.edges if e.is_boundary)
    loose = sum(1 for v in bm.verts if not v.link_edges)
    # connected islands
    seen = set(); islands = []
    for v in bm.verts:
        if v.index in seen: continue
        stack = [v]; n = 0; seen.add(v.index)
        while stack:
            c = stack.pop(); n += 1
            for e in c.link_edges:
                o = e.other_vert(c)
                if o.index not in seen:
                    seen.add(o.index); stack.append(o)
        islands.append(n)
    islands.sort(reverse=True)
    bm.free()
    # bounding box in world
    ws = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    mn = [min(p[i] for p in ws) for i in range(3)]; mx = [max(p[i] for p in ws) for i in range(3)]
    # weights
    groups = {g.index: g.name for g in ob.vertex_groups}
    infl_hist = {}; unweighted = 0; maxinf = 0; nonnorm = 0
    bone_verts = {}
    for v in me.vertices:
        ws_ = [(groups[g.group], g.weight) for g in v.groups if g.weight > 1e-4]
        k = len(ws_); infl_hist[k] = infl_hist.get(k, 0) + 1
        maxinf = max(maxinf, k)
        if k == 0: unweighted += 1
        s = sum(w for _, w in ws_)
        if k and abs(s - 1) > 0.02: nonnorm += 1
        for b, w in ws_:
            if w > 0.05:
                bone_verts[b] = bone_verts.get(b, 0) + 1
    report["meshes"].append({
        "name": ob.name, "verts": len(me.vertices), "faces": len(me.polygons), "tris": tris,
        "quads": quads, "ngons": ngons, "nonmanifold_edges": nonman, "boundary_edges": boundary,
        "loose_verts": loose, "islands": len(islands), "largest_islands": islands[:12],
        "small_islands_lt50": sum(1 for i in islands if i < 50),
        "bbox_min": mn, "bbox_max": mx,
        "materials": [m.name for m in me.materials if m],
        "uv_layers": [u.name for u in me.uv_layers],
        "vertex_groups": len(ob.vertex_groups),
        "influence_histogram": {str(k): v for k, v in sorted(infl_hist.items())},
        "unweighted_verts": unweighted, "non_normalized_verts": nonnorm, "max_influences": maxinf,
        "verts_per_bone_w>0.05": dict(sorted(bone_verts.items(), key=lambda x: -x[1])),
        "shape_keys": [k.name for k in me.shape_keys.key_blocks] if me.shape_keys else [],
        "parent": ob.parent.name if ob.parent else None,
    })

for ob in bpy.data.objects:
    if ob.type != "ARMATURE":
        continue
    arm = ob.data
    bones = []
    for b in arm.bones:
        bones.append({"name": b.name, "parent": b.parent.name if b.parent else None,
                      "head": [round(x, 4) for x in (ob.matrix_world @ b.head_local)],
                      "tail": [round(x, 4) for x in (ob.matrix_world @ b.tail_local)],
                      "length": round(b.length * ob.matrix_world.to_scale()[0], 4)})
    report["armatures"].append({"name": ob.name, "bone_count": len(arm.bones),
                                "scale": list(ob.matrix_world.to_scale()), "bones": bones})

for act in bpy.data.actions:
    fr = act.frame_range
    report["actions"].append({"name": act.name, "frames": [fr[0], fr[1]],
                              "seconds_at_scene_fps": (fr[1] - fr[0]) / bpy.context.scene.render.fps})
report["scene_fps"] = bpy.context.scene.render.fps

with open(out, "w", encoding="utf-8") as f:
    json.dump(report, f, indent=1)
print("AUDIT_OK", out)
