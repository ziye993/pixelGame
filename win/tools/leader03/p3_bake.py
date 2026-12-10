# Leader 03: UV-unwrap every low-poly mesh into one 2048 atlas and bake albedo + tangent normal from the Tripo high-poly.
#   blender -b <highpoly.blend> --python p3_bake.py -- <lowpoly.blend> <texture_dir> <out_baked.blend> [size]
# Hands carry their colours as a "Col" corner attribute (no high-poly counterpart) and are baked from it.
import bpy, sys, os, math, functools
print = functools.partial(print, flush=True)
sys.path.insert(0, os.path.dirname(__file__))
from p3_groups import GROUPS

a = sys.argv[sys.argv.index("--") + 1:]
lowpoly, texdir, out = a[0], a[1], a[2]
size = int(a[3]) if len(a) > 3 else 2048
os.makedirs(texdir, exist_ok=True)

with bpy.data.libraries.load(lowpoly, link=False) as (src, dst):
    dst.objects = [n for n in src.objects]
lpc = bpy.data.collections.new("LOWPOLY"); bpy.context.scene.collection.children.link(lpc)
for o in dst.objects:
    lpc.objects.link(o)
LP = [o for o in dst.objects if o.type == "MESH" and o.name.startswith("LP_")]
vl = bpy.context.view_layer

def only(objs, active):
    for o in vl.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    vl.objects.active = active

# hands: apply the subdivision so the bake and export see the final mesh
for o in LP:
    for m in list(o.modifiers):
        only([o], o); bpy.ops.object.modifier_apply(modifier=m.name)
# smooth shading before the bake: the tangent normal map is relative to these normals, and flat
# faces made the glTF exporter split every vertex (LP_body: 4 verts per quad)
for o in LP:
    o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
    o.data.update()

# ---- UVs: one multi-object smart project, face given more texels, packed together ----
# every mesh is a closed manifold shell (p3_rigid.py rebuilt the accessories), so one 60 deg smart project fits all
# except the hair: every spike breaks at 60 deg (1,069 islands); it is near-uniform brown, so a wide angle and a
# lower texel weight (TEXEL below) cost little detail
for grp, ang in (([o for o in LP if o.name != "LP_hair"], 60), ([o for o in LP if o.name == "LP_hair"], 80)):
    only(grp, grp[0])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(ang), island_margin=0.002, area_weight=0.0, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
import bmesh as _bm
for o in LP:
    b = _bm.new(); b.from_mesh(o.data); uvl = b.loops.layers.uv.active
    # count UV islands
    seen = set(); n = 0
    for f in b.faces:
        if f.index in seen: continue
        n += 1; st = [f]; seen.add(f.index)
        while st:
            c = st.pop()
            for e in c.edges:
                for g in e.link_faces:
                    if g.index in seen: continue
                    l1 = [l for l in c.loops if l.edge == e][0]; l2 = [l for l in g.loops if l.edge == e][0]
                    if (l1[uvl].uv - l2.link_loop_next[uvl].uv).length < 1e-6 and (l1.link_loop_next[uvl].uv - l2[uvl].uv).length < 1e-6:
                        seen.add(g.index); st.append(g)
    print("ISLANDS", o.name, n)
    b.free()
TEXEL = {"LP_head": 2.2, "LP_hair": 0.7, "LP_goggles": 1.4, "LP_hand_L": 0.8, "LP_hand_R": 0.8}
# smart_project normalises per island set; rescale UVs by sqrt(area ratio) so texel density is uniform, then boost.
import bmesh
dens = []
for o in LP:
    me = o.data; uv = me.uv_layers.active.data
    a3 = sum(p.area for p in me.polygons)
    a2 = 0.0
    for p in me.polygons:
        pts = [uv[i].uv for i in p.loop_indices]
        s = 0.0
        for i in range(len(pts)):
            x1, y1 = pts[i]; x2, y2 = pts[(i + 1) % len(pts)]; s += x1 * y2 - x2 * y1
        a2 += abs(s) / 2
    k = math.sqrt(a3 / max(a2, 1e-12)) * TEXEL.get(o.name, 1.0)
    for d in uv:
        d.uv = d.uv * k
    dens.append((o.name, round(k, 3)))
