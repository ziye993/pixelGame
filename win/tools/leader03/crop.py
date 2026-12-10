# blender -b --factory-startup --python crop.py -- <src> <out> x0 y0 x1 y1   (fractions, top-left origin); pads to square on bg color
import bpy, sys, numpy as np
a = sys.argv[sys.argv.index("--") + 1:]
im = bpy.data.images.load(a[0]); w, h = im.size
px = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]  # top-down
x0, y0, x1, y1 = [float(v) for v in a[2:6]]
c = px[int(y0*h):int(y1*h), int(x0*w):int(x1*w)]
ch, cw = c.shape[:2]; s = max(ch, cw)
bg = px[5, 5].copy()
o = np.zeros((s, s, 4), np.float32); o[:] = bg
oy, ox = (s-ch)//2, (s-cw)//2; o[oy:oy+ch, ox:ox+cw] = c
img = bpy.data.images.new("o", s, s, alpha=True); img.pixels[:] = o[::-1].ravel()
img.filepath_raw = a[1]; img.file_format = "PNG"; img.save(); print("CROP_OK", w, h, "->", s)
