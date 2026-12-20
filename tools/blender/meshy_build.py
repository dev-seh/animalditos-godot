"""Seh y Briz desde Meshy: separa, hornea el color, arregla la espalda, riggea y exporta.
Fuentes (art_src/meshy/, Godot no las importa):
  seh_briz_high.glb  - high poly con textura de color (los dos personajes juntos, T-pose)
  seh_briz_low.glb   - low poly de Meshy (misma posición), sólo trae normal map
Salida: art_src/<c>_rigged.glb, art_src/<c>_meshy.blend, assets/characters/<c>/<c>_meshy.png
Uso: blender -b --factory-startup --python tools/blender/meshy_build.py -- <seh|briz> <dir_renders> [--no-rig]
"""
import bpy, bmesh, os, sys, math
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
import common as C
import stylize as S
from mathutils import Vector, Matrix

ARGS = C.args()
WHO = ARGS[0]
OUT = ARGS[1] if len(ARGS) > 1 else os.path.join(C.ART, "renders")
DO_RIG = "--no-rig" not in ARGS
os.makedirs(OUT, exist_ok=True)
SRC = os.path.join(C.ART, "meshy")
TEX_RES = 2048
# altura de los modelos que ya usa el juego (así no cambian cápsula, pecho, humo, arma)
# oink (poli chancho): ~2.6 m en el juego contra ~2.3 m de Seh -> 9.375 * 2.6 / 2.3
HEIGHT = {"seh": 9.375, "briz": 9.18, "oink": 10.6}[WHO]
SIDE = {"seh": -1, "briz": 1, "oink": None}[WHO]   # en el archivo de Meshy Seh está a la izquierda (x<0)
SOURCES = {"oink": ("oink_high.glb", "oink_low.glb")}.get(WHO, ("seh_briz_high.glb", "seh_briz_low.glb"))
ANIM_DIR = "seh" if WHO == "oink" else WHO
# medidas del rig (unidades del modelo). El chancho: panza ancha (brazo empieza lejos del centro),
# piernas cortas y cabeza grande.
RIG = {
    "arm": {"LeftShoulder": 0.11, "LeftArm": 0.32, "LeftForeArm": 0.57, "LeftHand": 0.79},
    "arm_probe": 0.32,      # fracción de la mano donde se mide el centro del brazo para hombro/brazo
    "arm_y": 0.6,           # rango en y para buscar el brazo
    "neck": 0.55, "head": 0.3, "upleg": 0.33, "crotch_y": 0.6,
}
if WHO == "oink":
    RIG.update({"arm": {"LeftShoulder": 0.2, "LeftArm": 0.4, "LeftForeArm": 0.66, "LeftHand": 0.86},
                "arm_probe": 0.55, "arm_y": 1.5, "neck": 0.6, "head": 0.7, "upleg": 0.27, "crotch_y": 1.5})
     # oink no tiene anims propias: usa el esqueleto Mixamo de Seh
P = "mixamorig:"


