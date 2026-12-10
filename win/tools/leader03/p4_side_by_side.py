# Side-by-side at equal height: a crop of the concept sheet and model renders (transparent PNGs), on one canvas.
#   blender -b --factory-startup --python p4_side_by_side.py -- <out.png> <height_px> <concept.png> <x0,y0,x1,y1> <render1.png> [render2.png ...]
import bpy, sys, numpy as np
a = sys.argv[sys.argv.index("--") + 1:]
out, H, concept, box, renders = a[0], int(a[1]), a[2], [int(v) for v in a[3].split(",")], a[4:]
def load(p):
    im = bpy.data.images.load(p); w, h = im.size
    return np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1].copy()
def resize(px, newh):
    h, w = px.shape[:2]; s = newh / h; nw = max(1, int(w * s))
    ys = (np.arange(newh) / s).astype(int).clip(0, h - 1); xs = (np.arange(nw) / s).astype(int).clip(0, w - 1)
    return px[ys][:, xs]
panels = []
c = load(concept); x0, y0, x1, y1 = box
panels.append(resize(c[y0:y1, x0:x1], H))
for r in renders:
    px = load(r); al = px[..., 3] > 0.05
    ys = np.where(al.any(axis=1))[0]; xs = np.where(al.any(axis=0))[0]
    crop = px[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    bg = np.array([0.105, 0.11, 0.15, 1.0], dtype=np.float32)
    crop = crop[..., :3] * crop[..., 3:4] + bg[:3] * (1 - crop[..., 3:4])
    crop = np.concatenate([crop, np.ones(crop.shape[:2] + (1,), np.float32)], axis=2)
    panels.append(resize(crop, H))
W = sum(p.shape[1] for p in panels) + 20 * (len(panels) + 1)
canvas = np.zeros((H + 40, W, 4), np.float32); canvas[...] = (0.105, 0.11, 0.15, 1)
x = 20
for p in panels:
    canvas[20:20 + H, x:x + p.shape[1]] = p; x += p.shape[1] + 20
img = bpy.data.images.new("sbs", W, H + 40, alpha=True); img.pixels = canvas[::-1].ravel()
img.filepath_raw = out; img.file_format = "PNG"; img.save(); print("SBS_OK", out, W, H)
