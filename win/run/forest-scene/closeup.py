import bpy
from mathutils import Vector

OUT = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\forest-scene"
scene = bpy.data.scenes["ForestScene"]
def scene_col(prefix):
    return next(c for c in scene.collection.children if c.name.startswith(prefix))


trees = [o for o in scene_col("Forest_Trees").objects]
faces = [len(o.data.polygons) for o in trees]
print("trees", len(trees), "faces avg", round(sum(faces) / len(faces), 1), "min", min(faces), "max", max(faces))
# Frame a group of trees near the clearing.
target = min(trees, key=lambda o: (o.location.xy - Vector((-18.0, 30.0))).length)
cam = bpy.data.objects.get("ForestClose")
if cam is None:
    cam = bpy.data.objects.new("ForestClose", bpy.data.cameras.new("ForestClose"))
    scene_col("Forest_Lights").objects.link(cam)
cam.data.lens = 35
focus = target.location + Vector((0, 0, 4.0))
cam.location = focus + Vector((9.0, -14.0, 1.5))
cam.rotation_euler = (focus - cam.location).to_track_quat("-Z", "Y").to_euler()
main = scene.camera
scene.camera = cam
scene.render.filepath = OUT + "\\forest_closeup.png"
bpy.ops.render.render(write_still=True)
scene.camera = main
print("closeup of", target.name)
