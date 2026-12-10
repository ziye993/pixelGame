"""Simple forest game scene for review (pixelGame): rolling low-poly terrain,
a winding dirt path, a pond in a hollow, a clearing, and low-poly trees
(tapered trunk, curved branches, faceted leaf blobs). The meadow is blade
grass over soil, with the game's rock models. Built in its own scene
"ForestScene"; other scenes are untouched."""
import bpy
import bmesh
import math
import random
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

MOLD = r"C:\Users\ziye\Desktop\project\pixelGame\win\client\mold"
OUT = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\forest-scene"
SIZE = 160.0
STEP = 1.0
POND = Vector((28.0, -22.0))
CLEARING = Vector((-18.0, 16.0))
RNG = random.Random(11)

# ---------------------------------------------------------------- scene
scene = bpy.data.scenes.get("ForestScene")
if scene is not None:
    for o in list(scene.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.scenes.remove(scene)
for c in list(bpy.data.collections):
    if c.name.startswith("Forest_") and c.users == 0:
        bpy.data.collections.remove(c)
for m in list(bpy.data.meshes):
    if m.users == 0 and (m.name.startswith("VoxelTree_") or m.name.startswith("LowpolyTree_") or m.name.startswith("ForestGround") or m.name.startswith("ForestGrass")):
        bpy.data.meshes.remove(m)
scene = bpy.data.scenes.new("ForestScene")
bpy.context.window.scene = scene


def collection(name):
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    return c


def material(name, color, emission=None, strength=0.0, rough=0.85, vertex=False):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    if vertex:
        attr = nt.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Col"
        nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
    return m


# ---------------------------------------------------------------- terrain
def path_centre(y):
    return 10.0 * math.sin(y / 23.0) + 4.0 * math.sin(y / 9.0 + 1.0)


def path_distance(x, y):
    return abs(x - path_centre(y))


def height(x, y):
    p = Vector((x / 38.0, y / 38.0, 0.3))
    h = noise.fractal(p, 0.55, 2.1, 4, noise_basis="PERLIN_ORIGINAL") * 7.5
    h += noise.noise(Vector((x / 14.0, y / 14.0, 4.0))) * 1.6
    # Raised rim of hills round the edge, a hollow for the pond.
    r = math.hypot(x, y) / (SIZE * 0.5)
    h += max(0.0, r - 0.55) ** 1.6 * 26.0
    pd = (Vector((x, y)) - POND).length
    h -= 5.0 * math.exp(-(pd / 13.0) ** 2)
    cd = (Vector((x, y)) - CLEARING).length
    h = h * (1.0 - 0.7 * math.exp(-(cd / 14.0) ** 2))
    # The path is a gentle cutting.
    d = path_distance(x, y)
    h -= 0.8 * math.exp(-(d / 3.5) ** 2)
    return h


terrain_col = collection("Forest_Terrain")
n = int(SIZE / STEP) + 1
mesh = bpy.data.meshes.new("ForestGround")
bm = bmesh.new()
grid = []
for j in range(n):
    row = []
    for i in range(n):
        x = -SIZE / 2 + i * STEP
        y = -SIZE / 2 + j * STEP
        row.append(bm.verts.new((x, y, height(x, y))))
    grid.append(row)
for j in range(n - 1):
    for i in range(n - 1):
        bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
bm.normal_update()
col_layer = bm.loops.layers.color.new("Col")
moss = Vector((0.18, 0.20, 0.09))
soil = Vector((0.36, 0.28, 0.13))
dry = Vector((0.48, 0.38, 0.16))
dirt = Vector((0.50, 0.33, 0.16))
rock = Vector((0.30, 0.29, 0.31))
mud = Vector((0.16, 0.13, 0.09))
def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


vertex_colour = {}
for v in bm.verts:
    c = v.co
    up = v.normal.z
    t = noise.noise(Vector((c.x / 20.0, c.y / 20.0, 9.0))) * 0.5 + 0.5
    colour = moss.lerp(soil, t)
    colour = colour.lerp(dry, max(0.0, noise.noise(Vector((c.x / 9.0, c.y / 9.0, 2.0)))) * 0.55)
    colour = colour.lerp(rock, smoothstep(0.82, 0.6, up))
    d = path_distance(c.x, c.y)
    if abs(c.y) < SIZE * 0.47:
        colour = colour.lerp(dirt, smoothstep(2.8, 1.2, d))
    colour = colour.lerp(mud, 0.6 * smoothstep(16.0, 11.0, (Vector((c.x, c.y)) - POND).length))
    colour *= 0.92 + 0.16 * (noise.noise(Vector((c.x / 3.0, c.y / 3.0, 5.0))) * 0.5 + 0.5)
    vertex_colour[v] = (*colour, 1.0)
for f in bm.faces:
    for loop in f.loops:
        loop[col_layer] = vertex_colour[loop.vert]
bm.to_mesh(mesh)
bm.free()
for poly in mesh.polygons:
    poly.use_smooth = True
ground = bpy.data.objects.new("ForestGround", mesh)
terrain_col.objects.link(ground)
mesh.materials.append(material("Forest_Ground", (0.2, 0.3, 0.12), vertex=True, rough=0.95))

bvh = BVHTree.FromObject(ground, bpy.context.evaluated_depsgraph_get())


def surface(x, y):
    hit = bvh.ray_cast(Vector((x, y, 200.0)), Vector((0, 0, -1)))
    if hit[0] is None:
        return None, None
    return hit[0], hit[1]


# Pond water.
bpy.ops.mesh.primitive_circle_add(vertices=40, radius=13.0, fill_type="NGON", location=(POND.x, POND.y, height(POND.x, POND.y) + 2.6))
water = bpy.context.active_object
water.name = "ForestPond"
for c in water.users_collection:
    c.objects.unlink(water)
terrain_col.objects.link(water)
water.data.materials.append(material("Forest_Water", (0.05, 0.16, 0.22), (0.1, 0.6, 0.8), 0.15, rough=0.05))
water_level = water.location.z

# ---------------------------------------------------------------- models
def import_model(path, name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    mesh_obj = next(o for o in new if o.type == "MESH")
    for o in new:
        for c in o.users_collection:
            c.objects.unlink(o)
    mesh_obj.parent = None
    mesh_obj.name = name
    for o in new:
        if o is not mesh_obj:
            bpy.data.objects.remove(o, do_unlink=True)
    return mesh_obj


stone_src = import_model(MOLD + r"\brick\resource-stone-large.glb", "SRC_stone")
rockb_src = import_model(MOLD + r"\iron\rock-b.glb", "SRC_rock")


def place(src, col, x, y, scale, yaw, sink=0.05, tilt=0.0):
    point, normal = surface(x, y)
    if point is None:
        return None
    o = bpy.data.objects.new(src.name.replace("SRC_", "") + "_%d" % len(col.objects), src.data)
    o.location = (point.x, point.y, point.z - sink * scale)
    o.rotation_euler = (RNG.uniform(-tilt, tilt), RNG.uniform(-tilt, tilt), yaw)
    o.scale = (scale, scale, scale * RNG.uniform(0.9, 1.15))
    col.objects.link(o)
    return o


def forest_density(x, y):
    d = noise.fractal(Vector((x / 30.0, y / 30.0, 1.7)), 0.5, 2.0, 3) * 0.65 + 0.22
    d += min(1.0, math.hypot(x, y) / (SIZE * 0.5)) * 0.12
    if path_distance(x, y) < 8.0:
        return 0.0
    if (Vector((x, y)) - POND).length < 16.0 or (Vector((x, y)) - CLEARING).length < 13.0:
        return 0.0
    return max(0.0, min(1.0, d))


import colorsys

TRUNK = (0x69 / 255, 0x43 / 255, 0x4A / 255)
# Leaf families (sRGB): the game's cherry pink plus other neon-night hues.
FAMILIES = {
    "pink": (0xC4, 0x4B, 0x94),
    "rose": (0xD9, 0x4A, 0x6A),
    "violet": (0x8A, 0x5C, 0xD6),
    "cyan": (0x2F, 0xA8, 0xB8),
    "mint": (0x4F, 0xB0, 0x6A),
    "amber": (0xD8, 0x8A, 0x34),
}
FAMILY_ORDER = ["pink", "cyan", "violet", "mint", "amber", "rose"]
FAMILY_WEIGHTS = [0.34, 0.14, 0.15, 0.14, 0.12, 0.11]
leaf_mat = material("Forest_VoxelTree", (1, 1, 1), vertex=True, rough=0.8)


def jitter(rgb, rng):
    h, s, v = colorsys.rgb_to_hsv(*rgb)
    h = (h + rng.uniform(-0.018, 0.018)) % 1.0
    s = min(1.0, max(0.0, s + rng.uniform(-0.07, 0.07)))
    v = min(1.0, max(0.0, v + rng.uniform(-0.07, 0.07)))
    return colorsys.hsv_to_rgb(h, s, v)


def lightened(rgb, amount):
    return tuple(c + (1.0 - c) * amount for c in rgb)


def lowpoly_tree(name, family, density, kind, rng):
    """Faceted low-poly tree. `kind` is the silhouette: round, broad, tall,
    split, wind or tiered. `density` 0..2 only fills the crown in or out."""
    base = jitter(tuple(c / 255 for c in FAMILIES[family]), rng)
    bark = jitter(TRUNK, rng)
    bark_dark = tuple(c * 0.78 for c in bark)
    bm2 = bmesh.new()
    layer = bm2.loops.layers.color.new("Col")

    def paint(verts, colour, lit=False):
        faces = {f for v in verts for f in v.link_faces}
        bm2.normal_update()
        for f in faces:
            f.smooth = False
            shade = 1.0
            if lit:
                if f.normal.z < -0.25:
                    shade = 0.68
                elif f.normal.z > 0.55:
                    shade = 1.12
            for loop in f.loops:
                loop[layer] = tuple(min(1.0, c * shade) for c in colour) + (1.0,)

    def add_tube(p0, p1, r0, r1, colour, sides=8):
        p0, p1 = Vector(p0), Vector(p1)
        direction = p1 - p0
        length = direction.length
        if length < 0.02:
            return
        direction /= length
        made = bmesh.ops.create_cone(
            bm2, cap_ends=True, cap_tris=True, segments=sides,
            radius1=r0, radius2=r1, depth=length)
        quat = Vector((0.0, 0.0, 1.0)).rotation_difference(direction)
        mid = (p0 + p1) * 0.5
        for v in made["verts"]:
            v.co = quat @ v.co + mid
        paint(made["verts"], colour)

    def add_blob(centre, scale, colour, subdiv=1):
        made = bmesh.ops.create_icosphere(bm2, subdivisions=subdiv, radius=1.0)
        c = Vector(centre)
        for v in made["verts"]:
            v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2])) + c
        paint(made["verts"], colour, lit=True)

    def leaf_at(z, z0, z1):
        t = min(1.0, max(0.0, (z - z0) / max(0.2, z1 - z0)))
        dark = tuple(c * 0.70 for c in base)
        light = lightened(base, 0.42)
        return tuple(min(1.0, max(0.0, dark[i] * (1.0 - t) + light[i] * t + rng.uniform(-0.04, 0.04))) for i in range(3))

    def blob_scale(radius, flat=1.0):
        return (radius * rng.uniform(0.90, 1.25), radius * rng.uniform(0.85, 1.20), radius * rng.uniform(0.62, 0.92) * flat)

    girth = rng.uniform(0.82, 1.18)
    full = (0.96, 1.08, 1.18)[density]

    def roots(at, n=3, length=0.32, rad=0.07):
        phase = rng.uniform(0, math.tau)
        for i in range(n):
            ang = phase + i * math.tau / n + rng.uniform(-0.3, 0.3)
            d = Vector((math.cos(ang), math.sin(ang), 0.0))
            add_tube(at + d * 0.05 + Vector((0.0, 0.0, 0.05)),
                     at + d * rng.uniform(length * 0.75, length * 1.15) + Vector((0.0, 0.0, -0.01)),
                     rad * girth, rad * 0.25, bark_dark, sides=5)

    def curved(origin, end, ctrl, r0, r1, sides=6):
        pts = []
        for s in range(4):
            t = s / 3.0
            u = 1.0 - t
            pts.append(origin * (u * u) + ctrl * (2.0 * u * t) + end * (t * t))
        for s in range(3):
            t0, t1 = s / 3.0, (s + 1) / 3.0
            add_tube(pts[s], pts[s + 1], r0 + (r1 - r0) * t0, r0 + (r1 - r0) * t1, bark, sides=sides)
        return end

    def cluster(centre, radius, count, flat, z0, z1):
        centre = Vector(centre)
        for _ in range(count):
            ang = rng.uniform(0, math.tau)
            reach = rng.uniform(0.0, radius * 0.6)
            pos = centre + Vector((math.cos(ang) * reach, math.sin(ang) * reach, rng.uniform(-0.2, 0.28) * radius * flat))
            add_blob(pos, blob_scale(rng.uniform(radius * 0.55, radius) * full, flat), leaf_at(pos.z, z0, z1))
        for _ in range(max(2, count)):
            ang = rng.uniform(0, math.tau)
            pos = centre + Vector((math.cos(ang) * radius * rng.uniform(0.65, 1.05),
                                   math.sin(ang) * radius * rng.uniform(0.65, 1.05),
                                   rng.uniform(-0.05, 0.35) * radius))
            add_blob(pos, blob_scale(radius * rng.uniform(0.12, 0.2), flat), leaf_at(pos.z, z0, z1), subdiv=0)

    def direction(ang):
        d = Vector((math.cos(ang), math.sin(ang), 0.0))
        return d, Vector((-d.y, d.x, 0.0))

    base_pt = Vector((0.0, 0.0, 0.02))
    if kind == "broad":
        mid = Vector((rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), 0.30))
        top = mid + Vector((rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), 0.26))
        add_tube(base_pt, mid, 0.18 * girth, 0.12 * girth, bark_dark)
        add_tube(mid, top, 0.12 * girth, 0.07 * girth, bark)
        roots(base_pt, 4, 0.42, 0.08)
        n = (3, 4, 5)[density]
        phase = rng.uniform(0, math.tau)
        tips = []
        for i in range(n):
            d, side = direction(phase + i * math.tau / n + rng.uniform(-0.25, 0.25))
            length = rng.uniform(0.55, 0.9)
            lift = rng.uniform(0.04, 0.18)
            origin = Vector((0.0, 0.0, rng.uniform(0.28, 0.5))) + d * 0.06
            end = origin + d * length + Vector((0.0, 0.0, lift))
            ctrl = origin + d * length * 0.5 + Vector((0.0, 0.0, lift * 0.4)) + side * rng.uniform(-0.12, 0.12)
            tips.append(curved(origin, end, ctrl, 0.055 * girth, 0.016 * girth))
        for tip in tips:
            cluster(tip + Vector((0.0, 0.0, 0.06)), rng.uniform(0.30, 0.44), 2 if density else 1, 0.55, 0.4, 1.05)
        cluster(Vector((0.0, 0.0, 0.78)), 0.42, (1, 2, 2)[density], 0.5, 0.45, 1.05)
    elif kind == "tall":
        mid = Vector((rng.uniform(-0.02, 0.02), rng.uniform(-0.02, 0.02), 0.72))
        top = mid + Vector((rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), 0.7))
        add_tube(base_pt, mid, 0.11 * girth, 0.07 * girth, bark_dark)
        add_tube(mid, top, 0.07 * girth, 0.04 * girth, bark)
        roots(base_pt, 3, 0.26, 0.055)
        phase = rng.uniform(0, math.tau)
        for i in range((2, 3, 3)[density]):
            d, side = direction(phase + i * math.tau / 3 + rng.uniform(-0.3, 0.3))
            length = rng.uniform(0.18, 0.34)
            lift = rng.uniform(0.28, 0.48)
            origin = top - Vector((0.0, 0.0, 0.08))
            end = origin + d * length + Vector((0.0, 0.0, lift))
            ctrl = origin + d * length * 0.4 + Vector((0.0, 0.0, lift * 0.55)) + side * rng.uniform(-0.06, 0.06)
            tip = curved(origin, end, ctrl, 0.035 * girth, 0.012 * girth, sides=5)
            cluster(tip, rng.uniform(0.24, 0.34), 2, 1.15, 1.3, 2.15)
        cluster(top + Vector((0.0, 0.0, 0.28)), 0.38 * full, (3, 4, 4)[density], 1.2, 1.35, 2.2)
    elif kind == "split":
        mid = Vector((0.0, 0.0, 0.32))
        top = Vector((rng.uniform(-0.02, 0.02), rng.uniform(-0.02, 0.02), 0.58))
        add_tube(base_pt, mid, 0.16 * girth, 0.11 * girth, bark_dark)
        add_tube(mid, top, 0.11 * girth, 0.07 * girth, bark)
        roots(base_pt, 3, 0.34, 0.07)
        phase = rng.uniform(0, math.tau)
        spread = rng.uniform(0.55, 1.05)
        for sign in (-1.0, 1.0):
            d, side = direction(phase + sign * spread)
            length = rng.uniform(0.42, 0.72)
            lift = rng.uniform(0.4, 0.7)
            origin = top - Vector((0.0, 0.0, 0.02))
            end = origin + d * length + Vector((0.0, 0.0, lift))
            ctrl = origin + d * length * 0.45 + Vector((0.0, 0.0, lift * 0.2)) + side * rng.uniform(-0.08, 0.08)
            tip = curved(origin, end, ctrl, 0.06 * girth, 0.02 * girth)
            if density == 2 and rng.random() < 0.5:
                fork = tip + side * rng.choice((-1.0, 1.0)) * rng.uniform(0.2, 0.35) + Vector((0.0, 0.0, 0.12))
                curved(tip, fork, (tip + fork) * 0.5 + Vector((0.0, 0.0, 0.08)), 0.028 * girth, 0.012 * girth, sides=5)
                cluster(fork, 0.28, 1, 0.9, 0.7, 1.6)
            cluster(tip + Vector((0.0, 0.0, 0.1)), rng.uniform(0.34, 0.50) * full, (2, 3, 3)[density], rng.uniform(0.75, 1.05), 0.7, 1.7)
    elif kind == "wind":
        ang = rng.uniform(0, math.tau)
        w = Vector((math.cos(ang), math.sin(ang), 0.0))
        mid = Vector((0.0, 0.0, 0.5)) + w * rng.uniform(0.18, 0.32)
        top = Vector((0.0, 0.0, 0.95)) + w * rng.uniform(0.45, 0.7)
        add_tube(base_pt, mid, 0.14 * girth, 0.09 * girth, bark_dark)
        add_tube(mid, top, 0.09 * girth, 0.045 * girth, bark)
        roots(base_pt, 3, 0.3, 0.065)
        side = Vector((-w.y, w.x, 0.0))
        for i in range((2, 3, 4)[density]):
            yaw = rng.uniform(-0.7, 0.7)
            d = (w * math.cos(yaw) + side * math.sin(yaw)).normalized()
            length = rng.uniform(0.35, 0.75)
            lift = rng.uniform(-0.02, 0.16)
            z = rng.uniform(0.55, 0.9)
            t = (z - mid.z) / max(0.01, top.z - mid.z)
            origin = mid.lerp(top, min(1.0, max(0.0, t)))
            end = origin + d * length + Vector((0.0, 0.0, lift))
            ctrl = origin + d * length * 0.55 + Vector((0.0, 0.0, 0.05))
            tip = curved(origin, end, ctrl, 0.04 * girth, 0.014 * girth)
            cluster(tip + Vector((0.0, 0.0, 0.05)), rng.uniform(0.24, 0.38), 2, 0.7, 0.6, 1.4)
        cluster(top + w * 0.2 + Vector((0.0, 0.0, 0.08)), 0.44 * full, (2, 3, 4)[density], 0.65, 0.7, 1.45)
    elif kind == "tiered":
        mid = Vector((0.0, 0.0, 0.7))
        top = Vector((rng.uniform(-0.02, 0.02), rng.uniform(-0.02, 0.02), 1.45))
        add_tube(base_pt, mid, 0.12 * girth, 0.08 * girth, bark_dark)
        add_tube(mid, top, 0.08 * girth, 0.04 * girth, bark)
        roots(base_pt, 3, 0.28, 0.06)
        phase = rng.uniform(0, math.tau)
        for level, height, reach, radius in ((0, 0.55, 0.46, 0.32), (1, 0.98, 0.36, 0.26), (2, 1.42, 0.24, 0.22)):
            n = 3 if density else 2
            if density == 2 and level == 0:
                n = 4
            for i in range(n):
                d, side = direction(phase + level * 0.6 + i * math.tau / n)
                origin = Vector((0.0, 0.0, height))
                end = origin + d * reach * rng.uniform(0.85, 1.15) + Vector((0.0, 0.0, 0.06))
                ctrl = origin + d * reach * 0.5 + Vector((0.0, 0.0, 0.08)) + side * rng.uniform(-0.04, 0.04)
                tip = curved(origin, end, ctrl, 0.035 * girth, 0.014 * girth, sides=5)
                cluster(tip + Vector((0.0, 0.0, 0.04)), radius * full, 1, 0.8, height - 0.1, height + 0.35)
            if level == 2:
                cluster(top + Vector((0.0, 0.0, 0.12)), 0.26 * full, 2, 1.1, 1.3, 1.8)
    else:
        lean = Vector((rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), 0.0))
        mid = Vector((0.0, 0.0, 0.46)) + lean
        top = Vector((0.0, 0.0, 0.9)) + lean * 1.8
        add_tube(base_pt, mid, 0.15 * girth, 0.09 * girth, bark_dark)
        add_tube(mid, top, 0.09 * girth, 0.05 * girth, bark)
        roots(base_pt, rng.choice((3, 3, 4)), 0.34, 0.07)
        n = (2, 3, 4)[density]
        phase = rng.uniform(0, math.tau)
        for i in range(n):
            d, side = direction(phase + i * math.tau / n + rng.uniform(-0.4, 0.4))
            length = rng.uniform(0.36, 0.68)
            lift = rng.uniform(0.16, 0.46)
            origin = top - Vector((0.0, 0.0, rng.uniform(0.02, 0.16))) + d * 0.04
            end = origin + d * length + Vector((0.0, 0.0, lift))
            ctrl = origin + d * length * 0.45 + Vector((0.0, 0.0, lift * 0.25)) + side * rng.uniform(-0.16, 0.16)
            tip = curved(origin, end, ctrl, 0.048 * girth, 0.014 * girth)
            cluster(tip + Vector((0.0, 0.0, 0.06)), rng.uniform(0.24, 0.38), 2, rng.uniform(0.75, 1.05), 0.85, 1.6)
        cluster(top + Vector((0.0, 0.0, 0.26)), 0.46 * full, (3, 3, 4)[density], rng.uniform(0.8, 1.05), 0.9, 1.65)
    data = bpy.data.meshes.new(name)
    bm2.to_mesh(data)
    bm2.free()
    data.materials.append(leaf_mat)
    return data


