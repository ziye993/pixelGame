"""PixDog flat-world bake: the 10 km x 10 km open-world map "world_flat10k".

Generated once from a hand-drawn landmass sketch (sketch.py), noise and hand
parameters, then stored as permanent assets that both the server and the
client load. Nothing here runs at game runtime. Design notes:
win/docs/37-FLAT-WORLD-10KM-MAP.md.

Run with any Python 3.10+ that has numpy, e.g. Blender's bundled one:

    D:/APP/blender/5.2/python/bin/python.exe -I win/tools/flat_world_bake/bake.py
    ... bake.py --check     # bake again into a temp dir, require identical bytes

Gameplay model: the walkable land rolls (ground.bin, about 95% of it sloped,
like real or PUBG terrain); the client stands players, shots, props and
picking on that height while the server stays 2D. The ground falls to 0 at
the sea, rivers, bridge ends, the activity arena (server bots and monsters
live there) and the summit foot (tunnel and lift). Rounded rock outcrops are
part of that walkable ground: the summit height is unchanged and the skirt is
shallow enough to walk. Impassable relief (highlands, mountains, city
buildings) rises from the ground, and water lies below it (the sea around
four islands, three rivers). Bridges carry the walkable level across rivers and straits. The
summit city is walkable ground fenced by wall; the client draws it raised
and reaches it with a lift (cities.py).

Outputs (win/client/worlds/flat10k/), all addressed in tiles: 1 tile = 1 m,
x east, y south, same as every PixDog map:
    tiles.png      10000 x 10000 8-bit grayscale; value = server terrain code
                   0 ground, 1 wall (relief, buildings), 2 water, 3 brick, 4 grass, 5 tree, 6 iron, 7 crate
    heights.bin    b"FLATH1", u16 0, u32 points-per-edge, then int16 decimetres
                   on a 4 m grid (render surface: ground plus relief, water depth)
    ground.bin     b"FLATG1", u16 0, u32 points-per-edge, then int16 centimetres
                   on the same grid (walkable ground height, >= 0)
    decor.bin      b"FLATD1", u16 0, u32 count, records <BBHffff> type, 0, 0, x, y, scale, yaw
                   (visual-only trees and rocks on relief; never on walkable ground)
    surface.png    5000 x 5000 8-bit grayscale on the 2 m block grid (presentation): ground
                   finish 0 natural, 1 pavement, 2 plaza, 3 park, 4 dirt, 5 field, 6 sand, 7 rocky, 8 forest
    forest.bin     b"FLATF1", u16 0, u32 0. The woods are surface class 8 (about 30%
                   of the land). The client scatters the Blender trees, the grass
                   clumps and the glowing dots on the map's own ground.
    roads.png      5000 x 5000 8-bit grayscale on the same grid: road coverage 0..255
    cities.json    buildings, props, viaducts, roads, summit lift (presentation)
    manifest.json  size, spawn, activity arena, shops, bridges, cities, per-file sha256, world_hash
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import shutil
import struct
import sys
import tempfile
import time
import zlib

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)  # `python -I` does not put the script's folder on the path

import cities as cityk  # noqa: E402
import sketch  # noqa: E402

np.seterr(over="ignore")  # the integer hash relies on wrap-around

WIN = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(WIN, "client", "worlds", "flat10k")

WORLD_ID = "world_flat10k"
SIZE = 10_000          # tiles (metres) per edge
BLOCK = 2              # terrain classes are decided per 2 m block (matches the render mesh)
GRID = 4               # render height grid step (m)
SEED = 20261208
SPAWN = (5000, 5000)
ARENA = 300            # activity arena edge, centred on the spawn
CENTRE_CLEAR = 520.0   # no relief or rivers this close to the spawn
SPAWN_HEAD = 720.0     # land is guaranteed this close to the spawn
SHOP_SIDE = 22
MAX_SEA_BRIDGE = 900.0
FLAT_SLOPE = 0.02      # walkable ground below this gradient (~1.1 deg) counts as flat
MAX_FLAT_SHARE = 0.10  # at most this share of walkable land may be flat
MAX_WALK_SLOPE = 0.45  # 99.5th percentile gradient of walkable ground (~24 deg)

GROUND, WALL, WATER, BRICK, GRASS, TREE, IRON, CRATE = range(8)
RESOURCE_TYPES = [("brick", BRICK), ("grass", GRASS), ("tree", TREE), ("iron", IRON), ("crate", CRATE)]
DECOR_PINE, DECOR_ROUND, DECOR_ROCK = range(3)

# Cities on open ground: anchors are sketch pixels (sketch.FRAME), the bake
# picks the nearest roomy site. Hillside cities sit on flattened relief.
GROUND_CITIES = [
    {"id": "core", "name": "Neon Core", "style": "neon_core", "r": 300, "count": 150, "anchor": (380, 590)},
    {"id": "harbor", "name": "Saltwind Harbor", "style": "harbor", "r": 230, "count": 70, "anchor": (215, 365), "coast": True},
    {"id": "river", "name": "Lantern Quay", "style": "riverside", "r": 210, "count": 90, "anchor": (700, 545)},
    {"id": "works", "name": "Ironworks", "style": "industrial", "r": 250, "count": 45, "anchor": (520, 150)},
    {"id": "oldtown", "name": "Old Ferrow", "style": "old_town", "r": 200, "count": 110, "anchor": (520, 668)},
    {"id": "ruins", "name": "Ashfall Ruins", "style": "ruins", "r": 160, "count": 55, "anchor": (210, 500)},
    {"id": "hamlet_a", "name": "Millbrook", "style": "village", "r": 90, "count": 16, "anchor": (430, 395)},
    {"id": "hamlet_b", "name": "Reedhollow", "style": "village", "r": 80, "count": 12, "anchor": (790, 420)},
    {"id": "hamlet_c", "name": "Pinecross", "style": "village", "r": 80, "count": 12, "anchor": (300, 160)},
]
HILL_CITIES = [
    {"id": "terrace", "name": "Red Lantern Terraces", "style": "terrace", "r": 95, "count": 34, "anchor": (300, 250), "lo": 28, "hi": 70},
    {"id": "observatory", "name": "Starwatch", "style": "observatory", "r": 60, "count": 12, "anchor": (655, 320), "lo": 40, "hi": 110},
]


# ------------------------------------------------------------------ noise

def _hash2(ix, iy, seed):
    h = (ix.astype(np.uint32) * np.uint32(0x8DA6B343)) ^ (iy.astype(np.uint32) * np.uint32(0xD8163841)) ^ np.uint32(seed & 0xFFFFFFFF)
    h ^= h >> np.uint32(15)
    h *= np.uint32(0x2C1B3C6D)
    h ^= h >> np.uint32(12)
    h *= np.uint32(0x297A2D39)
    h ^= h >> np.uint32(15)
    return h.astype(np.float64) / 4294967296.0


def value_noise(x, y, seed):
    """2D value noise in [-1, 1] with quintic fade."""
    fx, fy = np.floor(x), np.floor(y)
    ix, iy = fx.astype(np.int64), fy.astype(np.int64)
    u, v = x - fx, y - fy
    u = u * u * u * (u * (u * 6 - 15) + 10)
    v = v * v * v * (v * (v * 6 - 15) + 10)
    a = _hash2(ix, iy, seed)
    b = _hash2(ix + 1, iy, seed)
    c = _hash2(ix, iy + 1, seed)
    d = _hash2(ix + 1, iy + 1, seed)
    return (a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v) * 2 - 1


def fbm(x, y, octaves, seed):
    total, amp, norm = 0.0, 1.0, 0.0
    for o in range(octaves):
        total = total + amp * value_noise(x * 2 ** o, y * 2 ** o, seed + 101 * o)
        norm += amp
        amp *= 0.5
    return total / norm


def ridged(x, y, octaves, seed):
    total, amp, norm = 0.0, 1.0, 0.0
    for o in range(octaves):
        n = 1 - np.abs(value_noise(x * 2 ** o, y * 2 ** o, seed + 313 * o))
        total = total + amp * n * n
        norm += amp
        amp *= 0.5
    return total / norm


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def ease_out(t):
    return 1 - (1 - t) ** 2


# ------------------------------------------------------------------ resampling

def resample_cells(field, step, coords):
    """Bilinear sample of a cell-centred grid (`step` m cells) at the square
    lattice `coords` (metres, same for both axes)."""
    n = field.shape[0]
    f = (coords - step / 2) / step
    i0 = np.clip(np.floor(f).astype(int), 0, n - 2)
    t = np.clip(f - i0, 0, 1).astype(np.float32)
    rows = field[:, i0] * (1 - t)[None, :] + field[:, i0 + 1] * t[None, :]
    return rows[i0, :] * (1 - t)[:, None] + rows[i0 + 1, :] * t[:, None]


def upsample2(field):
    """4 m grid points (g x g) to 2 m block centres (b x b), bilinear."""
    def along_x(a):
        lo, hi = a[:, :-1], a[:, 1:]
        out = np.empty((a.shape[0], 2 * lo.shape[1]), dtype=np.float32)
        out[:, 0::2] = lo * 0.75 + hi * 0.25
        out[:, 1::2] = lo * 0.25 + hi * 0.75
        return out
    f = field.astype(np.float32)
    return along_x(along_x(f).T).T


# ------------------------------------------------------------------ rivers

def river_lines():
    """Rivers as dense map-space polylines with half widths, source first."""
    out = []
    for name, pts in sketch.RIVERS.items():
        p = sketch.to_map(pts, SIZE)
        for _ in range(4):
            q = [p[0]]
            for (x1, y1), (x2, y2) in zip(p[:-1], p[1:]):
                q.append((0.75 * x1 + 0.25 * x2, 0.75 * y1 + 0.25 * y2))
                q.append((0.25 * x1 + 0.75 * x2, 0.25 * y1 + 0.75 * y2))
            q.append(p[-1])
            p = q
        # Meander: offset along the normal by a slow wave plus noise.
        total = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(p[:-1], p[1:]))
        s = 0.0
        line = []
        seed = SEED + 40 + ord(name)
        for k, (x, y) in enumerate(p):
            a = p[max(0, k - 1)]
            b = p[min(len(p) - 1, k + 1)]
            tx, ty = b[0] - a[0], b[1] - a[1]
            tl = math.hypot(tx, ty) or 1.0
            nx, ny = -ty / tl, tx / tl
            fade = min(1.0, s / 300.0, (total - s) / 200.0)
            off = (70 * math.sin(s / 260 + ord(name)) + 40 * float(fbm(np.array([s / 400]), np.array([0.3]), 2, seed)[0])) * fade
            line.append((x + nx * off, y + ny * off, 8.0 + 11.0 * s / total))
            if k + 1 < len(p):
                s += math.hypot(p[k + 1][0] - x, p[k + 1][1] - y)
        out.append((name, line))
    return out


def river_field(lines, g):
    """Distance to the nearest river centre line and that river's half width, on the 4 m grid."""
    dist = np.full((g, g), 1e4, dtype=np.float32)
    half = np.zeros((g, g), dtype=np.float32)
    for _, line in lines:
        for (x1, y1, w1), (x2, y2, w2) in zip(line[:-1], line[1:]):
            pad = 240
            j0, j1 = max(0, int((min(x1, x2) - pad) / GRID)), min(g, int((max(x1, x2) + pad) / GRID) + 1)
            i0, i1 = max(0, int((min(y1, y2) - pad) / GRID)), min(g, int((max(y1, y2) + pad) / GRID) + 1)
            yy = (np.arange(i0, i1, dtype=np.float32) * GRID)[:, None]
            xx = (np.arange(j0, j1, dtype=np.float32) * GRID)[None, :]
            vx, vy = x2 - x1, y2 - y1
            ll = vx * vx + vy * vy or 1.0
            t = np.clip(((xx - x1) * vx + (yy - y1) * vy) / ll, 0, 1)
            d = np.hypot(xx - (x1 + t * vx), yy - (y1 + t * vy))
            closer = d < dist[i0:i1, j0:j1]
            dist[i0:i1, j0:j1] = np.where(closer, d, dist[i0:i1, j0:j1])
            half[i0:i1, j0:j1] = np.where(closer, w1 + (w2 - w1) * t, half[i0:i1, j0:j1])
    return dist, half


