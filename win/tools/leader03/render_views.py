# Render turnaround, stress poses and animation strips of a skinned glTF, headless.
#   blender -b --factory-startup --python render_views.py -- <glb> <outdir> [mode]
# mode: turnaround | stress | takes   (default: all)
import bpy, sys, os, math
from mathutils import Vector, Euler, Quaternion

argv = sys.argv[sys.argv.index("--") + 1:]
src, outdir = argv[0], argv[1]
mode = argv[2] if len(argv) > 2 else "all"
os.makedirs(outdir, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
sc = bpy.context.scene
for o in list(bpy.data.objects):
    if o.type == "MESH" and o.name.startswith("Icosphere"):
        o.hide_render = True  # stray export artifact, audited separately
mesh = max((o for o in bpy.data.objects if o.type == "MESH" and not o.hide_render), key=lambda o: len(o.data.vertices))
arm = mesh.parent
for e in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "BLENDER_WORKBENCH"):
    try:
        sc.render.engine = e; break
    except TypeError:
        pass
sc.render.resolution_x = 640; sc.render.resolution_y = 800
sc.render.film_transparent = False
world = bpy.data.worlds.new("W"); sc.world = world; world.use_nodes = True
bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs[0].default_value = (0.08, 0.09, 0.12, 1); bg.inputs[1].default_value = 1.0
for rot, en in (((50, 0, 30), 3.0), ((60, 0, 200), 1.5), ((-20, 0, 100), 0.8)):
    l = bpy.data.objects.new("L", bpy.data.lights.new("L", "SUN")); l.data.energy = en
    l.rotation_euler = [math.radians(a) for a in rot]; sc.collection.objects.link(l)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"

def frame_cam(direction, center, size, elev=0.0):
    d = Vector(direction).normalized()
    cam.location = center + d * 6.0 + Vector((0, 0, elev))
    look = (center - cam.location).normalized()
    cam.rotation_euler = look.to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = size

def render(path):
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)

def clear_pose():
    if arm.animation_data: arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"; pb.rotation_euler = (0, 0, 0); pb.location = (0, 0, 0); pb.scale = (1, 1, 1)
        pb.rotation_quaternion = (1, 0, 0, 0)

center = Vector((0, 0, 0.85)); size = 1.95
views = {"front": (0, -1, 0), "back": (0, 1, 0), "left": (1, 0, 0), "right": (-1, 0, 0),
         "front45L": (0.7, -0.7, 0), "front45R": (-0.7, -0.7, 0), "back45": (0.7, 0.7, 0)}

if mode in ("all", "turnaround"):
    clear_pose(); sc.frame_set(0)
    for n, d in views.items():
        frame_cam(d, center, size); render(os.path.join(outdir, f"rest_{n}.png"))
    # close-ups
    frame_cam((0, -1, 0), Vector((0, 0, 1.35)), 0.7); render(os.path.join(outdir, "rest_head_close.png"))
    frame_cam((0.3, -1, 0), Vector((-0.5, 0, 1.12)), 0.35); render(os.path.join(outdir, "rest_righthand_close.png"))
    # in-game-ish camera: high three-quarter follow
    cam.data.type = "PERSP"; cam.data.lens = 35
    cam.location = Vector((2.2, -3.4, 3.0)); cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    render(os.path.join(outdir, "rest_gamecam.png")); cam.data.type = "ORTHO"

def aim(bn, direction, twist_deg=0.0):
    """Point bone bn (Mixamo short name) along a world direction, keeping it rooted at its head."""
    pb = arm.pose.bones.get("mixamorig:" + bn)
    if pb is None: return
    bpy.context.view_layer.update()
    mw = arm.matrix_world
    cur = (mw.to_3x3() @ pb.matrix.to_3x3()).normalized()
    cur_y = (cur @ Vector((0, 1, 0))).normalized()
    q = cur_y.rotation_difference(Vector(direction).normalized())
    if twist_deg:
        q = Quaternion(Vector(direction).normalized(), math.radians(twist_deg)) @ q
    new_w = (q.to_matrix() @ cur).to_4x4()
    head = mw @ pb.matrix.translation
    new_w.translation = head
    pb.matrix = mw.inverted() @ new_w
    bpy.context.view_layer.update()