def tinted(src, name, tint):
    """A copy of the tree mesh whose colormap is multiplied by `tint`."""
    data = src.data.copy()
    data.name = name
    mat = src.data.materials[0].copy()
    mat.name = name
    nt = mat.node_tree
    bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
    link = next((l for l in nt.links if l.to_socket == bsdf.inputs["Base Color"]), None)
    if link is not None:
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        mix.inputs[7].default_value = (*tint, 1.0)
        nt.links.new(link.from_socket, mix.inputs[6])
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    data.materials[0] = mat
    o = bpy.data.objects.new(name, data)
    return o


trees_col = collection("Forest_Trees")
spots = []
for _ in range(9000):
    x = RNG.uniform(-SIZE * 0.48, SIZE * 0.48)
    y = RNG.uniform(-SIZE * 0.48, SIZE * 0.48)
    dens = forest_density(x, y)
    if RNG.random() > dens ** 1.6:
        continue
    # Mostly mature trees, some tall ones, a few saplings. Size band is wide
    # on purpose so neighbours are not the same height.
    roll = RNG.random()
    scale = RNG.uniform(1.5, 2.6) if roll < 0.18 else (RNG.uniform(3.8, 5.2) if roll > 0.86 else RNG.uniform(2.3, 4.0))
    kind = RNG.choices(("round", "broad", "tall", "split", "wind", "tiered"), (0.22, 0.20, 0.16, 0.16, 0.13, 0.13))[0]
    foot = {"round": 1.05, "broad": 1.4, "tall": 0.85, "split": 1.3, "wind": 1.28, "tiered": 0.95}[kind]
    r = 1.02 * scale * foot
    if any((x - sx) ** 2 + (y - sy) ** 2 < (r + sr) ** 2 for sx, sy, sr in spots):
        continue
    spots.append((x, y, r))
    # Colour families grow in patches; a few strays mix in.
    wx = x + 14.0 * noise.noise(Vector((x / 20.0, y / 20.0, 3.0)))
    wy = y + 14.0 * noise.noise(Vector((x / 20.0, y / 20.0, 8.0)))
    patch = random.Random(hash((math.floor(wx / 30.0), math.floor(wy / 30.0), 5)) & 0xFFFFFFFF)
    family = patch.choices(FAMILY_ORDER, weights=FAMILY_WEIGHTS)[0]
    if RNG.random() < 0.12:
        family = RNG.choices(FAMILY_ORDER, weights=FAMILY_WEIGHTS)[0]
    density = RNG.choices((0, 1, 2), weights=(0.3, 0.45, 0.25))[0]
    data = lowpoly_tree("LowpolyTree_%d" % len(spots), family, density, kind, RNG)
    point, _ = surface(x, y)
    if point is None:
        continue
    o = bpy.data.objects.new(data.name, data)
    o.location = (point.x, point.y, point.z - 0.05 * scale)
    o.rotation_euler = (RNG.uniform(-0.04, 0.04), RNG.uniform(-0.04, 0.04), RNG.uniform(0, math.tau))
    sx = sy = scale
    sz = scale * RNG.uniform(0.94, 1.08)
    if kind == "broad":
        sx *= RNG.uniform(1.08, 1.22)
        sy *= RNG.uniform(1.08, 1.22)
        sz *= RNG.uniform(0.78, 0.92)
    elif kind in ("tall", "tiered"):
        sx *= RNG.uniform(0.82, 0.95)
        sy = sx
        sz *= RNG.uniform(1.12, 1.3)
    o.scale = (sx, sy, sz)
    trees_col.objects.link(o)

