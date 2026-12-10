# Leader 03 hands: procedural fingerless-glove hands built on the Leader03_armature finger bones.
# Run inside Blender with the armature present:  exec(open(r".../p3_hands.py").read())
# Each finger is a ring-loop tube with a loop at every joint; the glove has loops at the wrist and knuckles.
# Colours go to the "Col" corner attribute and are baked into the atlas later.
import bpy, bmesh, math
from mathutils import Vector

GLOVE = (0.13, 0.11, 0.16, 1)
SKIN = (0.93, 0.74, 0.62, 1)
BAND = (0.55, 0.55, 0.22, 1)
CUFF = (0.20, 0.17, 0.24, 1)
arm = bpy.data.objects["Leader03_armature"]
mw = arm.matrix_world


def ring_pts(c, d, ry, rz, n):
    d = d.normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 1e-4:
        side = d.cross(Vector((0, 1, 0)))
    side.normalize()
    u = side.cross(d).normalized()
    out = []
    for i in range(n):
        a = 2 * math.pi * (i + 0.5) / n
        ca, sa = math.cos(a), math.sin(a)
        # squarish cross-section: superellipse exponent 0.6 keeps the blocky style of the sheet
        sx = math.copysign(abs(ca) ** 0.6, ca)
        sy = math.copysign(abs(sa) ** 0.6, sa)
        out.append(c + side * (ry * sx) + u * (rz * sy))
    return out


def tube(bm, col, stations, n):
    rings = [([bm.verts.new(p) for p in ring_pts(c, d, ry, rz, n)], clr) for c, d, ry, rz, clr in stations]
    faces = []
    for (r0, c0), (r1, _c1) in zip(rings, rings[1:]):
        for i in range(n):
            faces.append((bm.faces.new((r0[i], r0[(i + 1) % n], r1[(i + 1) % n], r1[i])), c0))
    faces.append((bm.faces.new(list(reversed(rings[0][0]))), rings[0][1]))
    faces.append((bm.faces.new(rings[-1][0]), rings[-1][1]))
    for f, clr in faces:
        for loop in f.loops:
            loop[col] = clr


def bone(n, end="head"):
    b = arm.data.bones["mixamorig:" + n]
    return mw @ (b.head_local if end == "head" else b.tail_local)


def build(side, sx):
    bm = bmesh.new()
    col = bm.loops.layers.color.new("Col")
    X = Vector((sx, 0, 0))
    H = bone(side + "Hand")
    st = []
    for x, ry, rz, clr in ((0.425, 0.046, 0.029, CUFF), (0.437, 0.047, 0.030, BAND), (0.449, 0.047, 0.030, BAND),
                           (0.459, 0.044, 0.027, CUFF), (0.472, 0.043, 0.022, GLOVE), (0.492, 0.044, 0.021, GLOVE),
                           (0.509, 0.043, 0.020, GLOVE), (0.521, 0.040, 0.017, GLOVE)):
        st.append((Vector((sx * x, H.y + 0.0045, H.z)), X, ry, rz, clr))
    tube(bm, col, st, 12)
    for f, ry, rz in (("Index", 0.0092, 0.0105), ("Middle", 0.0095, 0.0108), ("Ring", 0.0090, 0.0102), ("Pinky", 0.0080, 0.0092)):
        p = [bone(side + "Hand%s%d" % (f, k)) for k in range(1, 5)] + [bone(side + "Hand%s4" % f, "tail")]
        d = (p[-1] - p[0]).normalized()
        s = [(p[0] - d * 0.010, d, ry, rz, GLOVE), (p[0], d, ry * 1.05, rz * 1.05, GLOVE),
             (p[1] - d * 0.004, d, ry, rz, GLOVE), (p[1] + d * 0.003, d, ry * 0.97, rz * 0.97, SKIN),
             (p[2], d, ry * 0.95, rz * 0.95, SKIN), (p[3], d, ry * 0.9, rz * 0.9, SKIN),
             (p[4] - d * 0.005, d, ry * 0.75, rz * 0.75, SKIN), (p[4], d, ry * 0.4, rz * 0.4, SKIN)]
        tube(bm, col, s, 8)
    t = [bone(side + "HandThumb%d" % k) for k in range(1, 5)] + [bone(side + "HandThumb4", "tail")]
    d = (t[-1] - t[0]).normalized()
    r = 0.0110
    s = [(t[0] - d * 0.008, d, r * 1.2, r * 1.15, GLOVE), (t[0], d, r * 1.15, r * 1.1, GLOVE), (t[1], d, r, r, GLOVE),
         (t[2] + d * 0.002, d, r * 0.96, r * 0.96, SKIN), (t[3], d, r * 0.9, r * 0.9, SKIN),
         (t[4] - d * 0.005, d, r * 0.75, r * 0.75, SKIN), (t[4], d, r * 0.4, r * 0.4, SKIN)]
    tube(bm, col, s, 8)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    name = "LP_hand_" + side[0]
    old = bpy.data.objects.get(name)
    if old:
        bpy.data.objects.remove(old)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    sub = o.modifiers.new("sub", "SUBSURF")
    sub.levels = sub.render_levels = 1
    return o


for _side, _sx in (("Left", 1), ("Right", -1)):
    build(_side, _sx)
print("HANDS_OK")
