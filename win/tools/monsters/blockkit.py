"""Block-kit for PixDog's voxel monsters (run inside Blender, headless).

A monster is authored in *game space* (Godot axes: x right, y up, z forward,
metres) as a list of boxes, each owned by one bone. The kit builds:

* one mesh, every box rigidly skinned (weight 1.0) to its bone, so blocks never
  shear or stretch: they move like real bricks;
* one texture atlas of pixel tiles (bevel frame, highlight, grain), sized at a
  fixed texel density so every block reads as the same pixel scale, plus an
  emission atlas for the glowing parts;
* an armature whose bones all share one rest orientation, so a key written as
  "rotate this bone by R in model axes" behaves like a Godot node rotation in
  its parent's space;
* one NLA track per clip -> one glTF animation per clip, sampled at 30 fps;
* a JSON sidecar listing every block (bone, rest centre, size, rotation, colour,
  atlas tile) so the game can break the posed body into its real blocks.

Lessons carried over from Leader 03 (records/leader03): export at 30 fps only,
image nodes are wired explicitly (base colour never points at another bake),
loops repeat their first key exactly, and gait speed is set from the server's
real ground speed so the feet do not skate.
"""
import bpy
import bmesh
import json
import math
import os
import random

import numpy as np
from mathutils import Matrix, Quaternion, Vector

FPS = 30
PPM = 44  # atlas pixels per metre: one pixel is ~2.3 cm on every block
MAX_TILE = 40
GUTTER = 2

# Godot space -> Blender space: (x, y, z) -> (x, -z, y)
C = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))


def g2b(v):
    return C @ Vector(v)


