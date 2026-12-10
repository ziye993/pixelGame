# Approach A feasibility: split the fused Meshy shell into parts by bone-weight regions; measure the holes left behind.
#   blender -b --factory-startup --python separation_test.py -- <glb> <out.json> <out.blend>
import bpy, bmesh, sys, json
a = sys.argv[sys.argv.index("--") + 1:]
src, out, blend = a[0], a[1], a[2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
mesh = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
arm = mesh.parent
G = {g.index: g.name for g in mesh.vertex_groups}
PARTS = {
  "scarf_cape": ("Bone_022", "Bone_023", "Bone_024", "Bone_025", "Bone_026", "Bone_027"),
  "pouches": ("Bone_010", "Bone_011", "Bone_012", "Bone_013"),
}
def w(v, names):
    return sum(g.weight for g in v.groups if G[g.group] in names)
bm = bmesh.new(); bm.from_mesh(mesh.data)
dl = bm.verts.layers.deform.active
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
rep = {"total_faces": len(bm.faces)}
for part, names in PARTS.items():
    idx = {G2: n for G2, n in G.items()}
    sel = []
    for f in bm.faces:
        s = 0
        for v in f.verts:
            d = v[dl]; s += sum(wt for gi, wt in d.items() if G.get(gi) in names)
        if s / len(f.verts) > 0.5: sel.append(f)
    fs = set(sel)
    border = [e for f in sel for e in f.edges if any(lf not in fs for lf in e.link_faces)]
    border = list(set(border))
    blen = sum(e.calc_length() for e in border)
    # loops: connected components of border edges
    adj = {}
    for e in border:
        for v in e.verts: adj.setdefault(v, []).append(e)
    seen = set(); loops = 0
    for e in border:
        if e in seen: continue
        loops += 1; st = [e]; seen.add(e)
        while st:
            c = st.pop()
            for v in c.verts:
                for n in adj[v]:
                    if n not in seen: seen.add(n); st.append(n)
    area = sum(f.calc_area() for f in sel)
    rep[part] = {"faces": len(sel), "area_m2": round(area, 4), "cut_length_m": round(blen, 3), "cut_loops": loops}
    for f in sel: f.select = True
    for f in bm.faces:
        if f not in fs: f.select = False
    mesh.data.update()
bm.free()
json.dump(rep, open(out, "w"), indent=1); print("SEP_OK", json.dumps(rep))
