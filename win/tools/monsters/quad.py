"""Quadruped helpers in game space (y up, z forward), for blockkit clips.

Legs are solved with planar 2-bone IK in the y/z plane: feet stay planted on
the ground during stance (no skating), and the step length comes from the
server's real ground speed. Bones hang straight down at rest, so a pitch of
+a degrees swings a leg backward and -a forward (Godot's X rotation sense).
"""
import math

from mathutils import Matrix, Vector


def rot_x(deg):
    return Matrix.Rotation(math.radians(deg), 3, "X")


def body_frame(pivot, offset, pitch, about=None):
    """World transform of the body bone: rotate by `pitch` about point `about`
    (defaults to the pivot), then translate by `offset`. Returns (fn point->world,
    pos offset to key on the body bone)."""
    pivot = Vector(pivot)
    about = Vector(about) if about is not None else pivot
    R = rot_x(pitch)
    shift = (about - pivot) - R @ (about - pivot) + Vector(offset)

    def to_world(point):
        return pivot + shift + R @ (Vector(point) - pivot)
    return to_world, tuple(shift)


def leg_ik(hip, foot, l1, l2, body_pitch, knee_forward=True):
    """hip, foot: world points (only y and z are used). Returns (upper pitch in the
    body frame, lower pitch relative to the upper, paw pitch relative to the lower
    that keeps the paw level with the ground)."""
    dz = foot[2] - hip[2]
    dy = foot[1] - hip[1]
    dist = math.hypot(dz, dy)
    dist = min(max(dist, abs(l1 - l2) + 1e-4), l1 + l2 - 1e-4)
    a = math.atan2(dz, -dy)
    alpha = math.acos(max(-1.0, min(1.0, (l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist))))
    t1 = a + alpha if knee_forward else a - alpha
    kz = hip[2] + l1 * math.sin(t1)
    ky = hip[1] - l1 * math.cos(t1)
    t2 = math.atan2(foot[2] - kz, -(foot[1] - ky))
    upper = -math.degrees(t1) - body_pitch
    lower = -math.degrees(t2 - t1)
    paw = math.degrees(t2)
    return upper, lower, paw


def gait_foot(phase, duty, stride, lift, ground_y, center_z):
    """Foot position over one cycle. phase 0..1, stance first (front to back)."""
    phase %= 1.0
    if phase < duty:
        x = phase / duty
        z = center_z + stride * (0.5 - x)
        return Vector((0, ground_y, z)), True
    x = (phase - duty) / (1 - duty)
    s = x * x * (3 - 2 * x)
    z = center_z + stride * (s - 0.5)
    y = ground_y + lift * math.sin(math.pi * x)
    return Vector((0, y, z)), False
