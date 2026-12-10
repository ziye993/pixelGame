# Cross-section outlines of the Leader 03 body at several planes, drawn as a PNG row (white = surface cut, filled grey = solid).
#   blender -b <file.blend|--factory-startup> --python p4_slices.py -- <label> <out.png> <body: name | prefix | GROUP:BODY | ALL> [glb]
# Planes: z=1.13 shoulders, z=1.03 chest, z=0.88 abdomen (top views, front down), and x=0.15 / x=0.0 side views (front left).
import bpy, sys, os, bmesh, numpy as np
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
label, out, which = a[0], a[1], a[2]
if len(a) > 3 and a[3].endswith(".glb"):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=a[3])
for o in bpy.data.objects:
    if o.type == "ARMATURE": o.data.pose_position = "REST"
dg = bpy.context.evaluated_depsgraph_get(); dg.update()
meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.name != "Icosphere"]
if which.startswith("GROUP:"):
    sys.path.insert(0, os.path.dirname(__file__)); from p3_groups import GROUPS
    objs = [o for o in meshes if o.name in {"HP_%d" % i for i in GROUPS[which[6:]]}]
elif which == "ALL":
    objs = meshes
else:
    objs = [o for o in meshes if o.name == which] or [o for o in meshes if o.name.startswith(which)]
bm = bmesh.new()
for o in objs:
    me = o.evaluated_get(dg).to_mesh(); t = bmesh.new(); t.from_mesh(me); t.transform(o.matrix_world)
    tm = bpy.data.meshes.new("t"); t.to_mesh(tm); bm.from_mesh(tm); bpy.data.meshes.remove(tm); t.free()
    o.evaluated_get(dg).to_mesh_clear()
PX = 300; S = 0.62  # metres across each panel
planes = [("z1.13 shoulders", Vector((0, 0, 1.13)), Vector((0, 0, 1)), (0, 1), (0, -0.02)),
          ("z1.03 chest", Vector((0, 0, 1.03)), Vector((0, 0, 1)), (0, 1), (0, -0.02)),
          ("z0.88 abdomen", Vector((0, 0, 0.88)), Vector((0, 0, 1)), (0, 1), (0, -0.02)),
          ("x0.15 side", Vector((0.15, 0, 0)), Vector((1, 0, 0)), (1, 2), (-0.02, 0.98)),
          ("x0.00 mid", Vector((0.0, 0, 0)), Vector((1, 0, 0)), (1, 2), (-0.02, 0.98))]
row = np.zeros((PX, PX * len(planes), 4), dtype=np.float32); row[..., 3] = 1
row[..., :3] = (0.12, 0.13, 0.16)
for k, (name, co, no, axes, ctr) in enumerate(planes):
    c = bm.copy()
    r = bmesh.ops.bisect_plane(c, geom=c.verts[:] + c.edges[:] + c.faces[:], plane_co=co, plane_no=no, dist=1e-6)
    segs = [e for e in r["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    img = np.zeros((PX, PX), dtype=np.uint8)
    def to_px(v):
        u = (v[axes[0]] - ctr[0]) / S + 0.5; w = (v[axes[1]] - ctr[1]) / S + 0.5
        return u * (PX - 1), w * (PX - 1)
    for e in segs:
        (x0, y0), (x1, y1) = to_px(e.verts[0].co), to_px(e.verts[1].co)
        n = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 2
        xs = np.linspace(x0, x1, n).round().astype(int); ys = np.linspace(y0, y1, n).round().astype(int)
        ok = (xs >= 0) & (xs < PX) & (ys >= 0) & (ys < PX)
        img[ys[ok], xs[ok]] = 255
    # solid fill by even-odd scanline parity along u, using the outlines (closed shells only)
    fill = np.zeros_like(img, dtype=bool)
    for yy in range(PX):
        inside = False; prev = False
        for xx in range(PX):
            cur = img[yy, xx] > 0
            if cur and not prev: inside = not inside
            prev = cur
            fill[yy, xx] = inside and not cur
    panel = row[:, k * PX:(k + 1) * PX]
    panel[fill] = (0.42, 0.44, 0.48, 1)
    panel[img > 0] = (1, 1, 1, 1)
    panel[:, :1] = (0.5, 0.5, 0.5, 1)
    c.free()
im = bpy.data.images.new(label, PX * len(planes), PX, alpha=True)
im.pixels = row.ravel(); im.filepath_raw = out; im.file_format = "PNG"; im.save()
print("SLICES_OK", label, out)
