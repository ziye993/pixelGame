# Leader 03 v3: build LP_body as a SOLID closed body (no hollow costume).
#   blender -b <lowpoly_reshaped.blend> --python p4_solid_body.py -- <highpoly_v3.blend> <out.blend> [target_tris]
# Why (records/leader03/phase4/HOLES-INVESTIGATION.md): the Tripo body parts are a hollow costume with no body inside;
# the old low-poly kept that cavity and retopology opened it at the shoulders. Here:
#   1. a torso filler is lofted slice by slice inside the costume: at each height, rays from the spine axis find the
#      costume's OUTER wall in 24 directions and the filler ring sits 4 mm inside it (so it overlaps the walls);
#   2. filler + costume parts are fused by one voxel remesh (solid volume, walls and filler become one);
#   3. every inner island (sealed voids) is deleted, the outer surface is smoothed and decimated to the budget.
# Acceptance: p4_cavity_mouths.py reports 0 escaping rays from inside the torso.
import bpy, bmesh, sys, os, math, functools
print = functools.partial(print, flush=True)
from mathutils import Vector
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(__file__))
from p3_groups import GROUPS

a = sys.argv[sys.argv.index("--") + 1:]
hp_blend, out = a[0], a[1]
TARGET = int(a[2]) if len(a) > 2 else 11000
VOXEL = 0.004
INSET = 0.004
P = "mixamorig:"
sc = bpy.context.scene; vl = bpy.context.view_layer
arm = bpy.data.objects["Leader03_armature"]
B = lambda n: arm.matrix_world @ arm.data.bones[P + n].head_local

need = ["HP_%d" % i for i in GROUPS["BODY"]]
with bpy.data.libraries.load(hp_blend, link=False) as (src, dst):
    dst.objects = [n for n in need if n in src.objects]
print("SOLID step load", len(dst.objects))
parts = []
for o in dst.objects:
    sc.collection.objects.link(o); parts.append(o)

# BVH of the costume (world space)
bm = bmesh.new()
for o in parts:
    t = bmesh.new(); t.from_mesh(o.data); t.transform(o.matrix_world)
    tm = bpy.data.meshes.new("t"); t.to_mesh(tm); bm.from_mesh(tm); bpy.data.meshes.remove(tm); t.free()
tree = BVHTree.FromBMesh(bm)
costume = bpy.data.meshes.new("costume"); bm.to_mesh(costume); bm.free()
for o in parts: bpy.data.objects.remove(o)
print("SOLID step bvh")

# ---- 1. torso filler loft ----
spine = [B(n) for n in ("Hips", "Spine", "Spine1", "Spine2", "Neck")]
def axis_at(z):
    for i in range(len(spine) - 1):
        a0, a1 = spine[i], spine[i + 1]
        if a0.z <= z <= a1.z:
            t = (z - a0.z) / max(a1.z - a0.z, 1e-9); return a0.lerp(a1, t)
    return spine[0] if z < spine[0].z else spine[-1]
z0 = B("LeftUpLeg").z - 0.05          # just below the hip joints, inside the pelvis
z1 = B("Neck").z + 0.015              # neck base (scarf and head cover it)
NDIR = 24; RMAX = 0.20; STEP = 0.012
rings = []
prev = None
z = z0
while z <= z1 + 1e-6:
    c = axis_at(z); c = Vector((0.0, c.y, z))
    ring = []
    for k in range(NDIR):
        ang = 2 * math.pi * k / NDIR
        d = Vector((math.cos(ang), math.sin(ang), 0))
        # walk all hits along the ray; the outer wall is the last hit within RMAX that faces outward
        start = c.copy(); trav = 0.0; outer = None
        while trav < RMAX:
            loc, nrm, idx, dist = tree.ray_cast(start, d, RMAX - trav)
            if loc is None: break
            trav += dist + 1e-4; start = c + d * trav
            if nrm.dot(d) > 0: outer = trav
        r = (outer - INSET) if outer else None
        ring.append(r)
    # fill missing directions from neighbours, then from the previous ring
    for k in range(NDIR):
        if ring[k] is None:
            nb = [ring[(k + j) % NDIR] for j in (-2, -1, 1, 2) if ring[(k + j) % NDIR] is not None]
            ring[k] = (sum(nb) / len(nb)) if nb else (prev[1][k] if prev else 0.05)
    # limit growth between slices (keeps the loft out of arms at shoulder level)
    if prev:
        ring = [min(r, pr + 0.012) for r, pr in zip(ring, prev[1])]
    rings.append((c, ring)); prev = rings[-1]
    z += STEP