def import_glb(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    for o in meshes:
        o.parent = None
        o.matrix_world = o.matrix_world.copy()
    for o in meshes:
        C.apply_transforms(o)
    for o in new:
        if o.type != "MESH": bpy.data.objects.remove(o)
    C.select_only(meshes, meshes[0]);
    if len(meshes) > 1: bpy.ops.object.join()
    return bpy.context.view_layer.objects.active


def keep_side(ob, side):
    """Deja sólo las piezas sueltas cuyo centro está del lado `side` (x<0: -1, x>0: +1)."""
    bm = bmesh.new(); bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    seen = set(); drop = []; crossing = 0
    for v in bm.verts:
        if v.index in seen: continue
        stack = [v]; seen.add(v.index); part = []
        while stack:
            a = stack.pop(); part.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b.index not in seen: seen.add(b.index); stack.append(b)
        xs = [p.co.x for p in part]
        if min(xs) < 0 < max(xs): crossing += 1
        if (sum(xs) / len(xs)) * side < 0: drop.extend(part)
    bmesh.ops.delete(bm, geom=drop, context="VERTS")
    bm.to_mesh(ob.data); bm.free()
    assert crossing == 0, f"{crossing} piezas cruzan x=0"


# ------------------------------------------------------------------ 1-2: importar, separar, escalar
C.reset()
high = import_glb(os.path.join(SRC, SOURCES[0])); high.name = "High"
low = import_glb(os.path.join(SRC, SOURCES[1])); low.name = "Body"
if SIDE is not None:
    for o in (high, low):
        keep_side(o, SIDE)
hl, hh = C.world_bbox([high]); ll, lh = C.world_bbox([low])
print(f"[{WHO}] high {C.tris(high)} tris bbox {hl} {hh}")
print(f"[{WHO}] low  {C.tris(low)} tris bbox {ll} {lh}  (dif {(hl - ll).length:.4f} / {(hh - lh).length:.4f})")
# misma transformación para las dos: centro en x=0, piso en z=0, altura del juego
s = HEIGHT / (hh.z - hl.z)
shift = Vector((-(hl.x + hh.x) / 2, -(hl.y + hh.y) / 2, -hl.z))
M = Matrix.Scale(s, 4) @ Matrix.Translation(shift)
for o in (high, low):
    o.data.transform(M); o.data.update()
C.basic_clean(low)
print(f"[{WHO}] escala x{s:.3f}, bbox final {C.world_bbox([low])}")

# ------------------------------------------------------------------ 4: UV nuevas y horneado del color
C.select_only([low])
low.data.uv_layers.new(name="Bake")
low.data.uv_layers.active = low.data.uv_layers["Bake"]
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.004, area_weight=0.0, scale_to_bounds=True)
bpy.ops.object.mode_set(mode="OBJECT")
for uv in [u for u in low.data.uv_layers if u.name != "Bake"]:
    low.data.uv_layers.remove(uv)

os.makedirs(os.path.join(C.PROJECT, f"assets/characters/{WHO}"), exist_ok=True)
tex_path = os.path.join(C.PROJECT, f"assets/characters/{WHO}/{WHO}_meshy.png")
img = bpy.data.images.new(f"{WHO}_meshy", TEX_RES, TEX_RES, alpha=False)
mat = bpy.data.materials.new(f"{WHO.capitalize()}Meshy")
nt = mat.node_tree
bsdf = nt.nodes["Principled BSDF"]
bsdf.inputs["Roughness"].default_value = 0.8
tnode = nt.nodes.new("ShaderNodeTexImage"); tnode.image = img
nt.links.new(tnode.outputs["Color"], bsdf.inputs["Base Color"])
low.data.materials.clear(); low.data.materials.append(mat)
nt.nodes.active = tnode

# high: sólo el color base, sin normal map (si no, el horneado DIFFUSE/COLOR igual sirve)
sc = bpy.context.scene
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 4
bk = sc.render.bake
bk.use_selected_to_active = True; bk.use_cage = False
bk.cage_extrusion = 0.06      # unidades del modelo (~9.3 de alto)
bk.max_ray_distance = 0.25
bk.margin = 12; bk.margin_type = "EXTEND"
bk.use_pass_direct = False; bk.use_pass_indirect = False; bk.use_pass_color = True
C.select_only([high, low], low)
bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_clear=True, margin=12)
print(f"[{WHO}] color horneado")


