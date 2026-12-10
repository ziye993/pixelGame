import bpy
path = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\forest-scene\forest_scene.blend"
bpy.ops.wm.save_as_mainfile(filepath=path, copy=True)
print("saved copy", path, "current file still", bpy.data.filepath, "dirty", bpy.data.is_dirty)
