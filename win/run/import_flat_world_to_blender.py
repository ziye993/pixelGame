"""Import the baked 10 km flat world into the open Blender scene.

Game axes: X and map-Y in metres, height up. Blender is Z-up, so map (x, y, h)
becomes (x, y, z). Heights stay in metres and match win/client/worlds/flat10k.
Terrain vertices are every 8 m (the bake is 4 m); buildings are the baked boxes.
"""
import json
import os
import struct
import time
import zlib

import bpy
import numpy as np
from mathutils import Vector

ROOT = r"C:\Users\ziye\Desktop\project\pixelGame\win\client\worlds\flat10k"
GRID_M = 4
STEP = 2  # 8 m between terrain vertices
T0 = time.time()

SURFACE_RGB = np.array([
    [58, 82, 62],     # 0 natural turf
    [78, 82, 102],    # 1 pavement
    [123, 120, 148],  # 2 plaza
    [59, 99, 64],     # 3 park
    [84, 71, 58],     # 4 dirt
    [89, 92, 51],     # 5 field
    [155, 143, 112],  # 6 sand
    [87, 84, 94],     # 7 rocky
    [41, 71, 32],     # 8 forest
], dtype=np.float32) / 255.0
WATER_RGB = np.array([0.13, 0.33, 0.42], dtype=np.float32)
ROAD_RGB = np.array([0.118, 0.122, 0.153], dtype=np.float32)
RELIEF_RGB = np.array([0.42, 0.40, 0.38], dtype=np.float32)
DECK_RGB = np.array([0.29, 0.30, 0.36], dtype=np.float32)


def read_png_gray(path):
    with open(path, "rb") as handle:
        data = handle.read()
    pos = 8
    idat = b""
    width = height = 0
    while pos < len(data):
        length = struct.unpack(">I", data[pos:pos + 4])[0]
        tag = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + length]
        if tag == b"IHDR":
            width, height = struct.unpack(">II", body[:8])
        elif tag == b"IDAT":
            idat += body
        pos += 12 + length
    raw = np.frombuffer(zlib.decompress(idat), dtype=np.uint8).reshape(height, width + 1)
    return raw[:, 1:]


def load_i16(path, scale):
    with open(path, "rb") as handle:
        data = handle.read()
    count = struct.unpack_from("<I", data, 8)[0]
    grid = np.frombuffer(data, dtype="<i2", count=count * count, offset=12).reshape(count, count)
    return grid.astype(np.float32) * scale


def fresh_collection():
    for obj in list(bpy.data.objects):
        if obj.name.startswith("FlatWorld"):
            mesh = obj.data if obj.type == "MESH" else None
            bpy.data.objects.remove(obj, do_unlink=True)
            if mesh is not None and mesh.users == 0:
                bpy.data.meshes.remove(mesh)
    old = bpy.data.collections.get("FlatWorld")
    if old is not None:
        bpy.data.collections.remove(old)
    collection = bpy.data.collections.new("FlatWorld")
    bpy.context.scene.collection.children.link(collection)
    return collection


def link(collection, obj):
    collection.objects.link(obj)
    for parent in obj.users_collection:
        if parent != collection:
            parent.objects.unlink(obj)