def bend(bn, axis_world, deg):
    """Rotate bone bn about a world axis by deg (relative to its current pose)."""
    pb = arm.pose.bones.get("mixamorig:" + bn)
    if pb is None: return
    bpy.context.view_layer.update()
    mw = arm.matrix_world
    w = mw @ pb.matrix
    q = Quaternion(Vector(axis_world).normalized(), math.radians(deg))
    r = (q.to_matrix() @ w.to_3x3()).to_4x4(); r.translation = w.translation
    pb.matrix = mw.inverted() @ r
    bpy.context.view_layer.update()

def pose(ops):
    clear_pose(); bpy.context.view_layer.update()
    for op in ops:
        op[0](*op[1:])

# Character faces -Y; +X is its left. Directions are world space.
STRESS = {
    "arms_overhead": [(aim, "LeftArm", (0.15, 0, 1)), (aim, "RightArm", (-0.15, 0, 1)), (aim, "LeftForeArm", (0.1, 0, 1)), (aim, "RightForeArm", (-0.1, 0, 1))],
    "arms_down": [(aim, "LeftArm", (0.25, 0, -1)), (aim, "RightArm", (-0.25, 0, -1)), (aim, "LeftForeArm", (0.15, 0, -1)), (aim, "RightForeArm", (-0.15, 0, -1))],
    "arm_fwd_back": [(aim, "LeftArm", (0.1, -1, 0.15)), (aim, "LeftForeArm", (0.1, -1, 0.15)), (aim, "RightArm", (-0.2, 0.9, -0.5)), (aim, "RightForeArm", (-0.2, 0.9, -0.5))],
    "elbow_deep": [(aim, "LeftArm", (0.3, -0.3, -1)), (aim, "LeftForeArm", (-0.2, -0.6, 1)), (aim, "RightArm", (-0.3, -0.3, -1)), (aim, "RightForeArm", (0.2, -0.6, 1))],
    "shoulder_cross": [(aim, "LeftArm", (-0.6, -1, 0.1)), (aim, "LeftForeArm", (-1, -0.2, 0.1)), (aim, "RightArm", (0.6, -1, 0.1)), (aim, "RightForeArm", (1, -0.2, 0.1))],
    "wrist_bend": [(aim, "LeftArm", (0.3, -1, 0)), (aim, "LeftForeArm", (0.2, -1, 0)), (aim, "LeftHand", (0.2, -0.3, -1)), (aim, "RightArm", (-0.3, -1, 0)), (aim, "RightForeArm", (-0.2, -1, 0)), (aim, "RightHand", (-0.2, -0.3, 1))],
    "deep_crouch": [(aim, "LeftUpLeg", (0.25, -1, -0.15)), (aim, "RightUpLeg", (-0.25, -1, -0.15)), (aim, "LeftLeg", (0.05, 0.25, -1)), (aim, "RightLeg", (-0.05, 0.25, -1)), (aim, "LeftFoot", (0, -1, -0.3)), (aim, "RightFoot", (0, -1, -0.3))],
    "knee_high": [(aim, "LeftUpLeg", (0.05, -1, 0.1)), (aim, "LeftLeg", (0.0, 0.3, -1)), (aim, "RightLeg", (0, 1, -0.3))],
    "spine_twist_bend": [(bend, "Spine", (1, 0, 0), 20), (bend, "Spine1", (1, 0, 0), 20), (bend, "Spine2", (0, 0, 1), 25), (bend, "Spine1", (0, 0, 1), 20)],
    "fist_grip": [(aim, "LeftArm", (0.3, -1, 0)), (aim, "LeftForeArm", (0.2, -1, 0)), (aim, "RightArm", (-0.3, -1, 0)), (aim, "RightForeArm", (-0.2, -1, 0))],
}
if mode in ("all", "stress"):
    for n, spec in STRESS.items():
        pose(spec)
        if n == "fist_grip":
            for side in ("Left", "Right"):
                for f in ("Index", "Middle", "Ring", "Pinky"):
                    for i in (1, 2, 3):
                        pb = arm.pose.bones.get(f"mixamorig:{side}Hand{f}{i}")
                        if pb is None: continue
                        pb.rotation_mode = "XYZ"; pb.rotation_euler = (math.radians(80), 0, 0)
                for i in (2, 3):
                    pb = arm.pose.bones.get(f"mixamorig:{side}HandThumb{i}")
                    if pb: pb.rotation_mode = "XYZ"; pb.rotation_euler = (math.radians(40), 0, 0)
            bpy.context.view_layer.update()
        for vn in ("front", "front45L", "back45"):
            frame_cam(views[vn], center, size); render(os.path.join(outdir, f"stress_{n}_{vn}.png"))