grass_col = collection("Forest_Grass")
grass_mat = material("Forest_GrassBlades", (0.30, 0.46, 0.12), vertex=True, rough=0.75)
if hasattr(grass_mat, "use_backface_culling"):
    grass_mat.use_backface_culling = False
# Soil shows between these. Greens stay in the leaf range of the scene,
# away from the cyan crystal tufts the game model used.
GRASS_GREENS = (
    ((0.16, 0.28, 0.08), (0.48, 0.66, 0.16)),
    ((0.18, 0.34, 0.09), (0.62, 0.78, 0.20)),
    ((0.26, 0.32, 0.09), (0.70, 0.64, 0.18)),
)


def grass_blade(bm, layer, base, yaw, height, width, bend, root, tip):
    side = Vector((-math.sin(yaw), math.cos(yaw), 0.0))
    forward = Vector((math.cos(yaw), math.sin(yaw), 0.0))
    mid = base + forward * (bend * 0.55) + Vector((0.0, 0.0, height * 0.52))
    top = base + forward * bend + Vector((0.0, 0.0, height))
    pts = (
        base - side * width, base + side * width,
        mid + side * width * 0.45, mid - side * width * 0.45,
        top + side * width * 0.08, top - side * width * 0.08,
    )
    span = (pts[1] - pts[0]).cross(pts[3] - pts[0])
    if span.length < 1e-8:
        span = Vector((0.0, 0.0, 1.0))
    shift = span.normalized() * 0.004
    front = [bm.verts.new(p) for p in pts]
    back = [bm.verts.new(p - shift) for p in pts]
    mid_c = tuple((root[i] + tip[i]) * 0.5 for i in range(3))
    shades = (root, root, mid_c, mid_c, tip, tip)
    faces = (
        bm.faces.new((front[0], front[1], front[2], front[3])),
        bm.faces.new((front[3], front[2], front[4], front[5])),
        bm.faces.new((back[3], back[2], back[1], back[0])),
        bm.faces.new((back[5], back[4], back[2], back[3])),
    )
    verts = front + back
    shades = shades + shades
    for face in faces:
        face.smooth = False
        for loop in face.loops:
            colour = shades[verts.index(loop.vert)]
            loop[layer] = (*colour, 1.0)


