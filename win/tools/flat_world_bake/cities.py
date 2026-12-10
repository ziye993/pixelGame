"""Cities, roads, cover rocks and the summit city of world_flat10k (docs/37).

Gameplay sees only what this module stamps into the block classes: building
and parked-vehicle footprints become wall (code 1), which already blocks
movement, sight and shots everywhere in PixDog. Everything else it produces is
presentation for the client (cities.json, surface.png): building shapes,
window light, props, road paint, the summit lift and the hillside viaducts.

The summit city stands on walkable ground (code 0) enclosed by wall, so it
is its own region of the 2D map. The client draws that region raised to the
summit height and carries players between it and the tunnel chamber at the
mountain foot with the round lift (client-trusted movement; no server rule).
"""

from __future__ import annotations

import heapq
import math

import numpy as np

GROUND, WALL, WATER = 0, 1, 2
BLOCK = 2

# surface.png, red channel: ground finish under the shader's turf/road paint
S_NATURAL, S_PAVE, S_PLAZA, S_PARK, S_DIRT, S_FIELD, S_SAND, S_ROCKY = range(8)
S_FOREST = 8

# cities.json building kinds (solid footprints unless listed as visual)
(K_TOWER, K_BLOCK, K_HOUSE, K_WAREHOUSE, K_FACTORY, K_RUIN, K_GLASS, K_SHOP, K_TANK,
 K_CONTAINER, K_DOME, K_PILLAR, K_CAR) = range(13)
# cities.json props (visual only, never in the tile grid)
(P_LAMP, P_TREE, P_BENCH, P_SIGN, P_ANTENNA, P_CRANE, P_STALL, P_HOLO, P_BUSH,
 P_BARRIER, P_LIGHTHOUSE, P_ROCKS, P_GATE) = range(13)
# window light colours
W_CYAN, W_WARM, W_WHITE, W_PINK, W_DIM = range(5)

SUMMIT_CENTRE = (5000.0, 6450.0)
SUMMIT_R = 110.0          # walkable summit disc radius
SUMMIT_H = 120.0          # summit plateau height (presentation)
SUMMIT_FOOT = 340.0       # mountain foot radius
SUMMIT_MOAT = 260.0       # lowland ring kept around the foot
PARAPET = 4.0
CHAMBER_R = 9.0
CORRIDOR_HALF = 4.0

PALETTES = {
    "neon_core": [0x8E7CC3, 0xB4A7D6, 0x6D9EEB, 0x9FC5E8, 0x76A5AF, 0x9A9AAE, 0xCCCCDD, 0x5B6C8F],
    "harbor": [0x3F7F8C, 0x5B8C6E, 0xC27C4A, 0x8C4A3A, 0x6F7F8F, 0xD9B26F],
    "riverside": [0xE8C9A0, 0xF2B8A2, 0xB7D7C2, 0xD8D0C0, 0xA9C4E0, 0xE0A96D],
    "industrial": [0x6B6B70, 0x8A7A63, 0x9A5B3C, 0x707A80, 0xB59A3A],
    "old_town": [0xE9DCC3, 0xD7A07A, 0xC9B28F, 0xB8C6A0, 0xE3C9A8, 0xF0E6D2],
    "village": [0xE9DCC3, 0xD7A07A, 0xC9B28F, 0xB8C6A0],
    "ruins": [0x6E6A66, 0x7D7873, 0x5C5955, 0x8A847C],
    "outpost": [0xF4A7C3, 0x9FD8E8, 0xC3B1E1, 0xFFD59E],
    "sky": [0xEAF2FF, 0xCFE3FF, 0xFFD6EC, 0xD9FFF5, 0xBFD4F2],
    "terrace": [0xC94F3D, 0xE8B04A, 0xF2E2C4, 0x8F3B2E, 0xD9773F],
    "observatory": [0xDFE6EE, 0xB9C4CF, 0xC9D3DC],
}


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def summit_frame(spawn):
    """Summit geometry shared by the relief, the classes and cities.json."""
    mx, my = SUMMIT_CENTRE
    dx, dy = spawn[0] - mx, spawn[1] - my
    n = math.hypot(dx, dy)
    ux, uy = dx / n, dy / n           # from the summit towards the spawn
    chamber_d = SUMMIT_R + PARAPET + 2.0 + CHAMBER_R
    pt = lambda d: (mx + ux * d, my + uy * d)
    return {
        "centre": (mx, my), "dir": (ux, uy), "chamber": pt(chamber_d), "chamber_d": chamber_d,
        "top_trigger": pt(SUMMIT_R - 2.5), "top_exit": pt(SUMMIT_R - 8.0),
        "bottom_exit": pt(chamber_d + 6.0), "portal": pt(SUMMIT_FOOT + 6.0),
    }


def summit_relief(gx, gy, fbm, seed):
    """(moat factor for the surrounding relief, summit cone heights)."""
    mx, my = SUMMIT_CENTRE
    d = np.hypot(gx - mx, gy - my)
    r0 = SUMMIT_R + PARAPET
    t = np.clip((d - r0) / (SUMMIT_FOOT - r0), 0, 1)
    crag = fbm(gx / 90.0, gy / 90.0, 3, seed + 71)
    cone = SUMMIT_H * (1 - t ** 0.62) + 14.0 * crag * np.sin(np.pi * t)
    cone = np.where(d < r0, SUMMIT_H, np.where(t >= 1, 0.0, np.maximum(cone, 0.0)))
    moat = smoothstep(SUMMIT_FOOT + 30, SUMMIT_FOOT + SUMMIT_MOAT, d)
    return moat, cone


# ------------------------------------------------------------------ context

