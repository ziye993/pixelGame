import bpy
import bmesh
import math
from mathutils import Vector, Euler

def purge():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.lights, bpy.data.cameras):
        for item in list(block):
            block.remove(item)

def mat(name, color, emission=None, strength=0.0, roughness=0.6, metallic=0.05):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*color[:3], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    if "Metallic" in bsdf.inputs:
        bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None and strength > 0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission[:3], 1.0)
            bsdf.inputs["Emission Strength"].default_value = strength
        elif "Emission" in bsdf.inputs:
            bsdf.inputs["Emission"].default_value = (*emission[:3], 1.0)
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = strength
    else:
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = 0.0
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    m.diffuse_color = (*color[:3], 1.0)
    return m

def collection(name):
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(c)
    return c

def empty(name, loc, col):
    o = bpy.data.objects.new(name, None)
    o.empty_display_size = 0.5
    o.location = Vector(loc)
    col.objects.link(o)
    return o

def box(name, size, loc, rot=(0,0,0), material=None, col=None, parent=None):
    mesh = bpy.data.meshes.new(name+"_M")
    obj = bpy.data.objects.new(name, mesh)
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0); bm.to_mesh(mesh); bm.free()
    obj.scale = Vector(size); obj.location = Vector(loc); obj.rotation_euler = Euler(rot)
    if material: obj.data.materials.append(material)
    col.objects.link(obj)
    if parent: obj.parent = parent
    return obj

def cyl(name, radius, depth, loc, rot=(0,0,0), material=None, col=None, parent=None, verts=10):
    mesh = bpy.data.meshes.new(name+"_M")
    obj = bpy.data.objects.new(name, mesh)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts, radius1=radius, radius2=radius, depth=depth)
    bm.to_mesh(mesh); bm.free()
    obj.location = Vector(loc); obj.rotation_euler = Euler(rot)
    if material: obj.data.materials.append(material)
    col.objects.link(obj)
    if parent: obj.parent = parent
    return obj

purge()
m = {
    "build_a": mat("Kit_BuildA", (0.22,0.28,0.38), roughness=0.65, metallic=0.1),
    "build_b": mat("Kit_BuildB", (0.34,0.22,0.36), roughness=0.6),
    "build_c": mat("Kit_BuildC", (0.18,0.30,0.28), roughness=0.7),
    "concrete": mat("Kit_Concrete", (0.40,0.42,0.44), roughness=0.88),
    "metal": mat("Kit_Metal", (0.45,0.48,0.52), roughness=0.35, metallic=0.8),
    "rust": mat("Kit_Rust", (0.42,0.18,0.08), roughness=0.82, metallic=0.25),
    "glass": mat("Kit_Glass", (0.25,0.45,0.58), roughness=0.2),
    "glass_lit": mat("Kit_GlassLit", (0.35,0.55,0.65), emission=(0.45,0.75,0.95), strength=0.25, roughness=0.25),
    "sign_cyan": mat("Kit_SignCyan", (0.10,0.55,0.60), emission=(0.20,0.95,0.95), strength=0.5),
    "sign_pink": mat("Kit_SignPink", (0.55,0.12,0.40), emission=(0.95,0.25,0.70), strength=0.5),
    "sign_amber": mat("Kit_SignAmber", (0.55,0.35,0.08), emission=(0.95,0.70,0.20), strength=0.45),
    "canopy": mat("Kit_Canopy", (0.85,0.35,0.65), roughness=0.55),
    "car_cyan": mat("Kit_CarCyan", (0.12,0.58,0.68), roughness=0.4, metallic=0.45),
    "car_pink": mat("Kit_CarPink", (0.62,0.14,0.32), roughness=0.42, metallic=0.4),
    "car_grey": mat("Kit_CarGrey", (0.28,0.30,0.34), roughness=0.5, metallic=0.35),
    "tire": mat("Kit_Tire", (0.05,0.05,0.06), roughness=0.95),
    "glass_dark": mat("Kit_GlassDark", (0.06,0.08,0.10), roughness=0.15),
    "cone": mat("Kit_Cone", (0.95,0.42,0.08), roughness=0.5),
    "bin": mat("Kit_Bin", (0.16,0.48,0.28), roughness=0.55),
    "barrier": mat("Kit_Barrier", (0.88,0.16,0.12), roughness=0.55),
    "hydrant": mat("Kit_Hydrant", (0.82,0.14,0.12), roughness=0.45, metallic=0.2),
    "lamp": mat("Kit_Lamp", (0.28,0.30,0.34), roughness=0.4, metallic=0.65),
    "lamp_glow": mat("Kit_LampGlow", (0.95,0.88,0.55), emission=(1.0,0.92,0.65), strength=1.2),
    "crate": mat("Kit_Crate", (0.48,0.30,0.14), roughness=0.75),
    "rubble": mat("Kit_Rubble", (0.32,0.30,0.28), roughness=0.95),
    "deck": mat("Kit_Deck", (0.18,0.22,0.28), roughness=0.45, metallic=0.55),
    "deck_edge": mat("Kit_DeckEdge", (0.08,0.45,0.55), emission=(0.15,0.85,0.95), strength=0.4, roughness=0.35, metallic=0.4),
    "pillar": mat("Kit_Pillar", (0.25,0.28,0.34), roughness=0.4, metallic=0.65),
    "asphalt": mat("Kit_Asphalt", (0.10,0.12,0.16), roughness=0.92),
    "sidewalk": mat("Kit_Sidewalk", (0.32,0.36,0.42), roughness=0.85),
    "lane": mat("Kit_Lane", (0.95,0.88,0.35), roughness=0.45),
    "floor": mat("Kit_Floor", (0.15,0.16,0.18), roughness=0.9),
}

