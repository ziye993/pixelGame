# Rest pose, bone heads and animation channel types of a rigged GLB.
import bpy, sys, json
a = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=a[0])
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
mw = arm.matrix_world
B = {b.name.replace("mixamorig:", ""): b for b in arm.data.bones}
for n in ["Hips", "Spine2", "Neck", "Head", "LeftArm", "LeftForeArm", "LeftHand", "LeftHandMiddle1", "LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase"]:
    b = B.get(n)
    if b: print("BONE", n, [round(v, 3) for v in (mw @ b.head_local)], "dir", [round(v, 2) for v in (mw.to_3x3() @ (b.tail_local - b.head_local)).normalized()])
chan = {}
for act in bpy.data.actions:
    for layer in getattr(act, "layers", []):
        for strip in layer.strips:
            for cb in strip.channelbags:
                for fc in cb.fcurves:
                    bn = fc.data_path.split('"')[1] if '"' in fc.data_path else "?"
                    kind = fc.data_path.rsplit(".", 1)[-1]
                    chan.setdefault(kind, set()).add(bn.replace("mixamorig:", ""))
    break
print("ACTION0", bpy.data.actions[0].name if bpy.data.actions else None)
for k, v in chan.items(): print("CHAN", k, len(v), sorted(v)[:12])
