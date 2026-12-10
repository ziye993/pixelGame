# One-off repair for blends baked before the p3_bake.py fix: Base Color must sample L03_albedo, not L03_normal.
#   blender -b <file.blend> --python p3_fixmat.py
# The orphan purge in p3_bake.py dropped the unused albedo image, so it is reloaded from textures/.
import bpy, os
mat = bpy.data.materials["L03_material"]
nt = mat.node_tree
bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
link = bsdf.inputs["Base Color"].links[0]
alb = bpy.data.images.get("L03_albedo")
if alb is None:
    alb = bpy.data.images.load(os.path.join(os.path.dirname(bpy.data.filepath), "textures", "leader03_albedo.png"))
    alb.name = "L03_albedo"
alb.colorspace_settings.name = "sRGB"
link.from_node.image = alb
nrm_link = bsdf.inputs["Normal"].links[0].from_node.inputs["Color"].links[0]
assert nrm_link.from_node.image.name == "L03_normal"
print("FIXMAT base=", link.from_node.image.name, alb.filepath, "normal=", nrm_link.from_node.image.name)
bpy.ops.wm.save_mainfile(compress=True)