CLOSE = [  # pose, joint bone to center on, view direction, ortho size
    ("arms_overhead", "LeftArm", (0.3, -1, 0.1), 0.45), ("arms_overhead", "LeftArm", (0.6, 0.8, 0.1), 0.45),
    ("arms_down", "LeftArm", (0.3, -1, 0.1), 0.45), ("arm_fwd_back", "RightArm", (-1, -0.2, 0.1), 0.5),
    ("elbow_deep", "LeftForeArm", (0.5, -1, 0), 0.35), ("elbow_deep", "LeftForeArm", (1, 0.3, 0), 0.35),
    ("shoulder_cross", "LeftArm", (0.4, -1, 0.3), 0.5), ("wrist_bend", "LeftHand", (1, -0.3, 0.2), 0.3),
    ("deep_crouch", "LeftLeg", (1, -0.4, 0.1), 0.6), ("deep_crouch", "LeftUpLeg", (0.4, -1, 0.1), 0.55),
    ("knee_high", "LeftLeg", (1, -0.3, 0), 0.5), ("fist_grip", "LeftHand", (0.6, -1, 0.3), 0.22),
    ("fist_grip", "RightHand", (-0.2, -0.4, 1), 0.22), ("spine_twist_bend", "Neck", (0.3, -1, 0.2), 0.6),
]
if mode in ("all", "close"):
    sc.render.resolution_x = 700; sc.render.resolution_y = 700
    for k, (pn, bn, d, sz) in enumerate(CLOSE):
        pose(STRESS[pn])
        if pn == "fist_grip":
            for side in ("Left", "Right"):
                for f in ("Index", "Middle", "Ring", "Pinky"):
                    for i in (1, 2, 3):
                        pb = arm.pose.bones.get(f"mixamorig:{side}Hand{f}{i}")
                        if pb: pb.rotation_mode = "XYZ"; pb.rotation_euler = (math.radians(80), 0, 0)
            bpy.context.view_layer.update()
        pb = arm.pose.bones["mixamorig:" + bn]
        c = arm.matrix_world @ pb.head
        frame_cam(d, c, sz); render(os.path.join(outdir, f"close_{k:02d}_{pn}_{bn}.png"))
    sc.render.resolution_x = 640; sc.render.resolution_y = 800

if mode in ("all", "takes"):
    clear_pose()
    acts = bpy.data.actions[:]
    for act in acts:
        arm.animation_data_create(); arm.animation_data.action = act
        try:
            arm.animation_data.action_slot = act.slots[0]
        except Exception:
            pass
        f0, f1 = act.frame_range
        for i in range(6):
            f = f0 + (f1 - f0) * i / 5
            sc.frame_set(int(round(f)))
            frame_cam(views["front45L"], center + Vector((0, 0, 0)), 2.6)
            render(os.path.join(outdir, f"take_{act.name}_{i}.png"))
print("RENDER_OK")