# ------------------------------------------------------------------ walkable ground

def soften_hills(relief, limit, slope, grid, keep):
    """Relief below `limit`, outside city plateaus, becomes a walkable hill.

    The summit value is kept. A cone dilation pushes the skirt out so the
    steepest slope is `slope` instead of the cliff where a wall tile met
    walkable ground. Taller relief and `keep` cells stay impassable.
    """
    small = np.where((relief < limit) & ~keep, relief, 0).astype(np.float32)
    drop_axis = np.float32(slope * grid)
    drop_diag = np.float32(slope * grid * math.sqrt(2.0))
    shifts = (
        (0, 1, drop_axis), (0, -1, drop_axis), (1, 0, drop_axis), (-1, 0, drop_axis),
        (1, 1, drop_diag), (1, -1, drop_diag), (-1, 1, drop_diag), (-1, -1, drop_diag),
    )
    steps = int(math.ceil(limit / (slope * grid))) + 1
    for _ in range(steps):
        acc = small
        for dy, dx, drop in shifts:
            shifted = np.roll(np.roll(small, dy, axis=0), dx, axis=1)
            if dy > 0:
                shifted[:dy, :] = 0
            elif dy < 0:
                shifted[dy:, :] = 0
            if dx > 0:
                shifted[:, :dx] = 0
            elif dx < 0:
                shifted[:, dx:] = 0
            acc = np.maximum(acc, shifted - drop)
        small = acc
    small[small < 0.05] = 0
    small[keep] = 0
    kept = np.where((relief >= limit) | keep, relief, 0).astype(np.float32)
    return small, kept


