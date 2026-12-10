import bpy
print("version", bpy.app.version_string)
print("scene objects", [o.name for o in bpy.context.scene.objects])
action = bpy.data.actions.new("ProbeAction")
print("action type", type(action))
print("has slots", hasattr(action, "slots"))
print("has layers", hasattr(action, "layers"))
if hasattr(action, "slots"):
    print("slots", list(action.slots))
    print("is_action_layered", getattr(action, "is_action_layered", None))
print([a for a in dir(action) if "slot" in a.lower() or "layer" in a.lower() or "fcurve" in a.lower() or "cyclic" in a.lower()])
bpy.data.actions.remove(action)
