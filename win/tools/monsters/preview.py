"""Preview sheet of a built monster.
blender -b <monster.blend> -P preview.py -- <out.png> <spec>
spec: semicolon-separated cells "clip@seconds@view" (view: front, side, three, back, top),
e.g. "idle@0@three;idle@0@front;run@0.18@side". One row per 4 cells."""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
out = argv[0]
cells = [c.split("@") for c in argv[1].split(";")]

scene = bpy.context.scene
for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
    try:
        scene.render.engine = engine
        break
    except TypeError:
        continue
scene.render.resolution_x = 520
scene.render.resolution_y = 440
scene.render.film_transparent = False
world = bpy.data.worlds.new("w") if scene.world is None else scene.world
scene.world = world
world.use_nodes = True
bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs[0].default_value = (0.05, 0.065, 0.12, 1)
bg.inputs[1].default_value = 0.9
try:
    scene.view_settings.view_transform = "Standard"
except TypeError:
    pass
try:
    scene.eevee.use_bloom = True
except AttributeError:
    pass

arm = next(o for o in scene.objects if o.type == "ARMATURE")
mesh = next(o for o in scene.objects if o.type == "MESH")
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.2
sun.rotation_euler = (math.radians(50), 0, math.radians(35))
scene.collection.objects.link(sun)
fill = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "SUN"))
fill.data.energy = 0.9
fill.rotation_euler = (math.radians(60), 0, math.radians(200))
scene.collection.objects.link(fill)
ground = bpy.data.meshes.new("g")
ground.from_pydata([(-6, -6, 0), (6, -6, 0), (6, 6, 0), (-6, 6, 0)], [], [(0, 1, 2, 3)])
gobj = bpy.data.objects.new("ground", ground)
gmat = bpy.data.materials.new("gm")
gmat.use_nodes = True
next(n for n in gmat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.11, 0.12, 0.16, 1)
ground.materials.append(gmat)
scene.collection.objects.link(gobj)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
scene.collection.objects.link(cam)
scene.camera = cam

dims = mesh.dimensions
extent = max(dims.x, dims.y, dims.z)
center = Vector((0, 0, dims.z * 0.45))
VIEWS = {  # blender directions from target to eye (monster faces -Y)
    "front": Vector((0, -1, 0.12)), "back": Vector((0, 1, 0.12)), "side": Vector((1, 0, 0.08)),
    "three": Vector((0.8, -1, 0.45)), "top": Vector((0.01, -0.3, 1)), "left": Vector((-1, 0, 0.08)),
}
tiles = []
tracks = {t.name: t for t in arm.animation_data.nla_tracks}
for clip, seconds, view in cells:
    for name, track in tracks.items():
        track.mute = name != clip
    action = tracks[clip].strips[0].action
    arm.animation_data.action = action
    scene.frame_set(int(round(float(seconds) * 30)))
    direction = VIEWS[view].normalized()
    cam.location = center + direction * 12
    cam.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = extent * 1.35
    path = os.path.join(os.path.dirname(out), "_tile.png")
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(path)
    px = np.array(img.pixels[:], dtype=np.float32).reshape(img.size[1], img.size[0], 4)
    tiles.append(np.flipud(px))
    bpy.data.images.remove(img)

cols = min(4, len(tiles))
rows = (len(tiles) + cols - 1) // cols
h, w = tiles[0].shape[:2]
sheet = np.zeros((rows * h, cols * w, 4), dtype=np.float32)
for i, tile in enumerate(tiles):
    r, c = divmod(i, cols)
    sheet[r * h:(r + 1) * h, c * w:(c + 1) * w] = tile
result = bpy.data.images.new("sheet", cols * w, rows * h, alpha=True)
result.pixels.foreach_set(np.flipud(sheet).ravel())
result.filepath_raw = out
result.file_format = "PNG"
result.save()
os.remove(path)
print("PREVIEW_OK", out)