print("UVSCALE", dens)
only(LP, LP[0])
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.pack_islands(udim_source="CLOSEST_UDIM", rotate=True, scale=True, margin_method="FRACTION", margin=0.0025, shape_method="CONCAVE")
bpy.ops.object.mode_set(mode="OBJECT")

# ---- target images and one shared material ----
alb = bpy.data.images.new("L03_albedo", size, size, alpha=False); alb.generated_color = (0.2, 0.18, 0.22, 1)
nrm = bpy.data.images.new("L03_normal", size, size, alpha=False, float_buffer=False); nrm.generated_color = (0.5, 0.5, 1.0, 1)
nrm.colorspace_settings.name = "Non-Color"
# glTF occlusion-roughness-metallic: R = 1 (no AO), G = roughness, B = metallic
orm = bpy.data.images.new("L03_orm", size, size, alpha=False, float_buffer=False)
orm.colorspace_settings.name = "Non-Color"
mat = bpy.data.materials.new("L03_material"); mat.use_nodes = True
nt = mat.node_tree
bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = alb
nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
for o in LP:
    o.data.materials.clear(); o.data.materials.append(mat)

# hands: temporary material driven by the Col attribute, same bake target node
hmat = bpy.data.materials.new("L03_hand_tmp"); hmat.use_nodes = True
hb = next(n for n in hmat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
ca = hmat.node_tree.nodes.new("ShaderNodeVertexColor"); ca.layer_name = "Col"
hmat.node_tree.links.new(ca.outputs["Color"], hb.inputs["Base Color"])
htex = hmat.node_tree.nodes.new("ShaderNodeTexImage"); htex.image = alb

sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 4
bk = sc.render.bake
bk.use_selected_to_active = True
bk.cage_extrusion = 0.03
bk.max_ray_distance = 0.08
bk.margin = 6
bk.use_clear = False

HP = {
    "LP_body": GROUPS["BODY"], "LP_head": [5], "LP_hair": GROUPS["HAIR"], "LP_goggles": GROUPS["GOGGLES"],
    "LP_scarf": GROUPS["SCARF"], "LP_cape": GROUPS["CAPE"], "LP_belt_gear": GROUPS["BELT_GEAR"],
    "LP_thigh_gear": GROUPS["THIGH_GEAR"], "LP_knee_pads": GROUPS["KNEE_PADS"],
}
# v3 (p4_gear.py): one object per gear piece, LP_<group>_<part id>, baked from that part alone
for _o in list(bpy.data.objects):
    for _g in ("belt_gear", "thigh_gear", "knee_pads"):
        if _o.type == "MESH" and _o.name.startswith("LP_%s_" % _g) and _o.name.rsplit("_", 1)[1].isdigit():
            HP[_o.name] = [int(_o.name.rsplit("_", 1)[1])]
            HP.pop("LP_" + _g, None)
HP = {k: v for k, v in HP.items() if k in bpy.data.objects}

def set_target(img):
    for m in (mat, hmat):
        for n in m.node_tree.nodes:
            if n.type == "TEX_IMAGE":
                n.image = img; m.node_tree.nodes.active = n

# ---- miss handling ----
# Where the smoothed low-poly bridges a crease between high-poly parts, the inward ray finds nothing and the
# pixel keeps the fill colour (dark specks on the torso in milestone 1, 0.8% of the body's pixels).
# Every pass bakes into a SENTINEL fill with no margin; missed pixels are re-baked with a wide cage, then the
# rest are filled from their neighbours inside the UV islands; the margin is grown last.
import numpy as np
SENT = (1.0, 0.0, 1.0)
FALLBACK_CAGE, FALLBACK_RAY = 0.08, 0.25
# Off: the missed pixels sit over slots between high-poly parts, and the long second ray reached into the slots
# and sampled the parts' untextured inner walls (dark slashes on the shirt). Neighbour fill gives the surface colour.
USE_FALLBACK = False
MARGIN = 8
BG = {"albedo": (0.2, 0.18, 0.22), "normal": (0.5, 0.5, 1.0), "orm": (1.0, 0.85, 0.0)}


def px_get(img):
    a = np.empty(size * size * 4, np.float32); img.pixels.foreach_get(a)
    return a.reshape(size, size, 4)


def px_set(img, a):
    img.pixels.foreach_set(a.ravel()); img.update()


def is_sent(a):
    return (a[..., 0] > 0.995) & (a[..., 1] < 0.005) & (a[..., 2] > 0.995)


def grow(a, valid, region, iters):
    """Fill region pixels that are not valid with the mean of valid 8-neighbours, ring by ring."""
    for _ in range(iters):
        need = region & ~valid
        if not need.any():
            break
        p = np.pad(a[..., :3] * valid[..., None], ((1, 1), (1, 1), (0, 0)))
        v = np.pad(valid.astype(np.float32), 1)
        acc = np.zeros_like(a[..., :3]); cnt = np.zeros(valid.shape, np.float32)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dy or dx:
                    acc += p[1 + dy:1 + dy + size, 1 + dx:1 + dx + size]
                    cnt += v[1 + dy:1 + dy + size, 1 + dx:1 + dx + size]
        new = need & (cnt > 0)
        a[new, :3] = acc[new] / cnt[new][:, None]
        valid = valid | new
    return valid


# ---- pad the Tripo source textures ----
# Each part texture is black outside its UV islands. Faces the generator never saw (groove walls between shirt
# panels) and bilinear taps at island edges read that black, which baked as dark slashes on the shirt. Grow the
# island colours into the background first. Background = near-black pixels connected to the image border, so
# enclosed dark paint (pupils, the neck opening) is kept.
def pad_texture(im, rings=32):
    w, h = im.size
    a = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(a); a = a.reshape(h, w, 4)
    dark = a[..., :3].max(-1) < 0.03
    bgm = np.zeros_like(dark); bgm[0, :] = dark[0, :]; bgm[-1, :] = dark[-1, :]; bgm[:, 0] = dark[:, 0]; bgm[:, -1] = dark[:, -1]
    while True:  # flood fill through dark pixels from the border
        g = bgm.copy()
        g[1:] |= bgm[:-1]; g[:-1] |= bgm[1:]; g[:, 1:] |= bgm[:, :-1]; g[:, :-1] |= bgm[:, 1:]
        g &= dark
        if (g == bgm).all():
            break
        bgm = g
    valid = ~bgm
    global size
    keep = size; size = w  # grow() works on size x size arrays; part textures are square
    assert w == h, im.name
    valid = grow(a, valid, np.ones_like(valid), rings)
    size = keep
    a[~valid, :3] = a[valid, :3].mean(0)
    im.pixels.foreach_set(a.ravel()); im.update()
    return float(bgm.mean())


padded = {}
for o in bpy.data.objects:
    if o.name.startswith("HP_"):
        for slot in o.material_slots:
            if slot.material and slot.material.node_tree:
                for n in slot.material.node_tree.nodes:
                    if n.type == "TEX_IMAGE" and n.image and n.image.name not in padded:
                        padded[n.image.name] = pad_texture(n.image)
print("PADDED %d source textures, mean background %.1f%%" % (len(padded), 100 * sum(padded.values()) / max(len(padded), 1)))

# coverage: every low-poly island, emitted white from the meshes themselves
cov_img = bpy.data.images.new("L03_cov", size, size, alpha=False); cov_img.generated_color = (0, 0, 0, 1)
cmat = bpy.data.materials.new("L03_cov_tmp"); cmat.use_nodes = True
for n in list(cmat.node_tree.nodes):
    if n.type == "BSDF_PRINCIPLED":
        cmat.node_tree.nodes.remove(n)
em = cmat.node_tree.nodes.new("ShaderNodeEmission")
cmat.node_tree.links.new(em.outputs[0], next(n for n in cmat.node_tree.nodes if n.type == "OUTPUT_MATERIAL").inputs[0])
ct = cmat.node_tree.nodes.new("ShaderNodeTexImage"); ct.image = cov_img; cmat.node_tree.nodes.active = ct
for o in LP:
    o.data.materials[0] = cmat
only(LP, LP[0])
bpy.ops.object.bake(type="EMIT", use_selected_to_active=False, margin=0, use_clear=False)
for o in LP:
    o.data.materials[0] = mat
cov = px_get(cov_img)[..., 0] > 0.5
print("COVERAGE %.1f%% of the atlas" % (100.0 * cov.mean()))

# Surface response per Tripo part. The generator gives every part roughness 0.9 / metallic 0, so these are
# authored from the turnaround sheet: glass lenses, metal buckle and goggle clip, leather, skin, cloth.
SURFACE = {"glass": (0.15, 0.0), "metal": (0.35, 0.8), "skin": (0.55, 0.0), "hair": (0.6, 0.0),
           "leather": (0.6, 0.0), "pad": (0.45, 0.0), "sole": (0.85, 0.0), "cloth": (0.85, 0.0)}
PART_SURFACE = {28: "glass", 32: "glass", 46: "metal", 43: "metal", 5: "skin", 0: "hair", 2: "hair", 36: "hair",
                24: "leather", 7: "leather", 12: "leather", 37: "leather", 44: "leather", 16: "leather",
                19: "leather", 27: "leather", 48: "leather", 31: "leather", 21: "leather", 8: "leather",
                23: "leather", 18: "pad", 20: "pad", 11: "sole", 22: "sole"}
HAND_SURFACE = "leather"


def hp_base(o, rgb):
    """Override a high-poly part's base colour with a constant (its Tripo material is unique to the part).
    Switching slots to new emission materials crashed Cycles bakes here (segfault at the next bake), so the
    ORM and part-ID passes bake the plain diffuse-colour pass of these overrides instead."""
    for slot in o.material_slots:
        m = slot.material
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        for l in list(b.inputs["Base Color"].links):
            m.node_tree.links.remove(l)
        b.inputs["Base Color"].default_value = tuple(rgb) + (1,)
        b.inputs["Metallic"].default_value = 0.0


owners = {}
for o in bpy.data.objects:
    if o.name.startswith("HP_"):
        for slot in o.material_slots:
            assert owners.setdefault(slot.material.name, o.name) == o.name, "shared material " + slot.material.name
r, mtl = SURFACE[HAND_SURFACE]
HAND_ORM = bpy.data.materials.new("L03_orm_hand"); HAND_ORM.use_nodes = True
hb2 = next(n for n in HAND_ORM.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
hb2.inputs["Base Color"].default_value = (1.0, r, mtl, 1)
ht2 = HAND_ORM.node_tree.nodes.new("ShaderNodeTexImage"); ht2.image = orm; HAND_ORM.node_tree.nodes.active = ht2

tmp = bpy.data.images.new("L03_tmp", size, size, alpha=False, float_buffer=False)
for pass_name, img, btype in (("albedo", alb, "DIFFUSE"), ("normal", nrm, "NORMAL"), ("orm", orm, "DIFFUSE")):
    if pass_name == "orm":
        # high-poly parts show their surface values as base colour; baked through the diffuse-colour pass
        for o in bpy.data.objects:
            if o.name.startswith("HP_"):
                r, mtl = SURFACE[PART_SURFACE.get(int(o.name[3:]), "cloth")]
                hp_base(o, (1.0, r, mtl))
    img.generated_color = SENT + (1,)
    set_target(img)
    if btype == "DIFFUSE":
        bk.use_pass_direct = False; bk.use_pass_indirect = False; bk.use_pass_color = True
    for name, ids in HP.items():
        lo = bpy.data.objects[name]
        srcs = [bpy.data.objects["HP_%d" % i] for i in ids]
        only(srcs + [lo], lo)
        bpy.ops.object.bake(type=btype, use_selected_to_active=True, cage_extrusion=bk.cage_extrusion,
                            max_ray_distance=bk.max_ray_distance, margin=0, use_clear=False)
        print("BAKED", pass_name, name)
    # hands have no high-poly: albedo from their vertex colours, normal from their own (smooth) normals
    for name in ("LP_hand_L", "LP_hand_R"):
        h = bpy.data.objects[name]
        if pass_name == "albedo":
            h.data.materials[0] = hmat
        elif pass_name == "orm":
            h.data.materials[0] = HAND_ORM
        only([h], h)
        bpy.ops.object.bake(type=btype, use_selected_to_active=False, margin=0, use_clear=False)
        h.data.materials[0] = mat
        print("BAKED", pass_name, name)
    print("STEP read", pass_name)
    main = px_get(img)
    miss0 = int((is_sent(main) & cov).sum())
    # second chance: wide cage, only where the first pass missed
    if img.colorspace_settings.name != tmp.colorspace_settings.name:
        tmp.colorspace_settings.name = img.colorspace_settings.name
    for name, ids in (HP.items() if USE_FALLBACK else ()):
        tmp.generated_color = SENT + (1,); tmp.source = "GENERATED"
        tmp.generated_width = size; tmp.generated_height = size
        set_target(tmp)
        print("STEP fallback", pass_name, name)
        lo = bpy.data.objects[name]
        only([bpy.data.objects["HP_%d" % i] for i in ids] + [lo], lo)
        bpy.ops.object.bake(type=btype, use_selected_to_active=True, cage_extrusion=FALLBACK_CAGE,
                            max_ray_distance=FALLBACK_RAY, margin=0, use_clear=False)
        t = px_get(tmp)
        take = is_sent(main) & ~is_sent(t)
        main[take] = t[take]
    miss1 = int((is_sent(main) & cov).sum())
    valid = ~is_sent(main)
    valid = grow(main, valid, cov, 64)
    miss2 = int((~valid & cov).sum())
    valid = grow(main, valid, np.ones_like(cov), MARGIN)
    main[~valid, :3] = BG[pass_name]
    main[..., 3] = 1.0
    px_set(img, main)
    set_target(img)
    print("MISSES %s first %d (%.3f%%) after wide cage %d, unfilled %d" % (pass_name, miss0, 100.0 * miss0 / cov.sum(), miss1, miss2))

bpy.data.images.remove(tmp); bpy.data.images.remove(cov_img); bpy.data.materials.remove(cmat)

alb.filepath_raw = os.path.join(texdir, "leader03_albedo.png"); alb.file_format = "PNG"; alb.save()
nrm.filepath_raw = os.path.join(texdir, "leader03_normal.png"); nrm.file_format = "PNG"; nrm.save()
orm.filepath_raw = os.path.join(texdir, "leader03_orm.png"); orm.file_format = "PNG"; orm.save()
alb.filepath = alb.filepath_raw; nrm.filepath = nrm.filepath_raw; orm.filepath = orm.filepath_raw
bpy.data.materials.remove(HAND_ORM)
# final material: albedo + normal map + ORM (G roughness, B metallic; the glTF exporter packs it as metallicRoughness). set_target() repointed every image node at the last bake target,
# so put the albedo back on the Base Color node explicitly.
tex.image = alb
nmap = nt.nodes.new("ShaderNodeNormalMap"); ntex = nt.nodes.new("ShaderNodeTexImage"); ntex.image = nrm
nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"]); nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
nt.nodes.active = tex
otex = nt.nodes.new("ShaderNodeTexImage"); otex.image = orm
sep = nt.nodes.new("ShaderNodeSeparateColor")
nt.links.new(otex.outputs["Color"], sep.inputs["Color"])
nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"]); nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
# keep only the low-poly set in the output file
for o in list(bpy.data.objects):
    if o.name.startswith("HP_"):
        bpy.data.objects.remove(o)
bpy.data.materials.remove(hmat)
bpy.ops.outliner.orphans_purge(do_recursive=True)
bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)
print("BAKE_OK")
