"""Heavy monster ("Citadel Beast", source/怪物2.png): a tusked green beast under a
stepped stone shell with gold trim, lime runes, a crystal crown and two banners.

Gameplay facts the clips are built around (server/src/activity.rs):
* ground speed 1 tile (1 m) per second, half on wire: `run` steps exactly that far;
* area/ship hits at most once per second: `attack_gore` (tusk thrust) is 0.9 s;
* the guardian's stomp (`lastSkillMs`) is `attack`; its slam lands at 0.58 s
  (CreatureArt.HEAVY_SLAM_AT, where the view spawns the shock ring).
"""
import math

from blockkit import Model, keys, wave
from quad import body_frame, gait_foot, leg_ik

SHELL = "#4b4358"
SHELL2 = "#564d64"
SHELL3 = "#615872"
SHELL_DARK = "#3a3346"
PLATE = "#8f8999"
PLATE_LIGHT = "#aaa4b2"
GOLD = "#c99c5c"
GOLD_LIGHT = "#e3bd7d"
SKIN = "#7b8d25"
SKIN_LIGHT = "#91a52f"
SKIN_DARK = "#5c6a1a"
LIME = "#c9f53c"
CREAM = "#ece1c2"
BANNER = "#45521f"
VOID = "#26290f"

RUNE_TREE = [
    "...#...",
    ".#.#.#.",
    "..###..",
    "#..#..#",
    ".#.#.#.",
    "..###..",
    "...#...",
]
RUNE_DIAMOND = [
    "..#..",
    ".#.#.",
    "#...#",
    ".#.#.",
    "..#..",
]

PIVOT = (0.0, 0.62, -0.05)
HIP_Y, KNEE_Y, ANKLE_Y = 0.80, 0.44, 0.12
L1, L2 = HIP_Y - KNEE_Y, KNEE_Y - ANKLE_Y
LEGS = {  # name: (x, z)
    "FL": (0.64, 0.46), "FR": (-0.64, 0.46), "HL": (0.64, -0.56), "HR": (-0.64, -0.56),
}
# Godot +x is the monster's left when it faces +z.


def glyph(m, bone, center, right, up, pattern, pixel, color, glow=0.9, depth=0.022):
    rows = len(pattern)
    cols = len(pattern[0])
    for r, line in enumerate(pattern):
        c = 0
        while c < cols:
            if line[c] != "#":
                c += 1
                continue
            start = c
            while c < cols and line[c] == "#":
                c += 1
            run = c - start
            ox = (start + run / 2 - cols / 2) * pixel
            oy = (rows / 2 - r - 0.5) * pixel
            pos = tuple(center[i] + right[i] * ox + up[i] * oy for i in range(3))
            size = [0, 0, 0]
            for i in range(3):
                size[i] = abs(right[i]) * run * pixel + abs(up[i]) * pixel
                if right[i] == 0 and up[i] == 0:
                    size[i] = depth
            m.box(bone, pos, tuple(size), color, "glow", glow=glow)


def crystal(m, bone, base, scale, tilt=0.0):
    """A faceted prism: wide glowing core, two narrowing steps and a bright tip."""
    x, y, z = base
    m.box(bone, (x, y + 0.20 * scale, z), (0.26 * scale, 0.40 * scale, 0.26 * scale), "#9fd12a", "gem", (0, 45, tilt), 0.55)
    m.box(bone, (x, y + 0.20 * scale, z), (0.30 * scale, 0.22 * scale, 0.20 * scale), "#b6e83a", "gem", (0, 45, tilt), 0.6)
    m.box(bone, (x, y + 0.46 * scale, z), (0.18 * scale, 0.16 * scale, 0.18 * scale), "#c9f34c", "gem", (0, 45, tilt), 0.7)
    m.box(bone, (x, y + 0.58 * scale, z), (0.09 * scale, 0.10 * scale, 0.09 * scale), "#e6ff9a", "gem", (0, 45, tilt), 0.8)


