# Contact sheet from PNGs:  blender -b --factory-startup --python make_sheet.py -- <out.png> <cols> <scale> <img1> <img2> ...
import bpy, sys, numpy as np
a = sys.argv[sys.argv.index("--") + 1:]
out, cols, scale, files = a[0], int(a[1]), float(a[2]), a[3:]
imgs = []
for f in files:
    im = bpy.data.images.load(f)
    w, h = im.size
    px = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
    if scale != 1.0:
        sw, sh = max(1, int(w * scale)), max(1, int(h * scale))
        ys = (np.arange(sh) / scale).astype(int).clip(0, h - 1); xs = (np.arange(sw) / scale).astype(int).clip(0, w - 1)
        px = px[ys][:, xs]
    imgs.append(px)
ch = max(i.shape[0] for i in imgs); cw = max(i.shape[1] for i in imgs)
rows = (len(imgs) + cols - 1) // cols
sheet = np.zeros((rows * ch, cols * cw, 4), dtype=np.float32); sheet[..., 3] = 1
for k, im in enumerate(imgs):
    r, c = divmod(k, cols); r = rows - 1 - r  # blender pixels are bottom-up
    sheet[r * ch:r * ch + im.shape[0], c * cw:c * cw + im.shape[1]] = im
o = bpy.data.images.new("sheet", cols * cw, rows * ch, alpha=True)
o.pixels[:] = sheet.ravel(); o.filepath_raw = out; o.file_format = "PNG"; o.save()
print("SHEET_OK", out)