kit = collection("00_Kit_Library")
# ground plate on the LEFT side for the kit shelf
box("Kit_Floor", (70, 40, 0.3), (-80, 0, -0.2), material=m["floor"], col=kit)

# ---- helpers for kit pieces (first-pass readable style) ----
def kit_building(name, loc, size, body, sign, col, floors=4, cols=4):
    root = empty(name, loc, col)
    sx, sy, sz = size
    box(f"{name}_Body", (sx,sy,sz), (0,0,sz/2), material=body, col=col, parent=root)
    box(f"{name}_Ledge", (sx+0.25,sy+0.25,0.22), (0,0,sz+0.08), material=m["concrete"], col=col, parent=root)
    box(f"{name}_AC", (1.1,0.85,0.65), (sx*0.18,-sy*0.12,sz+0.5), material=m["metal"], col=col, parent=root)
    face_y = -sy/2 - 0.08
    usable_w = sx - 1.0
    cell_w = usable_w / cols
    cell_h = (sz - 1.8) / floors
    for r in range(floors):
        for c in range(cols):
            if (r+c) % 5 == 0: continue
            lx = -usable_w/2 + cell_w/2 + c*cell_w
            lz = 1.3 + cell_h/2 + r*cell_h
            gm = m["glass_lit"] if (r+c)%4==0 else m["glass"]
            box(f"{name}_W_{r}_{c}", (cell_w*0.5, 0.08, cell_h*0.48), (lx, face_y, lz), material=gm, col=col, parent=root)
    box(f"{name}_Door", (1.35,0.1,2.15), (0,face_y,1.12), material=m["metal"], col=col, parent=root)
    box(f"{name}_Canopy", (min(sx*0.7,4.2),0.9,0.12), (0,face_y-0.55,2.85), material=m["canopy"], col=col, parent=root)
    box(f"{name}_Sign", (min(3.2,sx*0.45),0.12,0.7), (0,face_y-0.12,3.55), material=sign, col=col, parent=root)
    return root

def kit_car(name, loc, body, col, crushed=False):
    root = empty(name, loc, col)
    h = 0.55 if crushed else 0.85
    box(f"{name}_Body", (4.1,1.75,h), (0,0,0.5 if crushed else 0.55), material=body, col=col, parent=root)
    box(f"{name}_Cabin", (1.95,1.65,0.35 if crushed else 0.68), (-0.15,0,0.78 if crushed else 1.12), material=m["glass_dark"], col=col, parent=root)
    if crushed:
        box(f"{name}_Dent", (1.15,1.55,0.32), (1.25,0.12,0.52), rot=(0.18,0.12,0.08), material=m["rust"], col=col, parent=root)
    else:
        box(f"{name}_Door", (1.05,0.08,0.65), (0.15,-1.0,0.68), rot=(0.35,0,0.25), material=m["rust"], col=col, parent=root)
    for i,(wx,side) in enumerate([(-1.25,-0.92),(1.05,-0.92),(-1.25,0.92),(1.05,0.92)]):
        cyl(f"{name}_W_{i}", 0.3, 0.26, (wx,side,0.3), rot=(math.pi/2,0,0), material=m["tire"], col=col, parent=root, verts=12)
    box(f"{name}_Bump", (0.32,1.55,0.22), (2.15,0.15,0.32), rot=(0,0.25,0.15), material=m["metal"], col=col, parent=root)
    return root

def kit_lamp(name, loc, col):
    root = empty(name, loc, col)
    cyl(f"{name}_Pole", 0.07, 4.0, (0,0,2.0), material=m["lamp"], col=col, parent=root, verts=10)
    box(f"{name}_Arm", (1.1,0.1,0.1), (0.45,0,3.95), material=m["lamp"], col=col, parent=root)
    box(f"{name}_Head", (0.5,0.32,0.16), (0.95,0,3.85), material=m["metal"], col=col, parent=root)
    box(f"{name}_Glow", (0.4,0.24,0.05), (0.95,0,3.76), material=m["lamp_glow"], col=col, parent=root)
    return root

# ========== LAYOUT ON THE LEFT (x ~ -100 .. -50) ==========
# Row 1: buildings
kit_building("Kit_Bld_A", (-100, 12, 0), (6.5,4.5,9.5), m["build_a"], m["sign_cyan"], kit, floors=5, cols=4)
kit_building("Kit_Bld_B", (-90, 12, 0), (5.5,4.0,7.0), m["build_b"], m["sign_pink"], kit, floors=4, cols=4)
kit_building("Kit_Bld_C", (-80, 12, 0), (7.0,4.8,11.0), m["build_c"], m["sign_amber"], kit, floors=6, cols=5)
kit_building("Kit_Bld_D", (-69, 12, 0), (5.0,4.2,6.5), m["build_a"], m["sign_cyan"], kit, floors=3, cols=3)

