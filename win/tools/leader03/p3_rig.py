# Leader 03: bind the baked low-poly set to Leader03_armature and bring over the existing takes.
#   blender -b <leader03_baked.blend> --python p3_rig.py -- <old engineer-meshy.glb> <out_rigged.blend>
# Weighting rules (why: Phase 1 audit, records/leader03/AUDIT-PHASE1.md section 4):
#   body      bone heat over the body bones; UpLeg influence removed above the crotch so belt/pants top follow the hips
#   head      Head, neck stub blended into Neck
#   hair, goggles  Head only
#   scarf     Spine2 -> Neck by height, no Head weight (head weights dragged the collar in Phase 1)
#   cape      bone heat over Spine2 + the two cape chains (Bone_022-027)
#   belt gear Hips only (pouches never follow the thighs)
#   thigh gear UpLeg per side, knee pads Leg per side
#   hands     bone heat over Hand, ForeArm and finger bones per side
# Takes: imported from the shipping GLB; the pinky keys are replaced by the ring finger's (pinky rest was rebuilt).
import bpy, sys, math

a = sys.argv[sys.argv.index("--") + 1:]
old_glb, out = a[0], a[1]
vl = bpy.context.view_layer
arm = bpy.data.objects["Leader03_armature"]
P = "mixamorig:"


def only(objs, active):
    for o in vl.objects:
        o.select_set(False)
    for o in objs:
        o.hide_set(False)
        o.select_set(True)
    vl.objects.active = active


def heat(obj, bones):
    keep = {P + b if not b.startswith("Bone_") else b for b in bones}
    saved = {b.name: b.use_deform for b in arm.data.bones}
    for b in arm.data.bones:
        b.use_deform = b.name in keep
    only([obj, arm], arm)
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    for b in arm.data.bones:
        b.use_deform = saved[b.name]
    missing = sum(1 for v in obj.data.vertices if not v.groups)
    print("HEAT", obj.name, "unweighted", missing)


def bind_plain(obj):
    only([obj, arm], arm)
    bpy.ops.object.parent_set(type="ARMATURE_NAME")


def group(obj, name):
    return obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)


def set_w(obj, fn):
    """fn(world_co) -> {bone: weight}; replaces all weights."""
    for g in list(obj.vertex_groups):
        obj.vertex_groups.remove(g)
    mw = obj.matrix_world
    for v in obj.data.vertices:
        for bn, w in fn(mw @ v.co).items():
            if w > 0:
                group(obj, bn).add([v.index], w, "REPLACE")


def bonez(n):
    return (arm.matrix_world @ arm.data.bones[P + n].head_local).z


def smooth01(x, a, b):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


arm.data.pose_position = "REST"
BODY_BONES = ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
              "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand", "RightShoulder", "RightArm", "RightForeArm", "RightHand",
              "LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase", "RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"]
body = bpy.data.objects["LP_body"]
heat(body, BODY_BONES)
crotch = bonez("LeftUpLeg") - 0.10
belt_top = bonez("Hips") + 0.02
mw = body.matrix_world
gi = {g.index: g.name for g in body.vertex_groups}
hips = group(body, P + "Hips")
for v in body.data.vertices:
    z = (mw @ v.co).z
    if z < crotch:
        continue
    keep = 1.0 - smooth01(z, crotch, belt_top)  # 1 at the crotch, 0 at the belt
    moved = 0.0
    for g in v.groups:
        if gi[g.group].endswith("UpLeg"):
            nw = g.weight * keep
            moved += g.weight - nw
            g.weight = nw
    if moved > 0:
        hips.add([v.index], moved + sum(g.weight for g in v.groups if g.group == hips.index), "REPLACE")
only([body], body)
bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
bpy.ops.object.vertex_group_normalize_all(lock_active=False)

neck, head_z, spine2 = bonez("Neck"), bonez("Head"), bonez("Spine2")
for name in ("LP_head",):
    o = bpy.data.objects[name]
    bind_plain(o)
    set_w(o, lambda c: {P + "Head": smooth01(c.z, neck - 0.03, head_z + 0.01), P + "Neck": 1 - smooth01(c.z, neck - 0.03, head_z + 0.01)})
