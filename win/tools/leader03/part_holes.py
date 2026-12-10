# Boundary (open-cut) length per named part: blender -b --factory-startup --python part_holes.py -- <glb> part_a part_b ...
import bpy, bmesh, sys
a = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=a[0])
for n in a[1:]:
    ob = bpy.data.objects[n]; bm = bmesh.new(); bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    b = [e for e in bm.edges if e.is_boundary]; nm = [e for e in bm.edges if not e.is_manifold]
    print("HOLE", n, "faces", len(bm.faces), "boundary_edges", len(b), "boundary_len_m", round(sum(e.calc_length() for e in b), 3), "nonmanifold", len(nm))
    bm.free()
