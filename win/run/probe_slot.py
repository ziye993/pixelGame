import bpy

for name in list(bpy.data.objects.keys()):
    if name.startswith("Slot"):
        bpy.data.objects.remove(bpy.data.objects[name], do_unlink=True)
for name in list(bpy.data.actions.keys()):
    if name.startswith("Slot"):
        bpy.data.actions.remove(bpy.data.actions[name])

a = bpy.data.objects.new("SlotA", None)
b = bpy.data.objects.new("SlotB", None)
bpy.context.scene.collection.objects.link(a)
bpy.context.scene.collection.objects.link(b)
action = bpy.data.actions.new("SlotShared")
for obj in (a, b):
    obj.animation_data_create()
    obj.animation_data.action = action
print("slots after assign", [(s.identifier, s.target_id_type) for s in action.slots])
fc = action.fcurve_ensure_for_datablock(a, "location", index=0)
print("fc", fc.data_path, fc.array_index)
fc.keyframe_points.insert(1.0, 0.0)
fc.keyframe_points.insert(24.0, 2.0)
fc2 = action.fcurve_ensure_for_datablock(b, "rotation_euler", index=0)
fc2.keyframe_points.insert(1.0, 0.0)
fc2.keyframe_points.insert(24.0, 1.0)
print("slots", [(s.identifier, s.target_id_type) for s in action.slots])
for obj in (a, b):
    print(obj.name, "slot", None if obj.animation_data.action_slot is None else obj.animation_data.action_slot.identifier)
# Can two objects keep the same action and each a slot, and both evaluate?
scene = bpy.context.scene
scene.frame_set(24)
print("eval A", tuple(round(v, 3) for v in a.location), "B", tuple(round(v, 3) for v in b.rotation_euler))
scene.frame_set(1)
print("frame1 A", tuple(round(v, 3) for v in a.location))
print("use_cyclic", action.use_cyclic)
print("frame range", action.frame_range[:])
