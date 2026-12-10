"""PixDog moon bake (P1 spike).

Turns the canonical moon description (win/assets/moon/world.json + stamps.json)
into permanent baked data the client loads as-is. Nothing here runs at game
runtime: the noise is evaluated once, here, and the result is stored.

Design: win/docs/36-SPHERICAL-MOON-WORLD-DESIGN.md (Option D, P1).

Run with any Python 3.10+ that has numpy, e.g. Blender's bundled one:

    D:/APP/blender/5.2/python/bin/python.exe -I win/tools/moon_bake/bake.py
    ... bake.py --check     # bake twice into temp dirs and require identical bytes

Outputs (win/client/moon/baked/):
    face_<f>.bin     MOONF1, cells N, int16 heights (quantum), u8 biome; (N+1)^2 each, row j-major
    vegetation.bin   MOONV1, count, records <BBHffff> face, type, 0, i, j, scale, yaw
    manifest.json    radius, grid, sites, per-file sha256, world_hash

Cube-sphere convention (must match client/moon/moon_geometry.gd exactly):
    face f has outward normal n, tangent a (grid i), tangent b (grid j), a x b = n.
    alpha = -pi/4 + i * (pi/2) / N ; dir = normalize(n + tan(alpha) a + tan(beta) b)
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

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
WIN = os.path.normpath(os.path.join(HERE, "..", ".."))
CANON = os.path.join(WIN, "assets", "moon")
OUT = os.path.join(WIN, "client", "moon", "baked")

FACES = [
    # normal, a (i), b (j)
    ((1, 0, 0), (0, 0, -1), (0, 1, 0)),
    ((-1, 0, 0), (0, 0, 1), (0, 1, 0)),
    ((0, 1, 0), (1, 0, 0), (0, 0, -1)),
    ((0, -1, 0), (1, 0, 0), (0, 0, 1)),
    ((0, 0, 1), (1, 0, 0), (0, 1, 0)),
    ((0, 0, -1), (-1, 0, 0), (0, 1, 0)),
]

BIOME_SEABED, BIOME_SAND, BIOME_GRASS, BIOME_FOREST, BIOME_ROCK, BIOME_PEAK, BIOME_PLAZA = range(7)
VEG_PINE, VEG_ROUND, VEG_ROCK = range(3)


# ---------------------------------------------------------------- noise

def _hash(ix, iy, iz, seed):
    h = (ix.astype(np.uint32) * np.uint32(0x8DA6B343)) ^ (iy.astype(np.uint32) * np.uint32(0xD8163841)) \
        ^ (iz.astype(np.uint32) * np.uint32(0xCB1AB31F)) ^ np.uint32(seed & 0xFFFFFFFF)
    h ^= h >> np.uint32(15)
    h *= np.uint32(0x2C1B3C6D)
    h ^= h >> np.uint32(12)
    h *= np.uint32(0x297A2D39)
    h ^= h >> np.uint32(15)
    return h.astype(np.float64) / 4294967296.0


def value_noise(p, seed):
    """3D value noise in [-1, 1], quintic fade. p: (..., 3) float64."""
    fl = np.floor(p)
    f = p - fl
    i = fl.astype(np.int64)
    u = f * f * f * (f * (f * 6 - 15) + 10)
    out = 0.0
    for dz in (0, 1):
        wz = u[..., 2] if dz else 1 - u[..., 2]
        for dy in (0, 1):
            wy = u[..., 1] if dy else 1 - u[..., 1]
            for dx in (0, 1):
                wx = u[..., 0] if dx else 1 - u[..., 0]
                out = out + wx * wy * wz * _hash(i[..., 0] + dx, i[..., 1] + dy, i[..., 2] + dz, seed)
    return out * 2 - 1


def fbm(p, octaves, seed):
    total, amp, norm = 0.0, 1.0, 0.0
    for o in range(octaves):
        total = total + amp * value_noise(p * (2.0 ** o), seed + o * 1013)
        norm += amp
        amp *= 0.5
    return total / norm


def ridged(p, octaves, seed):
    total, amp, norm = 0.0, 1.0, 0.0
    for o in range(octaves):
        n = 1 - np.abs(value_noise(p * (2.0 ** o), seed + o * 7919))
        total = total + amp * n * n
        norm += amp
        amp *= 0.5
    return total / norm


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- geometry

def face_dirs(face, n_cells):
    n, a, b = (np.array(v, dtype=np.float64) for v in FACES[face])
    k = np.arange(n_cells + 1, dtype=np.float64)
    ang = -math.pi / 4 + k * (math.pi / 2) / n_cells
    t = np.tan(ang)
    tj, ti = np.meshgrid(t, t, indexing="ij")  # [j, i]
    d = n + ti[..., None] * a + tj[..., None] * b
    return d / np.linalg.norm(d, axis=-1, keepdims=True)


def unit(v):
    v = np.array(v, dtype=np.float64)
    return v / np.linalg.norm(v)


def geodesic_m(dirs, centre, radius):
    return radius * np.arccos(np.clip(dirs @ centre, -1, 1))


# ---------------------------------------------------------------- bake

def height_field(dirs, world, stamps, radius):
    nz = world["noise"]
    seed = world["seed"]
    warp = np.stack([fbm(dirs * nz["warp_freq"] + o, 3, seed + 50 + k) for k, o in enumerate((0.0, 17.3, 41.9))], -1)
    wd = dirs + warp * nz["warp_amp"]
    continent = fbm(wd * nz["continent_freq"], nz["continent_octaves"], seed + 1) + nz["continent_bias"]
    hills = fbm(wd * nz["hill_freq"], nz["hill_octaves"], seed + 2)
    ridge = ridged(wd * nz["mountain_freq"], nz["mountain_octaves"], seed + 3)
    land = smoothstep(-0.05, 0.25, continent)
    highland = smoothstep(0.18, 0.55, continent)
    h = continent * 90.0 + hills * nz["hill_amp_m"] * (0.35 + land) + ridge ** 2.2 * highland * nz["mountain_amp_m"]
    # Oceans: anything with negative continent sinks toward ocean depth.
    h = np.where(continent < 0, np.minimum(h, -nz["ocean_depth_m"] * smoothstep(0.0, -0.25, continent) - 1.0), h)
    for m in stamps.get("mountains", []):
        d = geodesic_m(dirs, unit(m["dir"]), radius)
        shape = (1 - smoothstep(0, m["radius_m"], d)) ** 1.6
        h = h + shape * m["height_m"] * (0.55 + 0.45 * ridge)
    for lake in stamps.get("lakes", []):
        d = geodesic_m(dirs, unit(lake["dir"]), radius)
        bowl = 1 - smoothstep(lake["radius_m"] * 0.55, lake["radius_m"], d)
        h = h * (1 - bowl) + bowl * (-lake["depth_m"])
    # Thronefall-like stylisation: terraces with crisp risers, flat beaches.
    step = nz["terrace_step_m"]
    land_mask = h > nz["beach_m"]
    k = np.floor(h / step)
    frac = h / step - k
    terr = step * (k + smoothstep(nz["terrace_sharpness"], 1.0, frac))
    h = np.where(land_mask, np.maximum(terr, nz["beach_m"]), h)
    h = np.where((h > 0) & (h <= nz["beach_m"]), np.clip(h, 0.6, nz["beach_m"]), h)
    plaza = np.zeros(h.shape, dtype=bool)
    for p in stamps.get("plateaus", []):
        c = unit(p["dir"])
        d = geodesic_m(dirs, c, radius)
        # Exactly on the tangent plane at height_m: |x| along c = R + height.
        plane_h = (radius + p["height_m"]) / np.clip(dirs @ c, 1e-6, None) - radius
        w = smoothstep(p["radius_m"], p["radius_m"] + p["blend_m"], d)
        h = plane_h * (1 - w) + h * w
        plaza |= d <= p["radius_m"]
    return h, plaza


def biomes(h, plaza, dirs, world, seed):
    nz = world["noise"]
    jitter = fbm(dirs * 23.0, 2, seed + 9) * 10.0
    b = np.full(h.shape, BIOME_GRASS, dtype=np.uint8)
    b[h <= 0.0] = BIOME_SEABED
    b[(h > 0.0) & (h <= nz["beach_m"] + 0.2)] = BIOME_SAND
    forest = fbm(dirs * 11.0, 3, seed + 11) > 0.08
    b[(h > nz["beach_m"] + 0.2) & forest & (h < 70 + jitter)] = BIOME_FOREST
    b[h > 85 + jitter] = BIOME_ROCK
    b[h > 150 + jitter] = BIOME_PEAK
    b[plaza] = BIOME_PLAZA
    return b


def slope_cos(h, dirs, radius):
    p = dirs * (radius + h)[..., None]
    di = np.gradient(p, axis=1)
    dj = np.gradient(p, axis=0)
    nrm = np.cross(di, dj)
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
    return np.abs(np.sum(nrm * dirs, axis=-1))


def scatter(face, h, b, cos_up, world, seed):
    veg = world["vegetation"]
    n = h.shape[0] - 1
    jj, ii = np.meshgrid(np.arange(n + 1), np.arange(n + 1), indexing="ij")
    rnd = [_hash(ii, jj, np.full_like(ii, face), seed + 100 + k) for k in range(5)]
    ok = (cos_up >= veg["max_slope_cos"]) & (ii > 0) & (jj > 0) & (ii < n) & (jj < n)
    records = []
    choose = [
        (b == BIOME_FOREST, veg["forest_density"], None),
        (b == BIOME_GRASS, veg["grass_density"], None),
        ((b == BIOME_ROCK) | (b == BIOME_SAND), veg["rock_density"], VEG_ROCK),
    ]
    taken = np.zeros(h.shape, dtype=bool)
    for mask, density, kind in choose:
        sel = ok & mask & (rnd[0] < density) & ~taken
        taken |= sel
        for j, i in zip(*np.nonzero(sel)):
            r1, r2, r3, r4 = rnd[1][j, i], rnd[2][j, i], rnd[3][j, i], rnd[4][j, i]
            t = kind if kind is not None else (VEG_PINE if r1 < (0.7 if b[j, i] == BIOME_FOREST else 0.35) else VEG_ROUND)
            records.append((face, t, float(i) + (r2 - 0.5) * 0.6, float(j) + (r3 - 0.5) * 0.6,
                            0.75 + r4 * 0.6, r1 * math.tau))
    return records


def bake(out_dir: str) -> dict:
    with open(os.path.join(CANON, "world.json"), encoding="utf-8") as f:
        world = json.load(f)
    with open(os.path.join(CANON, "stamps.json"), encoding="utf-8") as f:
        stamps = json.load(f)
    radius = math.sqrt(world["surface_area_m2"] / (4 * math.pi))
    n_cells = world["cells_per_face"]
    quantum = world["height_quantum_m"]
    seed = world["seed"]
    os.makedirs(out_dir, exist_ok=True)
    files = {}
    vegetation = []
    stats = {"min_h": 1e9, "max_h": -1e9, "water_fraction": 0.0}
    for face in range(6):
        dirs = face_dirs(face, n_cells)
        h, plaza = height_field(dirs, world, stamps, radius)
        hq = np.clip(np.round(h / quantum), -32768, 32767).astype("<i2")
        hd = hq.astype(np.float64) * quantum  # what the client sees
        b = biomes(hd, plaza, dirs, world, seed)
        cos_up = slope_cos(hd, dirs, radius)
        vegetation += scatter(face, hd, b, cos_up, world, seed)
        stats["min_h"] = min(stats["min_h"], float(hd.min()))
        stats["max_h"] = max(stats["max_h"], float(hd.max()))
        stats["water_fraction"] += float((hd <= world["sea_level_m"]).mean()) / 6
        name = f"face_{face}.bin"
        with open(os.path.join(out_dir, name), "wb") as f:
            f.write(b"MOONF1" + struct.pack("<HI", 0, n_cells))
            f.write(hq.tobytes())
            f.write(b.astype(np.uint8).tobytes())
    with open(os.path.join(out_dir, "vegetation.bin"), "wb") as f:
        f.write(b"MOONV1" + struct.pack("<HI", 0, len(vegetation)))
        for rec in vegetation:
            f.write(struct.pack("<BBHffff", rec[0], rec[1], 0, rec[2], rec[3], rec[4], rec[5]))
    for name in sorted(os.listdir(out_dir)):
        if name.endswith(".bin"):
            with open(os.path.join(out_dir, name), "rb") as f:
                files[name] = {"sha256": hashlib.sha256(f.read()).hexdigest(), "bytes": os.path.getsize(os.path.join(out_dir, name))}
    world_hash = hashlib.sha256("".join(files[k]["sha256"] for k in sorted(files)).encode()).hexdigest()
    sites = []
    for p in stamps.get("plateaus", []):
        c = unit(p["dir"])
        sites.append({"id": p["id"], "kind": p["kind"], "dir": [round(float(x), 9) for x in c],
                      "radius_m": p["radius_m"], "height_m": p["height_m"]})
    manifest = {
        "format": 1,
        "world_version": world["version"],
        "radius_m": radius,
        "cells_per_face": n_cells,
        "chunk_cells": world["chunk_cells"],
        "height_quantum_m": quantum,
        "sea_level_m": world["sea_level_m"],
        "min_height_m": stats["min_h"],
        "max_height_m": stats["max_h"],
        "water_fraction": round(stats["water_fraction"], 4),
        "vegetation_count": len(vegetation),
        "sites": sites,
        "files": files,
        "world_hash": world_hash,
    }
    with open(os.path.join(out_dir, "manifest.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, indent=2, sort_keys=True)
        f.write("\n")
    return manifest


def size_report(manifest: dict) -> str:
    n = manifest["cells_per_face"]
    data = sum(v["bytes"] for v in manifest["files"].values())
    full_n = 1024  # 4 m target from the design doc
    full_data = 6 * (full_n + 1) ** 2 * 3
    # Rendered LOD0 mesh: 2 triangles per cell, 3 unshared flat-shaded verts, ~ (12 pos + 4 nrm + 4 col) bytes.
    lod0 = 6 * full_n * full_n * 2 * 3 * 20
    lods = lod0 * (1 + 0.25 + 0.0625)
    return (
        f"P1 bake: {n} cells/face ({manifest['radius_m'] * math.pi / 2 / n:.2f} m at face centre), "
        f"data {data / 1e6:.2f} MB, vegetation {manifest['vegetation_count']}, "
        f"heights {manifest['min_height_m']:.1f}..{manifest['max_height_m']:.1f} m, water {manifest['water_fraction'] * 100:.1f}%\n"
        f"Full-res extrapolation ({full_n} cells/face, ~4.3 m): canonical heights+biome {full_data / 1e6:.1f} MB; "
        f"flat-shaded mesh LOD0 {lod0 / 1e6:.0f} MB, all LODs {lods / 1e6:.0f} MB uncompressed "
        f"(meshed on load from baked data in P1, so only the canonical size ships)"
    )


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="bake twice into temp dirs, require identical output")
    args = ap.parse_args()
    if args.check:
        hashes = []
        for _ in range(2):
            tmp = tempfile.mkdtemp(prefix="moonbake_")
            try:
                hashes.append(bake(tmp)["world_hash"])
            finally:
                shutil.rmtree(tmp, ignore_errors=True)
        with open(os.path.join(OUT, "manifest.json"), encoding="utf-8") as f:
            committed = json.load(f)["world_hash"]
        ok = hashes[0] == hashes[1] == committed
        print(f"MOON_BAKE_DETERMINISM {'OK' if ok else 'FAIL'} {hashes[0]} {hashes[1]} baked={committed}")
        return 0 if ok else 1
    manifest = bake(OUT)
    print(size_report(manifest))
    print("world_hash", manifest["world_hash"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