def grass_clump(bm, layer, point, kind):
    root, tip = GRASS_GREENS[RNG.randrange(len(GRASS_GREENS))]
    root = tuple(min(1.0, max(0.0, c + RNG.uniform(-0.03, 0.03))) for c in root)
    tip = tuple(min(1.0, max(0.0, c + RNG.uniform(-0.04, 0.04))) for c in tip)
    if kind == 0:
        count, height, width, bend = 7, RNG.uniform(0.28, 0.5), 0.09, RNG.uniform(0.04, 0.14)
    elif kind == 1:
        count, height, width, bend = 5, RNG.uniform(0.5, 0.8), 0.08, RNG.uniform(0.08, 0.2)
    else:
        count, height, width, bend = 4, RNG.uniform(0.85, 1.2), 0.07, RNG.uniform(0.12, 0.28)
    for _ in range(count):
        ang = RNG.uniform(0, math.tau)
        spread = RNG.uniform(0.0, 0.1)
        origin = point + Vector((math.cos(ang) * spread, math.sin(ang) * spread, -0.03))
        grass_blade(bm, layer, origin, RNG.uniform(0, math.tau), height * RNG.uniform(0.72, 1.15),
                    width * RNG.uniform(0.75, 1.25), bend, root, tip)


# One mesh per patch, so the meadow is grass geometry rather than a green ground colour.
TILE = 20.0
STEP_G = 0.42
half = SIZE * 0.5
tiles = int(SIZE / TILE)
for ix in range(tiles):
    for iy in range(tiles):
        bm = bmesh.new()
        layer = bm.loops.layers.color.new("Col")
        x = -half + ix * TILE
        while x < -half + (ix + 1) * TILE:
            y = -half + iy * TILE
            while y < -half + (iy + 1) * TILE:
                jx = x + RNG.uniform(-0.24, 0.24)
                jy = y + RNG.uniform(-0.24, 0.24)
                y += STEP_G
                if path_distance(jx, jy) < 2.1 or (Vector((jx, jy)) - POND).length < 12.0:
                    continue
                point, normal = surface(jx, jy)
                if point is None or normal.z < 0.78:
                    continue
                roll = RNG.random()
                grass_clump(bm, layer, point, 0 if roll < 0.78 else (1 if roll < 0.94 else 2))
            x += STEP_G
        if not bm.verts:
            bm.free()
            continue
        data = bpy.data.meshes.new("ForestGrass_%d_%d" % (ix, iy))
        bm.to_mesh(data)
        bm.free()
        for poly in data.polygons:
            poly.use_smooth = False
        data.materials.append(grass_mat)
        grass_col.objects.link(bpy.data.objects.new(data.name, data))

