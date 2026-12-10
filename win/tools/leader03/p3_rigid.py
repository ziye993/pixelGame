# Leader 03: rebuild the rigid accessory meshes as closed, manifold low-poly shells.
#   blender -b <leader03_lowpoly.blend> --python p3_rigid.py -- <leader03_highpoly.blend>
# Milestone 1 decimated the Tripo parts directly; that left hair with 407 shells and 4,773 non-manifold edges,
# and the unwrap shattered into ~3,000 islands that filled half the atlas. Here each group's high-poly parts are
# voxel-unioned (closed and manifold by construction), lightly smoothed, then collapse-decimated to the budget.
import bpy, sys, os, bmesh
sys.path.insert(0, os.path.dirname(__file__))
from p3_groups import GROUPS

hp_blend = sys.argv[sys.argv.index("--") + 1:][0]
# group -> (low-poly object, voxel size m, target triangles)
PLAN = {
    "HAIR": ("LP_hair", 0.0035, 5000),
    "GOGGLES": ("LP_goggles", 0.0025, 1800),
    "BELT_GEAR": ("LP_belt_gear", 0.0035, 2600),
    "THIGH_GEAR": ("LP_thigh_gear", 0.0035, 1800),
    "KNEE_PADS": ("LP_knee_pads", 0.0035, 1000),
}
need = sorted({"HP_%d" % i for g in PLAN for i in GROUPS[g]})
with bpy.data.libraries.load(hp_blend, link=False) as (src, dst):
    dst.objects = [n for n in need if n in src.objects]
hp = {o.name: o for o in dst.objects}
vl = bpy.context.view_layer
sc = bpy.context.scene


def only(objs, active):
    vl.update()
    for o in sc.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    vl.objects.active = active


def shells_and_nonmanifold(me):
    b = bmesh.new(); b.from_mesh(me)
    nm = sum(1 for e in b.edges if not e.is_manifold)
    seen = set(); n = 0
    for f in b.faces:
        if f.index in seen:
            continue
        n += 1; st = [f]; seen.add(f.index)
        while st:
            c = st.pop()
            for e in c.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index); st.append(g)
    b.free()
    return n, nm


for grp, (lpname, voxel, target) in PLAN.items():
    lp = bpy.data.objects[lpname]
    assert all(abs(lp.matrix_world[i][j] - (1.0 if i == j else 0.0)) < 1e-6 for i in range(4) for j in range(4)), lpname
    parts = []
    for i in GROUPS[grp]:
        o = hp["HP_%d" % i].copy(); o.data = o.data.copy()
        sc.collection.objects.link(o); parts.append(o)
    only(parts, parts[0])
    bpy.ops.object.join()
    work = parts[0]
    only([work], work)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    rm = work.modifiers.new("vox", "REMESH"); rm.mode = "VOXEL"; rm.voxel_size = voxel; rm.adaptivity = 0.0
    bpy.ops.object.modifier_apply(modifier=rm.name)
    sm = work.modifiers.new("sm", "SMOOTH"); sm.factor = 0.5; sm.iterations = 2
    bpy.ops.object.modifier_apply(modifier=sm.name)
    tris = sum(len(p.vertices) - 2 for p in work.data.polygons)
    dc = work.modifiers.new("dec", "DECIMATE"); dc.decimate_type = "COLLAPSE"; dc.ratio = min(1.0, target / tris)
    dc.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=dc.name)
    # drop specks left by the voxeliser (fewer than 12 faces, fully inside the group)
    b = bmesh.new(); b.from_mesh(work.data)
    seen = set(); kill = []
    for f in b.faces:
        if f in seen:
            continue
        isl = []; st = [f]; seen.add(f)
        while st:
            c = st.pop(); isl.append(c)
            for e in c.edges:
                for g in e.link_faces:
                    if g not in seen:
                        seen.add(g); st.append(g)
        if len(isl) < 12:
            kill.extend(isl)
    bmesh.ops.delete(b, geom=kill, context="FACES")
    bmesh.ops.recalc_face_normals(b, faces=b.faces)
    b.to_mesh(work.data); b.free()
    work.data.polygons.foreach_set("use_smooth", [True] * len(work.data.polygons))
    old = lp.data
    newme = work.data; newme.name = lpname
    old.name = lpname + "_m1"
    lp.data = newme
    bpy.data.objects.remove(work)
    bpy.data.meshes.remove(old)
    n, nm = shells_and_nonmanifold(lp.data)
    print("RIGID %s tris %d shells %d nonmanifold %d" % (lpname, len(lp.data.polygons), n, nm))

for o in list(hp.values()):
    if o.name in bpy.data.objects:
        bpy.data.objects.remove(o)
bpy.ops.outliner.orphans_purge(do_recursive=True)
bpy.ops.wm.save_mainfile(compress=True)
print("RIGID_OK")