# ------------------------------------------------------------------ 5: arreglar la espalda
def texel_maps(ob, uv_name, res):
    """Posición y normal (mundo) de cada texel, rasterizando los triángulos en UV.
    Devuelve pos (res,res,3), nrm (res,res,3) y covered (res,res) bool. Fila 0 = v 0 (como img.pixels)."""
    me = ob.data; me.calc_loop_triangles()
    uvl = me.uv_layers[uv_name].data
    pos = np.zeros((res, res, 3), np.float32); nrm = np.zeros((res, res, 3), np.float32)
    cov = np.zeros((res, res), bool)
    for t in me.loop_triangles:
        uv = np.array([uvl[l].uv[:] for l in t.loops]) * res - 0.5
        P = np.array([me.vertices[v].co[:] for v in t.vertices])
        x0, y0 = np.floor(uv.min(0)).astype(int) - 2; x1, y1 = np.ceil(uv.max(0)).astype(int) + 2
        x0, y0 = max(x0, 0), max(y0, 0); x1, y1 = min(x1, res - 1), min(y1, res - 1)
        if x1 < x0 or y1 < y0: continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        (ax, ay), (bx, by), (cx, cy) = uv
        d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(d) < 1e-12: continue
        w0 = ((by - cy) * (xs - cx) + (cx - bx) * (ys - cy)) / d
        w1 = ((cy - ay) * (xs - cx) + (ax - cx) * (ys - cy)) / d
        w2 = 1 - w0 - w1
        tol = 1.5 / max(1.0, math.sqrt(abs(d)))        # ~1.5 px de borde
        m = (w0 >= -tol) & (w1 >= -tol) & (w2 >= -tol)
        if not m.any(): continue
        p = w0[m, None] * P[0] + w1[m, None] * P[1] + w2[m, None] * P[2]
        pos[ys[m], xs[m]] = p; nrm[ys[m], xs[m]] = t.normal[:]; cov[ys[m], xs[m]] = True
    return pos, nrm, cov


def dilate_into(dst, src, cov, steps=16):
    """Copia src sobre dst en lo cubierto y lo extiende `steps` px hacia el margen (para que no sangre)."""
    out = dst.copy(); out[cov] = src[cov]; done = cov.copy()
    for _ in range(steps):
        grow = np.zeros_like(done); acc = np.zeros_like(out)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            sh = np.roll(np.roll(done, dy, 0), dx, 1) & ~done & ~grow
            acc[sh] = np.roll(np.roll(out, dy, 0), dx, 1)[sh]; grow |= sh
        out[grow] = acc[grow]; done |= grow
    return out


def smooth01(x):
    x = np.clip(x, 0, 1); return x * x * (3 - 2 * x)


px = np.array(img.pixels[:], np.float32).reshape(TEX_RES, TEX_RES, 4)
rgb = px[..., :3].copy()
pos, nrm, cov = texel_maps(low, "Bake", TEX_RES)
r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
red = cov & (r > g + 0.25) & (r > b + 0.25)
dark = cov & (rgb.max(-1) < 0.28)
blue = cov & (b > r + 0.2) & (b > g + 0.08)
fixed = rgb.copy()

