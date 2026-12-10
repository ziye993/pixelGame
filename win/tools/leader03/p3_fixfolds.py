# Remove QuadriFlow folds and slits from the solid low-poly meshes.
#   blender -b <leader03_lowpoly.blend> --python p3_fixfolds.py
# Milestone 1 shipped LP_body with 35 near-reversed edges (> 120 deg) and 169 creases > 75 deg, and LP_head with 9
# folds: they rendered as dark slashes on the shirt and shards on the face whatever the textures were.
#   1. relax a one-ring patch around every crease (clears the shallow folds);
#   2. what is left are slits (two walls of the voxel union facing each other, e.g. under the chest strap):
#      cut the faces around them, fill the hole, relax the patch.
# The cape and scarf are thin closed sheets whose rims fold by design, so they are not touched.
# p3_bake.py re-unwraps every mesh, so the new faces need no UVs here.
import bpy, bmesh, math

TARGETS = ("LP_body", "LP_head")
LIMIT = math.radians(75)
SLIT = math.radians(100)


def creases(b, lim=LIMIT):
    b.normal_update()
    return [e for e in b.edges if e.is_manifold and e.calc_face_angle(0) > lim]


def relax(b, passes):
    for it in range(passes):
        cr = creases(b)
        if not cr:
            return it
        vs = set(v for e in cr for v in e.verts)
        vs |= set(x for v in list(vs) for le in v.link_edges for x in le.verts)
        bmesh.ops.smooth_vert(b, verts=list(vs), factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    return passes


for name in TARGETS:
    o = bpy.data.objects[name]
    b = bmesh.new(); b.from_mesh(o.data)
    n0 = len(creases(b)); f0 = len(creases(b, math.radians(120)))
    relax(b, 60)
    n1 = len(creases(b))
    cuts = 0
    for rnd in range(4):
        slits = creases(b, SLIT)
        if not slits:
            break
        faces = set(f for e in slits for f in e.link_faces)
        for _ in range(2):
            faces |= set(g for f in list(faces) for v in f.verts for g in v.link_faces)
        bmesh.ops.delete(b, geom=list(faces), context="FACES_ONLY")
        # drop loose edges/verts the cut left, then cap every hole
        bmesh.ops.delete(b, geom=[e for e in b.edges if not e.link_faces], context="EDGES")
        bmesh.ops.delete(b, geom=[v for v in b.verts if not v.link_edges], context="VERTS")
        bnd = [e for e in b.edges if e.is_boundary]
        res = bmesh.ops.holes_fill(b, edges=bnd, sides=0)
        new = res["faces"]
        bmesh.ops.triangulate(b, faces=new)
        bmesh.ops.recalc_face_normals(b, faces=b.faces)
        patch = set(v for f in b.faces for v in f.verts if any(e.is_boundary for e in v.link_edges))
        cuts += len(faces)
        relax(b, 30)
    relax(b, 60)
    left = creases(b); slits_left = creases(b, SLIT)
    nonman = sum(1 for e in b.edges if not e.is_manifold)
    b.to_mesh(o.data); o.data.update(); b.free()
    o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
    print("FOLDS %s creases>75 %d -> relax %d -> final %d; folds>120 was %d; slits left %d; cut %d faces; non-manifold %d; faces %d"
          % (name, n0, n1, len(left), f0, len(slits_left), cuts, nonman, len(o.data.polygons)))
bpy.ops.wm.save_mainfile(compress=True)
print("FOLDS_OK")