for name in ("LP_hair", "LP_goggles"):
    o = bpy.data.objects[name]; bind_plain(o); set_w(o, lambda c: {P + "Head": 1.0})
o = bpy.data.objects["LP_scarf"]; bind_plain(o)
set_w(o, lambda c: {P + "Spine2": 1 - smooth01(c.z, spine2 + 0.06, neck + 0.01), P + "Neck": smooth01(c.z, spine2 + 0.06, neck + 0.01)})
# gear: v2 had one object per group, v3 one object per piece (LP_belt_gear_<id> ...); both are matched by prefix
def gear(prefix):
    return [x for x in bpy.data.objects if x.type == "MESH" and x.name.startswith(prefix)]
for o in gear("LP_belt_gear"):
    bind_plain(o); set_w(o, lambda c: {P + "Hips": 1.0})
for o in gear("LP_thigh_gear"):
    bind_plain(o); set_w(o, lambda c: {P + ("LeftUpLeg" if c.x > 0 else "RightUpLeg"): 1.0})
for o in gear("LP_knee_pads"):
    bind_plain(o); set_w(o, lambda c: {P + ("LeftLeg" if c.x > 0 else "RightLeg"): 1.0})
heat(bpy.data.objects["LP_cape"], ["Spine2", "Bone_022", "Bone_023", "Bone_024", "Bone_025", "Bone_026", "Bone_027"])
for side, name in (("Left", "LP_hand_L"), ("Right", "LP_hand_R")):
    bones = [side + "ForeArm", side + "Hand"] + [side + "Hand%s%d" % (f, k) for f in ("Thumb", "Index", "Middle", "Ring", "Pinky") for k in range(1, 4)]
    heat(bpy.data.objects[name], bones)
for o in [x for x in bpy.data.objects if x.name.startswith("LP_")]:
    only([o], o)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)

# ---- takes from the shipping model ----
# The takes are 30 fps; import them at 30 so every key lands on a whole frame and force-sampled
# export keeps the exact clip lengths (24 fps quantised walk 1.033 s to 1.0 s and popped the loop).
bpy.context.scene.render.fps = 30
bpy.context.scene.render.fps_base = 1.0
pre = set(bpy.data.objects.keys())
before_actions = set(bpy.data.actions.keys())
bpy.ops.import_scene.gltf(filepath=old_glb)
for n in [n for n in bpy.data.objects.keys() if n not in pre]:
    bpy.data.objects.remove(bpy.data.objects[n])
acts = [x for x in bpy.data.actions if x.name not in before_actions]
for act in acts:
    for layer in act.layers:
        for strip in layer.strips:
            for cb in strip.channelbags:
                curves = {fc.data_path + "|%d" % fc.array_index: fc for fc in cb.fcurves}
                for side in ("Left", "Right"):
                    for k in range(1, 5):
                        ring = 'pose.bones["%s%sHandRing%d"].rotation_quaternion' % (P, side, k)
                        pinky = 'pose.bones["%s%sHandPinky%d"].rotation_quaternion' % (P, side, k)
                        for i in range(4):
                            src = curves.get(ring + "|%d" % i)
                            dst = curves.get(pinky + "|%d" % i)
                            if src and dst:
                                dst.keyframe_points.clear()
                                dst.keyframe_points.add(len(src.keyframe_points))
                                for kd, ks in zip(dst.keyframe_points, src.keyframe_points):
                                    kd.co = ks.co; kd.interpolation = ks.interpolation
                                    kd.handle_left = ks.handle_left; kd.handle_right = ks.handle_right
    act.use_fake_user = True
print("ACTIONS", len(acts), sorted(x.name for x in acts))
arm.animation_data_create()
if acts:
    arm.animation_data.action = next((x for x in acts if x.name == "Idle"), acts[0])
    try:
        arm.animation_data.action_slot = arm.animation_data.action.slots[0]
    except Exception:
        pass
arm.data.pose_position = "POSE"
bpy.ops.outliner.orphans_purge(do_recursive=True)
bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)
print("RIG_OK")