def grid_mesh(name, coords, colors):
    """coords, colors: (ny, nx, 3) / (ny, nx, 4) float32, row-major y then x."""
    ny, nx = coords.shape[:2]
    mesh = bpy.data.meshes.new(name)
    mesh.vertices.add(nx * ny)
    mesh.vertices.foreach_set("co", np.ascontiguousarray(coords, dtype=np.float32).ravel())
    nfaces = (nx - 1) * (ny - 1)
    mesh.loops.add(nfaces * 4)
    mesh.polygons.add(nfaces)
    starts = np.arange(nfaces, dtype=np.int32) * 4
    mesh.polygons.foreach_set("loop_start", starts)
    mesh.polygons.foreach_set("loop_total", np.full(nfaces, 4, dtype=np.int32))
    iy, ix = np.mgrid[0:ny - 1, 0:nx - 1]
    base = (iy * nx + ix).astype(np.int32).ravel()
    loops = np.empty((base.size, 4), dtype=np.int32)
    loops[:, 0] = base
    loops[:, 1] = base + 1
    loops[:, 2] = base + nx + 1
    loops[:, 3] = base + nx
    mesh.loops.foreach_set("vertex_index", np.ascontiguousarray(loops).ravel())
    mesh.update()
    mesh.validate(verbose=False)
    attr = mesh.color_attributes.new("Col", "BYTE_COLOR", "POINT")
    attr.data.foreach_set("color", np.ascontiguousarray(colors, dtype=np.float32).ravel())
    mesh.color_attributes.active_color = attr
    if hasattr(mesh, "shade_flat"):
        mesh.shade_flat()
    obj = bpy.data.objects.new(name, mesh)
    paint(mesh)
    return obj


def boxes_mesh(name, verts, faces, colors):
    """verts (n, 3), faces (m, 4) int, colors (n, 4) float."""
    mesh = bpy.data.meshes.new(name)
    count = verts.shape[0]
    mesh.vertices.add(count)
    mesh.vertices.foreach_set("co", np.ascontiguousarray(verts, dtype=np.float32).ravel())
    nfaces = faces.shape[0]
    mesh.loops.add(nfaces * 4)
    mesh.polygons.add(nfaces)
    mesh.polygons.foreach_set("loop_start", np.arange(nfaces, dtype=np.int32) * 4)
    mesh.polygons.foreach_set("loop_total", np.full(nfaces, 4, dtype=np.int32))
    mesh.loops.foreach_set("vertex_index", np.ascontiguousarray(faces, dtype=np.int32).ravel())
    mesh.update()
    mesh.validate(verbose=False)
    attr = mesh.color_attributes.new("Col", "BYTE_COLOR", "POINT")
    attr.data.foreach_set("color", np.ascontiguousarray(colors, dtype=np.float32).ravel())
    mesh.color_attributes.active_color = attr
    if hasattr(mesh, "shade_flat"):
        mesh.shade_flat()
    obj = bpy.data.objects.new(name, mesh)
    paint(mesh)
    return obj


