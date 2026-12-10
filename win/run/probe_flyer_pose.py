import bpy
arm = bpy.data.objects["AmethystDragon"]
scene = bpy.context.scene
scene.frame_end = 30
print("cyclic", {name: bpy.data.actions[name].use_cyclic for name in ("idle", "run", "attack", "hurt", "death")})
scene.frame_set(1)
a = arm.pose.bones["LWing"].rotation_euler.y
scene.frame_set(27)
b = arm.pose.bones["LWing"].rotation_euler.y
print("wing y frame1", round(a, 3), "frame27", round(b, 3))
scene.frame_set(13)