if WHO == "seh":
    # remera: zona sacada del blanco del frente
    white = cov & (rgb.min(-1) > 0.72) & (nrm[..., 1] < -0.5) & (pos[..., 2] > 0.3 * HEIGHT) & (pos[..., 2] < 0.8 * HEIGHT)
    wz = pos[..., 2][white]; wx = pos[..., 0][white]
    hem, top = np.percentile(wz, 0.5), np.percentile(wz, 99.5)
    sleeve = np.percentile(np.abs(wx), 99.8)
    print(f"[seh] remera: ruedo z={hem:.2f}, hombros z={top:.2f}, mangas |x|<={sleeve:.2f}")
    # Remera repintada entera, como la del modelo anterior (art_src/ref/velez.png, textura del cap. 3):
    # blanca, V azul con logo A y escudo adelante, "ANIMALDITOS 420" atrás, puños y cuello azules.
    VELEZ = os.path.join(C.ART, "ref", "velez.png")
    WHITE = np.median(rgb[white], 0)
    BLUE = np.array([0.035, 0.325, 0.604], np.float32)    # azul de velez.png (img.pixels de 8 bits ya viene en sRGB)
    DECALS = {   # recortes de velez.png (x0, y0, x1, y1 en píxeles, y hacia abajo), rot90 k (+1 = antihorario)
        "A":      dict(box=(364, 611, 413, 661), k=1, side=-1, at=0.55, size=0.8),   # brazo izquierdo de la V (visto de frente)
        "escudo": dict(box=(356, 758, 428, 813), k=1, side=+1, at=0.55, size=0.95),
        "texto":  dict(box=(578, 572, 832, 845), k=-1, width=0.8, z=0.6),     # espalda: ancho rel. al torso, z rel. ruedo->hombro
    }
    EDGE = 0.015                                           # borde suavizado (~1.5 texels)

    vimg = bpy.data.images.load(VELEZ)
    vw, vh = vimg.size
    vel = np.array(vimg.pixels[:], np.float32).reshape(vh, vw, 4)[::-1, :, :3]   # fila 0 = arriba

    def crop(name):
        d = DECALS[name]; x0, y0, x1, y1 = d["box"]
        return np.rot90(vel[y0:y1, x0:x1], d["k"]).copy()

    def stamp(pic, cx, cz, w, h, from_back=False):
        """Muestrea `pic` (fila 0 arriba) proyectado en el plano x-z. Devuelve rgb y máscara de dentro."""
        x, z = pos[..., 0], pos[..., 2]
        u = ((cx + w / 2) - x) / w if from_back else (x - (cx - w / 2)) / w
        v = (z - (cz - h / 2)) / h
        inside = (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
        ph, pw = pic.shape[:2]
        ix = np.clip((u * pw).astype(int), 0, pw - 1); iy = np.clip(((1 - v) * ph).astype(int), 0, ph - 1)
        return pic[iy, ix], inside

    x, z = pos[..., 0], pos[..., 2]; ax = np.abs(x)
    front = nrm[..., 1] < -0.15; back = nrm[..., 1] > -0.35
    band = cov & (z > hem - 0.12) & (z < top + 0.45) & (ax < sleeve + 0.1)
    skin = (r - b > 0.12) & (g > 0.35) & (r > 0.5) & ~(r > g + 0.25) & (g - b > 0.03)   # piel cálida (ni rojo de Briz ni rosa)
    shirt = band & ~skin & ~(dark & ~back & (z > top - 0.6)) & ~(dark & (z < hem - 0.03))   # sin chivita ni short
    lower = cov & white & (z < hem + 0.5)
    torso = float(np.percentile(np.abs(pos[..., 0][lower]), 99)) if lower.any() else sleeve * 0.45

    # V del frente: recta z = a + b|x| ajustada a la V azul que pintó Meshy
    fb = cov & blue & (nrm[..., 1] < -0.5) & (z > hem) & (z < top - 0.05) & (ax > 0.25 * torso) & (ax < 0.9 * torso)
    bins = np.linspace(0.25 * torso, 0.9 * torso, 12); xs_, zc, th = [], [], []
    for lo, hi in zip(bins[:-1], bins[1:]):
        sel = fb & (ax >= lo) & (ax < hi)
        if sel.sum() < 30: continue
        zz = z[sel]; xs_.append((lo + hi) / 2); zc.append(np.median(zz)); th.append(np.percentile(zz, 95) - np.percentile(zz, 5))
    vb, va = np.polyfit(xs_, zc, 1); vt = float(np.median(th))
    print(f"[seh] V: z = {va:.2f} + {vb:.2f}|x|, grosor {vt:.2f}, torso |x|<={torso:.2f}")

    col = np.broadcast_to(WHITE, rgb.shape).copy()
    def paint(color, a):
        a = np.clip(a, 0, 1)[..., None]; col[:] = col * (1 - a) + color * a

    # puños y cuello
    paint(BLUE, smooth01((ax - (sleeve - 0.28)) / EDGE))
    paint(BLUE, smooth01((z - (top + 0.05)) / EDGE) * smooth01((0.75 - ax) / EDGE))
    # V
    dv = np.abs(z - (va + vb * ax))
    vmask = smooth01((vt / 2 - dv) / EDGE) * front * (ax < torso + 0.05)
    paint(BLUE, vmask)
    # logos blancos sobre la V (sólo donde hay V: el recorte trae esquinas blancas de afuera)
    for name in ("A", "escudo"):
        d = DECALS[name]; pic = crop(name)
        cx = d["side"] * d["at"] * torso; s = vt * d["size"]
        rgb_, ins = stamp(pic, cx, va + vb * abs(cx), s, s * pic.shape[0] / pic.shape[1])
        wa = smooth01((rgb_.min(-1) - 0.25) / 0.4) * ins * front * (vmask > 0.5)
        paint(WHITE, wa)
    # espalda: texto azul
    d = DECALS["texto"]; pic = crop("texto")
    tw = 2 * torso * d["width"]; tz = hem + d["z"] * (top - hem); thh = tw * pic.shape[0] / pic.shape[1]
    rgb_, ins = stamp(pic, 0.0, tz, tw, thh, from_back=True)
    ba = smooth01(((rgb_[..., 2] - rgb_[..., 0]) - 0.15) / 0.3) * ins * (nrm[..., 1] > 0.3) * (ax < torso)
    paint(BLUE, ba)
    print(f"[seh] espalda: texto {tw:.2f} x {thh:.2f} en z={tz:.2f}")

    fixed[shirt] = col[shirt]
    print(f"[seh] {shirt.sum()} texels de la remera repintados")

    # gorra toda negra (Meshy le pintó blancos la visera, arriba y abajo, y la banda): sólo queda la A del frente
    cap = cov & (z > 8.05 / 9.375 * HEIGHT) & ~skin
    logo = cap & (nrm[..., 1] < -0.6) & (z > 8.35 / 9.375 * HEIGHT) & (ax < 0.45) & (rgb.min(-1) > 0.35)
    CAP = np.median(rgb[cap & dark], 0)
    fixed[cap & ~logo] = CAP
    print(f"[seh] gorra: {(cap & ~logo).sum()} texels a negro {CAP}, A {logo.sum()} texels")

    # bordes de las mangas: rojo de Briz que se coló por dentro -> azul del puño
    cuff = cov & (z > hem) & (z < top + 0.45) & (ax > sleeve - 0.4) & (ax < sleeve + 0.5) & (r - g > 0.3)
    fixed[cuff] = BLUE
    print(f"[seh] puños: {cuff.sum()} texels rojos a azul")

    # pies: Meshy le pintó atrás las medias y talones rojos de Briz (adelante, pierna pelada).
    # Medias blancas con franja azul en toda la vuelta y zapatillas sólo azules y blancas.
    SHOE_TOP, SOCK_TOP, STRIPE = 0.93, 1.5, (1.2, 1.34)
    foot = cov & (z < 2.1)
    reds = foot & red
    print(f"[seh] rojo en los pies: z {np.percentile(z[reds], [1, 25, 50, 75, 99]).round(2)}")
    # rojo/violeta -> azul conservando la mezcla con blanco o negro del horneado
    amount = np.clip((r - g - np.where(skin, 0.3, 0.04)) / 0.8, 0, 1)[..., None] * foot[..., None]
    shoe = foot & (z <= SHOE_TOP)
    unmixed = np.clip(rgb + amount * (np.array([0.03, 0.27, 0.68]) - np.array([0.93, 0.06, 0.1])), 0, 1)
    fixed[shoe] = unmixed[shoe]
    leg = foot & (z > SHOE_TOP) & ~(dark & (z > SOCK_TOP))
    SKIN = np.median(rgb[leg & skin & (z > SOCK_TOP)], 0)
    sock = np.broadcast_to(WHITE, rgb.shape).copy()
    sa = (smooth01((z - STRIPE[0]) / EDGE) * smooth01((STRIPE[1] - z) / EDGE))[..., None]
    sock = sock * (1 - sa) + BLUE * sa
    fixed[leg & (z <= SOCK_TOP)] = sock[leg & (z <= SOCK_TOP)]
    above = leg & (z > SOCK_TOP) & (r - g > 0.3)
    fixed[above] = SKIN
    print(f"[seh] pies: {shoe.sum()} texels de zapatilla, {(leg & (z <= SOCK_TOP)).sum()} de media, {above.sum()} rojos a piel")
elif WHO == "briz":
    # zapatillas: el talón azul pasa al negro del frente
    ankle = 0.9
    shoe = cov & (pos[..., 2] < ankle)
    front_dark = shoe & dark & (nrm[..., 1] < -0.3)
    BLACK = np.median(rgb[front_dark], 0) if front_dark.any() else np.array([0.08, 0.08, 0.09])
    bad = shoe & blue
    k = rgb[..., :3].max(-1, keepdims=True)        # conserva el sombreado del horneado
    fixed[bad] = (BLACK * (0.6 + 0.4 * k / max(k[bad].mean(), 1e-3)))[bad]
    print(f"[briz] {bad.sum()} texels azules de las zapatillas -> negro {BLACK}")

px[..., :3] = dilate_into(rgb, fixed, cov)
img.pixels[:] = px.ravel()
img.filepath_raw = tex_path; img.file_format = "PNG"; img.save()
bpy.data.objects.remove(high)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(C.ART, f"{WHO}_meshy.blend"))
C.render_views(os.path.join(OUT, f"{WHO}_bake"), [low], engine="BLENDER_EEVEE",
               views=(("front", 0), ("threequarter", 35), ("back", 180), ("side", 90)))