class Ctx:
    """Mutable bake state shared by the city stages."""

    def __init__(self, classes, relief, grid_m, size, spawn, arena, shops, rng, log):
        self.classes = classes
        self.relief = relief
        self.grid_m = grid_m
        self.size = size
        self.b = classes.shape[0]
        self.spawn = spawn
        self.arena = arena
        self.shops = shops
        self.rng = rng
        self.log = log
        self.surface = np.zeros_like(classes)
        self.road = np.zeros(classes.shape, dtype=np.float32)
        self.reserved = np.zeros(classes.shape, dtype=bool)
        self.solid_mask = np.zeros(classes.shape, dtype=bool)
        self.city_mask = np.zeros(classes.shape, dtype=bool)
        self.buildings = []
        self.props = []
        self.decks = []
        self.cities = []
        self.nodes = []          # (x, y, name) road network anchors
        self.lifts = []
        self.elevator = None
        self.tunnel = None
        # Walkable mound height added onto ground.bin. Peaks stay at the
        # rolled height; the skirt is wide enough to walk. Empty until
        # scatter_outcrops.
        self.mounds = np.zeros_like(relief)

    # -- block helpers (x, y in tiles; rects are x0, y0, w, d)
    def ix(self, x0, y0, w, d):
        j0 = max(0, int(math.floor(x0 / BLOCK)))
        i0 = max(0, int(math.floor(y0 / BLOCK)))
        j1 = min(self.b, int(math.ceil((x0 + w) / BLOCK)))
        i1 = min(self.b, int(math.ceil((y0 + d) / BLOCK)))
        return i0, i1, j0, j1

    def free(self, x0, y0, w, d, margin=2):
        i0, i1, j0, j1 = self.ix(x0 - margin, y0 - margin, w + 2 * margin, d + 2 * margin)
        if i1 <= i0 or j1 <= j0:
            return False
        if (i1 - i0) * BLOCK < d or (j1 - j0) * BLOCK < w:
            return False
        return bool((self.classes[i0:i1, j0:j1] == GROUND).all() and not self.reserved[i0:i1, j0:j1].any())

    def stamp(self, x0, y0, w, d):
        i0, i1, j0, j1 = self.ix(x0, y0, w, d)
        self.classes[i0:i1, j0:j1] = WALL
        self.reserved[i0:i1, j0:j1] = True
        self.solid_mask[i0:i1, j0:j1] = True

    def reserve(self, x0, y0, w, d):
        i0, i1, j0, j1 = self.ix(x0, y0, w, d)
        self.reserved[i0:i1, j0:j1] = True

    def paint(self, cls, x0, y0, w, d, only_ground=True):
        i0, i1, j0, j1 = self.ix(x0, y0, w, d)
        view = self.surface[i0:i1, j0:j1]
        if only_ground:
            ok = self.classes[i0:i1, j0:j1] != WATER
            view[ok] = cls
        else:
            view[:] = cls

    def paint_disc(self, cls, cx, cy, r, only_ground=True):
        i0, i1, j0, j1 = self.ix(cx - r, cy - r, 2 * r, 2 * r)
        yy = (np.arange(i0, i1) + 0.5) * BLOCK
        xx = (np.arange(j0, j1) + 0.5) * BLOCK
        inside = (yy[:, None] - cy) ** 2 + (xx[None, :] - cx) ** 2 <= r * r
        if only_ground:
            inside &= self.classes[i0:i1, j0:j1] != WATER
        self.surface[i0:i1, j0:j1][inside] = cls

    def paint_road(self, pts, half):
        """Antialiased road coverage along a polyline (green channel)."""
        for (x1, y1), (x2, y2) in zip(pts[:-1], pts[1:]):
            pad = half + 2
            i0, i1, j0, j1 = self.ix(min(x1, x2) - pad, min(y1, y2) - pad, abs(x2 - x1) + 2 * pad, abs(y2 - y1) + 2 * pad)
            if i1 <= i0 or j1 <= j0:
                continue
            yy = (np.arange(i0, i1) + 0.5)[:, None] * BLOCK
            xx = (np.arange(j0, j1) + 0.5)[None, :] * BLOCK
            vx, vy = x2 - x1, y2 - y1
            ll = vx * vx + vy * vy
            t = np.clip(((xx - x1) * vx + (yy - y1) * vy) / ll, 0, 1) if ll > 0 else 0.0
            d = np.hypot(xx - (x1 + t * vx), yy - (y1 + t * vy))
            cov = np.clip(half + 1.0 - d, 0, 1)
            view = self.road[i0:i1, j0:j1]
            np.maximum(view, cov, out=view)

    def ground_fraction(self, x0, y0, w, d):
        i0, i1, j0, j1 = self.ix(x0, y0, w, d)
        if i1 <= i0 or j1 <= j0:
            return 0.0
        area = self.classes[i0:i1, j0:j1]
        return float(((area == GROUND) & ~self.reserved[i0:i1, j0:j1]).mean())

    def height(self, x, y):
        g = self.relief.shape[0]
        fx, fy = x / self.grid_m, y / self.grid_m
        ix, iy = int(math.floor(fx)), int(math.floor(fy))
        tx, ty = fx - ix, fy - iy
        ix, iy = min(max(ix, 0), g - 2), min(max(iy, 0), g - 2)
        r = self.relief
        top = r[iy, ix] * (1 - tx) + r[iy, ix + 1] * tx
        bot = r[iy + 1, ix] * (1 - tx) + r[iy + 1, ix + 1] * tx
        return float(top * (1 - ty) + bot * ty)

    # -- records
    def building(self, x0, y0, w, d, h, kind, color, win, lit, door=2, z=0.0, solid=True, margin=2):
        x0, y0 = int(round(x0 / 2)) * 2, int(round(y0 / 2)) * 2
        w, d = max(2, int(round(w / 2)) * 2), max(2, int(round(d / 2)) * 2)
        if solid:
            if not self.free(x0, y0, w, d, margin):
                return False
            self.stamp(x0, y0, w, d)
        self.buildings.append([x0, y0, w, d, round(float(h), 1), round(float(z), 1), int(kind), int(color),
                               int(win), round(float(lit), 2), int(self.rng.integers(0, 1 << 20)), int(door)])
        return True

    def prop(self, kind, x, y, z=0.0, yaw=0.0, scale=1.0):
        self.props.append([int(kind), round(float(x), 2), round(float(y), 2), round(float(z), 2),
                           round(float(yaw), 3), round(float(scale), 2)])


# ------------------------------------------------------------------ distance transform

def manhattan_clearance(open_mask):
    """L1 distance (cells) from each open cell to the nearest closed cell."""
    big = 1e6
    d = np.where(open_mask, big, 0.0)
    idx = np.arange(d.shape[0], dtype=np.float64)[:, None]
    d = np.minimum(np.minimum.accumulate(d - idx, axis=0) + idx, d)
    d = np.minimum((np.minimum.accumulate((d + idx)[::-1], axis=0))[::-1] - idx, d)
    jdx = np.arange(d.shape[1], dtype=np.float64)[None, :]
    d = np.minimum(np.minimum.accumulate(d - jdx, axis=1) + jdx, d)
    d = np.minimum((np.minimum.accumulate((d + jdx)[:, ::-1], axis=1))[:, ::-1] - jdx, d)
    return d


# ------------------------------------------------------------------ summit

def carve_summit(ctx):
    """Summit disc, parapet, chamber well and tunnel corridor in the classes."""
    f = summit_frame(ctx.spawn)
    mx, my = f["centre"]
    ux, uy = f["dir"]
    r_all = SUMMIT_FOOT + 40
    i0, i1, j0, j1 = ctx.ix(mx - r_all, my - r_all, 2 * r_all, 2 * r_all)
    yy = (np.arange(i0, i1) + 0.5)[:, None] * BLOCK
    xx = (np.arange(j0, j1) + 0.5)[None, :] * BLOCK
    d = np.hypot(xx - mx, yy - my)
    along = (xx - mx) * ux + (yy - my) * uy
    across = np.abs(-(xx - mx) * uy + (yy - my) * ux)
    cls = ctx.classes[i0:i1, j0:j1]
    cone_wall = d < SUMMIT_FOOT - 4
    cls[cone_wall & (cls != WATER)] = WALL
    cls[d < SUMMIT_R] = GROUND
    cls[(d >= SUMMIT_R) & (d < SUMMIT_R + PARAPET)] = WALL
    cx, cy = f["chamber"]
    chamber = np.hypot(xx - cx, yy - cy) <= CHAMBER_R
    corridor = (across <= CORRIDOR_HALF) & (along >= f["chamber_d"]) & (along <= SUMMIT_FOOT + 30)
    cls[chamber | corridor] = GROUND
    ctx.surface[i0:i1, j0:j1][chamber | corridor] = S_PAVE
    res = ctx.reserved[i0:i1, j0:j1]
    res[chamber | corridor] = True
    res[d < SUMMIT_FOOT + 30] = True
    # Keep the summit disc reserved except where the sky city builds; the
    # lift landing in front of the kiosk stays open.
    ctx.lifts.append({"x": round(mx, 2), "y": round(my, 2), "r": SUMMIT_R + 1.5, "h": SUMMIT_H})
    ctx.elevator = {
        "bottom": [round(cx, 2), round(cy, 2)], "bottom_exit": [round(v, 2) for v in f["bottom_exit"]],
        "top": [round(v, 2) for v in f["top_trigger"]], "top_exit": [round(v, 2) for v in f["top_exit"]],
        "dir": [round(ux, 6), round(uy, 6)], "height": SUMMIT_H, "radius": 3.0, "trigger": 2.2,
        "summit": {"x": round(mx, 2), "y": round(my, 2), "r": SUMMIT_R},
    }
    ctx.tunnel = {"from": [round(v, 2) for v in f["portal"]], "to": [round(cx, 2), round(cy, 2)],
                  "half": CORRIDOR_HALF, "chamber_r": CHAMBER_R}
    px, py = f["portal"]
    ctx.nodes.append((px + ux * 30, py + uy * 30, "summit_portal"))
    return f