# Row 2: cars
kit_car("Kit_Car_Cyan", (-100, 0, 0), m["car_cyan"], kit, crushed=True)
kit_car("Kit_Car_Pink", (-92, 0, 0), m["car_pink"], kit, crushed=False)
kit_car("Kit_Car_Grey", (-84, 0, 0), m["car_grey"], kit, crushed=True)

# Row 3: street props
kit_lamp("Kit_Lamp", (-100, -8, 0), kit)
cyl("Kit_Cone", 0.17, 0.68, (-95, -8, 0.34), material=m["cone"], col=kit, verts=8)
box("Kit_ConeBase", (0.34,0.34,0.05), (-95,-8,0.03), material=m["concrete"], col=kit)
box("Kit_Barrier", (1.15,0.42,0.82), (-91,-8,0.42), material=m["barrier"], col=kit)
cyl("Kit_Bin", 0.27, 0.88, (-87,-8,0.48), material=m["bin"], col=kit, verts=10)
box("Kit_BinLid", (0.52,0.52,0.05), (-87,-8,0.95), material=m["metal"], col=kit)
cyl("Kit_Hydrant", 0.17, 0.52, (-83,-8,0.32), material=m["hydrant"], col=kit, verts=8)
box("Kit_Crate", (0.68,0.68,0.68), (-79,-8,0.38), material=m["crate"], col=kit)
box("Kit_Rubble", (1.35,0.85,0.32), (-74,-8,0.18), rot=(0.1,0.05,0.35), material=m["rubble"], col=kit)

# Row 4: road / skyway parts
box("Kit_RoadPiece", (8, 4, 0.15), (-96, -16, 0.08), material=m["asphalt"], col=kit)
box("Kit_SidewalkPiece", (8, 1.5, 0.2), (-96, -13.2, 0.1), material=m["sidewalk"], col=kit)
box("Kit_LaneMark", (1.4,0.18,0.04), (-96,-16,0.18), material=m["lane"], col=kit)
box("Kit_SkyDeck", (8, 3.5, 0.25), (-84, -16, 0.2), material=m["deck"], col=kit)
box("Kit_SkyEdge", (8, 0.2, 0.12), (-84, -14.2, 0.35), material=m["deck_edge"], col=kit)
cyl("Kit_Pillar", 0.55, 4.0, (-78, -16, 2.0), material=m["pillar"], col=kit, verts=8)

# Labels as empties for clarity
for name, loc in [
    ("LABEL_Buildings", (-100, 18, 0)),
    ("LABEL_Cars", (-100, 4, 0)),
    ("LABEL_Props", (-100, -5, 0)),
    ("LABEL_RoadParts", (-100, -12, 0)),
]:
    e = empty(name, loc, kit)
    e.empty_display_type = "PLAIN_AXES"
    e.empty_display_size = 1.2

# soft light + camera looking at kit shelf
world = bpy.context.scene.world or bpy.data.worlds.new("KitWorld")
bpy.context.scene.world = world
world.use_nodes = True
nt = world.node_tree
for n in list(nt.nodes): nt.nodes.remove(n)
out = nt.nodes.new("ShaderNodeOutputWorld"); bg = nt.nodes.new("ShaderNodeBackground")
bg.inputs["Color"].default_value = (0.08,0.09,0.12,1); bg.inputs["Strength"].default_value = 0.6
nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

data = bpy.data.lights.new("KitKeyD", type="AREA")
data.energy = 250; data.color = (1,0.95,0.9); data.size = 12
key = bpy.data.objects.new("KitKey", data); key.location = (-80, -25, 20)
key.rotation_euler = Euler((math.radians(50),0,0))
bpy.context.collection.objects.link(key)

cam_data = bpy.data.cameras.new("KitCam"); cam_data.lens = 35
cam = bpy.data.objects.new("KitCam", cam_data)
bpy.context.collection.objects.link(cam)
bpy.context.scene.camera = cam
cam.location = (-85, -32, 18)
cam.rotation_euler = (Vector((-85,0,3)) - cam.location).to_track_quat("-Z","Y").to_euler()

scene = bpy.context.scene
for engine in ("BLENDER_EEVEE_NEXT","BLENDER_EEVEE","CYCLES"):
    try: scene.render.engine = engine; break
    except TypeError: continue
scene.render.resolution_x = 1600; scene.render.resolution_y = 900
scene.render.image_settings.file_format = "PNG"
scene.view_settings.exposure = 0.15
out = r"C:\Users\ziye\Desktop\project\pixelGame\win\run\neon-street-block"
scene.render.filepath = out + r"\kit_shelf"
bpy.ops.render.render(write_still=True)
blend = out + r"\kit_library.blend"
bpy.ops.wm.save_as_mainfile(filepath=blend)
print("KIT_READY", len(bpy.context.scene.objects), blend)