rocks_col = collection("Forest_Rocks")
for _ in range(90):
    x = RNG.uniform(-SIZE * 0.46, SIZE * 0.46)
    y = RNG.uniform(-SIZE * 0.46, SIZE * 0.46)
    if path_distance(x, y) < 3.0:
        continue
    src = stone_src if RNG.random() < 0.5 else rockb_src
    place(src, rocks_col, x, y, RNG.uniform(1.5, 4.0), RNG.uniform(0, math.tau), sink=0.15, tilt=0.15)
# A ring of stones and a campfire glow in the clearing.
fire_point, _ = surface(CLEARING.x, CLEARING.y)
for k in range(9):
    a = k / 9 * math.tau
    place(stone_src, rocks_col, CLEARING.x + 2.2 * math.cos(a), CLEARING.y + 2.2 * math.sin(a), 1.1, a, sink=0.1)

# ---------------------------------------------------------------- lights, sky, camera
lights_col = collection("Forest_Lights")
world = bpy.data.worlds.get("ForestNight") or bpy.data.worlds.new("ForestNight")
world.use_nodes = True
bg = next(nd for nd in world.node_tree.nodes if nd.type == "BACKGROUND")
bg.inputs["Color"].default_value = (0.012, 0.022, 0.07, 1.0)
bg.inputs["Strength"].default_value = 1.0
scene.world = world