def sky_city(ctx, f):
    """The summit city: glass towers around a hologram plaza (on walkable ground)."""
    mx, my = f["centre"]
    ux, uy = f["dir"]
    pal = PALETTES["sky"]
    rng = ctx.rng
    i0, i1, j0, j1 = ctx.ix(mx - SUMMIT_R, my - SUMMIT_R, 2 * SUMMIT_R, 2 * SUMMIT_R)
    ctx.reserved[i0:i1, j0:j1] &= False
    # Re-reserve outside the disc so nothing spills onto the parapet.
    yy = (np.arange(i0, i1) + 0.5)[:, None] * BLOCK
    xx = (np.arange(j0, j1) + 0.5)[None, :] * BLOCK
    ctx.reserved[i0:i1, j0:j1] |= np.hypot(xx - mx, yy - my) > SUMMIT_R - 6
    # Lift landing and the walk to the plaza stay clear.
    tx, ty = f["top_trigger"]
    for k in range(0, int(SUMMIT_R) + 1, 4):
        ctx.reserve(tx - ux * k - 7, ty - uy * k - 7, 14, 14)
    ctx.paint_disc(S_PAVE, mx, my, SUMMIT_R, only_ground=False)
    ctx.paint_disc(S_PLAZA, mx, my, 26, only_ground=False)
    ctx.reserve(mx - 26, my - 26, 52, 52)
    ctx.prop(P_HOLO, mx, my, SUMMIT_H, 0.0, 1.6)
    # Ring boulevard and four radial streets.
    ring = [(mx + 52 * math.cos(a), my + 52 * math.sin(a)) for a in np.linspace(0, math.tau, 49)]
    ctx.paint_road(ring, 5.0)
    for k in range(4):
        a = math.atan2(uy, ux) + k * math.pi / 2
        ctx.paint_road([(mx + 26 * math.cos(a), my + 26 * math.sin(a)),
                        (mx + (SUMMIT_R - 6) * math.cos(a), my + (SUMMIT_R - 6) * math.sin(a))], 4.0)
    count = 0
    for _ in range(900):
        a = rng.random() * math.tau
        r = 30 + rng.random() * (SUMMIT_R - 42)
        if abs(r - 52) < 9:
            continue
        cx, cy = mx + r * math.cos(a), my + r * math.sin(a)
        w = int(rng.integers(5, 9)) * 2
        dd = int(rng.integers(5, 9)) * 2
        near = 1 - r / SUMMIT_R
        kind = K_DOME if rng.random() < 0.08 else K_GLASS
        h = (10 + 46 * near * near + rng.random() * 14) if kind == K_GLASS else 9
        if ctx.building(cx - w / 2, cy - dd / 2, w, dd, h, kind, pal[int(rng.integers(len(pal)))], W_WHITE,
                        0.55, door=_door_towards(cx, cy, mx, my), z=SUMMIT_H, margin=3):
            count += 1
            if kind == K_GLASS and rng.random() < 0.35:
                ctx.prop(P_ANTENNA, cx, cy, SUMMIT_H + h, 0.0, 0.8 + rng.random() * 0.6)
        if count >= 34:
            break
    for k in range(24):
        a = k / 24 * math.tau
        ctx.prop(P_LAMP, mx + 44 * math.cos(a), my + 44 * math.sin(a), SUMMIT_H)
        ctx.prop(P_LAMP, mx + (SUMMIT_R - 3) * math.cos(a + 0.13), my + (SUMMIT_R - 3) * math.sin(a + 0.13), SUMMIT_H)
    for k in range(10):
        a = rng.random() * math.tau
        ctx.prop(P_TREE, mx + 20 * math.cos(a), my + 20 * math.sin(a), SUMMIT_H, rng.random() * 6, 0.9)
    ctx.cities.append({"id": "sky", "name": "Skyreach", "style": "sky", "x": round(mx), "y": round(my),
                       "r": SUMMIT_R, "base": SUMMIT_H, "buildings": count})
    ctx.log(f"  sky city: {count} buildings at {SUMMIT_H:.0f} m")


def _door_towards(x, y, tx, ty):
    dx, dy = tx - x, ty - y
    if abs(dx) > abs(dy):
        return 1 if dx > 0 else 3
    return 2 if dy > 0 else 0


# ------------------------------------------------------------------ hillside plateaus (visual)

def pick_plateau(relief, grid_m, anchor, radius, lo, hi, taken):
    """A spot on the relief near `anchor` whose height sits in [lo, hi]."""
    g = relief.shape[0]
    step = 8
    best = None
    ax, ay = anchor
    for gy in range(max(0, int((ay - 900) / grid_m)), min(g, int((ay + 900) / grid_m)), step):
        for gx in range(max(0, int((ax - 900) / grid_m)), min(g, int((ax + 900) / grid_m)), step):
            h = relief[gy, gx]
            if not (lo <= h <= hi):
                continue
            x, y = gx * grid_m, gy * grid_m
            if any(math.hypot(x - tx, y - ty) < tr + radius + 300 for tx, ty, tr in taken):
                continue
            k = int(radius / grid_m)
            patch = relief[max(0, gy - k):gy + k + 1:4, max(0, gx - k):gx + k + 1:4]
            if patch.min() < 6:
                continue
            score = -abs(h - (lo + hi) / 2) * 2 - patch.std() * 4 - math.hypot(x - ax, y - ay) * 0.05
            if best is None or score > best[0]:
                best = (score, x, y, float(h))
    return best


def flatten_plateau(relief, grid_m, cx, cy, radius, h):
    g = relief.shape[0]
    r_out = radius + 60
    i0, i1 = max(0, int((cy - r_out) / grid_m)), min(g, int((cy + r_out) / grid_m) + 2)
    j0, j1 = max(0, int((cx - r_out) / grid_m)), min(g, int((cx + r_out) / grid_m) + 2)
    yy = (np.arange(i0, i1) * grid_m)[:, None]
    xx = (np.arange(j0, j1) * grid_m)[None, :]
    d = np.hypot(xx - cx, yy - cy)
    s = smoothstep(radius + 6, r_out, d)
    view = relief[i0:i1, j0:j1]
    view[:] = np.where(d <= radius + 6, h, np.where(view > 0, h + (view - h) * s, view * s + h * (1 - s) * (1 - s)))


