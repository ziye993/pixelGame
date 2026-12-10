"""Robot hound ("Cyan Bone Hound", source/怪物3.png): an ivory skull-faced machine
dog with cyan eyes, purple horns and joints, rib armour, cyan-ringed shoulder
guards, glowing claws and a curled bladed tail.

Gameplay facts the clips are built around (server/src/activity.rs):
* hounds run at 2 m/s (half on wire): `run` is a gallop whose stance covers exactly that;
* a bite on a player (`biteStartedAtMs`) is `attack`: pounce, jaws shut at 0.46 s
  (CreatureArt.HOUND_BITE_AT);
* structure / area hits come at most once per second: `attack_claw` is 0.7 s.
"""
import math

from blockkit import Model, keys, wave
from quad import body_frame, gait_foot, leg_ik

IVORY = "#e3d7be"
IVORY_D = "#c7b898"
IVORY_L = "#f3ead6"
DARK = "#3b304a"
DARK2 = "#4d4060"
CYAN = "#2ff0ea"
VOID = "#151019"
TONGUE = "#a2404f"

PIVOT = (0.0, 0.60, -0.05)
HIP_Y, KNEE_Y, ANKLE_Y = 0.60, 0.35, 0.10
L1, L2 = HIP_Y - KNEE_Y, KNEE_Y - ANKLE_Y
LEGS = {  # name: (x, z, parent, knee_forward)
    "FL": (0.17, 0.26, "chest", False), "FR": (-0.17, 0.26, "chest", False),
    "HL": (0.17, -0.34, "hips", True), "HR": (-0.17, -0.34, "hips", True),
}
HEAD_PIVOT = (0.0, 0.76, 0.50)
HEAD_SCALE = 1.2
JAW_PIVOT = (0.0, 0.68, 0.60)
TAIL = [(0, 0.66, -0.47), (0, 0.76, -0.57), (0, 0.89, -0.62), (0, 1.01, -0.60)]