moon = bpy.data.lights.new("ForestMoon", "SUN")
moon.energy = 3.2
moon.color = (0.78, 0.86, 1.0)
moon.angle = math.radians(2.0)
moon_obj = bpy.data.objects.new("ForestMoon", moon)
moon_obj.rotation_euler = (math.radians(52), 0.0, math.radians(-35))
lights_col.objects.link(moon_obj)

fire = bpy.data.lights.new("Campfire", "POINT")
fire.energy = 900.0
fire.color = (1.0, 0.55, 0.22)
fire.shadow_soft_size = 0.4
fire_obj = bpy.data.objects.new("Campfire", fire)
fire_obj.location = fire_point + Vector((0, 0, 0.8))
lights_col.objects.link(fire_obj)
bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.45, location=fire_point + Vector((0, 0, 0.35)))
ember = bpy.context.active_object
ember.name = "CampfireEmber"
for c in ember.users_collection:
    c.objects.unlink(ember)
lights_col.objects.link(ember)
ember.data.materials.append(material("Forest_Ember", (1.0, 0.45, 0.15), (1.0, 0.45, 0.15), 12.0))

# Neon fireflies (cyan / pink), as in the game's night palette.
fly_mats = [material("Forest_FireflyCyan", (0.3, 0.95, 1.0), (0.3, 0.95, 1.0), 25.0),
            material("Forest_FireflyPink", (1.0, 0.35, 0.8), (1.0, 0.35, 0.8), 25.0)]
bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.09)
fly_src = bpy.context.active_object
for c in fly_src.users_collection:
    c.objects.unlink(fly_src)
for k in range(140):
    x = RNG.uniform(-SIZE * 0.42, SIZE * 0.42)
    y = RNG.uniform(-SIZE * 0.42, SIZE * 0.42)
    point, _ = surface(x, y)
    if point is None:
        continue
    fly = bpy.data.objects.new("Firefly_%d" % k, fly_src.data.copy())
    fly.data.materials.append(fly_mats[k % 2])
    fly.location = point + Vector((0, 0, RNG.uniform(0.6, 3.5)))
    lights_col.objects.link(fly)
bpy.data.objects.remove(fly_src, do_unlink=True)

# Path lanterns.
lantern_mat = material("Forest_Lantern", (0.3, 0.95, 1.0), (0.3, 0.95, 1.0), 8.0)
post_mat = material("Forest_Post", (0.12, 0.1, 0.09))
for y in range(-70, 71, 16):
    x = path_centre(y) + 2.6 * (1 if (y // 16) % 2 else -1)
    point, _ = surface(x, y)
    if point is None:
        continue
    bpy.ops.mesh.primitive_cube_add(size=1, location=point + Vector((0, 0, 0.8)))
    post = bpy.context.active_object
    post.scale = (0.14, 0.14, 1.6)
    post.name = "LanternPost"
    post.data.materials.append(post_mat)
    bpy.ops.mesh.primitive_cube_add(size=0.35, location=point + Vector((0, 0, 1.75)))
    head = bpy.context.active_object
    head.name = "Lantern"
    head.data.materials.append(lantern_mat)
    for o in (post, head):
        for c in o.users_collection:
            c.objects.unlink(o)
        lights_col.objects.link(o)
    lamp = bpy.data.lights.new("LanternLight", "POINT")
    lamp.energy = 60.0
    lamp.color = (0.4, 0.9, 1.0)
    lamp_obj = bpy.data.objects.new("LanternLight", lamp)
    lamp_obj.location = point + Vector((0, 0, 1.8))
    lights_col.objects.link(lamp_obj)

cam = bpy.data.cameras.new("ForestCamera")
cam.lens = 24
cam_obj = bpy.data.objects.new("ForestCamera", cam)
start_y = -40.0
p0, _ = surface(path_centre(start_y), start_y)
cam_obj.location = p0 + Vector((0, 0, 3.0))
target, _ = surface(path_centre(-8.0), -8.0)
direction = (target + Vector((0, 0, 2.0))) - cam_obj.location
cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
lights_col.objects.link(cam_obj)
scene.camera = cam_obj

try:
    scene.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 1280
scene.render.resolution_y = 720
scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in bpy.types.ColorManagedViewSettings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
scene.view_settings.exposure = 0.6
try:
    scene.eevee.use_bloom = True
except AttributeError:
    pass

print("terrain verts", len(mesh.vertices), "trees", len(trees_col.objects), "grass", len(grass_col.objects),
      "rocks", len(rocks_col.objects), "water z", round(water_level, 2))
