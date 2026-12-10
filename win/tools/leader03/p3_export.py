# Export the rigged Leader 03 set as one GLB with every take.
#   blender -b <leader03_rigged.blend> --python p3_export.py -- <out.glb>
import bpy, sys
out = sys.argv[sys.argv.index("--") + 1:][0]
vl = bpy.context.view_layer
# The shipping takes are 30 fps and p3_rig.py imports them at 30. Sampling at any other rate
# quantises the loop lengths (walk 1.033 s -> 1.0 s at 24 fps) and pops the loop wrap.
sc = bpy.context.scene
assert sc.render.fps == 30 and sc.render.fps_base == 1.0, "scene must be 30 fps (re-run p3_rig.py)"
for o in vl.objects: o.select_set(False)
objs = [bpy.data.objects["Leader03_armature"]] + [o for o in bpy.data.objects if o.name.startswith("LP_")]
for o in objs:
    o.hide_set(False); o.hide_viewport = False; o.select_set(True)
vl.objects.active = objs[0]
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True,
                          export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True,
                          export_frame_range=False, export_skins=True, export_all_influences=False,
                          export_image_format="AUTO", export_yup=True)
print("EXPORT_OK", out)