def walk_ground(gx, gy, warp_x, warp_y, hill_noise, landv, relief, river_d, river_hw, bridges, hill_sites, city_mask):
    """Height of the walkable land on the 4 m grid: broad swells, rolling
    hills, small bumps and foothills that climb towards the relief. It falls
    to 0 at the sea, rivers, bridge ends, the activity arena and the summit
    foot (tunnel and lift), and is graded smoother under cities."""
    # Wide smoothstep ranges: a clamped noise would leave flat tops and floors.
    broad = smoothstep(-0.8, 0.8, fbm(warp_x / 1100, warp_y / 1100, 3, SEED + 61))
    rolling = smoothstep(-0.8, 0.8, fbm(warp_x / 320, warp_y / 320, 3, SEED + 62))
    hills = smoothstep(0.25, 0.85, hill_noise)
    ground = 30.0 * broad + 16.0 * rolling + 14.0 * hills
    del broad, rolling, hills
    ground += 3.2 * (fbm(gx / 85, gy / 85, 2, SEED + 63) + 1) + 1.1 * fbm(gx / 34, gy / 34, 3, SEED + 64)
    ground += np.minimum(0.3 * sketch.box_blur(relief, 30), 45.0)
    g = ground.shape[0]
    cm = np.pad(city_mask[::2, ::2].astype(np.float32), ((0, g - city_mask.shape[0] // 2), (0, g - city_mask.shape[1] // 2)), mode="edge")
    graded = 0.4 * smoothstep(0.05, 0.6, sketch.box_blur(cm, 12))
    ground += (sketch.box_blur(ground, 40) - ground) * graded
    del cm, graded
    # Shores rise at once (ease-out), so beaches and banks are not flat strips.
    sea_d = sketch.box_blur(water_distance(landv <= 0, 64) * GRID, 2)
    att = ease_out(np.clip((sea_d - 6) / 230, 0, 1))
    del sea_d
    att *= ease_out(np.clip((river_d - river_hw - 5) / 255, 0, 1))
    cheb = np.maximum(np.abs(gx - SPAWN[0]), np.abs(gy - SPAWN[1]))
    att *= smoothstep(ARENA / 2 + 20, ARENA / 2 + 220, cheb)
    mx, my = cityk.SUMMIT_CENTRE
    att *= smoothstep(cityk.SUMMIT_FOOT + 12, cityk.SUMMIT_FOOT + cityk.SUMMIT_MOAT, np.hypot(gx - mx, gy - my))
    for spec, site in hill_sites:
        att *= smoothstep(spec["r"] + 40, spec["r"] + 220, np.hypot(gx - site[1], gy - site[2]))
    for br in bridges:
        half = br["length"] / 2
        att *= smoothstep(half + 20, half + 140, np.hypot(gx - br["x"], gy - br["y"]))
    ground = np.maximum(ground, 0.0) * att
    return np.where(landv > 0, ground, 0.0).astype(np.float32)


def water_distance(water, max_cells):
    """Approximate distance in cells to `water` (octagonal metric), capped."""
    dist = np.full(water.shape, float(max_cells), dtype=np.float32)
    front = water.copy()
    dist[front] = 0.0
    for k in range(1, max_cells):
        grown = front.copy()
        grown[1:] |= front[:-1]
        grown[:-1] |= front[1:]
        grown[:, 1:] |= front[:, :-1]
        grown[:, :-1] |= front[:, 1:]
        if k % 2 == 0:
            grown[1:, 1:] |= front[:-1, :-1]
            grown[:-1, :-1] |= front[1:, 1:]
            grown[1:, :-1] |= front[:-1, 1:]
            grown[:-1, 1:] |= front[1:, :-1]
        dist[grown & ~front] = k
        front = grown
    return dist


def _sample_grid(field, x, y):
    g = field.shape[0]
    fx, fy = x / GRID, y / GRID
    ix, iy = min(max(int(math.floor(fx)), 0), g - 2), min(max(int(math.floor(fy)), 0), g - 2)
    tx, ty = min(max(fx - ix, 0.0), 1.0), min(max(fy - iy, 0.0), 1.0)
    top = field[iy, ix] * (1 - tx) + field[iy, ix + 1] * tx
    bot = field[iy + 1, ix] * (1 - tx) + field[iy + 1, ix + 1] * tx
    return float(top * (1 - ty) + bot * ty)


def lift_city_onto_ground(ctx, ground):
    """City records were laid out on the y = 0 plane; stand them on the ground.
    A building sits at its lowest footprint corner so it never floats."""
    for b in ctx.buildings:
        x0, y0, w, d = b[0], b[1], b[2], b[3]
        low = min(_sample_grid(ground, x, y) for x, y in
                  ((x0, y0), (x0 + w, y0), (x0, y0 + d), (x0 + w, y0 + d), (x0 + w / 2, y0 + d / 2)))
        b[5] = round(b[5] + low, 1)
    for p in ctx.props:
        p[3] = round(p[3] + _sample_grid(ground, p[1], p[2]), 2)
    for deck in ctx.decks:
        for pt in deck["pts"]:
            pt[2] = round(pt[2] + _sample_grid(ground, pt[0], pt[1]), 2)


# ------------------------------------------------------------------ bake

def bake(out_dir: str, verbose=True) -> dict:
    t0 = time.time()
    log = (lambda *a: print(*a, flush=True)) if verbose else (lambda *a: None)
    os.makedirs(out_dir, exist_ok=True)
    rng = np.random.default_rng(SEED)

    # ---- land and relief on the 4 m grid
    g = SIZE // GRID + 1
    coords = np.arange(g, dtype=np.float64) * GRID
    gy, gx = np.meshgrid(coords, coords, indexing="ij")
    centre_d = np.hypot(gx - SPAWN[0], gy - SPAWN[1])
    edge_d = np.minimum(np.minimum(gx, gy), np.minimum(SIZE - gx, SIZE - gy))

    coast10 = sketch.box_blur(sketch.rasterize(sketch.COASTS.values(), SIZE, 10), 6)
    high10 = sketch.box_blur(sketch.rasterize(sketch.HIGHLANDS, SIZE, 10), 6)
    mount10 = sketch.box_blur(sketch.rasterize(sketch.MOUNTAINS, SIZE, 10), 5)
    coast = resample_cells(coast10, 10, coords)
    high = resample_cells(high10, 10, coords)
    mount = resample_cells(mount10, 10, coords)
    del coast10, high10, mount10
    landv = coast - 0.5 + 0.30 * fbm(gx / 900, gy / 900, 4, SEED + 11) + 0.10 * fbm(gx / 210, gy / 210, 3, SEED + 12)
    head_r = SPAWN_HEAD + 140 * fbm(gx / 500, gy / 500, 2, SEED + 13)
    landv = np.maximum(landv, 0.45 * (1 - centre_d / head_r))
    landv -= 1.5 * (1 - smoothstep(200, 520, edge_d))
    log(f"land done {time.time() - t0:.1f}s, land {float((landv > 0).mean()) * 100:.1f}% of the map")

    warp_x = gx + 260 * fbm(gx / 1900, gy / 1900, 3, SEED + 2)
    warp_y = gy + 260 * fbm(gx / 1900 + 9.1, gy / 1900, 3, SEED + 3)
    ridge = ridged(warp_x / 1700, warp_y / 1700, 5, SEED + 5)
    hill_noise = fbm(warp_x / 420, warp_y / 420, 4, SEED + 6)
    hn = smoothstep(-0.35, 0.45, hill_noise)
    hl_mask = smoothstep(0.38, 0.62, high + 0.28 * fbm(warp_x / 800, warp_y / 800, 3, SEED + 14))
    highland = hl_mask * (8 + 34 * hn)
    pockets = smoothstep(-0.30, 0.22, fbm(warp_x / 330, warp_y / 330, 3, SEED + 15))
    valleys = 1 - smoothstep(0.02, 0.13, np.abs(fbm(warp_x / 1300, warp_y / 1300, 3, SEED + 16)))
    highland *= pockets * (1 - valleys)
    highland = np.maximum(highland, hl_mask * smoothstep(0.62, 0.86, ridge) * (40 + 70 * ridge))
    mt_mask = smoothstep(0.30, 0.65, mount + 0.22 * fbm(warp_x / 700, warp_y / 700, 3, SEED + 17))
    mountains = mt_mask * (70 + 160 * ridge)
    # Lowland hills are walkable rolling ground now (see walk_ground), not relief.
    relief = np.maximum(highland, mountains)
    del highland, mountains, hn, pockets, valleys, hl_mask, mt_mask, high, mount
    relief *= smoothstep(0.04, 0.22, landv)
    relief *= smoothstep(CENTRE_CLEAR, CENTRE_CLEAR + 380, centre_d)
    lines = river_lines()
    river_d, river_hw = river_field(lines, g)
    relief *= smoothstep(river_hw + 16, river_hw + 140, river_d)
    moat, cone = cityk.summit_relief(gx, gy, fbm, SEED)
    relief = np.maximum(relief * moat, cone)
    del moat, cone, ridge
    relief = np.where(landv > 0, relief, 0.0).astype(np.float32)
    log(f"relief done {time.time() - t0:.1f}s, max {relief.max():.0f} m")

    # Hillside cities flatten their plateaus before the walls are classified.
    taken = [(SPAWN[0], SPAWN[1], 900.0), (cityk.SUMMIT_CENTRE[0], cityk.SUMMIT_CENTRE[1], cityk.SUMMIT_FOOT)]
    hill_sites = []
    for spec in HILL_CITIES:
        ax, ay = sketch.to_map([spec["anchor"]], SIZE)[0]
        site = cityk.pick_plateau(relief, GRID, (ax, ay), spec["r"], spec["lo"], spec["hi"], taken)
        if site is None:
            log(f"  no plateau for {spec['name']}")
            continue
        h = round(site[3] / 3.0) * 3.0
        cityk.flatten_plateau(relief, GRID, site[1], site[2], spec["r"], h)
        taken.append((site[1], site[2], spec["r"]))
        hill_sites.append((spec, (site[0], site[1], site[2], h)))

    # Rounded hills (highland blobs and rock mounds under this height) stay at
    # their peak and become walkable ground. Mountains, ridge crests and the
    # hillside-city plateaus stay walls.
    HILL_LIMIT = 36.0
    keep_hill = np.zeros(relief.shape, dtype=bool)
    for spec, site in hill_sites:
        keep_hill |= np.hypot(gx - site[1], gy - site[2]) <= spec["r"] + 60.0
    sx, sy = SPAWN
    keep_hill |= np.maximum(np.abs(gx - sx), np.abs(gy - sy)) <= ARENA / 2 + 40.0
    relief_full = relief
    hill_ground, relief = soften_hills(relief, HILL_LIMIT, 0.14, GRID, keep_hill)
    del keep_hill
    log(f"walkable hills: peak {hill_ground.max():.0f} m {time.time() - t0:.1f}s")

    # ---- classes on the 2 m block grid
    b = SIZE // BLOCK

    def rel_b_of(i0, i1, j0, j1):
        """Relief at block centres (nearest 4 m point is close enough for the wall test)."""
        ii = np.clip(np.rint((np.arange(i0, i1) + 0.5) * BLOCK / GRID).astype(int), 0, g - 1)
        jj = np.clip(np.rint((np.arange(j0, j1) + 0.5) * BLOCK / GRID).astype(int), 0, g - 1)
        return relief[np.ix_(ii, jj)]

    rel_b = rel_b_of(0, b, 0, b)
    landv_b = upsample2(landv)
    river_b = upsample2(river_d)
    hw_b = upsample2(river_hw)
    classes = np.full((b, b), GROUND, dtype=np.uint8)
    classes[rel_b > 1.0] = WALL
    water = (landv_b <= 0) | (river_b < hw_b)
    classes[water] = WATER
    del water
    log(f"classes done {time.time() - t0:.1f}s")

    shops = [
        {"x": SPAWN[0] - 70, "y": SPAWN[1] - 62, "size": SHOP_SIDE},
        {"x": SPAWN[0] + 46, "y": SPAWN[1] - 66, "size": SHOP_SIDE},
    ]
    ctx = cityk.Ctx(classes, relief, GRID, SIZE, SPAWN, ARENA, shops, rng, log)
    arena0 = (SPAWN[0] - ARENA // 2, SPAWN[1] - ARENA // 2)
    ctx.reserve(arena0[0] - 10, arena0[1] - 10, ARENA + 20, ARENA + 20)
    summit = cityk.carve_summit(ctx)

    # ---- bridges: rivers every ~650 m where both banks are open ground
    bridges = []

    def is_land(x, y):
        i, j = int(y // BLOCK), int(x // BLOCK)
        return 0 <= i < b and 0 <= j < b and classes[i, j] == GROUND

    for name, line in lines:
        s_acc = [0.0]
        for p, q in zip(line[:-1], line[1:]):
            s_acc.append(s_acc[-1] + math.hypot(q[0] - p[0], q[1] - p[1]))
        target = 420.0
        k = 0
        while k < len(line) - 1:
            if s_acc[k] < target:
                k += 1
                continue
            x, y, w = line[k]
            a, c = line[max(0, k - 2)], line[min(len(line) - 1, k + 2)]
            tx, ty = c[0] - a[0], c[1] - a[1]
            tl = math.hypot(tx, ty) or 1.0
            nx, ny = -ty / tl, tx / tl
            ends_ok = all(is_land(x + nx * sgn * (w + off), y + ny * sgn * (w + off))
                          for sgn in (-1, 1) for off in (6.0, 10.0, 16.0))
            if ends_ok and landv_b[int(y // BLOCK), int(x // BLOCK)] > 0.12:
                bridges.append({"river": name, "x": round(x, 2), "y": round(y, 2), "dx": round(nx, 6), "dy": round(ny, 6),
                                "length": round(2 * w + 12.0, 2), "width": 6.0})
                target = s_acc[k] + 600.0
            else:
                target = s_acc[k] + 60.0
            k += 1
    rasterize_bridges(classes, bridges, b)
    log(f"river bridges: {len(bridges)} {time.time() - t0:.1f}s")

    # ---- sea bridges: join every sizeable island to the spawn's land
    sea = sea_bridges(classes, b, log)
    rasterize_bridges(classes, sea, b)
    bridges += sea
    log(f"sea bridges: {len(sea)} {time.time() - t0:.1f}s")
    bridge_mask = np.zeros((b, b), dtype=bool)
    for br in bridges:
        _mark_rect(bridge_mask, br, br["length"] / 2 + 14, br["width"] / 2 + 10, b)
    ctx.reserved |= bridge_mask

    # ---- cities
    cityk.sky_city(ctx, summit)
    for spec, site in hill_sites:
        cityk.hillside_city(ctx, spec, site)
    anchors = {spec["id"]: sketch.to_map([spec["anchor"]], SIZE)[0] for spec in GROUND_CITIES}
    for spec, cx, cy in cityk.choose_sites(ctx, GROUND_CITIES, anchors):
        built = cityk.GROUND_BUILDERS[spec["style"]](ctx, spec, cx, cy)
        ctx.cities.append({"id": spec["id"], "name": spec["name"], "style": spec["style"], "x": round(cx), "y": round(cy),
                           "r": spec["r"], "base": 0.0, "buildings": built})
        ctx.nodes.append((cx, cy, spec["name"]))
        log(f"  {spec['name']} ({spec['style']}): {built} buildings at ({cx:.0f},{cy:.0f})")
    outpost = cityk.city_outpost(ctx, {"r": 0}, SPAWN[0], SPAWN[1])
    ctx.cities.append({"id": "gate", "name": "Neon Gate", "style": "outpost", "x": SPAWN[0], "y": SPAWN[1],
                       "r": ARENA // 2 + 90, "base": 0.0, "buildings": outpost})
    ctx.nodes.append((SPAWN[0], SPAWN[1] + ARENA / 2 + 40, "Neon Gate"))
    log(f"  Neon Gate (outpost): {outpost} buildings; cities done {time.time() - t0:.1f}s")

    # ---- roads, beaches, cover rocks
    roads = cityk.route_roads(ctx, bridges)
    log(f"roads: {len(roads)} segments {time.time() - t0:.1f}s")
    beach = (landv_b > 0) & (landv_b < 0.055) & (classes == GROUND) & (ctx.surface == cityk.S_NATURAL)
    ctx.surface[beach] = cityk.S_SAND
    del beach
    rocks = cityk.scatter_outcrops(ctx, rel_b_of, 1100, fbm, SEED)
    log(f"outcrops: {rocks} {time.time() - t0:.1f}s")

    # ---- connectivity (run-based union-find on blocks)
    walk = classes == GROUND
    comp, reach_fraction, main_label = connectivity(walk, (SPAWN[1] // BLOCK, SPAWN[0] // BLOCK))
    log(f"connectivity: {reach_fraction * 100:.2f}% of walkable ground reachable from the spawn {time.time() - t0:.1f}s")

    # ---- tiles (1 m)
    tiles = np.repeat(np.repeat(classes, BLOCK, axis=0), BLOCK, axis=1)
    reachable_tile = np.repeat(np.repeat(comp == main_label, BLOCK, axis=0), BLOCK, axis=1)
    bridge_tile = np.repeat(np.repeat(bridge_mask, BLOCK, axis=0), BLOCK, axis=1)
    # Keep resources off bridges, roads, city streets and the summit lift.
    no_scatter = bridge_tile | np.repeat(np.repeat((ctx.road > 0.05) | ctx.city_mask | (ctx.surface == cityk.S_FIELD), BLOCK, axis=0), BLOCK, axis=1)
    reserved = np.zeros((SIZE, SIZE), dtype=bool)
    for shop in shops:
        reserved[shop["y"] - 3:shop["y"] + shop["size"] + 3, shop["x"] - 3:shop["x"] + shop["size"] + 3] = True
    sx0, sy0 = SPAWN
    yy, xx = np.ogrid[0:SIZE, 0:SIZE]
    plaza = (xx - sx0) ** 2 + (yy - sy0) ** 2 <= 9 ** 2
    # (1) Spawn kit: every resource type within ~12-20 m of the respawn point.
    spawn_resources = []
    for k, (name, code) in enumerate(RESOURCE_TYPES):
        angle = math.radians(90 + 72 * k)
        cx, cy = int(round(sx0 + math.cos(angle) * 14)), int(round(sy0 + math.sin(angle) * 14))
        cells = [(cx + dx, cy + dy) for dy in (0, 1) for dx in (0, 1, 2)]
        for (x, y) in cells:
            tiles[y, x] = code
        spawn_resources.append({"type": name, "tiles": cells,
                                "distance_m": round(math.hypot(cx + 1 - sx0, cy + 0.5 - sy0), 1)})
    # (2) Open-world scatter: clusters on reachable open ground.
    weights = [("tree", TREE, 0.36, (4, 14)), ("grass", GRASS, 0.24, (3, 9)), ("brick", BRICK, 0.15, (3, 8)),
               ("crate", CRATE, 0.13, (2, 5)), ("iron", IRON, 0.12, (2, 6))]
    cdf = np.cumsum([w[2] for w in weights])
    want_clusters = 2400
    tries = 0
    clusters = 0
    while clusters < want_clusters and tries < want_clusters * 8:
        tries += 1
        x = int(rng.integers(400, SIZE - 400))
        y = int(rng.integers(400, SIZE - 400))
        if not reachable_tile[y, x] or tiles[y, x] != GROUND or no_scatter[y, x]:
            continue
        if math.hypot(x - sx0, y - sy0) < 40:
            continue
        pick = weights[int(np.searchsorted(cdf, rng.random() * cdf[-1]))]
        count = int(rng.integers(pick[3][0], pick[3][1] + 1))
        px, py = x, y
        for _ in range(count):
            if 0 < px < SIZE - 1 and 0 < py < SIZE - 1 and tiles[py, px] == GROUND and reachable_tile[py, px] \
                    and not no_scatter[py, px] and not reserved[py, px] and not plaza[py, px]:
                tiles[py, px] = pick[1]
            step_dir = int(rng.integers(0, 4))
            px += (1, -1, 0, 0)[step_dir] * (2 if pick[1] == TREE else 1)
            py += (0, 0, 1, -1)[step_dir] * (2 if pick[1] == TREE else 1)
        clusters += 1
    # (3) Loot in the cities: crate and iron caches beside buildings.
    caches = 0
    for city in ctx.cities:
        if city["base"] != 0.0 and city["id"] != "sky":
            continue
        for _ in range(max(4, city["buildings"] // 5)):
            a = rng.random() * math.tau
            r = rng.random() * city["r"]
            x, y = int(city["x"] + r * math.cos(a)), int(city["y"] + r * math.sin(a))
            kind = CRATE if rng.random() < 0.7 else IRON
            for dx, dy in ((0, 0), (1, 0), (0, 1)):
                px, py = x + dx, y + dy
                if 0 < px < SIZE - 1 and 0 < py < SIZE - 1 and tiles[py, px] == GROUND and not reserved[py, px] \
                        and ctx.road[py // BLOCK, px // BLOCK] < 0.3 and not bridge_tile[py, px]:
                    tiles[py, px] = kind
                    caches += 1
    elev = ctx.elevator
    for point in (elev["bottom"], elev["bottom_exit"], elev["top"], elev["top_exit"]):
        x, y = int(point[0]), int(point[1])
        tiles[y - 3:y + 4, x - 3:x + 4][tiles[y - 3:y + 4, x - 3:x + 4] >= BRICK] = GROUND
    # Make sure shop footprints and the spawn plaza are clear open ground.
    for shop in shops:
        area = tiles[shop["y"]:shop["y"] + shop["size"], shop["x"]:shop["x"] + shop["size"]]
        assert (area == GROUND).all(), "shop footprint is not open ground"
    counts = {name: int((tiles == code).sum()) for name, code in RESOURCE_TYPES}
    log(f"resources: {counts} total {sum(counts.values())} (city caches {caches}) {time.time() - t0:.1f}s")

    # ---- validation
    problems = []
    if reach_fraction < 0.95:
        problems.append(f"only {reach_fraction * 100:.1f}% of walkable ground is reachable")
    lb = comp == main_label
    for br in bridges:
        for sgn in (-1, 1):
            ex = br["x"] + br["dx"] * sgn * (br["length"] / 2 + 3)
            ey = br["y"] + br["dy"] * sgn * (br["length"] / 2 + 3)
            if not lb[int(ey // BLOCK), int(ex // BLOCK)]:
                problems.append(f"bridge {br.get('river', 'sea')} at ({br['x']:.0f},{br['y']:.0f}) does not reach the main ground")
    for name in sketch.RIVERS:
        if sum(1 for br in bridges if br.get("river") == name) < 1:
            problems.append(f"river {name} has no bridge")
    border = np.concatenate([tiles[0], tiles[-1], tiles[:, 0], tiles[:, -1]])
    if (border != WATER).any():
        problems.append("the map edge is not entirely water")
    arena_tiles = tiles[arena0[1]:arena0[1] + ARENA, arena0[0]:arena0[0] + ARENA]
    if np.isin(arena_tiles, (WALL, WATER)).any():
        problems.append("the activity arena around the spawn contains relief or water")
    for name, code in RESOURCE_TYPES:
        near = tiles[sy0 - 25:sy0 + 26, sx0 - 25:sx0 + 26]
        if not (near == code).any():
            problems.append(f"no {name} within 25 m of the spawn")
    if tiles[sy0, sx0] != GROUND:
        problems.append("spawn tile is not open ground")
    for name, line in lines:
        mid = line[len(line) // 2]
        if tiles[int(mid[1]), int(mid[0])] != WATER and not bridge_tile[int(mid[1]), int(mid[0])]:
            problems.append(f"river {name} is not water at its middle ({mid[0]:.0f},{mid[1]:.0f})")
    # The lift: the chamber is reachable, the summit is its own fenced region.
    bx, by = elev["bottom"]
    if not lb[int(by // BLOCK), int(bx // BLOCK)]:
        problems.append("the lift chamber is not reachable from the spawn")
    tx, ty = elev["top"]
    if comp[int(ty // BLOCK), int(tx // BLOCK)] in (main_label, -1):
        problems.append("the summit is not a separate walkable region")
    for point in (elev["bottom"], elev["bottom_exit"], elev["top"], elev["top_exit"]):
        if tiles[int(point[1]), int(point[0])] != GROUND:
            problems.append(f"lift point {point} is not open ground")

    # ---- walkable ground height (rolling land under everything)
    ground = walk_ground(gx, gy, warp_x, warp_y, hill_noise, landv, relief_full, river_d, river_hw,
                         bridges, hill_sites, ctx.city_mask)
    del warp_x, warp_y, hill_noise, relief_full
    # Outcrops and the softened highland hills keep their summits and sit on
    # the walkable ground, so the mesh and the feet share one surface.
    ground = ground + ctx.mounds + hill_ground
    del hill_ground
    lift_city_onto_ground(ctx, ground)
    walk_g = (relief <= 1.0) & (landv > 0) & (river_d >= river_hw + 1.0)
    slope = np.hypot(*np.gradient(ground, GRID))
    flat_share = float((slope[walk_g] < FLAT_SLOPE).mean())
    steep = float(np.percentile(slope[walk_g], 99.5))
    log(f"ground: max {ground.max():.0f} m, flat {flat_share * 100:.1f}% of walkable land, "
        f"99.5% slope {steep:.2f} {time.time() - t0:.1f}s")
    if flat_share > MAX_FLAT_SHARE:
        problems.append(f"{flat_share * 100:.1f}% of walkable land is flat (limit {MAX_FLAT_SHARE * 100:.0f}%)")
    if steep > MAX_WALK_SLOPE:
        problems.append(f"walkable ground is too steep (99.5th percentile slope {steep:.2f})")
    del walk_g, slope

    # ---- write files
    write_png(os.path.join(out_dir, "tiles.png"), tiles)
    del tiles, reachable_tile, bridge_tile, no_scatter, reserved, plaza
    heights = np.where(relief > 0, relief, 0.0) + ground
    # Water depth for rendering: rivers 2.6 m, sea deepening to 9 m offshore.
    river_g = river_d < river_hw + 1.0
    sea_g = landv <= 0
    depth = np.where(sea_g, -2.6 - 6.4 * smoothstep(0, 0.35, -landv), np.where(river_g, -2.6, 0.0))
    heights = np.where(depth < 0, depth, heights)
    # Summit parapet: a low rim above the summit plateau.
    mx, my = cityk.SUMMIT_CENTRE
    rim = (np.hypot(gx - mx, gy - my) >= cityk.SUMMIT_R) & (np.hypot(gx - mx, gy - my) < cityk.SUMMIT_R + cityk.PARAPET)
    heights = np.where(rim, cityk.SUMMIT_H + 1.4, heights)
    hq = np.clip(np.round(heights * 10), -32768, 32767).astype("<i2")
    with open(os.path.join(out_dir, "heights.bin"), "wb") as f:
        f.write(b"FLATH1" + struct.pack("<HI", 0, g))
        f.write(hq.tobytes())
    gq = np.clip(np.round(ground * 100), 0, 32767).astype("<i2")
    with open(os.path.join(out_dir, "ground.bin"), "wb") as f:
        f.write(b"FLATG1" + struct.pack("<HI", 0, g))
        f.write(gq.tobytes())
    del gq
    forest_info = place_forests(ctx, ground, rng)
    log(f"forests: {forest_info['share_of_land'] * 100:.1f}% of the land, "
        f"{forest_info['share_of_map'] * 100:.1f}% of the map, "
        f"{forest_info['cells']} cells")
    if forest_info["share_of_land"] < 0.295:
        problems.append(f"forest is {forest_info['share_of_land'] * 100:.1f}% of the land (need about 30%)")
    decor = scatter_decor(classes, rel_b, ctx.solid_mask | (ctx.surface != cityk.S_NATURAL), rng)
    with open(os.path.join(out_dir, "decor.bin"), "wb") as f:
        f.write(b"FLATD1" + struct.pack("<HI", 0, len(decor)))
        for rec in decor:
            f.write(struct.pack("<BBHffff", rec[0], 0, 0, rec[1], rec[2], rec[3], rec[4]))
    with open(os.path.join(out_dir, "forest.bin"), "wb") as f:
        # Trees and dots are scattered by the client from surface class 8.
        f.write(b"FLATF1" + struct.pack("<HI", 0, 0))
    write_png(os.path.join(out_dir, "surface.png"), ctx.surface)
    write_png(os.path.join(out_dir, "roads.png"), np.clip(np.round(ctx.road * 255), 0, 255).astype(np.uint8))
    city_doc = {
        "format": 1,
        "kinds": {"building": ["tower", "block", "house", "warehouse", "factory", "ruin", "glass", "shop", "tank",
                               "container", "dome", "pillar", "car"],
                  "prop": ["lamp", "tree", "bench", "sign", "antenna", "crane", "stall", "holo", "bush", "barrier",
                           "lighthouse", "rocks", "gate"],
                  "window": ["cyan", "warm", "white", "pink", "dim"],
                  "surface": ["natural", "pavement", "plaza", "park", "dirt", "field", "sand", "rocky", "forest"]},
        "building_fields": ["x", "y", "w", "d", "h", "z", "kind", "color", "window", "lit", "seed", "door"],
        "prop_fields": ["kind", "x", "y", "z", "yaw", "scale"],
        "cities": ctx.cities,
        "buildings": ctx.buildings,
        "props": ctx.props,
        "decks": ctx.decks,
        "roads": roads,
        "lifts": ctx.lifts,
        "elevator": ctx.elevator,
        "tunnel": ctx.tunnel,
    }
    with open(os.path.join(out_dir, "cities.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(city_doc, f, separators=(",", ":"))
        f.write("\n")
    files = {}
    for name in ("tiles.png", "heights.bin", "ground.bin", "decor.bin", "forest.bin", "surface.png", "roads.png", "cities.json"):
        with open(os.path.join(out_dir, name), "rb") as f:
            data = f.read()
        files[name] = {"sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data)}
    world_hash = hashlib.sha256("".join(files[k]["sha256"] for k in sorted(files)).encode()).hexdigest()
    manifest = {
        "format": 1,
        "id": WORLD_ID,
        "width": SIZE,
        "height": SIZE,
        "tile_m": 1.0,
        "block_m": BLOCK,
        "height_grid_m": GRID,
        "height_points": g,
        "height_quantum_m": 0.1,
        "ground_quantum_m": 0.01,
        "ground_max_m": round(float(ground.max()), 1),
        "flat_share": round(flat_share, 4),
        "water_level_m": -0.6,
        "spawn": list(SPAWN),
        "arena": {"x": SPAWN[0] - ARENA // 2, "y": SPAWN[1] - ARENA // 2, "size": ARENA},
        "shops": shops,
        "bridges": bridges,
        "cities": [{k: c[k] for k in ("id", "name", "style", "x", "y", "r", "base", "buildings")} for c in ctx.cities],
        "lift": {"bottom": elev["bottom"], "top": elev["top"], "height": elev["height"]},
        "spawn_resources": spawn_resources,
        "resource_counts": counts,
        "reachable_fraction": round(reach_fraction, 5),
        "decor_count": len(decor),
        "building_count": len(ctx.buildings),
        "outcrop_count": rocks,
        "forests": forest_info,
        "codes": {"ground": 0, "wall": 1, "water": 2, "brick": 3, "grass": 4, "tree": 5, "iron": 6, "crate": 7},
        "files": files,
        "world_hash": world_hash,
        "problems": problems,
    }
    with open(os.path.join(out_dir, "manifest.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, indent=2, sort_keys=True)
        f.write("\n")
    log(f"written {time.time() - t0:.1f}s; files " + ", ".join(f"{k} {v['bytes'] / 1e6:.1f} MB" for k, v in files.items()))
    return manifest


def _mark_rect(mask, br, half_l, half_w, b):
    x0, x1 = br["x"] - half_l - 4, br["x"] + half_l + 4
    y0, y1 = br["y"] - half_l - 4, br["y"] + half_l + 4
    j0, j1 = max(0, int(x0 // BLOCK)), min(b, int(x1 // BLOCK) + 1)
    i0, i1 = max(0, int(y0 // BLOCK)), min(b, int(y1 // BLOCK) + 1)
    if i1 <= i0 or j1 <= j0:
        return None
    yy = (np.arange(i0, i1) + 0.5)[:, None] * BLOCK - br["y"]
    xx = (np.arange(j0, j1) + 0.5)[None, :] * BLOCK - br["x"]
    along = xx * br["dx"] + yy * br["dy"]
    across = -xx * br["dy"] + yy * br["dx"]
    inside = (np.abs(along) <= half_l) & (np.abs(across) <= half_w)
    mask[i0:i1, j0:j1] |= inside
    return (i0, i1, j0, j1, inside)


def rasterize_bridges(classes, bridges, b):
    """Bridge decks turn the water they span into walkable ground."""
    for br in bridges:
        x0, x1 = br["x"] - br["length"] / 2 - 4, br["x"] + br["length"] / 2 + 4
        y0, y1 = br["y"] - br["length"] / 2 - 4, br["y"] + br["length"] / 2 + 4
        j0, j1 = max(0, int(x0 // BLOCK)), min(b, int(x1 // BLOCK) + 1)
        i0, i1 = max(0, int(y0 // BLOCK)), min(b, int(y1 // BLOCK) + 1)
        yy = (np.arange(i0, i1) + 0.5)[:, None] * BLOCK - br["y"]
        xx = (np.arange(j0, j1) + 0.5)[None, :] * BLOCK - br["x"]
        along = xx * br["dx"] + yy * br["dy"]
        across = -xx * br["dy"] + yy * br["dx"]
        inside = (np.abs(along) <= br["length"] / 2) & (np.abs(across) <= br["width"] / 2)
        view = classes[i0:i1, j0:j1]
        view[inside & (view == WATER)] = GROUND


def sea_bridges(classes, b, log):
    """Straight bridges over the sea from every sizeable island to the spawn's
    land, shortest first; large islands get a second crossing far from the first."""
    out = []
    for _round in range(12):
        walk = classes == GROUND
        labels, _, main = connectivity(walk, (SPAWN[1] // BLOCK, SPAWN[0] // BLOCK))
        ids, sizes = np.unique(labels[labels >= 0], return_counts=True)
        islands = [(int(s), int(i)) for i, s in zip(ids, sizes) if i != main and s > 40_000]
        if not islands:
            break
        islands.sort(reverse=True)
        main_pts = _shore_points(labels == main, classes, 3)
        added = False
        for size, label in islands:
            pts = _shore_points(labels == label, classes, 3)
            cands = _closest_pairs(pts, main_pts, MAX_SEA_BRIDGE)
            chosen = []
            for d, (y1, x1), (y2, x2) in cands:
                if chosen and (len(chosen) >= (2 if size > 400_000 else 1) or
                               any(math.hypot((x1 + x2) / 2 - c["x"], (y1 + y2) / 2 - c["y"]) < 1500 for c in chosen)):
                    if len(chosen) >= (2 if size > 400_000 else 1):
                        break
                    continue
                if chosen and d > 1.45 * chosen[0]["span"]:
                    break
                if not _clear_line(classes, x1, y1, x2, y2):
                    continue
                ux, uy = (x2 - x1) / d, (y2 - y1) / d
                chosen.append({"river": None, "sea": True, "x": round((x1 + x2) / 2, 2), "y": round((y1 + y2) / 2, 2),
                               "dx": round(ux, 6), "dy": round(uy, 6), "length": round(d + 16.0, 2), "width": 8.0,
                               "span": d})
            for c in chosen:
                c.pop("span")
                c.pop("river")
                out.append(c)
                log(f"  sea bridge {c['length']:.0f} m at ({c['x']:.0f},{c['y']:.0f})")
            if chosen:
                rasterize_bridges(classes, chosen, b)
                added = True
                break
        if not added:
            log(f"  {len(islands)} islands could not be bridged")
            break
    return out


def _shore_points(mask, classes, stride):
    """Land blocks of `mask` with water next to them, subsampled; (i, j) * BLOCK + 1 metres."""
    water = classes == WATER
    near = np.zeros_like(water)
    near[1:, :] |= water[:-1, :]
    near[:-1, :] |= water[1:, :]
    near[:, 1:] |= water[:, :-1]
    near[:, :-1] |= water[:, 1:]
    ii, jj = np.nonzero(mask & near)
    keep = ((ii + jj) % stride) == 0
    return np.stack([ii[keep] * BLOCK + 1.0, jj[keep] * BLOCK + 1.0], axis=1)


def _closest_pairs(a, b_pts, limit):
    pairs = []
    if len(a) == 0 or len(b_pts) == 0:
        return pairs
    for k in range(0, len(a), 256):
        chunk = a[k:k + 256]
        d = np.hypot(chunk[:, None, 0] - b_pts[None, :, 0], chunk[:, None, 1] - b_pts[None, :, 1])
        best = d.argmin(axis=1)
        dist = d[np.arange(len(chunk)), best]
        for m in np.nonzero(dist < limit)[0]:
            pairs.append((float(dist[m]), tuple(chunk[m]), tuple(b_pts[best[m]])))
    pairs.sort()
    return pairs


def _clear_line(classes, x1, y1, x2, y2):
    """A bridge may cross water and low ground, never relief."""
    d = math.hypot(x2 - x1, y2 - y1)
    n = int(d / 1.5) + 2
    water = 0
    for k in range(n + 1):
        t = k / n
        x, y = x1 + (x2 - x1) * t, y1 + (y2 - y1) * t
        for off in (-4.5, 0.0, 4.5):
            px = x - (y2 - y1) / d * off
            py = y + (x2 - x1) / d * off
            c = classes[int(py // BLOCK), int(px // BLOCK)]
            if c == WALL:
                return False
            water += c == WATER
    return water > n


def connectivity(walk, start):
    """Labels 4-connected components with a run-length union-find.
    Returns (label grid, fraction of walkable cells in start's component, that label)."""
    n_rows = walk.shape[0]
    parent = []

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    row_runs = []
    for i in range(n_rows):
        row = walk[i].astype(np.int8)
        d = np.diff(np.concatenate(([0], row, [0])))
        starts = np.nonzero(d == 1)[0]
        ends = np.nonzero(d == -1)[0]
        ids = list(range(len(parent), len(parent) + len(starts)))
        parent.extend(ids)
        row_runs.append((starts, ends, ids))
        if i > 0:
            ps, pe, pid = row_runs[i - 1]
            a = c = 0
            while a < len(starts) and c < len(ps):
                if starts[a] < pe[c] and ps[c] < ends[a]:
                    ra, rc = find(ids[a]), find(pid[c])
                    if ra != rc:
                        parent[ra] = rc
                if ends[a] < pe[c]:
                    a += 1
                else:
                    c += 1
    labels = np.full(walk.shape, -1, dtype=np.int32)
    root_of = np.array([find(k) for k in range(len(parent))], dtype=np.int32)
    for i, (starts, ends, ids) in enumerate(row_runs):
        for s, e, rid in zip(starts, ends, ids):
            labels[i, s:e] = root_of[rid]
    main = labels[start]
    total = int(walk.sum())
    reach = int((labels == main).sum()) if main >= 0 else 0
    return labels, (reach / total if total else 0.0), main


def place_forests(ctx, ground, rng):
    """Paint woodland over about 30% of the land.

    The sea is most of the square and cannot hold a forest, so the share is
    of every block that is not water. Cities, roads, beaches, the activity
    arena and the summit foot stay open. The Blender trees, the glowing dots
    and the grass clumps are not stored here: the client scatters them on
    this paint, using the map's own ground height. Dirt paths are cut through
    the woods afterwards and given back if they would drop the woods under
    the target.
    """
    del ground, rng
    b = ctx.b
    yy = (np.arange(b) + 0.5)[:, None] * BLOCK
    xx = (np.arange(b) + 0.5)[None, :] * BLOCK
    land = ctx.classes != WATER
    arena = (np.abs(xx - SPAWN[0]) <= ARENA * 0.5) & (np.abs(yy - SPAWN[1]) <= ARENA * 0.5)
    summit = np.hypot(xx - cityk.SUMMIT_CENTRE[0], yy - cityk.SUMMIT_CENTRE[1]) < cityk.SUMMIT_FOOT
    eligible = ((ctx.classes == GROUND) & ~ctx.reserved & ~ctx.city_mask
                & (ctx.surface == cityk.S_NATURAL) & (ctx.road <= 0.05) & ~arena & ~summit)
    broad = fbm(xx / 820.0, yy / 820.0, 4, SEED + 90)
    ragged = fbm(xx / 150.0, yy / 150.0, 2, SEED + 94)
    score = broad + 0.22 * ragged
    land_n = int(land.sum())
    target = int(math.ceil(0.30 * land_n))
    elig_n = int(eligible.sum())
    # Room for the dirt paths, which are painted out of the woods below.
    need = min(elig_n, int(math.ceil(target / 0.94)))
    if elig_n == 0 or need == 0:
        return {"share_of_land": 0.0, "share_of_map": 0.0, "cells": 0}
    chosen = score[eligible]
    if need >= elig_n:
        forest = eligible.copy()
    else:
        cut = float(np.partition(chosen, elig_n - need)[elig_n - need])
        forest = eligible & (score >= cut)
    dirt = forest & ((np.abs(fbm(xx / 90.0, yy / 90.0, 2, SEED + 91)) < 0.032)
                     | (fbm(xx / 26.0, yy / 26.0, 3, SEED + 92) > 0.66))
    woods = forest & ~dirt
    short = target - int(woods.sum())
    if short > 0 and int(dirt.sum()) > 0:
        ys, xs = np.nonzero(dirt)
        give = min(short, ys.size)
        dirt[ys[:give], xs[:give]] = False
        woods = forest & ~dirt
    ctx.surface[woods] = cityk.S_FOREST
    ctx.surface[dirt] = cityk.S_DIRT
    cells = int(woods.sum())
    return {"share_of_land": round(cells / land_n, 4) if land_n else 0.0,
            "share_of_map": round(cells / float(b * b), 4),
            "cells": cells}


def scatter_decor(classes, rel_b, exclude, rng):
    """Visual-only vegetation on natural relief (never on walkable ground,
    buildings or the paved hillside plateaus)."""
    wall = (classes == WALL) & ~exclude
    density = np.where(rel_b < 60, 0.012, np.where(rel_b < 130, 0.006, 0.002))
    pick = wall & (rng.random(classes.shape) < density)
    out = []
    for i, j in zip(*np.nonzero(pick)):
        x = (j + rng.random()) * BLOCK
        y = (i + rng.random()) * BLOCK
        h = rel_b[i, j]
        t = DECOR_ROCK if h > 130 or rng.random() < 0.18 else (DECOR_PINE if rng.random() < 0.6 else DECOR_ROUND)
        out.append((t, float(x), float(y), float(0.8 + rng.random() * 0.8), float(rng.random() * math.tau)))
    return out


def write_png(path, array):
    """8-bit grayscale (h, w) or gray+alpha (h, w, 2) PNG with filter-0 rows."""
    h, w = array.shape[:2]
    channels = 1 if array.ndim == 2 else array.shape[2]
    raw = np.zeros((h, w * channels + 1), dtype=np.uint8)
    raw[:, 1:] = array.reshape(h, w * channels)

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0 if channels == 1 else 4, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw.tobytes(), 6)))
        f.write(chunk(b"IEND", b""))


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="bake again into a temp dir and require identical output")
    args = ap.parse_args()
    if args.check:
        tmp = tempfile.mkdtemp(prefix="flatbake_")
        try:
            again = bake(tmp, verbose=False)["world_hash"]
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
        with open(os.path.join(OUT, "manifest.json"), encoding="utf-8") as f:
            baked = json.load(f)["world_hash"]
        ok = again == baked
        print(f"FLAT_WORLD_BAKE_DETERMINISM {'OK' if ok else 'FAIL'} {again} baked={baked}")
        return 0 if ok else 1
    manifest = bake(OUT)
    if manifest["problems"]:
        print("FLAT_WORLD_BAKE_PROBLEMS")
        for p in manifest["problems"]:
            print(" -", p)
        return 1
    print("FLAT_WORLD_BAKE_OK", manifest["world_hash"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
