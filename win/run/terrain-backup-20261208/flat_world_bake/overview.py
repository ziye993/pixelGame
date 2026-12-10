"""Top-down overview image of the baked flat world (review aid, not a runtime asset).

    D:/APP/blender/5.2/python/bin/python.exe -I win/tools/flat_world_bake/overview.py [scale] [x0 y0 x1 y1]

Writes win/run/flat-world-review/overview.png: water blue, relief grey, ground
green, resources orange, city pavement and roads from surface.png when present,
cities labelled by a white cross. One output pixel covers `scale` tiles (default 10).
"""

from __future__ import annotations

import json
import os
import struct
import sys
import zlib

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
WIN = os.path.normpath(os.path.join(HERE, "..", ".."))
WORLD = os.environ.get("FLAT_WORLD_DIR") or os.path.join(WIN, "client", "worlds", "flat10k")
OUT = os.path.join(WIN, "run", "flat-world-review")


def read_png(path):
    """Reads the bake's own PNGs (8-bit gray or gray+alpha, filter 0 rows)."""
    with open(path, "rb") as f:
        data = f.read()
    pos = 8
    idat = b""
    w = h = 0
    channels = 1
    while pos < len(data):
        length = struct.unpack(">I", data[pos:pos + 4])[0]
        tag = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + length]
        if tag == b"IHDR":
            w, h, _, ctype = struct.unpack(">IIBB", body[:10])
            channels = {0: 1, 4: 2, 2: 3, 6: 4}[ctype]
        elif tag == b"IDAT":
            idat += body
        pos += 12 + length
    raw = np.frombuffer(zlib.decompress(idat), dtype=np.uint8).reshape(h, w * channels + 1)
    return raw[:, 1:].reshape(h, w, channels) if channels > 1 else raw[:, 1:]


def write_png_rgb(path, rgb):
    h, w, _ = rgb.shape
    raw = np.zeros((h, w * 3 + 1), dtype=np.uint8)
    raw[:, 1:] = rgb.reshape(h, w * 3)

    def chunk(tag, body):
        return struct.pack(">I", len(body)) + tag + body + struct.pack(">I", zlib.crc32(tag + body) & 0xFFFFFFFF)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw.tobytes(), 6)))
        f.write(chunk(b"IEND", b""))


def main() -> int:
    scale = int(sys.argv[1]) if len(sys.argv) > 1 else 10
    box = [int(v) for v in sys.argv[2:6]] if len(sys.argv) >= 6 else [0, 0, 10000, 10000]
    tiles = read_png(os.path.join(WORLD, "tiles.png"))[box[1]:box[3]:scale, box[0]:box[2]:scale]
    rgb = np.zeros(tiles.shape + (3,), dtype=np.uint8)
    rgb[:] = (60, 92, 70)
    rgb[tiles == 1] = (120, 112, 125)
    rgb[tiles == 2] = (35, 80, 120)
    rgb[tiles >= 3] = (230, 140, 50)
    surface_path = os.path.join(WORLD, "surface.png")
    if os.path.exists(surface_path):
        step = max(1, scale // 2)
        window = (slice(box[1] // 2, box[3] // 2, step), slice(box[0] // 2, box[2] // 2, step))
        cls = read_png(surface_path)[window][:rgb.shape[0], :rgb.shape[1]]
        road = read_png(os.path.join(WORLD, "roads.png"))[window][:rgb.shape[0], :rgb.shape[1]]
        rgb[(cls == 1) & (tiles != 1)] = (150, 150, 175)
        rgb[(cls == 2)] = (200, 190, 210)
        rgb[(cls == 3)] = (90, 160, 90)
        rgb[(cls == 4) | (cls == 5)] = (150, 120, 80)
        rgb[road > 100] = (25, 25, 35)
        rgb[(tiles == 1) & (cls >= 1) & (cls <= 2)] = (255, 120, 200)
    manifest = json.load(open(os.path.join(WORLD, "manifest.json"), encoding="utf-8"))
    for city in manifest.get("cities", []):
        cx = int((city["x"] - box[0]) / scale)
        cy = int((city["y"] - box[1]) / scale)
        if 0 <= cx < rgb.shape[1] and 0 <= cy < rgb.shape[0]:
            rgb[max(0, cy - 6):cy + 7, cx] = 255
            rgb[cy, max(0, cx - 6):cx + 7] = 255
    sx, sy = manifest["spawn"]
    cx, cy = int((sx - box[0]) / scale), int((sy - box[1]) / scale)
    if 0 <= cx < rgb.shape[1] and 0 <= cy < rgb.shape[0]:
        rgb[max(0, cy - 4):cy + 5, max(0, cx - 4):cx + 5] = (255, 60, 60)
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, "overview.png")
    write_png_rgb(path, rgb)
    print("OVERVIEW", path, rgb.shape)
    return 0


if __name__ == "__main__":
    sys.exit(main())