if not DO_RIG:
    raise SystemExit(0)

# ------------------------------------------------------------------ 6: rig Mixamo
from mathutils.bvhtree import BVHTree
co = np.array([v.co[:] for v in low.data.vertices])
bm = bmesh.new(); bm.from_mesh(low.data); bvh = BVHTree.FromBMesh(bm); bm.free()
L = co[co[:, 0] > 0]                                   # lado izquierdo (x>0), el derecho se espeja

def slab(axis, val, w, pts=L):
    s = pts[np.abs(pts[:, axis] - val) < w]
    return s if len(s) else None

def arm_line(x):
    """Centro (y, z) del brazo en el corte x (busca rayos verticales que toquen el brazo)."""
    hits = []
    for y in np.linspace(-RIG["arm_y"], RIG["arm_y"], 41):
        top = bvh.ray_cast(Vector((x, y, HEIGHT + 1)), Vector((0, 0, -1)))[0]
        if top is None: continue
        bot = bvh.ray_cast(Vector((x, y, top.z - 2.0)), Vector((0, 0, 1)))[0]
        if bot is None or top.z - bot.z > 2.0: continue
        hits.append((y, (top.z + bot.z) / 2))
    a = np.array(hits); return float(np.median(a[:, 0])), float(np.median(a[:, 1]))