def hex_rgb(value):
    value = value.lstrip("#")
    return np.array([int(value[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float32)


def euler_yxz(deg):
    """Godot's default Euler order (YXZ): R = Ry * Rx * Rz, angles in degrees."""
    x, y, z = (math.radians(a) for a in deg)
    rx = Matrix.Rotation(x, 3, "X")
    ry = Matrix.Rotation(y, 3, "Y")
    rz = Matrix.Rotation(z, 3, "Z")
    return ry @ rx @ rz


class Model:
    def __init__(self, name, seed=7):
        self.name = name
        self.bones = {}
        self.order = []
        self.blocks = []
        self.markers = {}
        self.clips = []
        self.events = {}
        self.rng = random.Random(seed)

    # ---- construction -------------------------------------------------
    def bone(self, name, head, parent=None):
        self.bones[name] = {"head": Vector(head), "parent": parent}
        self.order.append(name)
        return name

    def box(self, bone, center, size, color, style="plate", rot=(0, 0, 0), glow=0.0, shard=True):
        assert bone in self.bones, bone
        self.blocks.append({
            "bone": bone, "c": Vector(center), "s": Vector(size), "color": color,
            "style": style, "rot": tuple(rot), "glow": float(glow), "shard": shard,
        })

    def mirror(self, bone_of_side, center, size, color, style="plate", rot=(0, 0, 0), glow=0.0):
        """Place a box on both sides. bone_of_side(side) -> bone name; rot z/y flip."""
        for side in (-1, 1):
            c = (center[0] * side, center[1], center[2])
            r = (rot[0], rot[1] * side, rot[2] * side)
            self.box(bone_of_side(side), c, size, color, style, r, glow)

    def marker(self, name, bone, pos):
        self.markers[name] = {"bone": bone, "pos": list(pos)}

    def clip(self, name, length, loop, tracks, events=None):
        """tracks: {bone: {"rot": fn(t)->(deg x,y,z) | [(t,(x,y,z))], "pos": ...}}
        Lengths must be whole 30 fps frames: glTF stores samples, so a 0.68 s loop
        would be cut to 0.667 s and pop at the seam (the Leader 03 walk lesson)."""
        frames = length * FPS
        if abs(frames - round(frames)) > 1e-4:
            raise ValueError("clip %s: %.4f s is not a whole number of %d fps frames" % (name, length, FPS))
        self.clips.append({"name": name, "length": length, "loop": loop, "tracks": tracks})
        if events:
            self.events[name] = events


# ---------------------------------------------------------------- atlas ----
def _tile(style, rgb, w, h, rng, glow):
    noise_amp = {"skin": 0.075, "stone": 0.06, "bone": 0.045, "metal": 0.03, "gem": 0.02, "glow": 0.015}.get(style, 0.04)
    jitter = 1.0 + (np.array([[rng.uniform(-1, 1) for _ in range(w)] for _ in range(h)], dtype=np.float32) * noise_amp)
    img = np.clip(rgb[None, None, :] * jitter[:, :, None], 0, 1)
    em = np.zeros_like(img)
    big = w >= 4 and h >= 4
    if style in ("plate", "bone", "metal", "stone", "skin", "trim"):
        dark = {"plate": 0.66, "bone": 0.74, "metal": 0.60, "stone": 0.70, "skin": 0.80, "trim": 0.70}[style]
        light = {"plate": 1.16, "bone": 1.10, "metal": 1.28, "stone": 1.12, "skin": 1.08, "trim": 1.22}[style]
        if big:
            img[1, 1:-1] = np.clip(img[1, 1:-1] * light, 0, 1)
            img[1:-1, 1] = np.clip(img[1:-1, 1] * light, 0, 1)
            img[-2, 1:-1] *= 0.88
            img[1:-1, -2] *= 0.88
        img[0, :] *= dark
        img[-1, :] *= dark
        img[:, 0] *= dark
        img[:, -1] *= dark
    if style == "stone" and big:
        # Masonry: mortar rows every 4 px with staggered joints.
        for row in range(4, h - 1, 4):
            img[row, 1:-1] *= 0.80
            offset = 3 if (row // 4) % 2 else 0
            for col in range(1 + offset, w - 1, 6):
                img[max(1, row - 3):row, col] *= 0.82
    if style == "bone" and big:
        for col in range(2, w - 2, 3):
            img[2:-2, col] *= 0.95
    if style == "gem":
        yy, xx = np.mgrid[0:h, 0:w]
        d = np.sqrt(((xx + 0.5) / w - 0.38) ** 2 + ((yy + 0.5) / h - 0.35) ** 2)
        lift = np.clip(0.55 - d, 0, 0.55)[:, :, None]
        img = np.clip(img * (0.82 + lift) + lift * 0.55, 0, 1)
        img[0, :] *= 0.75
        img[-1, :] *= 0.75
        img[:, 0] *= 0.75
        img[:, -1] *= 0.75
    if glow > 0:
        em = np.clip(img * glow, 0, 1)
    return img, em


class Atlas:
    def __init__(self, rng):
        self.rng = rng
        self.tiles = {}
        self.order = []

    def request(self, style, color, glow, w, h):
        variant = self.rng.randrange(3)
        key = (style, color, round(glow, 2), w, h, variant)
        if key not in self.tiles:
            img, em = _tile(style, hex_rgb(color), w, h, random.Random(hash(key) & 0xFFFFFF), glow)
            self.tiles[key] = {"img": img, "em": em, "w": w, "h": h, "rect": None}
            self.order.append(key)
        return key

    def pack(self):
        keys = sorted(self.order, key=lambda k: -self.tiles[k]["h"])
        area = sum((self.tiles[k]["w"] + 2 * GUTTER) * (self.tiles[k]["h"] + 2 * GUTTER) for k in keys)
        size = 256
        while size * size < area * 1.35:
            size *= 2
        while True:
            x = y = shelf = 0
            ok = True
            for k in keys:
                t = self.tiles[k]
                tw, th = t["w"] + 2 * GUTTER, t["h"] + 2 * GUTTER
                if x + tw > size:
                    x, y, shelf = 0, y + shelf, 0
                if y + th > size:
                    ok = False
                    break
                t["rect"] = (x + GUTTER, y + GUTTER)
                x += tw
                shelf = max(shelf, th)
            if ok:
                break
            size *= 2
        self.size = size
        base = np.zeros((size, size, 4), dtype=np.float32)
        base[:, :, 3] = 1
        emit = base.copy()
        for k in keys:
            t = self.tiles[k]
            px, py = t["rect"]
            for target, src in ((base, t["img"]), (emit, t["em"])):
                padded = np.pad(src, ((GUTTER, GUTTER), (GUTTER, GUTTER), (0, 0)), mode="edge")
                target[py - GUTTER:py + t["h"] + GUTTER, px - GUTTER:px + t["w"] + GUTTER, :3] = padded
        return base, emit

    def uv(self, key, u, v):
        """u, v in 0..1 across the tile (v up) -> atlas UV (Blender, v up)."""
        t = self.tiles[key]
        px, py = t["rect"]
        x = px + u * t["w"]
        y = py + (1 - v) * t["h"]
        return (x / self.size, 1 - y / self.size)


def _image(name, pixels, path, srgb=True):
    if name in bpy.data.images:
        bpy.data.images.remove(bpy.data.images[name])
    size = pixels.shape[0]
    image = bpy.data.images.new(name, size, size, alpha=False)
    image.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
    image.pixels.foreach_set(np.flipud(pixels).ravel())
    image.filepath_raw = path
    image.file_format = "PNG"
    image.save()
    return image


# ------------------------------------------------------------ the build ----
# Face definitions in block-local game axes: normal, u axis, v axis (v = "up" on the tile).
FACES = [
    ((1, 0, 0), (0, 0, -1), (0, 1, 0)),
    ((-1, 0, 0), (0, 0, 1), (0, 1, 0)),
    ((0, 0, 1), (1, 0, 0), (0, 1, 0)),
    ((0, 0, -1), (-1, 0, 0), (0, 1, 0)),
    ((0, 1, 0), (1, 0, 0), (0, 0, -1)),
    ((0, -1, 0), (1, 0, 0), (0, 0, 1)),
]


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.render.fps_base = 1.0


def build(model, out_dir):
    os.makedirs(out_dir, exist_ok=True)
    reset_scene()
    rng = random.Random(11)
    atlas = Atlas(rng)
    # Request one tile per face.
    face_tiles = []
    for block in model.blocks:
        s = block["s"]
        keys = []
        for normal, u_axis, v_axis in FACES:
            du = abs(sum(a * b for a, b in zip(u_axis, s)))
            dv = abs(sum(a * b for a, b in zip(v_axis, s)))
            w = max(2, min(MAX_TILE, round(du * PPM)))
            h = max(2, min(MAX_TILE, round(dv * PPM)))
            keys.append(atlas.request(block["style"], block["color"], block["glow"], w, h))
        face_tiles.append(keys)
    base_px, emit_px = atlas.pack()
    base_img = _image(model.name + "_albedo", base_px, os.path.join(out_dir, model.name + "_albedo.png"))
    emit_img = _image(model.name + "_emission", emit_px, os.path.join(out_dir, model.name + "_emission.png"))

    # Armature: every bone points up in game space with the same rest frame.
    arm_data = bpy.data.armatures.new(model.name + "_rig")
    arm = bpy.data.objects.new(model.name + "_rig", arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name in model.order:
        info = model.bones[name]
        eb = arm_data.edit_bones.new(name)
        head = g2b(info["head"])
        eb.head = head
        eb.tail = head + Vector((0, 0, 0.08))
        eb.roll = 0
        if info["parent"]:
            eb.parent = arm_data.edit_bones[info["parent"]]
            eb.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    rest = {b.name: b.matrix_local.to_3x3() for b in arm_data.bones}

    # Mesh
    mesh = bpy.data.meshes.new(model.name)
    obj = bpy.data.objects.new(model.name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    deform = bm.verts.layers.deform.new()
    groups = {name: i for i, name in enumerate(model.order)}
    for name in model.order:
        obj.vertex_groups.new(name=name)
    sidecar = []
    for index, block in enumerate(model.blocks):
        R = euler_yxz(block["rot"])
        c = block["c"]
        half = block["s"] / 2
        gid = groups[block["bone"]]
        for f, (normal, u_axis, v_axis) in enumerate(FACES):
            n = Vector(normal)
            u = Vector(u_axis)
            v = Vector(v_axis)
            corners = []
            for cu, cv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                local = Vector((n.x * half.x, n.y * half.y, n.z * half.z))
                local += Vector((u.x * half.x * cu, u.y * half.y * cu, u.z * half.z * cu))
                local += Vector((v.x * half.x * cv, v.y * half.y * cv, v.z * half.z * cv))
                corners.append(((cu + 1) / 2, (cv + 1) / 2, g2b(c + R @ local)))
            verts = []
            for _, _, p in corners:
                vert = bm.verts.new(p)
                vert[deform][gid] = 1.0
                verts.append(vert)
            face = bm.faces.new(verts)
            face.smooth = False
            for loop, (cu, cv, _) in zip(face.loops, corners):
                loop[uv_layer].uv = atlas.uv(face_tiles[index][f], cu, cv)
        side_key = face_tiles[index][2]
        px, py = atlas.tiles[side_key]["rect"]
        sidecar.append({
            "bone": block["bone"], "c": [round(x, 4) for x in block["c"]], "s": [round(x, 4) for x in block["s"]],
            "r": list(block["rot"]), "color": block["color"], "glow": block["glow"], "shard": block["shard"],
            "uv": [px / atlas.size, py / atlas.size, atlas.tiles[side_key]["w"] / atlas.size, atlas.tiles[side_key]["h"] / atlas.size],
        })
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    obj.parent = arm
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm

    # Material: base colour and emission atlases, wired by node type (names are localised).
    mat = bpy.data.materials.new(model.name + "_mat")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = base_img
    tex.interpolation = "Closest"
    etex = nodes.new("ShaderNodeTexImage")
    etex.image = emit_img
    etex.interpolation = "Closest"
    links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    links.new(etex.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.0
    bsdf.inputs["Roughness"].default_value = 0.82
    bsdf.inputs["Metallic"].default_value = 0.0
    obj.data.materials.append(mat)

    # Clips
    arm.animation_data_create()
    arm.rotation_mode = "XYZ"
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    for clip in model.clips:
        _bake_clip(arm, rest, clip)
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)

    blend_path = os.path.join(out_dir, model.name + ".blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    glb_path = os.path.join(out_dir, model.name + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = arm
    assert bpy.context.scene.render.fps == 30
    bpy.ops.export_scene.gltf(
        filepath=glb_path, export_format="GLB", use_selection=True, export_apply=False,
        export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True,
        export_skins=True, export_all_influences=False, export_yup=True, export_image_format="AUTO",
        export_anim_single_armature=True, export_reset_pose_bones=True)
    meta = {
        "name": model.name, "fps": FPS, "blocks": sidecar, "markers": model.markers,
        "clips": {c["name"]: {"length": c["length"], "loop": c["loop"]} for c in model.clips},
        "events": model.events, "atlas": atlas.size, "triangles": len(model.blocks) * 12,
    }
    with open(os.path.join(out_dir, model.name + ".json"), "w", encoding="utf-8") as handle:
        json.dump(meta, handle, indent=1)
    print("BUILD_OK", model.name, "blocks", len(model.blocks), "bones", len(model.order), "atlas", atlas.size,
          "tiles", len(atlas.order), "clips", [c["name"] for c in model.clips])
    return arm, obj


def _samples(track, length, loop):
    """Returns [(t, value)] from either a key list or a function of t."""
    if callable(track):
        steps = max(2, int(round(length * FPS)))
        keys = [(i / FPS, track(i / FPS)) for i in range(steps + 1)]
        if loop:
            keys[-1] = (length, track(0.0))
        return keys
    return list(track)


def _bake_clip(arm, rest, clip):
    action = bpy.data.actions.new(clip["name"])
    arm.animation_data.action = action
    for pb in arm.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
    length = clip["length"]
    end_frame = int(round(length * FPS))
    touched = set()
    for bone, channels in clip["tracks"].items():
        pb = arm.pose.bones[bone]
        B = rest[bone]
        Binv = B.inverted()
        if "rot" in channels:
            prev = None
            for t, deg in _samples(channels["rot"], length, clip["loop"]):
                Rg = euler_yxz(deg)
                Rb = C @ Rg @ C.inverted()
                q = (Binv @ Rb @ B).to_quaternion()
                if prev is not None and prev.dot(q) < 0:
                    q.negate()
                prev = q
                pb.rotation_quaternion = q
                pb.keyframe_insert("rotation_quaternion", frame=t * FPS)
            touched.add((bone, "rot"))
        if "pos" in channels:
            for t, offset in _samples(channels["pos"], length, clip["loop"]):
                pb.location = Binv @ (C @ Vector(offset))
                pb.keyframe_insert("location", frame=t * FPS)
            touched.add((bone, "pos"))
    # Hold every untouched bone at rest so a clip never inherits another's pose.
    for pb in arm.pose.bones:
        if (pb.name, "rot") not in touched:
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.keyframe_insert("rotation_quaternion", frame=0)
            pb.keyframe_insert("rotation_quaternion", frame=end_frame)
        if (pb.name, "pos") not in touched:
            pb.location = (0, 0, 0)
            pb.keyframe_insert("location", frame=0)
            pb.keyframe_insert("location", frame=end_frame)
    track = arm.animation_data.nla_tracks.new()
    track.name = clip["name"]
    strip = track.strips.new(clip["name"], 0, action)
    strip.action_frame_start = 0
    strip.action_frame_end = end_frame
    track.mute = False
    arm.animation_data.action = None


# --------------------------------------------------------------- helpers ---
def wave(t, period, phase=0.0):
    return math.sin(2 * math.pi * (t / period + phase))


def ease(a, b, x):
    x = max(0.0, min(1.0, x))
    x = x * x * (3 - 2 * x)
    return a + (b - a) * x


def keys(points):
    """Piecewise smooth interpolation over [(t, (x,y,z)), ...] -> fn(t)."""
    def fn(t):
        if t <= points[0][0]:
            return points[0][1]
        for (t0, v0), (t1, v1) in zip(points, points[1:]):
            if t <= t1:
                x = (t - t0) / max(1e-6, t1 - t0)
                return tuple(ease(a, b, x) for a, b in zip(v0, v1))
        return points[-1][1]
    return fn
