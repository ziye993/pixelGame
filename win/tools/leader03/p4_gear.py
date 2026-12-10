# Leader 03 v3: every equipment piece as its own closed low-poly object (belt, each pouch, each knee pad, each thigh rig).
#   blender -b <lowpoly_solid.blend> --python p4_gear.py -- <highpoly_v3.blend> <out.blend>
# v2 fused each group into one voxel union (belt + pouches as one mesh). Here each Tripo part is voxel-closed,
# smoothed and decimated on its own, named LP_<group>_<part id>, and the old group object is removed.
# The triangle budget of a group is shared by surface area (at least 250 per piece).
import bpy, bmesh, sys, os, functools
print = functools.partial(print, flush=True)
sys.path.insert(0, os.path.dirname(__file__))
from p3_groups import GROUPS

a = sys.argv[sys.argv.index("--") + 1:]
hp_blend, out = a[0], a[1]
PLAN = {"BELT_GEAR": ("LP_belt_gear", 2600), "THIGH_GEAR": ("LP_thigh_gear", 1800), "KNEE_PADS": ("LP_knee_pads", 1000)}
VOXEL = 0.003
sc = bpy.context.scene; vl = bpy.context.view_layer
need = sorted({"HP_%d" % i for g in PLAN for i in GROUPS[g]})
with bpy.data.libraries.load(hp_blend, link=False) as (src, dst):
    dst.objects = [n for n in need if n in src.objects]
hp = {o.name: o for o in dst.objects}

def only(o):
    vl.update()
    for x in sc.objects: x.select_set(False)
    o.select_set(True); vl.objects.active = o

def islands(b):
    seen = set(); res = []
    for f in b.faces:
        if f in seen: continue
        isl = []; st = [f]; seen.add(f)
        while st:
            c = st.pop(); isl.append(c)
            for e in c.edges:
                for g in e.link_faces:
                    if g not in seen: seen.add(g); st.append(g)
        res.append(isl)
    return res

made = []
for grp, (old_name, budget) in PLAN.items():
    ids = [i for i in GROUPS[grp] if "HP_%d" % i in hp]
    area = {}
    for i in ids:
        me = hp["HP_%d" % i].data
        area[i] = sum(p.area for p in me.polygons)
    tot = sum(area.values())
    for i in ids:
        src_o = hp["HP_%d" % i]
        me = src_o.data.copy(); me.transform(src_o.matrix_world)
        o = bpy.data.objects.new("LP_%s_%d" % (grp.lower(), i), me); sc.collection.objects.link(o)
        only(o)
        me.remesh_voxel_size = VOXEL; me.use_remesh_fix_poles = True
        bpy.ops.object.voxel_remesh()
        sm = o.modifiers.new("sm", "SMOOTH"); sm.factor = 0.5; sm.iterations = 2
        bpy.ops.object.modifier_apply(modifier=sm.name)
        target = max(250, int(budget * area[i] / tot))
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        dc = o.modifiers.new("dec", "DECIMATE"); dc.decimate_type = "COLLAPSE"; dc.ratio = min(1.0, target / max(tris, 1)); dc.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dc.name)
        b = bmesh.new(); b.from_mesh(o.data)
        isl = islands(b); isl.sort(key=len, reverse=True)
        bmesh.ops.delete(b, geom=[f for s in isl[1:] if len(s) < 12 for f in s], context="FACES")
        bmesh.ops.recalc_face_normals(b, faces=b.faces)
        nm = sum(1 for e in b.edges if not e.is_manifold); ni = len(islands(b))
        b.to_mesh(o.data); b.free()
        o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
        o.data.materials.clear()
        for c in list(o.users_collection):
            c.objects.unlink(o)
        cols = bpy.data.objects[old_name].users_collection if old_name in bpy.data.objects else ()
        tgt = cols[0] if cols else sc.collection
        tgt.objects.link(o)
        made.append(o.name)
        print("GEAR %-22s tris %5d shells %d nonmanifold %d" % (o.name, len(o.data.polygons), ni, nm))
    if old_name in bpy.data.objects:
        bpy.data.objects.remove(bpy.data.objects[old_name])
for o in list(hp.values()):
    if o.name in bpy.data.objects: bpy.data.objects.remove(o)
bpy.ops.outliner.orphans_purge(do_recursive=True)
bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)
print("GEAR_OK", len(made), "pieces")