# taper the top two rings into the neck so the filler closes under the scarf
neck_r = 0.055
for j, f in ((1, 0.6), (0, 1.0)):
    c, ring = rings[-1 - j]
    rings[-1 - j] = (c, [r * (1 - f) + neck_r * f if r > neck_r else r for r in ring])
fb = bmesh.new()
vr = []
for c, ring in rings:
    row = []
    for k, r in enumerate(ring):
        ang = 2 * math.pi * k / NDIR
        row.append(fb.verts.new(c + Vector((math.cos(ang) * r, math.sin(ang) * r, 0))))
    vr.append(row)
for i in range(len(vr) - 1):
    for k in range(NDIR):
        fb.faces.new((vr[i][k], vr[i][(k + 1) % NDIR], vr[i + 1][(k + 1) % NDIR], vr[i + 1][k]))
fb.faces.new(list(reversed(vr[0]))); fb.faces.new(vr[-1])
bmesh.ops.recalc_face_normals(fb, faces=fb.faces)
fme = bpy.data.meshes.new("torso_filler"); fb.to_mesh(fme); fb.free()
filler = bpy.data.objects.new("torso_filler", fme); sc.collection.objects.link(filler)
print("SOLID filler rings", len(rings), "z %.3f..%.3f" % (z0, z1))

print("SOLID step fuse")
# ---- 2. fuse by voxel remesh ----
def only(objs, active):
    vl.update()
    for o in sc.objects: o.select_set(False)
    for o in objs: o.select_set(True)
    vl.objects.active = active
cb = bmesh.new(); cb.from_mesh(costume); cb.from_mesh(fme)
wme = bpy.data.meshes.new("body_union"); cb.to_mesh(wme); cb.free()
work = bpy.data.objects.new("body_union", wme); sc.collection.objects.link(work)
bpy.data.objects.remove(filler)
only([work], work)
print("SOLID step union faces", len(wme.polygons))
wme.remesh_voxel_size = VOXEL
wme.use_remesh_fix_poles = True
bpy.ops.object.voxel_remesh()
print("SOLID step voxel faces", len(work.data.polygons))

# ---- 3. keep the outer surface only, smooth, decimate ----
def islands(b):
    seen = set(); out_ = []
    for f in b.faces:
        if f in seen: continue
        isl = []; st = [f]; seen.add(f)
        while st:
            cf = st.pop(); isl.append(cf)
            for e in cf.edges:
                for g in e.link_faces:
                    if g not in seen: seen.add(g); st.append(g)
        out_.append(isl)
    return out_
b = bmesh.new(); b.from_mesh(work.data)
isl = islands(b)
isl.sort(key=lambda s: -sum(f.calc_area() for f in s))
kill = [f for s in isl[1:] for f in s]
print("SOLID voxel islands", len(isl), "kept outer", len(isl[0]), "removed inner faces", len(kill))
bmesh.ops.delete(b, geom=kill, context="FACES")
b.to_mesh(work.data); b.free()
sm = work.modifiers.new("sm", "SMOOTH"); sm.factor = 0.5; sm.iterations = 2
bpy.ops.object.modifier_apply(modifier=sm.name)
tris = sum(len(p.vertices) - 2 for p in work.data.polygons)
dc = work.modifiers.new("dec", "DECIMATE"); dc.decimate_type = "COLLAPSE"; dc.ratio = min(1.0, TARGET / tris); dc.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier=dc.name)
b = bmesh.new(); b.from_mesh(work.data)
isl = islands(b)
small = [f for s in isl if len(s) < 20 for f in s]
bmesh.ops.delete(b, geom=small, context="FACES")
bmesh.ops.recalc_face_normals(b, faces=b.faces)
nm = sum(1 for e in b.edges if not e.is_manifold); nisl = len(islands(b))
b.to_mesh(work.data); b.free()
work.data.polygons.foreach_set("use_smooth", [True] * len(work.data.polygons))
lp = bpy.data.objects["LP_body"]
assert all(abs(lp.matrix_world[i][j] - (1.0 if i == j else 0.0)) < 1e-6 for i in range(4) for j in range(4))
old = lp.data; work.data.name = "LP_body"; old.name = "LP_body_v2"
lp.data = work.data
bpy.data.objects.remove(work); bpy.data.meshes.remove(old)
lp.data.materials.clear()
print("SOLID LP_body tris %d islands %d nonmanifold %d" % (len(lp.data.polygons), nisl, nm))
bpy.ops.outliner.orphans_purge(do_recursive=True)
bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)
print("SOLID_OK", out)
