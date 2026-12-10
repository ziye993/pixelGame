# Count welded islands of every mesh in a GLB:  blender -b --factory-startup --python islands.py -- <glb> <out.json>
import bpy, bmesh, sys, json
a = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=a[0])
rep = []
for ob in [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]:
    bm = bmesh.new(); bm.from_mesh(ob.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.verts.ensure_lookup_table(); seen = set(); isl = []
    for v in bm.verts:
        if v.index in seen: continue
        st = [v]; seen.add(v.index); n = 0; zs = []
        while st:
            c = st.pop(); n += 1; zs.append(c.co.z)
            for e in c.link_edges:
                o = e.other_vert(c)
                if o.index not in seen: seen.add(o.index); st.append(o)
        isl.append((n, round(min(zs), 3), round(max(zs), 3)))
    isl.sort(reverse=True)
    rep.append({"name": ob.name, "faces": len(bm.faces), "tris": sum(len(f.verts) - 2 for f in bm.faces),
                "quads": sum(1 for f in bm.faces if len(f.verts) == 4), "islands": len(isl), "top": isl[:15]})
    bm.free()
json.dump(rep, open(a[1], "w"), indent=1); print("ISL_OK", json.dumps(rep)[:1500])