def build_model():
    m = Model("monster_heavy_v2", seed=21)
    m.bone("root", (0, 0, 0))
    m.bone("body", PIVOT, "root")
    m.bone("head", (0, 0.66, 0.80), "body")
    m.bone("jaw", (0, 0.478, 0.911), "head")
    m.bone("banner_L", (0.66, 2.12, -0.70), "body")
    m.bone("banner_R", (-0.66, 2.12, -0.70), "body")
    for leg, (x, z) in LEGS.items():
        m.bone("leg_" + leg, (x, HIP_Y, z), "body")
        m.bone("shin_" + leg, (x, KNEE_Y, z), "leg_" + leg)
        m.bone("paw_" + leg, (x, ANKLE_Y, z), "shin_" + leg)

    b = "body"
    # Belly and neck (green, visible between the legs and under the shell).
    m.box(b, (0, 0.60, -0.05), (1.30, 0.40, 1.55), SKIN_DARK, "skin")
    m.box(b, (0, 0.62, 0.78), (0.52, 0.36, 0.30), SKIN_DARK, "skin")
    # Shell: skirt, three tiers and a gold cap.
    m.box(b, (0, 0.75, -0.05), (1.94, 0.20, 1.98), SHELL_DARK, "stone")
    m.box(b, (0, 0.985, -0.08), (1.74, 0.29, 1.78), SHELL, "stone")
    m.box(b, (0, 1.225, -0.10), (1.36, 0.19, 1.42), SHELL2, "stone")
    m.box(b, (0, 1.39, -0.12), (0.92, 0.14, 0.98), SHELL3, "stone")
    m.box(b, (0, 1.49, -0.12), (0.50, 0.06, 0.50), GOLD, "trim")
    # Gold trim along each tier edge.
    for y, w, d, z in ((0.865, 1.96, 2.00, -0.05), (1.135, 1.76, 1.80, -0.08), (1.325, 1.38, 1.44, -0.10)):
        m.box(b, (0, y, z + d / 2 - 0.035), (w - 0.04, 0.05, 0.08), GOLD, "trim")
        m.box(b, (0, y, z - d / 2 + 0.035), (w - 0.04, 0.05, 0.08), GOLD, "trim")
        for side in (-1, 1):
            m.box(b, (side * (w / 2 - 0.035), y, z), (0.08, 0.05, d - 0.04), GOLD, "trim")
    # Gold ribs running up the shell corners (the hex frame of the sheet).
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box(b, (sx * 0.80, 1.02, -0.08 + sz * 0.82), (0.11, 0.26, 0.11), GOLD_LIGHT, "trim")
            m.box(b, (sx * 0.62, 1.24, -0.10 + sz * 0.64), (0.10, 0.17, 0.10), GOLD_LIGHT, "trim")
            m.box(b, (sx * 0.40, 1.40, -0.12 + sz * 0.43), (0.09, 0.12, 0.09), GOLD_LIGHT, "trim")
    # Front shell panel with chevron trim and the tree rune.
    m.box(b, (0, 1.00, 0.818), (0.62, 0.25, 0.03), SHELL_DARK, "stone")
    glyph(m, b, (0, 1.00, 0.838), (1, 0, 0), (0, 1, 0), RUNE_TREE, 0.032, LIME)
    for side in (-1, 1):
        m.box(b, (side * 0.43, 1.03, 0.83), (0.30, 0.06, 0.05), GOLD, "trim", (0, 0, side * 26))
        m.box(b, (side * 0.30, 1.245, 0.62), (0.26, 0.05, 0.05), GOLD, "trim", (0, 0, side * 20))
    m.box(b, (0, 1.245, 0.614), (0.36, 0.13, 0.03), SHELL_DARK, "stone")
    glyph(m, b, (0, 1.245, 0.632), (1, 0, 0), (0, 1, 0), RUNE_DIAMOND, 0.024, LIME)
    # Side panels with runes, and diamond marks on the skirt.
    for side in (-1, 1):
        m.box(b, (side * 0.885, 1.00, -0.08), (0.03, 0.22, 0.70), SHELL_DARK, "stone")
        glyph(m, b, (side * 0.905, 1.00, -0.08), (0, 0, -side), (0, 1, 0), RUNE_TREE, 0.028, LIME)
        for z in (0.45, -0.60):
            glyph(m, b, (side * 0.985, 0.75, z), (0, 0, -side), (0, 1, 0), RUNE_DIAMOND, 0.03, LIME, 0.75)
    # Studded grey plates around the skirt.
    for i in range(5):
        x = -0.76 + i * 0.38
        m.box(b, (x, 0.73, 0.965), (0.30, 0.22, 0.06), PLATE, "plate")
        m.box(b, (x, 0.76, 1.000), (0.06, 0.06, 0.03), PLATE_LIGHT, "metal")
        m.box(b, (x, 0.73, -1.065), (0.30, 0.22, 0.06), PLATE, "plate")
    for side in (-1, 1):
        for i in range(5):
            z = -0.82 + i * 0.38
            if abs(z - 0.46) < 0.2 or abs(z + 0.56) < 0.2:
                continue
            m.box(b, (side * 0.985, 0.73, z), (0.06, 0.22, 0.30), PLATE, "plate")
            m.box(b, (side * 1.02, 0.76, z), (0.03, 0.06, 0.06), PLATE_LIGHT, "metal")
    # Brow plates over the head.
    m.box(b, (0, 0.86, 1.00), (0.84, 0.14, 0.16), PLATE, "plate")
    for side in (-1, 1):
        m.box(b, (side * 0.26, 0.92, 1.06), (0.16, 0.16, 0.10), PLATE_LIGHT, "plate", (0, 0, side * 12))
        m.box(b, (side * 0.26, 0.93, 1.115), (0.05, 0.05, 0.02), GOLD_LIGHT, "metal")
    # Crystal crown and side crystals.
    m.box(b, (0, 1.535, -0.12), (0.36, 0.05, 0.36), SHELL_DARK, "stone")
    crystal(m, b, (0, 1.53, -0.12), 1.0)
    for side in (-1, 1):
        crystal(m, b, (side * 0.19, 1.52, -0.12), 0.48, side * 16)
        m.box(b, (side * 0.80, 1.155, -0.10), (0.24, 0.06, 0.24), GOLD, "trim")
        crystal(m, b, (side * 0.80, 1.17, -0.10), 0.62)
    # Banners: poles on the shell, cloth on the swaying banner bone.
    for side, bone in ((1, "banner_L"), (-1, "banner_R")):
        x = side * 0.66
        m.box(b, (x, 1.62, -0.70), (0.075, 1.06, 0.075), SHELL_DARK, "metal")
        m.box(b, (x, 1.13, -0.70), (0.14, 0.08, 0.14), GOLD, "trim")
        m.box(b, (x, 2.19, -0.70), (0.11, 0.08, 0.11), GOLD_LIGHT, "trim")
        m.box(bone, (x, 2.10, -0.655), (0.48, 0.07, 0.07), GOLD, "trim")
        for end in (-1, 1):
            m.box(bone, (x + end * 0.25, 2.10, -0.655), (0.07, 0.10, 0.09), GOLD_LIGHT, "trim")
        m.box(bone, (x, 1.80, -0.64), (0.36, 0.54, 0.03), BANNER, "plate")
        for edge in (-1, 1):
            m.box(bone, (x + edge * 0.18, 1.80, -0.64), (0.035, 0.54, 0.045), GOLD, "trim")
            m.box(bone, (x + edge * 0.11, 1.49, -0.64), (0.14, 0.10, 0.03), BANNER, "plate")
        glyph(m, bone, (x, 1.83, -0.62), (1, 0, 0), (0, 1, 0), RUNE_TREE, 0.034, LIME, 0.85)

    # Head (built at 1.18x about the neck: the sheet's head is big and forward)
    S = 1.18

    def hbox(bone, c, size, *rest):
        c = (c[0] * S, 0.62 + (c[1] - 0.62) * S, 0.84 + (c[2] - 0.84) * S)
        m.box(bone, c, tuple(v * S for v in size), *rest)
    h = "head"
    hbox(h, (0, 0.66, 1.02), (0.62, 0.40, 0.42), SKIN, "skin")
    hbox(h, (0, 0.835, 1.08), (0.66, 0.10, 0.32), SKIN_DARK, "skin")
    hbox(h, (0, 0.585, 1.205), (0.44, 0.17, 0.12), SKIN_LIGHT, "skin")
    hbox(h, (0, 0.535, 1.243), (0.40, 0.025, 0.02), VOID, "flat")
    for side in (-1, 1):
        hbox(h, (side * 0.15, 0.74, 1.232), (0.17, 0.095, 0.02), VOID, "flat", (0, 0, side * 12))
        hbox(h, (side * 0.15, 0.737, 1.245), (0.12, 0.05, 0.02), LIME, "glow", (0, 0, side * 12), 1.3)
        hbox(h, (side * 0.09, 0.60, 1.268), (0.05, 0.04, 0.02), VOID, "flat")
        hbox(h, (side * 0.335, 0.63, 1.00), (0.07, 0.26, 0.32), SKIN_DARK, "skin")
        hbox(h, (side * 0.20, 0.88, 0.94), (0.14, 0.08, 0.14), SKIN_LIGHT, "skin")
    # Jaw and tusks
    j = "jaw"
    hbox(j, (0, 0.47, 1.03), (0.54, 0.12, 0.38), SKIN_DARK, "skin")
    hbox(j, (0, 0.51, 1.15), (0.40, 0.03, 0.12), "#3b1d18", "flat")
    for side in (-1, 1):
        hbox(j, (side * 0.25, 0.51, 1.16), (0.12, 0.12, 0.12), CREAM, "bone")
        hbox(j, (side * 0.305, 0.615, 1.20), (0.10, 0.13, 0.10), CREAM, "bone", (10, 0, -side * 15))
        hbox(j, (side * 0.345, 0.725, 1.23), (0.075, 0.11, 0.075), "#f6eed6", "bone", (18, 0, -side * 27))
        hbox(j, (side * 0.11, 0.545, 1.19), (0.05, 0.06, 0.05), CREAM, "bone")

    # Legs
    for leg, (x, z) in LEGS.items():
        out = 1 if x > 0 else -1
        up, sh, pw = "leg_" + leg, "shin_" + leg, "paw_" + leg
        m.box(up, (x, 0.62, z), (0.40, 0.36, 0.40), SKIN, "skin")
        m.box(up, (x, 0.55, z), (0.46, 0.16, 0.46), PLATE, "plate")
        m.box(up, (x, 0.64, z), (0.48, 0.03, 0.48), GOLD, "trim")
        m.box(up, (x, 0.46, z), (0.48, 0.03, 0.48), GOLD, "trim")
        m.box(up, (x, 0.55, z + 0.236), (0.10, 0.10, 0.02), LIME, "gem", (0, 0, 45), 0.8)
        m.box(up, (x + out * 0.236, 0.55, z), (0.02, 0.10, 0.10), LIME, "gem", (45, 0, 0), 0.8)
        m.box(sh, (x, 0.29, z), (0.37, 0.31, 0.37), SKIN, "skin")
        m.box(sh, (x, 0.38, z + 0.19), (0.20, 0.07, 0.02), SKIN_LIGHT, "skin")
        m.box(sh, (x, 0.25, z + 0.19), (0.14, 0.05, 0.02), SKIN_DARK, "skin")
        m.box(pw, (x, 0.07, z + 0.02), (0.46, 0.14, 0.48), SKIN_DARK, "skin")
        for toe in (-1, 0, 1):
            m.box(pw, (x + toe * 0.14, 0.055, z + 0.27), (0.11, 0.11, 0.07), CREAM, "bone")

    m.marker("Mouth", "jaw", (0, 0.50, 1.31))
    add_clips(m)
    return m


