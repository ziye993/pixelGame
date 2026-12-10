# Export the rigged Leader 03 set as FBX for the Unreal validation import (UE's skeletal importer here takes FBX/OBJ only).
#   blender -b <leader03_rigged.blend> --python p3_export_fbx.py -- <out.fbx>
# Same objects as p3_export.py, no takes (UE checks mesh, skeleton, weights). The .blend is not modified.
# Units, as measured against this UE 5.8 FbxFactory: it ignores the header UnitScaleFactor and honours node scales.
#   FBX_SCALE_ALL  -> metres in geometry, scale only in the header -> imported 1.67 cm tall (wrong)
#   x100 applied in memory + FBX_SCALE_NONE -> centimetres AND a 100 node scale -> 166.9 m tall (wrong)
#   FBX_SCALE_NONE + apply_unit_scale (Blender defaults) -> metres x 100 node scale -> centimetres (used here)
import bpy, sys
out = sys.argv[sys.argv.index("--") + 1:][0]
vl = bpy.context.view_layer
objs = [bpy.data.objects["Leader03_armature"]] + [o for o in bpy.data.objects if o.name.startswith("LP_")]
for o in vl.objects: o.select_set(False)
for o in objs:
    o.hide_set(False); o.hide_viewport = False; o.select_set(True)
vl.objects.active = objs[0]
bpy.ops.export_scene.fbx(filepath=out, use_selection=True, apply_unit_scale=True, global_scale=1.0,
                         apply_scale_options="FBX_SCALE_NONE", object_types={"ARMATURE", "MESH"},
                         use_mesh_modifiers=True, mesh_smooth_type="FACE", add_leaf_bones=False,
                         primary_bone_axis="Y", secondary_bone_axis="X", armature_nodetype="NULL",
                         bake_anim=False, path_mode="COPY", embed_textures=True)
print("FBX_OK", out, len(objs), "objects")