def build_model():
    m = Model("monster_dog_v2", seed=33)
    m.bone("root", (0, 0, 0))
    m.bone("body", PIVOT, "root")
    m.bone("chest", (0, 0.62, 0.18), "body")
    m.bone("hips", (0, 0.60, -0.28), "body")
    m.bone("neck", (0, 0.70, 0.34), "chest")
    m.bone("head", HEAD_PIVOT, "neck")
    m.bone("jaw", tuple(HEAD_PIVOT[i] + (JAW_PIVOT[i] - HEAD_PIVOT[i]) * HEAD_SCALE for i in range(3)), "head")
    parent = "hips"
    for i, p in enumerate(TAIL):
        m.bone("tail_%d" % (i + 1), p, parent)
        parent = "tail_%d" % (i + 1)
    for leg, (x, z, par, _) in LEGS.items():
        m.bone("leg_" + leg, (x, HIP_Y, z), par)
        m.bone("shin_" + leg, (x, KNEE_Y, z), "leg_" + leg)
        m.bone("paw_" + leg, (x, ANKLE_Y, z), "shin_" + leg)

    # ---- skull: a snarling machine skull, drawn 1.2x about the head pivot.
    h, j = "head", "jaw"

    def hb(bone, c, size, color, style, rot=(0, 0, 0), glow=0.0):
        c = tuple(HEAD_PIVOT[i] + (c[i] - HEAD_PIVOT[i]) * HEAD_SCALE for i in range(3))
        m.box(bone, c, tuple(v * HEAD_SCALE for v in size), color, style, rot, glow)

    hb(h, (0, 0.865, 0.56), (0.40, 0.25, 0.32), IVORY, "bone")
    hb(h, (0, 0.85, 0.41), (0.30, 0.21, 0.08), DARK, "plate")
    hb(h, (0, 0.80, 0.765), (0.29, 0.12, 0.22), IVORY, "bone")              # muzzle
    hb(h, (0, 0.865, 0.83), (0.20, 0.05, 0.10), IVORY_D, "bone", (12, 0, 0))  # nose bridge
    hb(h, (0, 0.728, 0.78), (0.25, 0.022, 0.20), VOID, "flat")              # palate
    hb(h, (0, 0.95, 0.735), (0.07, 0.13, 0.014), VOID, "flat")
    hb(h, (0, 0.955, 0.745), (0.034, 0.10, 0.012), CYAN, "glow", glow=1.2)
    for side in (-1, 1):
        # Angry brow: plates that dip toward the nose, over deep slanted sockets.
        hb(h, (side * 0.105, 0.925, 0.728), (0.20, 0.06, 0.08), IVORY_D, "bone", (0, 0, side * 20))
        hb(h, (side * 0.175, 0.975, 0.70), (0.05, 0.11, 0.05), IVORY_L, "bone", (-25, 0, -side * 30))
        hb(h, (side * 0.105, 0.868, 0.733), (0.16, 0.085, 0.02), VOID, "flat", (0, 0, side * 20))
        hb(h, (side * 0.108, 0.866, 0.744), (0.11, 0.042, 0.016), CYAN, "glow", (0, 0, side * 20), 1.7)
        hb(h, (side * 0.122, 0.869, 0.750), (0.045, 0.02, 0.012), "#e6fffe", "glow", (0, 0, side * 20), 2.0)
        # Nasal cavity.
        hb(h, (side * 0.028, 0.832, 0.877), (0.03, 0.065, 0.02), VOID, "flat", (0, 0, -side * 22))
        # Cheekbones flaring back into spikes.
        hb(h, (side * 0.195, 0.80, 0.63), (0.07, 0.13, 0.26), IVORY_D, "bone")
        hb(h, (side * 0.245, 0.85, 0.47), (0.045, 0.045, 0.20), IVORY_L, "bone", (8, side * 24, 0))
        hb(h, (side * 0.235, 0.775, 0.49), (0.04, 0.04, 0.16), IVORY_D, "bone", (-6, side * 20, 0))
        # Horns sweeping up and back.
        hb(h, (side * 0.150, 0.995, 0.53), (0.09, 0.09, 0.09), DARK, "plate", (-15, 0, -side * 14))
        hb(h, (side * 0.172, 1.065, 0.495), (0.075, 0.09, 0.075), DARK2, "plate", (-32, 0, -side * 14))
        hb(h, (side * 0.186, 1.115, 0.44), (0.06, 0.08, 0.06), "#5c4d70", "plate", (-52, 0, -side * 8))
        hb(h, (side * 0.192, 1.14, 0.38), (0.04, 0.07, 0.04), "#7a6893", "plate", (-70, 0, -side * 4))
        # Upper fangs: long canines over the jaw, a jagged row behind them.
        hb(h, (side * 0.118, 0.665, 0.848), (0.036, 0.13, 0.036), IVORY_L, "bone", (10, 0, 0))
        hb(h, (side * 0.135, 0.69, 0.785), (0.026, 0.07, 0.026), IVORY_L, "bone")
        hb(h, (side * 0.14, 0.70, 0.725), (0.024, 0.055, 0.024), IVORY_D, "bone")
    for x in (-0.06, 0.0, 0.06):
        hb(h, (x, 0.698, 0.872), (0.03, 0.055, 0.026), IVORY_L, "bone")
    for z in (0.62, 0.53):
        hb(h, (0, 1.0, z), (0.045, 0.09, 0.06), IVORY_L, "bone", (-30, 0, 0))
    # ---- jaw: lower fangs, a dark mouth and a cyan furnace throat.
    hb(j, (0, 0.645, 0.72), (0.27, 0.07, 0.26), IVORY, "bone")
    hb(j, (0, 0.683, 0.73), (0.22, 0.014, 0.20), VOID, "flat")
    hb(j, (0, 0.690, 0.655), (0.11, 0.012, 0.08), CYAN, "glow", glow=0.9)
    hb(j, (0, 0.61, 0.79), (0.07, 0.05, 0.06), IVORY_D, "bone", (25, 0, 0))
    for side in (-1, 1):
        hb(j, (side * 0.098, 0.712, 0.832), (0.032, 0.08, 0.03), IVORY_L, "bone", (-8, 0, 0))
        hb(j, (side * 0.045, 0.70, 0.845), (0.024, 0.045, 0.024), IVORY_L, "bone")
        hb(j, (side * 0.125, 0.70, 0.765), (0.024, 0.05, 0.024), IVORY_D, "bone")
        hb(j, (side * 0.15, 0.655, 0.63), (0.045, 0.08, 0.13), IVORY_D, "bone")
    # ---- neck
    n = "neck"
    m.box(n, (0, 0.72, 0.40), (0.15, 0.15, 0.16), DARK, "plate")
    m.box(n, (0, 0.725, 0.40), (0.17, 0.035, 0.17), CYAN, "glow", glow=0.9)
    m.box(n, (0, 0.81, 0.39), (0.13, 0.05, 0.17), IVORY, "bone")
    m.box(n, (0, 0.87, 0.37), (0.045, 0.10, 0.04), IVORY_D, "bone", (-35, 0, 0))

    def ribs(bone, zs, width, height, y):
        for z in zs:
            for side in (-1, 1):
                m.box(bone, (side * width / 2, y - 0.03, z), (0.05, height, 0.07), IVORY, "bone", (0, 0, side * 8))
            m.box(bone, (0, y - height / 2 - 0.02, z), (width, 0.05, 0.07), IVORY_D, "bone")
            m.box(bone, (0, y + 0.135, z), (0.13, 0.05, 0.09), IVORY, "bone")
            m.box(bone, (0, y + 0.122, z + 0.065), (0.08, 0.035, 0.04), CYAN, "glow", glow=1.0)
            m.box(bone, (0, y + 0.21, z - 0.01), (0.045, 0.12, 0.04), IVORY_L, "bone", (-38, 0, 0))

    c = "chest"
    m.box(c, (0, 0.62, 0.15), (0.24, 0.24, 0.36), DARK, "plate")
    m.box(c, (0, 0.47, 0.15), (0.08, 0.04, 0.32), DARK2, "plate")
    ribs(c, (0.27, 0.15, 0.03), 0.34, 0.27, 0.62)
    b = "body"
    m.box(b, (0, 0.63, -0.08), (0.19, 0.17, 0.30), DARK, "plate")
    m.box(b, (0, 0.635, -0.08), (0.21, 0.04, 0.24), CYAN, "glow", glow=0.7)
    ribs(b, (-0.09,), 0.28, 0.20, 0.63)
    p = "hips"
    m.box(p, (0, 0.655, -0.31), (0.30, 0.15, 0.22), IVORY, "bone")
    m.box(p, (0, 0.60, -0.31), (0.20, 0.10, 0.18), DARK, "plate")
    m.box(p, (0, 0.745, -0.31), (0.12, 0.05, 0.16), IVORY_D, "bone")
    m.box(p, (0, 0.80, -0.32), (0.045, 0.11, 0.04), IVORY_L, "bone", (-38, 0, 0))
    m.box(p, (0, 0.735, -0.235), (0.08, 0.035, 0.04), CYAN, "glow", glow=1.0)
    # tail
    for i, pos in enumerate(TAIL):
        bone = "tail_%d" % (i + 1)
        nxt = TAIL[i + 1] if i + 1 < len(TAIL) else (0, pos[1] + 0.12, pos[2] + 0.02)
        mid = tuple((a + b2) / 2 for a, b2 in zip(pos, nxt))
        m.box(bone, mid, (0.075, 0.13, 0.075), IVORY if i % 2 == 0 else DARK2, "bone" if i % 2 == 0 else "plate")
        m.box(bone, pos, (0.09, 0.06, 0.09), DARK, "plate")
    tip = TAIL[-1]
    m.box("tail_4", (0, tip[1] + 0.15, tip[2] + 0.03), (0.05, 0.08, 0.09), IVORY_D, "bone")
    m.box("tail_4", (0, tip[1] + 0.27, tip[2] + 0.07), (0.03, 0.20, 0.08), CYAN, "gem", (18, 0, 0), 1.1)
    m.box("tail_4", (0, tip[1] + 0.39, tip[2] + 0.12), (0.022, 0.09, 0.05), "#9ffcf7", "gem", (28, 0, 0), 1.3)

    # legs
    for leg, (x, z, _, _) in LEGS.items():
        out = 1 if x > 0 else -1
        front = leg[0] == "F"
        up, sh, pw = "leg_" + leg, "shin_" + leg, "paw_" + leg
        m.box(up, (x, 0.48, z), (0.09, 0.24, 0.10), DARK, "plate")
        if front:
            # Round shoulder guard with a cyan ring light.
            m.box(up, (x + out * 0.035, 0.56, z), (0.12, 0.20, 0.22), IVORY, "bone")
            m.box(up, (x + out * 0.035, 0.56, z), (0.14, 0.14, 0.17), IVORY_D, "bone")
            m.box(up, (x + out * 0.102, 0.56, z), (0.016, 0.12, 0.12), VOID, "flat")
            m.box(up, (x + out * 0.108, 0.56, z), (0.014, 0.085, 0.085), CYAN, "glow", glow=1.1)
            m.box(up, (x + out * 0.112, 0.56, z), (0.012, 0.04, 0.04), "#bffdfb", "glow", glow=1.3)
            m.box(up, (x, 0.43, z + 0.045), (0.11, 0.15, 0.05), IVORY, "bone")
        else:
            m.box(up, (x + out * 0.025, 0.52, z - 0.01), (0.10, 0.22, 0.24), IVORY, "bone")
            m.box(up, (x + out * 0.08, 0.53, z - 0.01), (0.014, 0.09, 0.09), VOID, "flat")
            m.box(up, (x + out * 0.086, 0.53, z - 0.01), (0.012, 0.06, 0.06), CYAN, "glow", glow=1.1)
        m.box(up, (x, KNEE_Y, z), (0.10, 0.07, 0.10), DARK2, "plate")
        m.box(sh, (x, 0.23, z), (0.075, 0.24, 0.08), DARK, "plate")
        m.box(sh, (x, 0.24, z + (0.035 if front else -0.035)), (0.12, 0.20, 0.07), IVORY, "bone")
        m.box(sh, (x, 0.24, z + (0.073 if front else -0.073)), (0.07, 0.13, 0.012), IVORY_D, "bone")
        m.box(pw, (x, 0.05, z + 0.03), (0.13, 0.08, 0.17), DARK2, "plate")
        m.box(pw, (x, 0.085, z), (0.09, 0.04, 0.09), DARK, "plate")
        for toe in (-1, 0, 1):
            m.box(pw, (x + toe * 0.042, 0.035, z + 0.13), (0.03, 0.045, 0.07), CYAN, "gem", (22, 0, 0), 1.0)

    m.marker("Mouth", "jaw", tuple(HEAD_PIVOT[i] + (c - HEAD_PIVOT[i]) * HEAD_SCALE for i, c in enumerate((0, 0.70, 0.87))))
    add_clips(m)
    return m


