# Leader 03 v3 art-direction reshape: one smooth deformation field applied identically to the high-poly parts,
# the low-poly meshes and the armature, so the bake stays aligned and the rig matches the new proportions.
#   blender -b <file.blend> --python p4_reshape.py -- <rig.blend> <out.blend>
#   (rig.blend supplies Leader03_armature's rest bones when the file being reshaped has no armature, e.g. the high-poly)
# Targets (records/leader03/phase4/DESIGN-V3.md):
#   head+hair x1.08 about the head pivot; shoulders 12 mm narrower per side; torso and arm girth x0.90;
#   legs x0.92; boots and hands keep their size (radial factor ramps to 1 past the ankle / wrist);
#   pouches x0.85, knee pads and thigh gear x0.90 about their own contact centre (high-poly parts only;
#   the low-poly gear is rebuilt from them).
import bpy, sys, os, math
from mathutils import Vector
sys.path.insert(0, os.path.dirname(__file__))
from p3_groups import GROUPS

a = sys.argv[sys.argv.index("--") + 1:]
rig_blend, out = a[0], a[1]
P = "mixamorig:"
HEAD_SCALE = 1.08
SHOULDER_IN = 0.012
K_TORSO, K_ARM, K_LEG = 0.90, 0.90, 0.92
SIGMA = 0.025
GEAR_SCALE = {"BELT_GEAR": 0.85, "THIGH_GEAR": 0.90, "KNEE_PADS": 0.90}

arm = bpy.data.objects.get("Leader03_armature")
if arm is None:
    with bpy.data.libraries.load(rig_blend, link=False) as (src, dst):
        dst.objects = ["Leader03_armature"]
    rig = dst.objects[0]
    temp_rig = True
else:
    rig = arm
    temp_rig = False
bones = {b.name.replace(P, ""): (rig.matrix_world @ b.head_local, rig.matrix_world @ b.tail_local) for b in rig.data.bones}
H = lambda n: bones[n][0].copy()

def chain(names):
    return [H(n) for n in names]
CHAINS = {
    "torso": (chain(["Hips", "Spine", "Spine1", "Spine2", "Neck"]), K_TORSO, False),
    "armL": (chain(["LeftArm", "LeftForeArm", "LeftHand"]), K_ARM, True),
    "armR": (chain(["RightArm", "RightForeArm", "RightHand"]), K_ARM, True),
    "legL": (chain(["LeftUpLeg", "LeftLeg", "LeftFoot"]), K_LEG, True),
    "legR": (chain(["RightUpLeg", "RightLeg", "RightFoot"]), K_LEG, True),
}
HEAD_PIVOT = H("Head")
NECK_Z = H("Neck").z

def smooth01(x, lo, hi):
    t = min(1.0, max(0.0, (x - lo) / (hi - lo)))
    return t * t * (3 - 2 * t)

def closest_on_chain(p, pts):
    """closest point, distance and normalised arc parameter (0 at start, 1 at end)."""
    best = (None, 1e9, 0.0)
    lengths = [(pts[i + 1] - pts[i]).length for i in range(len(pts) - 1)]
    total = sum(lengths); acc = 0.0
    for i in range(len(pts) - 1):
        a0, a1 = pts[i], pts[i + 1]; ab = a1 - a0
        t = max(0.0, min(1.0, (p - a0).dot(ab) / max(ab.length_squared, 1e-12)))
        q = a0 + ab * t; d = (p - q).length
        if d < best[1]:
            best = (q, d, (acc + t * lengths[i]) / total)
        acc += lengths[i]
    return best

def field(p):
    """new position for world point p."""
    items = []
    for name, (pts, k, ramp_end) in CHAINS.items():
        q, d, s = closest_on_chain(p, pts)
        # radial factor ramps to 1 at the chain ends where hands and boots begin, and near the neck for the torso
        kk = k
        if ramp_end:
            kk = k + (1 - k) * smooth01(s, 0.85, 1.0)
        else:
            kk = k + (1 - k) * smooth01(p.z, NECK_Z - 0.06, NECK_Z + 0.01)
        np_ = q + (p - q) * kk
        if name.startswith("arm"):
            np_ = np_ + Vector((-SHOULDER_IN if name == "armL" else SHOULDER_IN, 0, 0))
        items.append((d, np_))
    dmin = min(d for d, _ in items)
    ws = [math.exp(-(d - dmin) / SIGMA) for d, _ in items]
    tot = sum(ws)
    body = sum((np_ * w for (d, np_), w in zip(items, ws)), Vector()) / tot
    # head: scale about the pivot, blended in from the neck to the head pivot
    hw = smooth01(p.z, NECK_Z + 0.01, HEAD_PIVOT.z + 0.02)
    headp = HEAD_PIVOT + (p - HEAD_PIVOT) * HEAD_SCALE
    return body * (1 - hw) + headp * hw

import numpy as np

def _sm(x, lo, hi):
    t = np.clip((x - lo) / (hi - lo), 0.0, 1.0)
    return t * t * (3 - 2 * t)