def hillside_city(ctx, spec, site):
    """Visual city on a flattened relief plateau, reached by a viaduct."""
    _, cx, cy, h = site
    style = spec["style"]
    pal = PALETTES[style]
    rng = ctx.rng
    r = spec["r"]
    ctx.paint_disc(S_PAVE, cx, cy, r, only_ground=False)
    ctx.paint_disc(S_PLAZA, cx, cy, 14, only_ground=False)
    count = 0
    target = spec["count"]
    for _ in range(target * 30):
        a = rng.random() * math.tau
        rr = 16 + rng.random() * (r - 24)
        bx, by = cx + rr * math.cos(a), cy + rr * math.sin(a)
        if style == "observatory":
            kind = K_DOME if count % 3 == 0 else K_BLOCK
            w = dd = int(rng.integers(5, 9)) * 2
            bh = 8 if kind == K_DOME else 5 + rng.random() * 8
            win = W_WHITE
        else:
            kind = K_HOUSE if rng.random() < 0.55 else K_BLOCK
            w = int(rng.integers(4, 8)) * 2
            dd = int(rng.integers(4, 7)) * 2
            bh = (5 + rng.random() * 4) if kind == K_HOUSE else (8 + rng.random() * 14)
            win = W_WARM
        rect = (bx - w / 2, by - dd / 2, w, dd)
        if any(_overlap(rect, (b[0], b[1], b[2], b[3]), 3) for b in ctx.buildings[-count:] if count):
            continue
        ctx.building(*rect, bh, kind, pal[int(rng.integers(len(pal)))], win, 0.5,
                     door=_door_towards(bx, by, cx, cy), z=h, solid=False)
        count += 1
        if count >= target:
            break
    for k in range(int(r / 6)):
        a = k / int(r / 6) * math.tau
        ctx.prop(P_LAMP, cx + (r - 2) * math.cos(a), cy + (r - 2) * math.sin(a), h)
    if style == "observatory":
        ctx.prop(P_ANTENNA, cx, cy, h, 0.0, 3.0)
    else:
        for k in range(6):
            a = rng.random() * math.tau
            ctx.prop(P_STALL, cx + 10 * math.cos(a), cy + 10 * math.sin(a), h, a)
    # Viaduct: from the plateau rim down to the nearest open lowland.
    best = None
    for k in range(32):
        a = k / 32 * math.tau
        for dist in range(int(r) + 10, int(r) + 1200, 8):
            x, y = cx + dist * math.cos(a), cy + dist * math.sin(a)
            i, j = int(y // BLOCK), int(x // BLOCK)
            if not (0 <= i < ctx.b and 0 <= j < ctx.b):
                break
            c = ctx.classes[i, j]
            if c == WATER:
                break
            if c == GROUND and ctx.ground_fraction(x - 12, y - 12, 24, 24) > 0.95:
                if best is None or dist < best[0]:
                    best = (dist, a)
                break
    if best is not None:
        dist, a = best
        end = dist + 24
        pts = []
        n = max(2, int((end - r + 4) / 8))
        for k in range(n + 1):
            s = k / n
            d = (r - 4) + s * (end - r + 4)
            x, y = cx + d * math.cos(a), cy + d * math.sin(a)
            z = max(h * (1 - s) ** 1.15, ctx.height(x, y) + 0.4 if s < 0.97 else 0.0)
            pts.append([round(x, 2), round(y, 2), round(z if s < 1 else 0.05, 2)])
        ctx.decks.append({"w": 9.0, "pts": pts, "style": style})
        ctx.paint_road([(p[0], p[1]) for p in pts[-4:]], 4.5)
        ctx.nodes.append((pts[-1][0], pts[-1][1], spec["name"]))
    ctx.cities.append({"id": spec["id"], "name": spec["name"], "style": style, "x": round(cx), "y": round(cy),
                       "r": r, "base": round(h, 1), "buildings": count})
    ctx.log(f"  {spec['name']}: hillside {count} buildings at {h:.0f} m")


def _overlap(a, b, gap):
    return not (a[0] + a[2] + gap <= b[0] or b[0] + b[2] + gap <= a[0] or a[1] + a[3] + gap <= b[1] or b[1] + b[3] + gap <= a[1])


# ------------------------------------------------------------------ ground cities

def grid_blocks(ctx, cx, cy, radius, block, street, wobble_seed):
    """Blocks of a street grid around (cx, cy) that fall on open ground."""
    ox = int(round(cx / 2)) * 2
    oy = int(round(cy / 2)) * 2
    n = int(radius / block) + 1
    rng = np.random.default_rng(wobble_seed)
    lobes = rng.random(6) * 0.35
    phase = rng.random() * math.tau
    blocks = []
    for bi in range(-n, n + 1):
        for bj in range(-n, n + 1):
            x0 = ox + bj * block - block / 2
            y0 = oy + bi * block - block / 2
            mx, my = x0 + block / 2, y0 + block / 2
            ang = math.atan2(my - cy, mx - cx)
            reach = radius * (1 - 0.25 + sum(lobes[k] * math.cos((k + 1) * ang + phase * (k + 1)) for k in range(3)) * 0.6 + 0.25)
            dist = math.hypot(mx - cx, my - cy)
            if dist > reach:
                continue
            if ctx.ground_fraction(x0 + street / 2, y0 + street / 2, block - street, block - street) < 0.7:
                continue
            blocks.append({"x0": x0, "y0": y0, "bi": bi, "bj": bj, "t": dist / max(reach, 1.0)})
    return blocks


def lay_streets(ctx, blocks, block, street):
    have = {(b["bi"], b["bj"]) for b in blocks}
    half = street / 2
    for b in blocks:
        x0, y0 = b["x0"], b["y0"]
        ctx.paint(S_PAVE, x0 + half, y0 + half, block - street, block - street)
        ctx.city_mask[ctx.ix(x0, y0, block, block)[0]:ctx.ix(x0, y0, block, block)[1],
                      ctx.ix(x0, y0, block, block)[2]:ctx.ix(x0, y0, block, block)[3]] = True
        # Street on the north and west side of every block, east/south on the rim.
        ctx.paint_road([(x0 - half, y0), (x0 + block + half, y0)], half)
        ctx.paint_road([(x0, y0 - half), (x0, y0 + block + half)], half)
        if (b["bi"] + 1, b["bj"]) not in have:
            ctx.paint_road([(x0 - half, y0 + block), (x0 + block + half, y0 + block)], half)
        if (b["bi"], b["bj"] + 1) not in have:
            ctx.paint_road([(x0 + block, y0 - half), (x0 + block, y0 + block + half)], half)


def street_lamps(ctx, blocks, block, street, z=0.0, every=2):
    for k, b in enumerate(blocks):
        if k % every:
            continue
        inset = street / 2 + 1.2
        for (px, py) in ((b["x0"] + inset, b["y0"] + inset), (b["x0"] + block - inset, b["y0"] + block / 2)):
            i, j = int(py // BLOCK), int(px // BLOCK)
            if 0 <= i < ctx.b and 0 <= j < ctx.b and ctx.classes[i, j] == GROUND:
                ctx.prop(P_LAMP, px, py, z)


def parked_cars(ctx, blocks, block, street, chance):
    rng = ctx.rng
    for b in blocks:
        if rng.random() > chance:
            continue
        # Kerbside on the block's north street, facing along it.
        x = b["x0"] + 8 + rng.random() * (block - 20)
        y = b["y0"] - street / 2 + 1
        ctx.building(x, y - 1, 4, 2, 1.5, K_CAR, int(rng.choice([0xD94A4A, 0x4A7AD9, 0xE8E8E8, 0x2E2E36, 0xE0B040, 0x50B080])),
                     W_DIM, 0.0, door=0, margin=1)


def subdivide_lots(b, block, street, setback, rng, splits):
    """Lots inside a block: 1, 2 or 4 parcels."""
    x0 = b["x0"] + street / 2 + setback
    y0 = b["y0"] + street / 2 + setback
    inner = block - street - 2 * setback
    k = splits
    if k == 1:
        return [(x0, y0, inner, inner, 0)]
    if k == 2:
        half = (inner - 4) / 2
        if rng.random() < 0.5:
            return [(x0, y0, half, inner, 3), (x0 + half + 4, y0, half, inner, 1)]
        return [(x0, y0, inner, half, 0), (x0, y0 + half + 4, inner, half, 2)]
    half = (inner - 4) / 2
    return [(x0, y0, half, half, 0), (x0 + half + 4, y0, half, half, 1),
            (x0, y0 + half + 4, half, half, 3), (x0 + half + 4, y0 + half + 4, half, half, 2)]


def city_neon_core(ctx, spec, cx, cy):
    rng = ctx.rng
    pal = PALETTES["neon_core"]
    block, street = 60, 12
    blocks = grid_blocks(ctx, cx, cy, spec["r"], block, street, int(rng.integers(1 << 30)))
    lay_streets(ctx, blocks, block, street)
    centre = min(blocks, key=lambda b: b["t"]) if blocks else None
    count = 0
    for b in blocks:
        if b is centre:
            ctx.paint(S_PLAZA, b["x0"] + 6, b["y0"] + 6, block - 12, block - 12)
            px, py = b["x0"] + block / 2, b["y0"] + block / 2
            ctx.prop(P_HOLO, px, py, 0.0, 0.0, 2.0)
            for k in range(8):
                a = k / 8 * math.tau
                ctx.prop(P_TREE, px + 17 * math.cos(a), py + 17 * math.sin(a), 0.0, a, 1.0)
                ctx.prop(P_BENCH, px + 11 * math.cos(a + 0.4), py + 11 * math.sin(a + 0.4), 0.0, a + 0.4 + math.pi / 2)
            continue
        if rng.random() < 0.08:
            ctx.paint(S_PARK, b["x0"] + 6, b["y0"] + 6, block - 12, block - 12)
            for _ in range(10):
                ctx.prop(P_TREE, b["x0"] + 10 + rng.random() * (block - 20), b["y0"] + 10 + rng.random() * (block - 20), 0, rng.random() * 6, 0.8 + rng.random() * 0.5)
            continue
        splits = 1 if b["t"] < 0.3 and rng.random() < 0.6 else int(rng.choice([2, 4, 4]))
        for (x0, y0, w, d, door) in subdivide_lots(b, block, street, 2, rng, splits):
            ww = w - int(rng.integers(0, 3)) * 2
            dd = d - int(rng.integers(0, 3)) * 2
            centre_k = max(0.0, 1 - b["t"])
            h = (10 + 62 * centre_k ** 1.6) * (0.55 + rng.random() * 0.6)
            kind = K_GLASS if (h > 36 and rng.random() < 0.4) else K_TOWER
            if ctx.building(x0 + (w - ww) / 2, y0 + (d - dd) / 2, ww, dd, h, kind, pal[int(rng.integers(len(pal)))],
                            W_CYAN if rng.random() < 0.7 else W_PINK, 0.28 + rng.random() * 0.25, door=door):
                count += 1
                if h > 30 and rng.random() < 0.3:
                    ctx.prop(P_SIGN, x0 + w / 2, y0 + d / 2, h, rng.random() * math.tau, 1.0 + rng.random())
    street_lamps(ctx, blocks, block, street)
    parked_cars(ctx, blocks, block, street, 0.5)
    _elevated_avenue(ctx, blocks, block, cx, cy)
    return count


def _elevated_avenue(ctx, blocks, block, cx, cy):
    """Elevated highway over the city's central east-west street (pillars are solid)."""
    rows = {}
    for b in blocks:
        rows.setdefault(b["bi"], []).append(b)
    if not rows:
        return
    bi = min(rows, key=lambda r: abs(r))
    row = sorted(rows[bi], key=lambda b: b["bj"])
    y = row[0]["y0"]
    x_start, x_end = row[0]["x0"] - 20, row[-1]["x0"] + block + 20
    pts = [[round(x, 1), y, 8.0] for x in np.arange(x_start, x_end + 1, 12)]
    pts[0][2] = pts[-1][2] = 0.6
    if len(pts) > 4:
        pts[1][2] = pts[-2][2] = 4.5
    ctx.decks.append({"w": 10.0, "pts": pts, "style": "neon_core"})
    for p in pts[2:-2:2]:
        ctx.building(p[0] - 1, p[1] - 1, 2, 2, 8.0, K_PILLAR, 0x5B5F70, W_DIM, 0.0, margin=0)


def city_harbor(ctx, spec, cx, cy):
    rng = ctx.rng
    pal = PALETTES["harbor"]
    block, street = 56, 12
    blocks = grid_blocks(ctx, cx, cy, spec["r"], block, street, int(rng.integers(1 << 30)))
    lay_streets(ctx, blocks, block, street)
    count = 0
    for b in blocks:
        x0 = b["x0"] + street / 2 + 2
        y0 = b["y0"] + street / 2 + 2
        inner = block - street - 4
        roll = rng.random()
        if roll < 0.55:
            horizontal = rng.random() < 0.5
            w, d = (inner, 18) if horizontal else (18, inner)
            if ctx.building(x0, y0, w, d, 9 + rng.random() * 4, K_WAREHOUSE, pal[int(rng.integers(len(pal)))], W_WARM, 0.2,
                            door=2 if horizontal else 1):
                count += 1
            # Container rows on the rest of the block.
            for k in range(3):
                cxp = x0 + (0 if horizontal else 24 + k * 6)
                cyp = y0 + (24 + k * 6 if horizontal else 0)
                if ctx.building(cxp, cyp, 12 if horizontal else 2, 2 if horizontal else 12, 2.6 * int(rng.integers(1, 4)),
                                K_CONTAINER, int(rng.choice([0xC0392B, 0x2471A3, 0x239B56, 0xD68910, 0x7D3C98])), W_DIM, 0.0, margin=1):
                    count += 1
        elif roll < 0.8:
            for (lx, ly, w, d, door) in subdivide_lots(b, block, street, 3, rng, 4):
                if ctx.building(lx, ly, w, d, 6 + rng.random() * 10, K_BLOCK, pal[int(rng.integers(len(pal)))], W_WARM, 0.4, door=door):
                    count += 1
        else:
            ctx.paint(S_DIRT, x0, y0, inner, inner)
            ctx.prop(P_CRANE, x0 + inner / 2, y0 + inner / 2, 0.0, rng.random() * math.tau, 1.0)
    street_lamps(ctx, blocks, block, street)
    parked_cars(ctx, blocks, block, street, 0.3)
    # Lighthouse and cranes on the waterfront nearest to the centre.
    shore = _nearest_shore(ctx, cx, cy, spec["r"] + 160)
    if shore:
        ctx.prop(P_LIGHTHOUSE, shore[0], shore[1], 0.0, 0.0, 1.0)
        ctx.reserve(shore[0] - 4, shore[1] - 4, 8, 8)
    return count


def _nearest_shore(ctx, cx, cy, reach):
    best = None
    for k in range(48):
        a = k / 48 * math.tau
        for d in range(10, int(reach), 6):
            x, y = cx + d * math.cos(a), cy + d * math.sin(a)
            i, j = int(y // BLOCK), int(x // BLOCK)
            if not (0 <= i < ctx.b and 0 <= j < ctx.b):
                break
            c = ctx.classes[i, j]
            if c == WALL:
                break
            if c == WATER:
                lx, ly = cx + (d - 8) * math.cos(a), cy + (d - 8) * math.sin(a)
                li, lj = int(ly // BLOCK), int(lx // BLOCK)
                if ctx.classes[li, lj] == GROUND and not ctx.reserved[li, lj] and (best is None or d < best[2]):
                    best = (lx, ly, d)
                break
    return best


def city_riverside(ctx, spec, cx, cy):
    rng = ctx.rng
    pal = PALETTES["riverside"]
    block, street = 44, 10
    blocks = grid_blocks(ctx, cx, cy, spec["r"], block, street, int(rng.integers(1 << 30)))
    lay_streets(ctx, blocks, block, street)
    count = 0
    for b in blocks:
        if rng.random() < 0.1:
            ctx.paint(S_PARK, b["x0"] + 5, b["y0"] + 5, block - 10, block - 10)
            for _ in range(6):
                ctx.prop(P_TREE, b["x0"] + 9 + rng.random() * (block - 18), b["y0"] + 9 + rng.random() * (block - 18), 0, rng.random() * 6, 0.9)
            ctx.prop(P_BENCH, b["x0"] + block / 2, b["y0"] + block / 2, 0, rng.random() * 6)
            continue
        for (x0, y0, w, d, door) in subdivide_lots(b, block, street, 2, rng, int(rng.choice([2, 4]))):
            h = (10 + 22 * (1 - b["t"])) * (0.6 + rng.random() * 0.6)
            if ctx.building(x0, y0, w, d, h, K_BLOCK, pal[int(rng.integers(len(pal)))], W_WARM, 0.45 + rng.random() * 0.2, door=door):
                count += 1
                if rng.random() < 0.2:
                    ctx.prop(P_SIGN, x0 + w / 2, y0 + d / 2, h, rng.random() * math.tau, 0.8)
    street_lamps(ctx, blocks, block, street, every=1)
    parked_cars(ctx, blocks, block, street, 0.4)
    _promenade(ctx, cx, cy, spec["r"] + 40)
    return count


def _promenade(ctx, cx, cy, r):
    """Paved banks and lamps where the city meets water."""
    i0, i1, j0, j1 = ctx.ix(cx - r, cy - r, 2 * r, 2 * r)
    cls = ctx.classes[i0:i1, j0:j1]
    water = cls == WATER
    near = np.zeros_like(water)
    for d in range(1, 5):
        near[d:, :] |= water[:-d, :]
        near[:-d, :] |= water[d:, :]
        near[:, d:] |= water[:, :-d]
        near[:, :-d] |= water[:, d:]
    bank = near & (cls == GROUND)
    yy = (np.arange(i0, i1) + 0.5)[:, None] * BLOCK
    xx = (np.arange(j0, j1) + 0.5)[None, :] * BLOCK
    bank &= np.hypot(xx - cx, yy - cy) <= r
    ctx.surface[i0:i1, j0:j1][bank] = S_PAVE
    ii, jj = np.nonzero(bank)
    for k in range(0, len(ii), 14):
        ctx.prop(P_LAMP, (j0 + jj[k] + 0.5) * BLOCK, (i0 + ii[k] + 0.5) * BLOCK, 0.0)


def city_industrial(ctx, spec, cx, cy):
    rng = ctx.rng
    pal = PALETTES["industrial"]
    block, street = 84, 14
    blocks = grid_blocks(ctx, cx, cy, spec["r"], block, street, int(rng.integers(1 << 30)))
    lay_streets(ctx, blocks, block, street)
    count = 0
    for b in blocks:
        x0 = b["x0"] + street / 2 + 4
        y0 = b["y0"] + street / 2 + 4
        inner = block - street - 8
        ctx.paint(S_DIRT, x0 - 2, y0 - 2, inner + 4, inner + 4)
        w = int(rng.integers(16, 22)) * 2
        d = int(rng.integers(11, 16)) * 2
        if ctx.building(x0, y0, w, d, 11 + rng.random() * 7, K_FACTORY, pal[int(rng.integers(len(pal)))], W_DIM, 0.3, door=2):
            count += 1
        # Tanks along the free side, containers in the yard.
        for k in range(int(rng.integers(1, 4))):
            s = int(rng.integers(4, 6)) * 2
            if ctx.building(x0 + inner - s - k * (s + 4), y0 + inner - s, s, s, s * 1.1, K_TANK, 0xB8B8C0, W_DIM, 0.0):
                count += 1
        for k in range(int(rng.integers(0, 3))):
            if ctx.building(x0 + 2, y0 + d + 6 + k * 5, 12, 2, 2.6, K_CONTAINER,
                            int(rng.choice([0xC0392B, 0x2471A3, 0xD68910])), W_DIM, 0.0, margin=1):
                count += 1
    street_lamps(ctx, blocks, block, street, every=1)
    return count


def city_old_town(ctx, spec, cx, cy, style="old_town"):
    rng = ctx.rng
    pal = PALETTES[style]
    block, street = 30, 6
    blocks = grid_blocks(ctx, cx, cy, spec["r"], block, street, int(rng.integers(1 << 30)))
    have = {(b["bi"], b["bj"]) for b in blocks}
    for b in blocks:
        x0, y0 = b["x0"], b["y0"]
        ctx.paint(S_PAVE if style == "old_town" else S_NATURAL, x0 + 3, y0 + 3, block - 6, block - 6)
        i0, i1, j0, j1 = ctx.ix(x0, y0, block, block)
        ctx.city_mask[i0:i1, j0:j1] = True
        # Lanes are narrower and partly dirt.
        ctx.paint_road([(x0 - 3, y0), (x0 + block + 3, y0)], 2.6)
        ctx.paint_road([(x0, y0 - 3), (x0, y0 + block + 3)], 2.6)
        if (b["bi"] + 1, b["bj"]) not in have:
            ctx.paint_road([(x0 - 3, y0 + block), (x0 + block + 3, y0 + block)], 2.6)
        if (b["bi"], b["bj"] + 1) not in have:
            ctx.paint_road([(x0 + block, y0 - 3), (x0 + block, y0 + block + 3)], 2.6)
    count = 0
    target = spec["count"]
    for b in blocks:
        if count >= target:
            break
        if rng.random() < 0.12:
            ctx.paint(S_PARK, b["x0"] + 4, b["y0"] + 4, block - 8, block - 8)
            ctx.prop(P_TREE, b["x0"] + block / 2, b["y0"] + block / 2, 0, rng.random() * 6, 1.2)
            continue
        slots = [(b["x0"] + 4, b["y0"] + 4, 0), (b["x0"] + 16, b["y0"] + 4, 0), (b["x0"] + 4, b["y0"] + 16, 2), (b["x0"] + 16, b["y0"] + 16, 2)]
        for (x0, y0, door) in slots:
            if rng.random() < 0.2:
                continue
            w = int(rng.integers(4, 6)) * 2
            d = int(rng.integers(4, 6)) * 2
            jx, jy = int(rng.integers(-1, 2)) * 2, int(rng.integers(-1, 2)) * 2
            kind = K_HOUSE if rng.random() < 0.85 else K_SHOP
            if ctx.building(x0 + jx * 0.5, y0 + jy * 0.5, w, d, 4.5 + rng.random() * 3.5, kind, pal[int(rng.integers(len(pal)))],
                            W_WARM, 0.5, door=door, margin=1):
                count += 1
    for k, b in enumerate(blocks):
        if k % 3 == 0:
            ctx.prop(P_LAMP, b["x0"] + 1.5, b["y0"] + 1.5, 0.0)
    _fields_around(ctx, cx, cy, spec["r"])
    return count


def _fields_around(ctx, cx, cy, r):
    rng = ctx.rng
    for _ in range(14):
        a = rng.random() * math.tau
        d = r + 30 + rng.random() * 140
        w = int(rng.integers(12, 30)) * 2
        h = int(rng.integers(10, 22)) * 2
        x0, y0 = cx + d * math.cos(a) - w / 2, cy + d * math.sin(a) - h / 2
        if ctx.ground_fraction(x0, y0, w, h) > 0.97:
            ctx.paint(S_FIELD, x0, y0, w, h)
            ctx.reserve(x0, y0, w, h)


def city_ruins(ctx, spec, cx, cy):
    rng = ctx.rng
    pal = PALETTES["ruins"]
    block, street = 44, 10
    blocks = grid_blocks(ctx, cx, cy, spec["r"], block, street, int(rng.integers(1 << 30)))
    lay_streets(ctx, blocks, block, street)
    count = 0
    for b in blocks:
        ctx.paint(S_DIRT if rng.random() < 0.5 else S_ROCKY, b["x0"] + 5, b["y0"] + 5, block - 10, block - 10)
        for (x0, y0, w, d, door) in subdivide_lots(b, block, street, 3, rng, int(rng.choice([1, 2, 4]))):
            if rng.random() < 0.3:
                ctx.prop(P_ROCKS, x0 + w / 2, y0 + d / 2, 0, rng.random() * 6, 1.0 + rng.random())
                ctx.prop(P_BUSH, x0 + rng.random() * w, y0 + rng.random() * d, 0, rng.random() * 6, 1.0)
                continue
            if ctx.building(x0, y0, w, d, 4 + rng.random() * 18, K_RUIN, pal[int(rng.integers(len(pal)))], W_DIM, 0.06, door=door):
                count += 1
                for _ in range(2):
                    ctx.prop(P_BUSH, x0 - 1 + rng.random() * (w + 2), y0 - 1 + rng.random() * (d + 2), 0, rng.random() * 6, 0.8)
    for k, b in enumerate(blocks):
        if k % 2 == 0:
            ctx.prop(P_BARRIER, b["x0"] - 2, b["y0"] + block / 2, 0, math.pi / 2)
    return count


def city_outpost(ctx, spec, cx, cy):
    """Neon Gate: a ring of shops and stalls just outside the activity arena."""
    rng = ctx.rng
    pal = PALETTES["outpost"]
    sx, sy = ctx.spawn
    count = 0
    ring_r = ctx.arena / 2 + 60
    for k in range(40):
        a = k / 40 * math.tau + 0.04
        r = ring_r + (k % 2) * 26
        x, y = sx + r * math.cos(a), sy + r * math.sin(a)
        w = int(rng.integers(5, 8)) * 2
        d = int(rng.integers(5, 7)) * 2
        if ctx.building(x - w / 2, y - d / 2, w, d, 5 + rng.random() * 9, K_SHOP if rng.random() < 0.6 else K_BLOCK,
                        pal[int(rng.integers(len(pal)))], W_PINK if k % 3 else W_CYAN, 0.6, door=_door_towards(x, y, sx, sy), margin=3):
            count += 1
            if rng.random() < 0.5:
                ctx.prop(P_SIGN, x, y, 6 + rng.random() * 3, a + math.pi, 0.9)
    ring = [(sx + (ring_r - 18) * math.cos(a), sy + (ring_r - 18) * math.sin(a)) for a in np.linspace(0, math.tau, 73)]
    ctx.paint_road(ring, 4.0)
    for k in range(36):
        a = k / 36 * math.tau
        ctx.prop(P_LAMP, sx + (ring_r - 24) * math.cos(a), sy + (ring_r - 24) * math.sin(a), 0.0)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        ctx.prop(P_GATE, sx + (ring_r - 18) * math.cos(a), sy + (ring_r - 18) * math.sin(a), 0.0, a + math.pi / 2, 1.0)
    for k in range(10):
        a = rng.random() * math.tau
        ctx.prop(P_STALL, sx + (ring_r + 12) * math.cos(a), sy + (ring_r + 12) * math.sin(a), 0.0, a)
    return count


GROUND_BUILDERS = {
    "neon_core": city_neon_core,
    "harbor": city_harbor,
    "riverside": city_riverside,
    "industrial": city_industrial,
    "old_town": city_old_town,
    "village": lambda ctx, spec, cx, cy: city_old_town(ctx, spec, cx, cy, "village"),
    "ruins": city_ruins,
}


def choose_sites(ctx, specs, anchors_map):
    """Greedy site choice on an 8 m clearance field."""
    step = 8
    k = step // BLOCK
    n = ctx.b // k
    view = ctx.classes[:n * k, :n * k].reshape(n, k, n, k)
    open_cells = (view == GROUND).all(axis=(1, 3)) & ~ctx.reserved[:n * k, :n * k].reshape(n, k, n, k).any(axis=(1, 3))
    clear = manhattan_clearance(open_cells) * step / 1.25
    taken = []
    out = []
    for spec in specs:
        ax, ay = anchors_map[spec["id"]]
        best = None
        need = spec["r"] * 0.55
        ci0, ci1 = max(0, int((ay - 1600) / step)), min(n, int((ay + 1600) / step))
        cj0, cj1 = max(0, int((ax - 1600) / step)), min(n, int((ax + 1600) / step))
        sub = clear[ci0:ci1, cj0:cj1]
        ys, xs = np.nonzero(sub >= need)
        for y, x in zip(ys[::7], xs[::7]):
            px, py = (cj0 + x + 0.5) * step, (ci0 + y + 0.5) * step
            if any(math.hypot(px - tx, py - ty) < tr + spec["r"] + 260 for tx, ty, tr in taken):
                continue
            if math.hypot(px - ctx.spawn[0], py - ctx.spawn[1]) < ctx.arena + spec["r"] + 120:
                continue
            score = min(sub[y, x], spec["r"] * 1.2) - math.hypot(px - ax, py - ay) * 0.12
            if spec.get("coast"):
                score -= abs(sub[y, x] - spec["r"] * 0.7) * 1.5
            if best is None or score > best[0]:
                best = (score, px, py)
        if best is None:
            ctx.log(f"  no site for {spec['name']}")
            continue
        taken.append((best[1], best[2], spec["r"]))
        out.append((spec, best[1], best[2]))
    return out


# ------------------------------------------------------------------ roads

def route_roads(ctx, bridges):
    """A* road network on an 8 m grid between the city anchors (bridges are links)."""
    step = 8
    k = step // BLOCK
    n = ctx.b // k
    view = ctx.classes[:n * k, :n * k].reshape(n, k, n, k)
    ground = (view == GROUND).mean(axis=(1, 3))
    passable = ground >= 0.75
    cost = np.where(ground >= 0.999, 1.0, 1.6).astype(np.float32)
    links = {}
    for br in bridges:
        ends = []
        for sgn in (-1, 1):
            ex = br["x"] + br["dx"] * sgn * (br["length"] / 2 + 6)
            ey = br["y"] + br["dy"] * sgn * (br["length"] / 2 + 6)
            ends.append((int(ey // step), int(ex // step), ex, ey))
        (i1, j1, x1, y1), (i2, j2, x2, y2) = ends
        if 0 <= i1 < n and 0 <= j1 < n and 0 <= i2 < n and 0 <= j2 < n:
            length = br["length"] / step
            links.setdefault((i1, j1), []).append(((i2, j2), length, (x1, y1), (x2, y2)))
            links.setdefault((i2, j2), []).append(((i1, j1), length, (x2, y2), (x1, y1)))
            passable[i1, j1] = passable[i2, j2] = True
    on_road = np.zeros((n, n), dtype=bool)
    nodes = ctx.nodes
    # Minimum spanning tree over straight distances, plus a few loop edges.
    pairs = []
    m = len(nodes)
    for a in range(m):
        for b in range(a + 1, m):
            pairs.append((math.hypot(nodes[a][0] - nodes[b][0], nodes[a][1] - nodes[b][1]), a, b))
    pairs.sort()
    parent = list(range(m))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    edges = []
    extra = []
    for d, a, b in pairs:
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[ra] = rb
            edges.append((a, b))
        elif d < 2600 and len(extra) < max(3, m // 3):
            extra.append((a, b))
    roads = []
    for a, b in edges + extra:
        path = astar(passable, cost, on_road, links, nodes[a], nodes[b], step)
        if path is None:
            ctx.log(f"  no road {nodes[a][2]} -> {nodes[b][2]}")
            continue
        for seg in path:
            for (i, j) in seg["cells"]:
                on_road[i, j] = True
            pts = smooth_path(seg["pts"])
            ctx.paint_road(pts, 4.5)
            roads.append({"pts": [[round(x, 1), round(y, 1)] for x, y in pts], "w": 9.0})
    return roads


def astar(passable, cost, on_road, links, start, goal, step):
    n = passable.shape[0]
    si, sj = int(start[1] // step), int(start[0] // step)
    gi, gj = int(goal[1] // step), int(goal[0] // step)
    si, sj = _nearest_passable(passable, si, sj)
    gi, gj = _nearest_passable(passable, gi, gj)
    if si is None or gi is None:
        return None
    best = {(si, sj): 0.0}
    came = {}
    heap = [(0.0, 0.0, si, sj)]
    nbr = [(-1, 0, 1.0), (1, 0, 1.0), (0, -1, 1.0), (0, 1, 1.0), (-1, -1, 1.414), (-1, 1, 1.414), (1, -1, 1.414), (1, 1, 1.414)]
    found = False
    pops = 0
    while heap:
        f, g, i, j = heapq.heappop(heap)
        if g > best.get((i, j), 1e18) + 1e-9:
            continue
        pops += 1
        if (i, j) == (gi, gj):
            found = True
            break
        if pops > 900_000:
            break
        for di, dj, w in nbr:
            a, b = i + di, j + dj
            if not (0 <= a < n and 0 <= b < n) or not passable[a, b]:
                continue
            c = w * cost[a, b] * (0.55 if on_road[a, b] else 1.0)
            ng = g + c
            if ng < best.get((a, b), 1e18):
                best[(a, b)] = ng
                came[(a, b)] = (i, j, None)
                heapq.heappush(heap, (ng + 0.55 * math.hypot(a - gi, b - gj), ng, a, b))
        for (a, b), length, _, _ in links.get((i, j), ()):
            ng = g + length * 0.8
            if ng < best.get((a, b), 1e18):
                best[(a, b)] = ng
                came[(a, b)] = (i, j, "bridge")
                heapq.heappush(heap, (ng + 0.55 * math.hypot(a - gi, b - gj), ng, a, b))
    if not found:
        return None
    # Walk back, splitting the path at bridge links (the deck itself is the bridge).
    segs = [{"cells": [], "pts": []}]
    cur = (gi, gj)
    while True:
        segs[-1]["cells"].append(cur)
        segs[-1]["pts"].append(((cur[1] + 0.5) * step, (cur[0] + 0.5) * step))
        if cur == (si, sj):
            break
        pi, pj, via = came[cur]
        if via == "bridge":
            segs.append({"cells": [], "pts": []})
        cur = (pi, pj)
    return [s for s in segs if len(s["pts"]) >= 2]


def _nearest_passable(passable, i, j):
    n = passable.shape[0]
    for r in range(0, 40):
        for a in range(i - r, i + r + 1):
            for b in (j - r, j + r) if r else (j,):
                if 0 <= a < n and 0 <= b < n and passable[a, b]:
                    return a, b
        for b in range(j - r, j + r + 1):
            for a in (i - r, i + r):
                if 0 <= a < n and 0 <= b < n and passable[a, b]:
                    return a, b
    return None, None


def smooth_path(pts):
    """Douglas-Peucker then Chaikin: grid staircases become flowing roads."""
    if len(pts) < 3:
        return pts
    keep = _rdp(pts, 5.0)
    for _ in range(3):
        if len(keep) < 3:
            break
        out = [keep[0]]
        for (x1, y1), (x2, y2) in zip(keep[:-1], keep[1:]):
            out.append((0.75 * x1 + 0.25 * x2, 0.75 * y1 + 0.25 * y2))
            out.append((0.25 * x1 + 0.75 * x2, 0.25 * y1 + 0.75 * y2))
        out.append(keep[-1])
        keep = out
    return keep


def _rdp(pts, eps):
    if len(pts) < 3:
        return list(pts)
    (x1, y1), (x2, y2) = pts[0], pts[-1]
    vx, vy = x2 - x1, y2 - y1
    ll = math.hypot(vx, vy) or 1.0
    worst, idx = 0.0, 0
    for k in range(1, len(pts) - 1):
        d = abs((pts[k][0] - x1) * vy - (pts[k][1] - y1) * vx) / ll
        if d > worst:
            worst, idx = d, k
    if worst <= eps:
        return [pts[0], pts[-1]]
    return _rdp(pts[:idx + 1], eps)[:-1] + _rdp(pts[idx:], eps)


# ------------------------------------------------------------------ cover rocks

def scatter_outcrops(ctx, rel_b_of, count, fbm, seed):
    """Walkable mounds on open lowland. The summit stays at the rolled height
    `h`; the skirt is a smoothstep long enough that its steepest slope is
    about 0.34, so a player can walk up. They are ground, not walls.
    Highlands and mountains are untouched. Never on roads, cities, painted
    ground or the activity arena. `rel_b_of`, `fbm` and `seed` stay in the
    signature so the bake call does not change."""
    del rel_b_of, fbm, seed
    rng = ctx.rng
    g = ctx.mounds.shape[0]
    gm = ctx.grid_m
    placed = 0
    tries = 0
    sx, sy = ctx.spawn
    # 1.5 is the maximum derivative of smoothstep. The skirt is gentler than
    # this number because it is added onto ground that is already sloped;
    # the bake rejects a walkable 99.5th percentile above 0.45.
    max_slope = 0.20
    while placed < count and tries < count * 40:
        tries += 1
        x = 400 + rng.random() * (ctx.size - 800)
        y = 400 + rng.random() * (ctx.size - 800)
        if math.hypot(x - sx, y - sy) < ctx.arena * 0.75 + 60:
            continue
        r = 5 + rng.random() ** 2 * 18
        h = 4 + rng.random() * 10 * (r / 23) + rng.random() * 3
        cap = r * 0.30
        skirt = 1.5 * h / max_slope
        toe = cap + skirt
        reach = toe * 1.18 + 4.0
        if not ctx.free(x - reach, y - reach, 2 * reach, 2 * reach, 0):
            continue
        i0, i1, j0, j1 = ctx.ix(x - reach, y - reach, 2 * reach, 2 * reach)
        if i1 <= i0 or j1 <= j0:
            continue
        if ctx.road[i0:i1, j0:j1].max() > 0.01 or ctx.city_mask[i0:i1, j0:j1].any() or ctx.surface[i0:i1, j0:j1].any():
            continue
        gi0 = max(0, int((y - reach) / gm))
        gi1 = min(g, int((y + reach) / gm) + 2)
        gj0 = max(0, int((x - reach) / gm))
        gj1 = min(g, int((x + reach) / gm) + 2)
        yy = (np.arange(gi0, gi1) * gm)[:, None]
        xx = (np.arange(gj0, gj1) * gm)[None, :]
        ang = np.arctan2(yy - y, xx - x)
        wob = 1.0 + 0.10 * np.sin(3 * ang + rng.random() * 6) + 0.06 * np.sin(5 * ang + rng.random() * 6)
        radius = toe * wob
        cap_r = cap * wob
        skirt_r = np.maximum(radius - cap_r, 1.0)
        d = np.hypot(xx - x, yy - y)
        t = np.clip((radius - d) / skirt_r, 0.0, 1.0)
        shape = (h * t * t * (3.0 - 2.0 * t)).astype(np.float32)
        view = ctx.mounds[gi0:gi1, gj0:gj1]
        np.maximum(view, shape, out=view)
        placed += 1
    return placed
