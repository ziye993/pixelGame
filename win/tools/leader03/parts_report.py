# Per-part stats for a multi-object GLB: blender -b --factory-startup --python parts_report.py -- <glb> <out.json>
import bpy, sys, json
a = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=a[0])
rep = []
for ob in [o for o in bpy.data.objects if o.type == "MESH"]:
    me = ob.data; mw = ob.matrix_world
    if not me.vertices: continue
    xs, ys, zs = zip(*[(mw @ v.co)[:] for v in list(me.vertices)[::max(1, len(me.vertices)//4000)]])
    rep.append({"name": ob.name, "faces": len(me.polygons), "c": [round(sum(xs)/len(xs), 3), round(sum(ys)/len(ys), 3), round(sum(zs)/len(zs), 3)],
                "x": [round(min(xs), 3), round(max(xs), 3)], "y": [round(min(ys), 3), round(max(ys), 3)], "z": [round(min(zs), 3), round(max(zs), 3)]})
rep.sort(key=lambda r: -r["c"][2])
json.dump(rep, open(a[1], "w"), indent=1)
for r in rep: print("PART", r["name"], r["faces"], "c", r["c"], "z", r["z"], "x", r["x"])