def field_np(P):
    """vectorised field(): P (N,3) world points -> (N,3) new points. Same maths as field()."""
    news, dists = [], []
    for name, (pts, k, ramp_end) in CHAINS.items():
        A = np.array([p[:] for p in pts])
        seg = A[1:] - A[:-1]; L = np.linalg.norm(seg, axis=1); cum = np.concatenate([[0], np.cumsum(L)]); tot = cum[-1]
        best_d = np.full(len(P), 1e9); best_q = np.zeros_like(P); best_s = np.zeros(len(P))
        for i in range(len(seg)):
            t = np.clip(((P - A[i]) @ seg[i]) / max(L[i] ** 2, 1e-12), 0, 1)
            q = A[i] + t[:, None] * seg[i]; d = np.linalg.norm(P - q, axis=1)
            m = d < best_d
            best_d[m] = d[m]; best_q[m] = q[m]; best_s[m] = (cum[i] + t[m] * L[i]) / tot
        kk = k + (1 - k) * (_sm(best_s, 0.85, 1.0) if ramp_end else _sm(P[:, 2], NECK_Z - 0.06, NECK_Z + 0.01))
        np_ = best_q + (P - best_q) * kk[:, None]
        if name.startswith("arm"):
            np_[:, 0] += -SHOULDER_IN if name == "armL" else SHOULDER_IN
        news.append(np_); dists.append(best_d)
    D = np.stack(dists); dmin = D.min(axis=0)
    W = np.exp(-(D - dmin) / SIGMA); W /= W.sum(axis=0)
    body = sum(W[i][:, None] * news[i] for i in range(len(news)))
    hw = _sm(P[:, 2], NECK_Z + 0.01, HEAD_PIVOT.z + 0.02)[:, None]
    piv = np.array(HEAD_PIVOT[:])
    headp = piv + (P - piv) * HEAD_SCALE
    return body * (1 - hw) + headp * hw

def deform_mesh(o):
    me = o.data
    if me.users > 1:
        o.data = me = me.copy()
    nv = len(me.vertices)
    if nv == 0:
        return
    co = np.zeros(nv * 3, dtype=np.float64); me.vertices.foreach_get("co", co); co = co.reshape(nv, 3)
    M = np.array(o.matrix_world); Mi = np.linalg.inv(M)
    W = co @ M[:3, :3].T + M[:3, 3]
    out = np.zeros_like(W)
    for s in range(0, nv, 200000):
        out[s:s + 200000] = field_np(W[s:s + 200000])
    loc = out @ Mi[:3, :3].T + Mi[:3, 3]
    me.vertices.foreach_set("co", loc.astype(np.float32).ravel())
    me.update()

def scale_part_about_contact(o, s, axis_pts):
    """shrink a gear part about the centroid of its 20% vertices closest to the body axis (its contact face)."""
    me = o.data; mw = o.matrix_world; iw = mw.inverted()
    ws = [mw @ v.co for v in me.vertices]
    d = sorted(range(len(ws)), key=lambda i: closest_on_chain(ws[i], axis_pts)[1])
    near = d[:max(1, len(d) // 5)]
    c = sum((ws[i] for i in near), Vector()) / len(near)
    for v, w in zip(me.vertices, ws):
        v.co = iw @ (c + (w - c) * s)
    me.update()

# the vectorised field must match the reference implementation
_probe = np.array([[0.1, -0.05, 1.0], [0.35, 0.0, 1.13], [-0.1, 0.02, 0.45], [0.0, 0.0, 1.45], [0.2, -0.1, 0.8]])
_ref = np.array([field(Vector(p))[:] for p in _probe])
assert np.abs(field_np(_probe) - _ref).max() < 1e-6, (field_np(_probe), _ref)

n = 0
hp = {o.name: o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("HP_")}
if hp:
    for grp, s in GEAR_SCALE.items():
        for i in GROUPS[grp]:
            o = hp.get("HP_%d" % i)
            if o is None:
                continue
            # the belt itself (widest part of the belt group) is not shrunk: it wraps the waist
            if grp == "BELT_GEAR":
                widest = max((hp["HP_%d" % j] for j in GROUPS[grp] if "HP_%d" % j in hp), key=lambda x: x.dimensions.x)
                if o is widest:
                    continue
            axis = CHAINS["torso"][0] if grp == "BELT_GEAR" else (CHAINS["legL"][0] if (o.matrix_world @ o.data.vertices[0].co).x > 0 else CHAINS["legR"][0])
            scale_part_about_contact(o, s, axis)
for o in bpy.data.objects:
    if o.type == "MESH" and (o.name.startswith("HP_") or o.name.startswith("LP_")):
        deform_mesh(o); n += 1

if not temp_rig:
    vl = bpy.context.view_layer
    for x in vl.objects: x.select_set(False)
    linked_tmp = arm.name not in vl.objects
    if linked_tmp:
        bpy.context.scene.collection.objects.link(arm)
    arm.hide_set(False); arm.hide_viewport = False; arm.select_set(True); vl.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    iw = arm.matrix_world.inverted(); mw = arm.matrix_world
    new = {}
    for eb in arm.data.edit_bones:
        new[eb.name] = (iw @ field(mw @ eb.head), iw @ field(mw @ eb.tail))
    for eb in arm.data.edit_bones:
        eb.head, eb.tail = new[eb.name]
    bpy.ops.object.mode_set(mode="OBJECT")
    if linked_tmp:
        bpy.context.scene.collection.objects.unlink(arm)
    sa = (arm.matrix_world @ arm.data.bones[P + "LeftArm"].head_local - arm.matrix_world @ arm.data.bones[P + "RightArm"].head_local).length
    print("RESHAPE armature shoulder span %.3f" % sa)
else:
    bpy.data.objects.remove(rig)
print("RESHAPE deformed", n, "meshes")
bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)
print("RESHAPE_OK", out)