BONES = ["root", "body", "chest", "hips", "neck", "head", "jaw"] + ["tail_%d" % i for i in range(1, 5)] + [
    p + "_" + leg for leg in LEGS for p in ("leg", "shin", "paw")]


def solve(body_off, body_rot, feet, root=(0, 0, 0), root_rot=(0, 0, 0), chest=(0, 0, 0), hips=(0, 0, 0), neck=(0, 0, 0),
          head=(0, 0, 0), jaw=(0, 0, 0), tail=((0, 0, 0),) * 4, override=None, limp=0.0):
    """feet: {leg: (world dz from rest, world ankle y)} relative to the root's position."""
    to_world, shift = body_frame(PIVOT, body_off, body_rot[0])
    pose = {
        "root": {"pos": root, "rot": root_rot},
        "body": {"pos": shift, "rot": body_rot},
        "chest": {"pos": (0, 0, 0), "rot": chest},
        "hips": {"pos": (0, 0, 0), "rot": hips},
        "neck": {"pos": (0, 0, 0), "rot": neck},
        "head": {"pos": (0, 0, 0), "rot": head},
        "jaw": {"pos": (0, 0, 0), "rot": jaw},
    }
    for i in range(4):
        pose["tail_%d" % (i + 1)] = {"pos": (0, 0, 0), "rot": tail[i]}
    for leg, (x, z, par, knee_forward) in LEGS.items():
        anchor = to_world((x, HIP_Y, z))
        # The chest/hips bones pitch the shoulder/hip about their own pivots.
        sub_pitch = (chest if par == "chest" else hips)[0]
        pivot = to_world((0, 0.62, 0.18) if par == "chest" else (0, 0.60, -0.28))
        rel = [anchor[i] - pivot[i] for i in range(3)]
        a = math.radians(body_rot[0] + sub_pitch) - math.radians(body_rot[0])
        hip = (anchor[0], pivot[1] + rel[1] * math.cos(a) - rel[2] * math.sin(a), pivot[2] + rel[1] * math.sin(a) + rel[2] * math.cos(a))
        dz, fy = feet.get(leg, (0.0, ANKLE_Y))
        upper, lower, paw = leg_ik(hip, (0, fy, z + dz), L1, L2, body_rot[0] + sub_pitch, knee_forward)
        if override and leg in override:
            upper, lower, paw = override[leg]
        if limp > 0:
            lu, ll, lp = (-25, 30, 20) if leg[0] == "F" else (25, -35, 15)
            upper, lower, paw = (upper + (lu - upper) * limp, lower + (ll - lower) * limp, paw + (lp - paw) * limp)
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
    tracks = {bone: {"rot": (lambda b: lambda t: get(t)[b]["rot"])(bone), "pos": (lambda b: lambda t: get(t)[b]["pos"])(bone)} for bone in BONES}
    m.clip(name, length, loop, tracks, events)