tip = L[:, 0].max()
# entrepierna: primer z (desde abajo) donde un rayo en x=0 de frente toca la malla
# entrepierna: primer z (desde abajo) donde el punto x=0 queda DENTRO de la malla (rayo +X sale por una cara de espalda)
def inside(p):
    hit = bvh.ray_cast(p, Vector((1, 0, 0)), 3.0)
    return hit[0] is not None and hit[1].x > 0
crotch = next(z for z in np.arange(0.3, HEIGHT / 2, 0.02)
              if any(inside(Vector((0, y, z))) for y in np.linspace(-RIG["crotch_y"], RIG["crotch_y"], 21)))
feet = L[L[:, 2] < 0.9]
leg_x = float(np.median(feet[:, 0]))
toe_y = float(feet[:, 1].min()); heel_y = float(feet[:, 1].max())
shirt_top = float(slab(0, 0.9, 0.25)[:, 2].max())     # hombro (arriba de la manga, cerca del cuello)
J = {}
for name, f in RIG["arm"].items():
    y, z = arm_line(tip * f if f > RIG["arm_probe"] else tip * RIG["arm_probe"])
    J[name] = (tip * f, y, z)
J["LeftShoulder"] = (J["LeftShoulder"][0], J["LeftArm"][1], J["LeftArm"][2] + 0.12)
neck_z = J["LeftArm"][2] + RIG["neck"]
J["Neck"] = (0, 0.05, neck_z); J["Head"] = (0, 0.05, neck_z + RIG["head"]); J["HeadTop_End"] = (0, 0.0, HEIGHT)
upleg_z = max(crotch + 0.3, RIG["upleg"] * HEIGHT)      # la cadera va por encima de la entrepierna
hips_z = upleg_z + 0.3
J["Hips"] = (0, 0.05, hips_z)
for i, k in enumerate(("Spine", "Spine1", "Spine2")):
    J[k] = (0, 0.05, hips_z + (neck_z - 0.3 - hips_z) * (i + 1) / 3.5)
