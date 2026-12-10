"""Rebuild the game's flying monster (AmethystDragon) in Blender.

The flyer is not a GLB. voxel_creature_art.gd builds the voxel body and the
idle / run / attack / hurt / death clips. Godot is Y-up and faces +Z; Blender
is Z-up and the dragon faces -Y. Rotations are Godot's YXZ euler, sampled and
converted so the clips match, including the death tumble.
"""
import math
import colorsys

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

C = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
ACTION_NAMES = ("idle", "run", "attack", "hurt", "death")
LOOPING = {"idle", "run"}


def srgb(hex_color):
    value = hex_color.lstrip("#")
    return tuple(int(value[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def hsv_map(rgb, fn):
    h, s, v = colorsys.rgb_to_hsv(*rgb)
    r, g, b = colorsys.hsv_to_rgb(h, s, fn(v))
    return (r, g, b)


def darkened(rgb, amount):
    return hsv_map(rgb, lambda v: v * (1.0 - amount))


def lightened(rgb, amount):
    return hsv_map(rgb, lambda v: v + (1.0 - v) * amount)


def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def to_linear(rgb):
    def f(u):
        return u / 12.92 if u <= 0.04045 else ((u + 0.055) / 1.055) ** 2.4
    return tuple(f(c) for c in rgb)


def conv(vec):
    return C @ Vector(vec)


def check_euler():
    swung = Euler((0.0, 0.0, math.radians(90)), "YXZ").to_matrix() @ Vector((1, 0, 0))
    if (swung - Vector((0, 1, 0))).length > 1e-5:
        raise RuntimeError("YXZ euler does not match Godot: %s" % swung)


def clear_previous():
    for name in list(bpy.data.objects.keys()):
        if name.startswith("Slot"):
            bpy.data.objects.remove(bpy.data.objects[name], do_unlink=True)
    collection = bpy.data.collections.get("FlyingMonster")
    if collection is not None:
        for obj in list(collection.objects):
            data = obj.data
            bpy.data.objects.remove(obj, do_unlink=True)
            if data is not None and getattr(data, "users", 1) == 0:
                if isinstance(data, bpy.types.Mesh):
                    bpy.data.meshes.remove(data)
                elif isinstance(data, bpy.types.Armature):
                    bpy.data.armatures.remove(data)
        bpy.data.collections.remove(collection)
    for name in ACTION_NAMES:
        action = bpy.data.actions.get(name)
        if action is not None:
            bpy.data.actions.remove(action)
    for name in list(bpy.data.actions.keys()):
        if name.startswith("Slot"):
            bpy.data.actions.remove(bpy.data.actions[name])
    cube = bpy.data.objects.get("Cube")
    if cube is not None and cube.type == "MESH" and Vector(cube.location).length < 1e-4:
        cube.hide_set(True)
        cube.hide_render = True


def add_block(blocks, bone, pivot, position, size, color, glow=False, rot=(0.0, 0.0, 0.0)):
    blocks.append({
        "bone": bone,
        "pivot": Vector(pivot),
        "pos": Vector(position),
        "size": Vector(size),
        "color": color,
        "glow": glow,
        "rot": rot,
    })


def build_blocks():
    dark = srgb("302039")
    light = srgb("754d87")
    horn = srgb("b459df")
    gem = srgb("ff46ee")
    throat = srgb("ff7a1a")
    palate = srgb("ff9a3c")
    fang = srgb("f5d8ed")
    nostril = srgb("221527")
    brow = srgb("b991bb")
    web0 = srgb("6d278c")
    web1 = srgb("dc43ee")
    blocks = []
    chest = Vector((0, 0.77, 0))
    head = chest + Vector((0, 0.17, 0.79))
    jaw = head + Vector((0, -0.20, 0.12))
    add_block(blocks, "Chest", chest, (0, 0, 0), (0.68, 0.53, 1.06), dark)
    for i in range(5):
        z = -0.51 + 0.22 * i
        width = 0.54 + 0.16 * math.sin(i * math.pi / 4)
        add_block(blocks, "Chest", chest, (0, 0.16, z), (width, 0.27, 0.25), darkened(light, 0.11 * (i % 3)), rot=(-0.13, 0, 0))
        add_block(blocks, "Chest", chest, (0, 0.35, z), (0.10, 0.18, 0.14), darkened(horn, 0.25), rot=(-0.43, 0, 0))
    add_block(blocks, "Chest", chest, (0, 0.08, 0.52), (0.45, 0.39, 0.52), dark)
    add_block(blocks, "Head", head, (0, 0, 0), (0.63, 0.46, 0.55), light)
    add_block(blocks, "Head", head, (0, -0.09, 0.35), (0.46, 0.19, 0.43), dark)
    add_block(blocks, "Jaw", jaw, (0, -0.09, 0.20), (0.39, 0.10, 0.43), light, rot=(0.13, 0, 0))
    add_block(blocks, "Jaw", jaw, (0, -0.035, 0.17), (0.30, 0.04, 0.34), throat, True)
    for side in (-1, 1):
        add_block(blocks, "Jaw", jaw, (side * 0.15, -0.01, 0.34), (0.045, 0.07, 0.05), fang)
    add_block(blocks, "Head", head, (0, -0.185, 0.30), (0.32, 0.03, 0.30), palate, True)
    add_block(blocks, "Head", head, (0, 0.22, 0.19), (0.14, 0.24, 0.14), gem, True, rot=(0, 0, math.pi / 4))
    for side in (-1, 1):
        add_block(blocks, "Head", head, (side * 0.31, -0.10, 0.045), (0.12, 0.18, 0.39), lightened(light, 0.13), rot=(0.27, 0, 0))
        add_block(blocks, "Head", head, (side * 0.142, 0.015, 0.473), (0.074, 0.035, 0.088), nostril)
        add_block(blocks, "Head", head, (side * 0.27, 0.016, 0.245), (0.14, 0.077, 0.12), gem, True, rot=(0, 0, side * 0.24))
        add_block(blocks, "Head", head, (side * 0.24, 0.10, 0.24), (0.24, 0.08, 0.15), brow, rot=(0, 0, side * 0.28))
        for i in range(5):
            thick = 0.185 - i * 0.027
            add_block(
                blocks, "Head", head,
                (side * (0.225 + 0.026 * i), 0.24 + 0.093 * i, -0.11 - 0.018 * i * i),
                (thick, 0.15, thick + 0.035), lightened(horn, 0.08 * i), rot=(-0.22 * i, 0, 0),
            )
        for i in range(3):
            add_block(blocks, "Head", head, (side * 0.18, -0.207, 0.21 + i * 0.13), (0.048, 0.085, 0.052), fang)
        for z, end in ((-0.40, "B"), (0.37, "F")):
            leg_name = "Leg%s%s" % ("L" if side < 0 else "R", end)
            leg = chest + Vector((side * 0.28, -0.12, z))
            add_block(blocks, leg_name, leg, (side * 0.07, -0.10, -0.07), (0.24, 0.33, 0.30), light, rot=(0.42, 0, 0))
            add_block(blocks, leg_name, leg, (side * 0.13, -0.28, 0.01), (0.16, 0.18, 0.29), dark)
            for toe in range(3):
                add_block(blocks, leg_name, leg, (side * (0.045 + 0.077 * toe), -0.37, 0.19), (0.055, 0.10, 0.17), horn, rot=(0.48, 0, 0))
        wing_name = "LWing" if side < 0 else "RWing"
        wing = Vector((side * 0.26, 0.96, -0.13))
        for i in range(18):
            t = i / 17.0
            wrist = math.sin(t * math.pi)
            front = 0.50 * wrist - 0.49 * t * t
            arch = 0.44 * wrist - 0.12 * t
            chord = (0.36 + 0.67 * wrist + 0.26 * abs(math.cos(t * math.pi * 3))) * (1.0 - 0.94 * t ** 3)
            x = side * (0.045 + i * 0.101)
            add_block(blocks, wing_name, wing, (x, arch, front), (0.117, 0.115, 0.15), lightened(dark, 0.12 * wrist))
            for band in range(3):
                depth = chord * (band + 0.5) / 3.0
                tint = light if i in (4, 10, 16) else lerp(web0, web1, band * 0.46)
                add_block(
                    blocks, wing_name, wing,
                    (x, arch - depth * 0.85, front - depth),
                    (0.112, 0.077, chord * 0.44 + 0.025),
                    tint, band == 2, rot=(-0.705, 0, 0),
                )
        add_block(blocks, wing_name, wing, (side * 0.85, 0.46, 0.30), (0.16, 0.14, 0.16), gem, True, rot=(0, 0, math.pi / 4))
    tail = Vector((0, 0.77, -0.54))
    for i in range(10):
        thick = 0.34 - 0.024 * i
        tint = lerp(dark, light, (i % 3) * 0.24)
        add_block(blocks, "Tail", tail, (0.005 * i * i, -0.035 * math.sin(i * 0.5), -0.135 * i), (thick, thick, 0.19), tint, rot=(0, -0.065 * i, 0))
    add_block(blocks, "Tail", tail, (0.49, 0.03, -1.32), (0.17, 0.17, 0.31), gem, True, rot=(0, -0.5, math.pi / 4))
    pivots = {
        "Rig": Vector((0, 0, 0)),
        "Chest": chest,
        "Head": head,
        "Jaw": jaw,
        "Mouth": head + Vector((0, -0.21, 0.60)),
        "LWing": Vector((-0.26, 0.96, -0.13)),
        "RWing": Vector((0.26, 0.96, -0.13)),
        "Tail": tail,
    }
    for side in (-1, 1):
        for z, end in ((-0.40, "B"), (0.37, "F")):
            pivots["Leg%s%s" % ("L" if side < 0 else "R", end)] = chest + Vector((side * 0.28, -0.12, z))
    return blocks, pivots


PARENT = {
    "Chest": "Rig", "Head": "Chest", "Jaw": "Head", "Mouth": "Head",
    "LWing": "Rig", "RWing": "Rig", "Tail": "Rig",
    "LegLB": "Chest", "LegLF": "Chest", "LegRB": "Chest", "LegRF": "Chest",
}


def build_armature(collection, pivots):
    arm_data = bpy.data.armatures.new("AmethystDragon")
    arm = bpy.data.objects.new("AmethystDragon", arm_data)
    collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    edit = {}
    order = ["Rig", "Chest", "Head", "Jaw", "Mouth", "LWing", "RWing", "Tail", "LegLB", "LegLF", "LegRB", "LegRF"]
    for name in order:
        bone = arm_data.edit_bones.new(name)
        head = conv(pivots[name])
        bone.head = head
        bone.tail = head + Vector((0, 0.16, 0))
        bone.roll = 0.0
        bone.use_deform = name != "Mouth"
        edit[name] = bone
    for name, parent in PARENT.items():
        edit[name].parent = edit[parent]
        edit[name].use_connect = False
    bpy.ops.object.mode_set(mode="POSE")
    for pose in arm.pose.bones:
        pose.rotation_mode = "XYZ"
    bpy.ops.object.mode_set(mode="OBJECT")
    arm_data.display_type = "OCTAHEDRAL"
    arm.show_in_front = True
    return arm


CUBE = (
    ((0, 1, 2, 3),),
)
CORNERS = (
    (-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1),
    (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1),
)
FACES = (
    (0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1),
    (3, 2, 6, 7), (0, 3, 7, 4), (1, 5, 6, 2),
)


def build_mesh(collection, arm, blocks):
    mesh = bpy.data.meshes.new("AmethystDragonBody")
    body = bpy.data.materials.new("FlyerBody")
    glow = bpy.data.materials.new("FlyerGlow")
    for mat, emit in ((body, False), (glow, True)):
        mat.use_nodes = True
        bsdf = next(node for node in mat.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
        color = mat.node_tree.nodes.new("ShaderNodeVertexColor")
        color.layer_name = "Col"
        mat.node_tree.links.new(color.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 1.0
        if emit:
            mat.node_tree.links.new(color.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = 1.6
    mesh.materials.append(body)
    mesh.materials.append(glow)
    bm = bmesh.new()
    groups = {}
    colors = []
    for block in blocks:
        rotation = Euler(block["rot"], "YXZ").to_matrix()
        size = block["size"]
        made = []
        for sx, sy, sz in CORNERS:
            local = Vector((sx * size.x * 0.5, sy * size.y * 0.5, sz * size.z * 0.5))
            world = block["pivot"] + block["pos"] + rotation @ local
            made.append(bm.verts.new(conv(world)))
        groups.setdefault(block["bone"], []).extend(made)
        tint = to_linear(block["color"]) + (1.0,)
        colors.extend([tint] * 8)
        for face in FACES:
            poly = bm.faces.new([made[index] for index in face])
            poly.material_index = 1 if block["glow"] else 0
            poly.smooth = False
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.verts.ensure_lookup_table()
    index_groups = {name: [vert.index for vert in verts] for name, verts in groups.items()}
    bm.to_mesh(mesh)
    bm.free()
    mesh.validate()
    attr = mesh.color_attributes.new("Col", "BYTE_COLOR", "POINT")
    flat = []
    for color in colors:
        flat.extend(color)
    attr.data.foreach_set("color", flat)
    obj = bpy.data.objects.new("AmethystDragonBody", mesh)
    collection.objects.link(obj)
    obj.parent = arm
    modifier = obj.modifiers.new("Armature", "ARMATURE")
    modifier.object = arm
    for name, indices in index_groups.items():
        group = obj.vertex_groups.new(name=name)
        group.add(indices, 1.0, "REPLACE")
    return obj


def sample(keys, t):
    if t <= keys[0][0]:
        return keys[0][1]
    if t >= keys[-1][0]:
        return keys[-1][1]
    for (t0, v0), (t1, v1) in zip(keys, keys[1:]):
        if t0 <= t <= t1:
            span = t1 - t0
            alpha = 0.0 if span <= 1e-8 else (t - t0) / span
            return tuple(v0[i] + (v1[i] - v0[i]) * alpha for i in range(3))
    return keys[-1][1]


def convert_rotation(samples):
    prev = None
    out = []
    for t, degrees in samples:
        godot = Euler(tuple(math.radians(v) for v in degrees), "YXZ").to_matrix()
        blender = (C @ godot.to_3x3() @ C.inverted()).to_euler("XYZ")
        if prev is not None:
            blender = Euler(tuple(
                blender[i] - math.tau * round((blender[i] - prev[i]) / math.tau)
                for i in range(3)
            ), "XYZ")
        prev = blender
        out.append((t, blender))
    return out


def convert_location(samples, rest):
    out = []
    for t, pos in samples:
        delta = conv((pos[0] - rest[0], pos[1] - rest[1], pos[2] - rest[2]))
        out.append((t, delta))
    return out


def clips():
    wing_idle_l = [(0.0, (0, 0, 18)), (0.52, (0, 0, -36)), (1.05, (0, 0, 18))]
    wing_idle_r = [(0.0, (0, 0, -18)), (0.52, (0, 0, 36)), (1.05, (0, 0, -18))]
    tail_idle = [(0.0, (12, 0, 0)), (0.525, (-12, 0, 0)), (1.05, (12, 0, 0))]
    jaw_idle = [(0.0, (0, 0, 0)), (0.5, (5, 0, 0)), (1.05, (0, 0, 0))]
    attack_t = [0.0, 0.30, 0.44, 0.78, 1.05]
    chest_rest = (0, 0.77, 0)
    centre = Vector((0, 0.77, 0))
    centres = [(0, 0.77, 0), (0, 0.95, -0.12), (0, 0.75, -0.08), (0, 0.10, 0.08), (0, -0.56, 0.15), (0, -0.48, 0.16), (0, -0.56, 0.16)]
    turns = [(0, 0, 0), (-18, 0, 6), (8, 40, 25), (30, 120, 55), (12, 190, 82), (8, 194, 76), (10, 194, 82)]
    death_t = [0.0, 0.10, 0.35, 0.62, 0.86, 0.96, 1.2]
    spots = []
    for turn, point in zip(turns, centres):
        basis = Euler(tuple(math.radians(v) for v in turn), "YXZ").to_matrix()
        spots.append(tuple(Vector(point) - basis @ centre))
    zero = [(0.0, (0, 0, 0))]
    fly_t = [0.0, 0.175, 0.35, 0.525, 0.70]
    return {
        "idle": {"length": 1.05, "loop": True, "rot": {
            "LWing": wing_idle_l, "RWing": wing_idle_r, "Tail": tail_idle, "Jaw": jaw_idle,
        }, "loc": {}},
        "attack": {"length": 1.05, "loop": False, "rot": {
            "Chest": list(zip(attack_t, [(0, 0, 0), (-10, 0, 0), (8, 0, 0), (5, 0, 0), (0, 0, 0)])),
            "Head": list(zip(attack_t, [(0, 0, 0), (-30, 0, 0), (16, 0, 0), (12, 0, 0), (0, 0, 0)])),
            "Jaw": [(0.0, (0, 0, 0)), (0.30, (6, 0, 0)), (0.38, (30, 0, 0)), (0.44, (42, 0, 0)), (0.80, (38, 0, 0)), (1.0, (0, 0, 0))],
            "LWing": list(zip(attack_t, [(0, 0, -18), (-20, 0, 62), (14, 0, -34), (6, 0, 10), (0, 0, -18)])),
            "RWing": list(zip(attack_t, [(0, 0, 18), (-20, 0, -62), (14, 0, 34), (6, 0, -10), (0, 0, 18)])),
            "Tail": list(zip(attack_t, [(0, 0, 0), (-18, 0, 0), (24, 14, 0), (10, -8, 0), (0, 0, 0)])),
        }, "loc": {
            "Chest": list(zip(attack_t, [chest_rest, (0, 0.88, -0.16), (0, 0.74, 0.18), (0, 0.76, 0.08), chest_rest])),
        }},
        "hurt": {"length": 0.34, "loop": False, "rot": {
            "Chest": [(0.0, (0, 0, 0)), (0.08, (-14, 0, 9)), (0.34, (0, 0, 0))],
            "Jaw": [(0.0, (0, 0, 0)), (0.08, (24, 0, 0)), (0.34, (0, 0, 0))],
        }, "loc": {
            "Chest": [(0.0, chest_rest), (0.08, (0, 0.82, -0.2)), (0.34, chest_rest)],
        }},
        "run": {"length": 0.70, "loop": True, "rot": {
            "LWing": list(zip(fly_t, [(8, 0, 30), (-6, 0, -44), (8, 0, 30), (-6, 0, -44), (8, 0, 30)])),
            "RWing": list(zip(fly_t, [(8, 0, -30), (-6, 0, 44), (8, 0, -30), (-6, 0, 44), (8, 0, -30)])),
            "Rig": list(zip(fly_t, [(10, 0, 0), (12, 0, 0), (10, 0, 0), (12, 0, 0), (10, 0, 0)])),
            "Tail": list(zip(fly_t, [(-8, 8, 0), (-4, 0, 0), (-8, -8, 0), (-4, 0, 0), (-8, 8, 0)])),
            "Head": list(zip(fly_t, [(-12, 0, 0), (-9, 0, 0), (-12, 0, 0), (-9, 0, 0), (-12, 0, 0)])),
        }, "loc": {
            "Rig": list(zip(fly_t, [(0, 0.03, 0), (0, -0.03, 0), (0, 0.03, 0), (0, -0.03, 0), (0, 0.03, 0)])),
        }},
        "death": {"length": 1.2, "loop": False, "rot": {
            "Rig": list(zip(death_t, turns)),
            "LWing": list(zip(death_t, [(0, 0, -18), (-20, 0, 70), (20, 0, -60), (-10, 0, 50), (10, 0, 8), (8, 0, 14), (10, 0, 8)])),
            "RWing": list(zip(death_t, [(0, 0, 18), (-20, 0, -70), (20, 0, 60), (-10, 0, -50), (24, 0, -62), (20, 0, -50), (24, 0, -60)])),
            "Head": list(zip(death_t, [(0, 0, 0), (-40, 0, 0), (-20, 10, 0), (10, -10, 0), (30, 0, 10), (24, 0, 8), (30, 0, 10)])),
            "Jaw": list(zip(death_t, [(0, 0, 0), (40, 0, 0), (30, 0, 0), (20, 0, 0), (12, 0, 0), (14, 0, 0), (12, 0, 0)])),
            "Tail": list(zip(death_t, [(0, 0, 0), (-30, 0, 0), (20, 30, 0), (-10, -30, 0), (20, 10, 0), (16, 8, 0), (20, 10, 0)])),
        }, "loc": {"Rig": list(zip(death_t, spots))}},
    }, zero


ROT_BONES = ("Rig", "Chest", "Head", "Jaw", "LWing", "RWing", "Tail")
LOC_BONES = {"Rig": (0, 0, 0), "Chest": (0, 0.77, 0)}


def write_curve(action, arm, path, samples, length, fps):
    curves = [action.fcurve_ensure_for_datablock(arm, path, index=index) for index in range(3)]
    steps = max(1, int(round(length * fps)))
    for curve in curves:
        curve.keyframe_points.clear()
    for step in range(steps + 1):
        t = length * step / steps
        frame = 1.0 + t * fps
        value = sample(samples, t)
        for index, curve in enumerate(curves):
            point = curve.keyframe_points.insert(frame, value[index])
            point.interpolation = "LINEAR"
    for curve in curves:
        curve.update()


def build_actions(arm, fps):
    library, zero = clips()
    arm.animation_data_create()
    made = []
    for name in ACTION_NAMES:
        spec = library[name]
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        action.use_cyclic = spec["loop"]
        arm.animation_data.action = action
        length = spec["length"]
        for bone in ROT_BONES:
            keys = spec["rot"].get(bone, zero)
            write_curve(action, arm, 'pose.bones["%s"].rotation_euler' % bone, convert_rotation(keys), length, fps)
        for bone, rest in LOC_BONES.items():
            keys = spec["loc"].get(bone, [(0.0, rest)])
            write_curve(action, arm, 'pose.bones["%s"].location' % bone, convert_location(keys, rest), length, fps)
        made.append((name, length))
    idle = bpy.data.actions["idle"]
    arm.animation_data.action = idle
    return made


def frame_view(arm, fps):
    scene = bpy.context.scene
    scene.frame_start = 1
    scene.frame_end = int(round(1.05 * fps))
    scene.frame_set(int(round(1 + 0.52 * fps)))
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    for window in bpy.context.window_manager.windows:
        for area in window.screen.areas:
            if area.type != "VIEW_3D":
                continue
            space = area.spaces.active
            space.clip_start = 0.01
            space.clip_end = 200.0
            space.shading.type = "MATERIAL"
            region = next(item for item in area.regions if item.type == "WINDOW")
            with bpy.context.temp_override(window=window, area=area, region=region):
                bpy.ops.view3d.view_selected(use_all_regions=False)


def main():
    check_euler()
    clear_previous()
    collection = bpy.data.collections.new("FlyingMonster")
    bpy.context.scene.collection.children.link(collection)
    blocks, pivots = build_blocks()
    arm = build_armature(collection, pivots)
    body = build_mesh(collection, arm, blocks)
    fps = bpy.context.scene.render.fps
    made = build_actions(arm, fps)
    frame_view(arm, fps)
    print(
        "flyer imported: %d blocks, %d verts, actions %s, fps %d"
        % (len(blocks), len(body.data.vertices), ", ".join("%s %.2fs" % item for item in made), fps)
    )


main()