def tail_wave(t, period, yaw, pitch=0.0, base=(0, 0, 0)):
    return tuple((base[0] + pitch * wave(t, period, -0.08 * i), yaw * wave(t, period, -0.1 * i), 0) for i in range(4))


def add_clips(m):
    rest = {leg: (0.0, ANKLE_Y) for leg in LEGS}

    # Idle: alert, breathing, scanning, a low growl and a slow tail sweep.
    P = 2.0

    def idle(t):
        br = wave(t, P)
        return solve((0, -0.012 + 0.008 * br, 0), (0, 0, 0), rest, chest=(-1.5 * br, 0, 0),
                     neck=(5 + 2 * wave(t, P, 0.3), 6 * wave(t, P), 0), head=(-4 + 3 * wave(t, 1.0), 6 * wave(t, P, 0.1), 3 * wave(t, P)),
                     jaw=(9 + 5 * max(0, wave(t, 1.0)), 0, 0), tail=tail_wave(t, P, 14, 4))
    to_clip(m, "idle", P, True, idle)

    # Gallop ("run"): transverse gallop at the server's 2 m/s. Hinds push (HL, HR),
    # the body stretches, fronts catch (FR, FL), then a gathered suspension with
    # every foot off the ground. Each stance covers exactly speed x stance time.
    W = 12 / 30
    SPEED = 2.0
    DUTY = 0.32
    STRIDE = SPEED * W * DUTY
    phases = {"HL": 0.0, "HR": 0.10, "FR": 0.45, "FL": 0.55}
    reach = {"HL": 0.05, "HR": 0.05, "FR": 0.07, "FL": 0.07}
    lift = {"HL": 0.15, "HR": 0.15, "FR": 0.19, "FL": 0.19}
    TWO_PI = 2 * math.pi

    def gallop(t):
        u = t / W
        feet = {}
        for leg, ph in phases.items():
            p, _ = gait_foot(u - ph, DUTY, STRIDE, lift[leg], ANKLE_Y, reach[leg])
            feet[leg] = (p.z, p.y)
        gather = math.cos(TWO_PI * (u - 0.95))   # 1 at the gathered suspension
        y = -0.035 + 0.032 * gather
        pitch = 2.0 - 6.0 * math.sin(TWO_PI * u)
        neck = 5 + 4 * math.cos(TWO_PI * (u - 0.7))
        tail = (-38 + 6 * gather, -12 + 8 * math.sin(TWO_PI * u), -6 + 10 * math.sin(TWO_PI * (u - 0.15)), 8 * math.sin(TWO_PI * (u - 0.3)))
        return solve((0, y, 0), (pitch, 0, 0), feet, chest=(7 * gather, 0, 0), hips=(-7 * gather, 0, 0),
                     neck=(neck, 0, 0), head=(-6 - 3 * math.cos(TWO_PI * (u - 0.7)) - pitch * 0.5, 0, 0),
                     jaw=(16 + 6 * max(0.0, math.sin(TWO_PI * (u - 0.4))), 0, 0), tail=tuple((v, 0, 0) for v in tail))
    to_clip(m, "run", W, True, gallop)

    # Pounce bite ("attack"): crouch, leap, jaws wide, snap shut at 0.46 s, land, hop back.
    bite = 0.46
    rootk = keys([(0, (0, 0, 0)), (0.22, (0, -0.07, -0.08)), (0.36, (0, 0.22, 0.32)), (bite, (0, 0.12, 0.50)), (0.58, (0, 0.0, 0.40)),
                  (0.64, (0, -0.03, 0.38)), (0.74, (0, 0.06, 0.18)), (25 / 30, (0, 0, 0))])
    pitchk = keys([(0, (0,)), (0.22, (8,)), (0.36, (-16,)), (bite, (8,)), (0.58, (6,)), (0.66, (0,)), (0.74, (-6,)), (25 / 30, (0,))])
    headk = keys([(0, (0, 0, 0)), (0.22, (10, 0, 0)), (0.36, (-20, 0, 0)), (bite, (14, 0, 0)), (0.6, (4, 0, 0)), (25 / 30, (0, 0, 0))])
    jawk = keys([(0, (6, 0, 0)), (0.22, (8, 0, 0)), (0.30, (30, 0, 0)), (0.40, (48, 0, 0)), (bite, (-2, 0, 0)), (0.58, (10, 0, 0)), (25 / 30, (6, 0, 0))])
    airk = keys([(0, (0,)), (0.24, (0,)), (0.32, (1,)), (0.52, (1,)), (0.58, (0,)), (0.68, (0,)), (0.71, (1,)), (0.78, (1,)), (25 / 30, (0,))])
    tailk = keys([(0, (0, 0, 0)), (0.22, (18, 0, 0)), (0.36, (-30, 0, 0)), (bite, (-12, 0, 0)), (0.6, (10, 0, 0)), (25 / 30, (0, 0, 0))])

    def pounce(t):
        r = rootk(t)
        air = airk(t)[0]
        feet = {}
        for leg in LEGS:
            ground = (-r[2], ANKLE_Y)
            if leg[0] == "F":
                flight = (0.16, r[1] + 0.30)
            else:
                flight = (-0.18, r[1] + 0.24)
            feet[leg] = (ground[0] + (flight[0] - ground[0]) * air, ground[1] + (flight[1] - ground[1]) * air)
        tk = tailk(t)
        return solve((0, 0, 0), (pitchk(t)[0], 0, 0), feet, root=r, neck=(headk(t)[0] * 0.5, 0, 0), head=headk(t), jaw=jawk(t),
                     tail=(tk, (tk[0] * 0.6, 0, 0), (tk[0] * 0.4, 0, 0), (0, 0, 0)))
    to_clip(m, "attack", 25 / 30, False, pounce, {"impact": bite})

    # Claw swipe ("attack_claw"): rock back, right forepaw high, slash down at 0.34 s.
    hit = 0.34
    sw = keys([(0, (0.0, ANKLE_Y, 0)), (0.16, (0.14, 0.48, -15)), (0.26, (0.20, 0.52, -25)), (hit, (0.30, 0.12, 30)), (0.46, (0.22, ANKLE_Y, 10)),
               (0.58, (0.08, 0.18, 0)), (0.7, (0.0, ANKLE_Y, 0))])
    bodyk = keys([(0, (0, 0, 0, 0)), (0.16, (-0.06, -0.01, -10, 6)), (0.26, (-0.07, 0.0, -12, 8)), (hit, (0.06, -0.04, 6, -4)), (0.5, (0.02, -0.02, 2, -1)), (0.7, (0, 0, 0, 0))])
    headc = keys([(0, (0, 0, 0)), (0.2, (-8, -10, 6)), (hit, (14, 12, -6)), (0.5, (4, 4, 0)), (0.7, (0, 0, 0))])
    jawc = keys([(0, (6, 0, 0)), (0.2, (26, 0, 0)), (hit, (34, 0, 0)), (0.5, (10, 0, 0)), (0.7, (6, 0, 0))])

    def claw(t):
        z, y, p, r = bodyk(t)
        s = sw(t)
        feet = dict(rest)
        feet["FR"] = (s[0], s[1])
        pose = solve((0, y, z), (p, 0, r), feet, head=headc(t), neck=(headc(t)[0] * 0.4, headc(t)[1] * 0.5, 0), jaw=jawc(t),
                     tail=tail_wave(t, 0.7, 12, 0, (-14, 0, 0)))
        up = pose["leg_FR"]["rot"]
        pose["leg_FR"]["rot"] = (up[0], s[2] * 0.4, s[2])
        return pose
    to_clip(m, "attack_claw", 0.7, False, claw, {"impact": hit})

    # Hurt: yelp and recoil.
    hk = keys([(0, (0, 0, 0, 0)), (0.06, (-0.08, 0.03, -10, -7)), (0.18, (-0.03, -0.01, -3, -2)), (11 / 30, (0, 0, 0, 0))])
    hh = keys([(0, (0, 0, 0)), (0.06, (-22, 10, 8)), (0.2, (-6, 3, 2)), (11 / 30, (0, 0, 0))])
    hj = keys([(0, (6, 0, 0)), (0.06, (30, 0, 0)), (0.22, (10, 0, 0)), (11 / 30, (6, 0, 0))])

    def hurt(t):
        z, y, p, r = hk(t)
        return solve((0, y, z), (p, 0, r), rest, head=hh(t), neck=(hh(t)[0] * 0.5, 0, 0), jaw=hj(t), tail=tail_wave(0, 1, 0, 0, (-25 * (1 - abs(t - 0.06) / 0.29) if t < 0.35 else 0, 0, 0)))
    to_clip(m, "hurt", 11 / 30, False, hurt)

    # Death: yelp up, legs give, the frame topples onto its side and twitches still.
    # The view breaks the body into its blocks at 1.05 s.
    dr = keys([(0, (0, 0, 0, 0, 0)), (0.10, (0, 0.04, -0.06, 0, -4)), (0.35, (0, -0.10, -0.04, 0, 10)), (0.62, (0.10, -0.28, -0.04, 72, 6)),
               (0.72, (0.12, -0.25, -0.04, 64, 6)), (0.82, (0.12, -0.28, -0.04, 70, 6)), (1.3, (0.12, -0.28, -0.04, 70, 6))])
    dh = keys([(0, (0, 0, 0)), (0.10, (-30, 6, 0)), (0.35, (-10, 0, 0)), (0.62, (20, 0, -10)), (0.74, (12, 0, -6)), (0.86, (18, 0, -8)), (1.3, (18, 0, -8))])
    dj = keys([(0, (6, 0, 0)), (0.10, (40, 0, 0)), (0.4, (20, 0, 0)), (0.7, (28, 0, 0)), (1.3, (26, 0, 0))])
    dl = keys([(0, (0,)), (0.3, (0,)), (0.62, (1,)), (1.3, (1,))])

    def death(t):
        x, y, z, roll, p = dr(t)
        limp = dl(t)[0]
        sink = y * (1 - min(1.0, roll / 70))  # legs buckle first; once on its side the roll carries it
        return solve((0, sink, z), (p, 0, 0), rest, root=(x, 0, 0), root_rot=(0, 0, roll), head=dh(t), neck=(dh(t)[0] * 0.4, 0, 0), jaw=dj(t),
                     tail=tuple((10 * limp, 0, -8 * limp) for _ in range(4)), limp=limp)
    to_clip(m, "death", 1.3, False, death, {"shatter": 1.05})