ankle_z = 0.048 * HEIGHT
J["LeftUpLeg"] = (leg_x * 0.9, 0.08, upleg_z)
J["LeftFoot"] = (leg_x, heel_y - 0.45, ankle_z)
J["LeftLeg"] = (leg_x * 0.98, 0.1, (J["LeftUpLeg"][2] + ankle_z) / 2 - 0.05)
J["LeftToeBase"] = (leg_x, toe_y + (heel_y - toe_y) * 0.35, 0.12)
J["LeftToe_End"] = (leg_x, toe_y + 0.05, 0.08)
for k, (x, y, z) in list(J.items()):
    if k.startswith("Left"): J["Right" + k[4:]] = (-x, y, z)
print(f"[{WHO}] articulaciones: entrepierna {crotch:.2f}, punta mano {tip:.2f}, piernas x={leg_x:.2f}")
for k in sorted(J): print(f"   {k}: ({J[k][0]:.2f}, {J[k][1]:.2f}, {J[k][2]:.2f})")

objs = C.import_fbx(os.path.join(C.PROJECT, f"assets/characters/{ANIM_DIR}/anim_Run.fbx"))
arm = [o for o in objs if o.type == "ARMATURE"][0]; arm.name = "Armature"
arm.animation_data_clear()
for pb in arm.pose.bones: pb.matrix_basis = Matrix()
C.select_only([arm], arm)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for o in objs:
    if o.type != "ARMATURE": bpy.data.objects.remove(o)
for a in list(bpy.data.actions): bpy.data.actions.remove(a)
bpy.ops.object.mode_set(mode="EDIT")
for eb in arm.data.edit_bones: eb.use_connect = False
for eb in arm.data.edit_bones:
    key = eb.name[len(P):]
    d = Vector(J[key]) - eb.head
    eb.head += d; eb.tail += d                          # sólo traslación: las anims Mixamo siguen sirviendo
bpy.ops.object.mode_set(mode="OBJECT")

# piezas enteras por encima del cuello (gorra, anteojos, vincha) -> rígidas a Head
C.select_only([low]); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.separate(type="LOOSE"); bpy.ops.object.mode_set(mode="OBJECT")
pieces = list(bpy.context.selected_objects)
head_z = J["Head"][2] - 0.05
rigid = [p for p in pieces if min(v.co.z for v in p.data.vertices) > head_z]
soft = [p for p in pieces if p not in rigid]
C.select_only(soft, soft[0]); bpy.ops.object.join(); body = bpy.context.active_object
C.select_only([body, arm], arm)
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
unw = sum(1 for v in body.data.vertices if not any(g.weight > 0 for g in v.groups))
print(f"[{WHO}] pesos automáticos: {len(soft)} piezas, {unw} vértices sin peso; rígidas a Head: {len(rigid)}")
for o in rigid: S.rigid(o, P + "Head")
S.tidy_weights(body, smooth=1)
C.select_only([body] + rigid, body); bpy.ops.object.join()
body = bpy.context.active_object; body.name = "Body"
for m in list(body.modifiers):
    if m.type == "ARMATURE": body.modifiers.remove(m)
body.parent = arm; body.matrix_parent_inverse = Matrix()
mod = body.modifiers.new("Armature", "ARMATURE"); mod.object = arm
print(f"[{WHO}] Body final: {C.tris(body)} tris")
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(C.ART, f"{WHO}_meshy.blend"))

C.select_only([arm, body], arm)
bpy.ops.export_scene.gltf(filepath=os.path.join(C.ART, f"{WHO}_rigged.glb"), export_format="GLB",
                          use_selection=True, export_animations=False, export_skins=True,
                          export_all_influences=False, export_yup=True, export_apply=False)
print(f"[{WHO}] exportado {WHO}_rigged.glb")
mk = C.bone_markers(arm, radius=0.08)
C.render_views(os.path.join(OUT, f"{WHO}_joints"), [body], engine="BLENDER_WORKBENCH", xray=True,
               views=(("front", 0), ("side", 90)))
for m in mk: bpy.data.objects.remove(m)
