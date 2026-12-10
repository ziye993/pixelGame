# Measure bake misses on one low-poly mesh: pixels inside its UV islands that no ray wrote.
#   blender -b <highpoly.blend> --python p3_bake_diag.py -- <baked.blend> <LP name> <out_dir> <size> cage:ray[,cage:ray...]
# Writes <out_dir>/miss_<cage>_<ray>.png (magenta = miss) and prints MISS <cage> <ray> <missed>/<covered>.
import bpy, sys, os
sys.path.insert(0, os.path.dirname(__file__))
from p3_groups import GROUPS

a = sys.argv[sys.argv.index("--") + 1:]
baked, lpname, outdir, size, trials = a[0], a[1], a[2], int(a[3]), a[4]
os.makedirs(outdir, exist_ok=True)
HP = {"LP_body": GROUPS["BODY"], "LP_head": [5], "LP_hair": GROUPS["HAIR"], "LP_goggles": GROUPS["GOGGLES"],
      "LP_scarf": GROUPS["SCARF"], "LP_cape": GROUPS["CAPE"], "LP_belt_gear": GROUPS["BELT_GEAR"],
      "LP_thigh_gear": GROUPS["THIGH_GEAR"], "LP_knee_pads": GROUPS["KNEE_PADS"]}
with bpy.data.libraries.load(baked, link=False) as (src, dst):
    dst.objects = [lpname]
lo = dst.objects[0]
bpy.context.scene.collection.objects.link(lo)
vl = bpy.context.view_layer
sc = bpy.context.scene
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 1


def only(objs, active):
    for o in vl.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    vl.objects.active = active


def mat_with(img, emit_white):
    m = bpy.data.materials.new("diag"); m.use_nodes = True
    nt = m.node_tree
    if emit_white:
        for n in list(nt.nodes):
            if n.type == "BSDF_PRINCIPLED":
                nt.nodes.remove(n)
        e = nt.nodes.new("ShaderNodeEmission"); e.inputs["Strength"].default_value = 1.0
        out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
        nt.links.new(e.outputs[0], out.inputs[0])
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = img; nt.nodes.active = t
    return m


# coverage mask: emit white from the low-poly itself into a black image, no margin
cov = bpy.data.images.new("cov", size, size, alpha=False); cov.generated_color = (0, 0, 0, 1)
lo.data.materials.clear(); lo.data.materials.append(mat_with(cov, True))
only([lo], lo)
bpy.ops.object.bake(type="EMIT", use_selected_to_active=False, margin=0, use_clear=False)
covpx = list(cov.pixels)
covered = [covpx[i] > 0.5 for i in range(0, len(covpx), 4)]
ncov = sum(covered)

srcs = [bpy.data.objects["HP_%d" % i] for i in HP[lpname]]
for trial in trials.split(","):
    cage, ray = (float(x) for x in trial.split(":"))
    img = bpy.data.images.new("t", size, size, alpha=False); img.generated_color = (1, 0, 1, 1)
    lo.data.materials.clear(); lo.data.materials.append(mat_with(img, False))
    only(srcs + [lo], lo)
    bk = sc.render.bake; bk.use_pass_direct = False; bk.use_pass_indirect = False; bk.use_pass_color = True
    bpy.ops.object.bake(type="DIFFUSE", use_selected_to_active=True, cage_extrusion=cage, max_ray_distance=ray,
                        margin=0, use_clear=False)
    px = list(img.pixels)
    miss = 0
    for k, c in enumerate(covered):
        if c and px[4 * k] > 0.99 and px[4 * k + 1] < 0.01 and px[4 * k + 2] > 0.99:
            miss += 1
    print("MISS", lpname, cage, ray, miss, ncov, "%.3f%%" % (100.0 * miss / max(ncov, 1)))
    # overlay: uncovered grey, covered-but-missed pure red
    for k, c in enumerate(covered):
        m = px[4 * k] > 0.99 and px[4 * k + 1] < 0.01 and px[4 * k + 2] > 0.99
        if not c:
            px[4 * k:4 * k + 3] = (0.35, 0.35, 0.35)
        elif m:
            px[4 * k:4 * k + 3] = (1.0, 0.0, 0.0)
    img.pixels[:] = px
    img.filepath_raw = os.path.join(outdir, "miss_%s_%g_%g.png" % (lpname, cage, ray)); img.file_format = "PNG"; img.save()
