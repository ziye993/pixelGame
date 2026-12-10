import bpy
import math
from mathutils import Vector

OUT = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\forest-scene"
scene = bpy.data.scenes["ForestScene"]
bpy.context.window.scene = scene
main = scene.camera
aerial = bpy.data.objects.get("ForestAerial")
if aerial is None:
    aerial = bpy.data.objects.new("ForestAerial", bpy.data.cameras.new("ForestAerial"))
    aerial.data.lens = 28
    bpy.data.collections["Forest_Lights"].objects.link(aerial)
aerial.location = (-95.0, -105.0, 75.0)
aerial.rotation_euler = (Vector((5.0, 0.0, -6.0)) - aerial.location).to_track_quat("-Z", "Y").to_euler()
aerial.data.clip_end = 1000
for cam, name in ((main, "forest_path_lowpoly.png"), (aerial, "forest_aerial_lowpoly.png")):
    scene.camera = cam
    scene.render.filepath = OUT + "\\" + name
    bpy.ops.render.render(write_still=True)
scene.camera = main
print("rendered", scene.render.engine)