# ------------------------------------------------------------------ clips --
BONES = ["root", "body", "head", "jaw", "banner_L", "banner_R"] + [
    p + "_" + leg for leg in LEGS for p in ("leg", "shin", "paw")]


def solve(body_off, body_rot, about, feet, head=(0, 0, 0), jaw=(0, 0, 0), banners=((0, 0, 0), (0, 0, 0)), root=(0, 0, 0)):
    """feet: {leg: (dz forward from rest, ankle height)} in world space."""
    to_world, shift = body_frame(PIVOT, body_off, body_rot[0], about)
    pose = {
        "root": {"pos": root, "rot": (0, 0, 0)},
        "body": {"pos": shift, "rot": body_rot},
        "head": {"rot": head, "pos": (0, 0, 0)},
        "jaw": {"rot": jaw, "pos": (0, 0, 0)},
        "banner_L": {"rot": banners[0], "pos": (0, 0, 0)},
        "banner_R": {"rot": banners[1], "pos": (0, 0, 0)},
    }
    for leg, (x, z) in LEGS.items():
        hip = to_world((x, HIP_Y, z))
        dz, fy = feet.get(leg, (0.0, ANKLE_Y))
        foot = (0, fy, z + dz)
        upper, lower, paw = leg_ik(hip, foot, L1, L2, body_rot[0], knee_forward=True)
        pose["leg_" + leg] = {"rot": (upper, 0, 0), "pos": (0, 0, 0)}
        pose["shin_" + leg] = {"rot": (lower, 0, 0), "pos": (0, 0, 0)}
        pose["paw_" + leg] = {"rot": (paw, 0, 0), "pos": (0, 0, 0)}
    return pose


