import bpy
arm = bpy.data.objects["AmethystDragon"]
body = bpy.data.objects["AmethystDragonBody"]
for obj in bpy.context.view_layer.objects:
    obj.select_set(False)
arm.select_set(True)
body.select_set(True)
bpy.context.view_layer.objects.active = arm
for window in bpy.context.window_manager.windows:
    for area in window.screen.areas:
        if area.type != "VIEW_3D":
            continue
        region = next(item for item in area.regions if item.type == "WINDOW")
        with bpy.context.temp_override(window=window, area=area, region=region):
            bpy.ops.view3d.view_selected(use_all_regions=False)
print("framed")