def paint(mesh):
    mat = bpy.data.materials.get("FlatWorldVertex")
    if mat is None:
        mat = bpy.data.materials.new("FlatWorldVertex")
        mat.use_nodes = True
        tree = mat.node_tree
        bsdf = next(node for node in tree.nodes if node.type == "BSDF_PRINCIPLED")
        color = tree.nodes.new("ShaderNodeVertexColor")
        color.layer_name = "Col"
        tree.links.new(color.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.9
    mesh.materials.append(mat)


def build_terrain():
    heights = load_i16(os.path.join(ROOT, "heights.bin"), 0.1)[::STEP, ::STEP]
    ground = load_i16(os.path.join(ROOT, "ground.bin"), 0.01)[::STEP, ::STEP]
    surface = read_png_gray(os.path.join(ROOT, "surface.png"))
    roads = read_png_gray(os.path.join(ROOT, "roads.png"))
    ny, nx = heights.shape
    xs = (np.arange(nx, dtype=np.float32) * GRID_M * STEP)
    ys = (np.arange(ny, dtype=np.float32) * GRID_M * STEP)
    sx = np.clip((xs / 2).astype(np.int32), 0, surface.shape[1] - 1)
    sy = np.clip((ys / 2).astype(np.int32), 0, surface.shape[0] - 1)
    cls = surface[sy[:, None], sx[None, :]].astype(np.int32)
    cls = np.clip(cls, 0, SURFACE_RGB.shape[0] - 1)
    road = roads[sy[:, None], sx[None, :]].astype(np.float32) / 255.0
    rgb = SURFACE_RGB[cls]
    relief = (heights - ground) > 8.0
    rgb[relief] = RELIEF_RGB
    cover = np.clip((road - 0.22) / 0.4, 0.0, 1.0)[..., None]
    dry = heights > -0.15
    rgb = np.where(dry[..., None], rgb * (1.0 - cover) + ROAD_RGB * cover, rgb)
    rgb = np.where((~dry)[..., None], WATER_RGB, rgb)
    coords = np.empty((ny, nx, 3), dtype=np.float32)
    coords[:, :, 0] = xs[None, :]
    coords[:, :, 1] = ys[:, None]
    coords[:, :, 2] = heights
    colors = np.empty((ny, nx, 4), dtype=np.float32)
    colors[:, :, :3] = rgb
    colors[:, :, 3] = 1.0
    return grid_mesh("FlatWorldTerrain", coords, colors), float(heights.min()), float(heights.max())


def build_buildings():
    with open(os.path.join(ROOT, "cities.json"), "r", encoding="utf-8") as handle:
        doc = json.load(handle)
    rows = doc.get("buildings", [])
    if not rows:
        return None, doc, 0
    verts = np.empty((len(rows) * 8, 3), dtype=np.float32)
    colors = np.empty((len(rows) * 8, 4), dtype=np.float32)
    faces = np.empty((len(rows) * 6, 4), dtype=np.int32)
    quads = np.array([
        [0, 1, 5, 4],
        [1, 2, 6, 5],
        [2, 3, 7, 6],
        [3, 0, 4, 7],
        [4, 5, 6, 7],
        [0, 3, 2, 1],
    ], dtype=np.int32)
    for index, row in enumerate(rows):
        x, y, w, d, h, z = (float(row[i]) for i in range(6))
        cx, cy = x + w * 0.5, y + d * 0.5
        color = int(row[7]) & 0xFFFFFF
        rgb = np.array([
            ((color >> 16) & 255) / 255.0,
            ((color >> 8) & 255) / 255.0,
            (color & 255) / 255.0,
            1.0,
        ], dtype=np.float32)
        base = index * 8
        x0, x1 = cx - w * 0.5, cx + w * 0.5
        y0, y1 = cy - d * 0.5, cy + d * 0.5
        z1 = z + max(h, 0.2)
        corners = (
            (x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z),
            (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1),
        )
        for corner, point in enumerate(corners):
            verts[base + corner] = point
        colors[base:base + 8] = rgb
        faces[index * 6:(index + 1) * 6] = quads + base
    return boxes_mesh("FlatWorldBuildings", verts, faces, colors), doc, len(rows)


def build_decks(doc, collection):
    decks = doc.get("decks") or []
    slabs = []
    for deck in decks:
        pts = deck.get("pts") or []
        half = float(deck.get("w", 9.0)) * 0.5
        for a, b in zip(pts, pts[1:]):
            ax, ay, az = float(a[0]), float(a[1]), float(a[2])
            bx, by, bz = float(b[0]), float(b[1]), float(b[2])
            dx, dy = bx - ax, by - ay
            length = (dx * dx + dy * dy) ** 0.5
            if length < 0.5:
                continue
            px, py = -dy / length * half, dx / length * half
            # CCW when seen from above so the deck faces up.
            slabs.append((
                (ax + px, ay + py, az),
                (bx + px, by + py, bz),
                (bx - px, by - py, bz),
                (ax - px, ay - py, az),
            ))
    if not slabs:
        return 0
    verts = np.empty((len(slabs) * 4, 3), dtype=np.float32)
    colors = np.ones((len(slabs) * 4, 4), dtype=np.float32)
    colors[:, :3] = DECK_RGB
    faces = np.empty((len(slabs), 4), dtype=np.int32)
    for index, quad in enumerate(slabs):
        verts[index * 4:(index + 1) * 4] = quad
        faces[index] = [index * 4, index * 4 + 1, index * 4 + 2, index * 4 + 3]
    obj = boxes_mesh("FlatWorldDecks", verts, faces, colors)
    link(collection, obj)
    return len(slabs)


def add_labels(doc, collection):
    for city in doc.get("cities", []):
        curve = bpy.data.curves.new("FlatWorldLabel_" + city["name"], "FONT")
        curve.body = city["name"]
        curve.align_x = "CENTER"
        curve.align_y = "CENTER"
        curve.extrude = 0.02
        label = bpy.data.objects.new("FlatWorldLabel_" + city["name"], curve)
        label.location = (float(city["x"]), float(city["y"]), float(city.get("base", 0)) + 30.0)
        label.scale = (40.0, 40.0, 40.0)
        link(collection, label)
    spawn = doc.get("spawn")
    return len(doc.get("cities", []))


def frame(obj):
    scene = bpy.context.scene
    cam = scene.camera
    if cam is not None:
        cam.location = (5000.0, -1800.0, 3200.0)
        cam.data.clip_end = 80000.0
        cam.data.lens = 28.0
        for constraint in list(cam.constraints):
            if constraint.type == "TRACK_TO":
                cam.constraints.remove(constraint)
        track = cam.constraints.new("TRACK_TO")
        track.target = obj
        track.track_axis = "TRACK_NEGATIVE_Z"
        track.up_axis = "UP_Y"
    sun = next((item for item in scene.objects if item.type == "LIGHT"), None)
    if sun is not None:
        sun.data.type = "SUN"
        sun.data.energy = 3.0
        sun.rotation_euler = (0.9, 0.15, 0.6)
    world = scene.world
    if world is not None and world.use_nodes:
        background = next((node for node in world.node_tree.nodes if node.type == "BACKGROUND"), None)
        if background is not None:
            background.inputs[0].default_value = (0.53, 0.68, 0.84, 1.0)
            background.inputs[1].default_value = 0.6
    for window in bpy.context.window_manager.windows:
        for area in window.screen.areas:
            if area.type != "VIEW_3D":
                continue
            space = area.spaces.active
            space.clip_start = 0.5
            space.clip_end = 100000.0
            space.shading.type = "SOLID"
            try:
                space.shading.color_type = "VERTEX"
            except TypeError:
                print("color_type choices", [item.identifier for item in space.shading.bl_rna.properties["color_type"].enum_items])
            region = next((item for item in area.regions if item.type == "WINDOW"), None)
            if region is None:
                continue
            with bpy.context.temp_override(window=window, area=area, region=region):
                bpy.ops.object.select_all(action="DESELECT")
                obj.select_set(True)
                bpy.context.view_layer.objects.active = obj
                bpy.ops.view3d.view_selected(use_all_regions=False)


def main():
    collection = fresh_collection()
    terrain, low, high = build_terrain()
    link(collection, terrain)
    buildings, doc, count = build_buildings()
    if buildings is not None:
        link(collection, buildings)
    decks = build_decks(doc, collection)
    labels = add_labels(doc, collection)
    empty = bpy.data.objects.new("FlatWorldSpawn", None)
    empty.empty_display_type = "PLAIN_AXES"
    empty.empty_display_size = 80.0
    spawn = (doc.get("elevator") or {}).get("bottom")
    manifest_spawn = None
    manifest_path = os.path.join(ROOT, "manifest.json")
    with open(manifest_path, "r", encoding="utf-8") as handle:
        manifest_spawn = json.load(handle).get("spawn", [5000, 5000])
    empty.location = (float(manifest_spawn[0]), float(manifest_spawn[1]), 40.0)
    link(collection, empty)
    frame(terrain)
    print(
        "flat world imported: terrain %d verts, height %.1f..%.1f m, %d buildings, %d deck spans, %d city labels, %.1fs"
        % (len(terrain.data.vertices), low, high, count, decks, labels, time.time() - T0)
    )
    if spawn:
        print("lift bottom", spawn)


main()