def to_clip(m, name, length, loop, pose_fn, events=None):
    cache = {}

    def get(t):
        k = round(t, 5)
        if k not in cache:
            cache[k] = pose_fn(t)
        return cache[k]
    tracks = {}
    for bone in BONES:
        tracks[bone] = {
            "rot": (lambda bone: lambda t: get(t)[bone]["rot"])(bone),
            "pos": (lambda bone: lambda t: get(t)[bone]["pos"])(bone),
        }
    m.clip(name, length, loop, tracks, events)


def add_clips(m):
    rest_feet = {leg: (0.0, ANKLE_Y) for leg in LEGS}
    hind = (0, 0.62, -0.56)
    front = (0, 0.62, 0.46)

    # Idle: slow breathing, a heavy look around, banners stirring.
    P = 2.4

    def idle(t):
        breath = wave(t, P)
        return solve((0, -0.008 + 0.012 * breath, 0), (0.8 * breath, 0, 0), None, rest_feet,
                     head=(3 * wave(t, P, 0.25), 9 * wave(t, P), 0), jaw=(3 + 3 * breath, 0, 0),
                     banners=((2 * wave(t, 1.2), 0, 3 * wave(t, 1.2)), (2 * wave(t, 1.2, 0.3), 0, 3 * wave(t, 1.2, 0.3))))
    to_clip(m, "idle", P, True, idle)

    # Walk ("run" in the game): 1 m/s, four-beat lateral sequence, 0.72 s cycle.
    W = 20 / 30
    DUTY = 0.64
    STRIDE = 1.0 * W * DUTY
    phases = {"HL": 0.0, "FL": 0.25, "HR": 0.5, "FR": 0.75}

    def walk(t):
        u = t / W
        feet = {}
        for leg, ph in phases.items():
            p, _ = gait_foot(u - ph, DUTY, STRIDE, 0.12, ANKLE_Y, 0.0)
            feet[leg] = (p.z, p.y)
        bob = -0.012 * math.cos(4 * math.pi * u * 2)
        roll = 2.5 * wave(t, W)
        return solve((0.025 * wave(t, W), -0.022 + bob, 0), (1.0 * math.cos(4 * math.pi * u), 0, roll), None, feet,
                     head=(2.5 * math.cos(4 * math.pi * u + 0.6), -3 * wave(t, W), -roll * 0.6),
                     jaw=(2, 0, 0),
                     banners=((4 * wave(t, W, 0.15), 0, -5 * wave(t, W, 0.2)), (4 * wave(t, W, 0.15), 0, -5 * wave(t, W, 0.2))))
    to_clip(m, "run", W, True, walk)

    # Stomp ("attack"): rear onto the hind legs, front feet tucked, slam at 0.58 s.
    slam = 0.58
    pitch = keys([(0, (0,)), (0.12, (4,)), (0.40, (-26,)), (0.50, (-28,)), (slam, (6,)), (0.68, (2,)), (0.90, (0,)), (35 / 30, (0,))])
    lift = keys([(0, (-0.03,)), (0.12, (-0.07,)), (0.40, (0.03,)), (0.50, (0.04,)), (slam, (-0.09,)), (0.68, (-0.05,)), (1.0, (-0.03,)), (35 / 30, (-0.03,))])
    head_p = keys([(0, (0, 0, 0)), (0.12, (8, 0, 0)), (0.40, (-30, 0, 0)), (0.50, (-26, 0, 0)), (slam, (20, 0, 0)), (0.72, (6, 0, 0)), (1.0, (0, 0, 0)), (35 / 30, (0, 0, 0))])
    jaw_k = keys([(0, (2, 0, 0)), (0.25, (12, 0, 0)), (0.42, (34, 0, 0)), (slam, (14, 0, 0)), (0.8, (3, 0, 0)), (35 / 30, (2, 0, 0))])
    ban = keys([(0, (0, 0, 0)), (0.40, (16, 0, 0)), (slam, (-24, 0, 6)), (0.72, (12, 0, -4)), (0.9, (-4, 0, 1)), (35 / 30, (0, 0, 0))])
    front_dz = keys([(0, (0.0, ANKLE_Y)), (0.14, (0.0, ANKLE_Y)), (0.40, (0.20, 0.52)), (0.50, (0.22, 0.56)), (slam, (0.10, ANKLE_Y)),
                     (0.86, (0.10, ANKLE_Y)), (0.97, (0.05, ANKLE_Y + 0.10)), (1.08, (0.0, ANKLE_Y)), (35 / 30, (0.0, ANKLE_Y))])

    def stomp(t):
        fd = front_dz(t)
        feet = dict(rest_feet)
        feet["FL"] = (fd[0], fd[1] if fd[1] <= ANKLE_Y + 1e-6 else fd[1] + 0.12)
        feet["FR"] = feet["FL"]
        return solve((0, lift(t)[0], 0), (pitch(t)[0], 0, 0), hind, feet, head=head_p(t), jaw=jaw_k(t), banners=(ban(t), ban(t)))
    to_clip(m, "attack", 35 / 30, False, stomp, {"impact": slam})

    # Tusk gore ("attack_gore"): drop the head, pull back, thrust up and hook at 0.42 s.
    hit = 0.42
    g_pitch = keys([(0, (0,)), (0.18, (7,)), (hit, (-9,)), (0.55, (-5,)), (0.9, (0,))])
    g_z = keys([(0, (0.0, -0.03)), (0.18, (-0.10, -0.06)), (hit, (0.17, -0.02)), (0.55, (0.12, -0.03)), (0.9, (0.0, -0.03))])
    g_head = keys([(0, (0, 0, 0)), (0.18, (24, -4, 0)), (hit, (-30, 14, -6)), (0.56, (-16, 8, -3)), (0.9, (0, 0, 0))])
    g_jaw = keys([(0, (2, 0, 0)), (0.2, (6, 0, 0)), (hit, (20, 0, 0)), (0.6, (8, 0, 0)), (0.9, (2, 0, 0))])
    g_ban = keys([(0, (0, 0, 0)), (0.2, (-8, 0, 0)), (hit + 0.05, (14, 0, 3)), (0.7, (-5, 0, -1)), (0.9, (0, 0, 0))])

    def gore(t):
        z, y = g_z(t)
        return solve((0, y, z), (g_pitch(t)[0], 0, 0), front, rest_feet, head=g_head(t), jaw=g_jaw(t), banners=(g_ban(t), g_ban(t)))
    to_clip(m, "attack_gore", 0.9, False, gore, {"impact": hit})

    # Hurt: a hard flinch back and to the side.
    hz = keys([(0, (0.0, -0.03, 0, 0)), (0.07, (-0.09, -0.01, -7, 5)), (0.2, (-0.03, -0.04, -2, 1)), (0.4, (0.0, -0.03, 0, 0))])
    hh = keys([(0, (0, 0, 0)), (0.07, (-18, 6, 4)), (0.22, (-4, 2, 0)), (0.4, (0, 0, 0))])
    hj = keys([(0, (2, 0, 0)), (0.07, (22, 0, 0)), (0.25, (6, 0, 0)), (0.4, (2, 0, 0))])
    hb = keys([(0, (0, 0, 0)), (0.1, (16, 0, -6)), (0.25, (-6, 0, 2)), (0.4, (0, 0, 0))])

    def hurt(t):
        z, y, p, r = hz(t)
        return solve((0, y, z), (p, 0, r), None, rest_feet, head=hh(t), jaw=hj(t), banners=(hb(t), hb(t)))
    to_clip(m, "hurt", 0.4, False, hurt)

    # Death: recoil, the front gives way, the shell crashes down and rolls, the head
    # hits the ground and the banners topple. The view breaks it into blocks at 1.3 s.
    dz = keys([(0, (0.0, -0.03, 0, 0)), (0.10, (-0.08, -0.01, -8, 4)), (0.45, (0.02, -0.20, 12, -2)), (0.80, (0.02, -0.39, 5, 7)),
               (0.92, (0.02, -0.36, 4, 6)), (1.05, (0.02, -0.38, 4, 7)), (1.6, (0.02, -0.38, 4, 7))])
    dh = keys([(0, (0, 0, 0)), (0.10, (-22, 8, 4)), (0.45, (-18, -6, 0)), (0.80, (30, 10, 8)), (0.92, (24, 10, 8)), (1.6, (26, 10, 8))])
    dj = keys([(0, (2, 0, 0)), (0.12, (26, 0, 0)), (0.45, (34, 0, 0)), (0.85, (10, 0, 0)), (1.6, (12, 0, 0))])
    dbl = keys([(0, (0, 0, 0)), (0.12, (14, 0, -6)), (0.5, (-10, 0, 8)), (0.95, (40, 0, 38)), (1.10, (32, 0, 30)), (1.6, (34, 0, 32))])
    dbr = keys([(0, (0, 0, 0)), (0.12, (14, 0, 6)), (0.5, (-10, 0, -8)), (0.95, (46, 0, -24)), (1.10, (38, 0, -20)), (1.6, (40, 0, -22))])

    def death(t):
        z, y, p, r = dz(t)
        sink = max(0.0, -y - 0.03)
        feet = {leg: (0.0 + (0.06 if leg[0] == "F" else -0.04) * min(1.0, sink / 0.3), ANKLE_Y) for leg in LEGS}
        return solve((0, y, z), (p, 0, r), None, feet, head=dh(t), jaw=dj(t), banners=(dbl(t), dbr(t)))
    to_clip(m, "death", 1.6, False, death, {"shatter": 1.3})


if __name__ == "__main__":
    import sys
    from blockkit import build
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build(build_model(), argv[0] if argv else "out")
