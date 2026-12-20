"""Etapa 2b de Seh: estilo de la referencia low-poly. Lee art_src/seh_stage2.blend, guarda seh_stage2b.blend.
 - sin pucho en la boca, piel durazno lisa, cuello polo azul, zapatillas blancas con azul, facetado
Uso: blender -b art_src/seh_stage2.blend --python tools/blender/seh_style.py -- <dir_renders>
"""
import bpy, bmesh, os, sys, math
sys.path.insert(0, os.path.dirname(__file__))
import common as C
import stylize as S
from mathutils import Vector

out_dir = C.args()[0] if C.args() else C.ART
os.makedirs(out_dir, exist_ok=True)
SKIN = (250, 206, 176)
BLUE = (45, 95, 208)
WHITE = (240, 240, 236)
SOLE = (205, 205, 200)

bpy.data.objects.remove(bpy.data.objects["SehCig"])
body, shirt = bpy.data.objects["SehBody"], bpy.data.objects["SehShirt"]

# --- piel: caras claras y cálidas de la textura del cuerpo (el logo de la gorra es blanco neutro)
skin = S.flat_material("Skin", SKIN)
cols = S.face_colors(body)
is_skin = lambda c: c is not None and min(c) > 0.62 and c[0] - c[2] > 0.035
idx = [i for i, c in enumerate(cols) if is_skin(c)]
S.assign_faces(body, idx, skin)
print(f"piel: {len(idx)} caras")

# --- cuello polo: anillo ajustado al escote de la remera
sv = [shirt.matrix_world @ v.co for v in shirt.data.vertices]
ztop = max(p.z for p in sv if abs(p.x) < 1.0)
neck = [p for p in sv if abs(p.x) < 1.0 and p.z > ztop - 0.22]
c = sum(neck, Vector()) / len(neck)
rx = sum(abs(p.x - c.x) for p in neck) / len(neck) * 1.25
ry = sum(abs(p.y - c.y) for p in neck) / len(neck) * 1.25
print(f"escote: centro {c}, radios {rx:.2f} {ry:.2f}, ztop {ztop:.2f}")

col = S.collar(c, rx * 1.1, ry * 1.1, ztop - 0.08, S.flat_material("CollarBlue", BLUE), up=0.24, fold=1.8, drop=0.1)

# --- zapatillas: casco convexo del pie, inflado y con la base plana
white, blue, sole = (S.flat_material(n, k) for n, k in (("ShoeWhite", WHITE), ("ShoeBlue", BLUE), ("ShoeSole", SOLE)))
bv = [body.matrix_world @ v.co for v in body.data.vertices]
shoes = []
for side, sgn in (("L", 1), ("R", -1)):
    pts = [p for p in bv if p.z < 0.62 and p.x * sgn > 0.2]
    ctr = sum(pts, Vector()) / len(pts)
    pts = [Vector((ctr.x + (p.x - ctr.x) * 1.16, ctr.y + (p.y - ctr.y) * 1.12, max(-0.02, ctr.z + (p.z - ctr.z) * 1.12)))
           for p in pts]
    pts += [Vector((p.x, p.y, -0.02)) for p in pts if p.z < 0.15]  # suela plana
    sh = S.convex_hull_object(f"Acc_Shoe{side}", pts, white)
    C.decimate_to(sh, 140)
    for m in (blue, sole): sh.data.materials.append(m)
    for p in sh.data.polygons:
        n = p.normal; z = (sh.matrix_world @ p.center).z
        if z < 0.13 or n.z < -0.5: p.material_index = 2            # suela
        elif abs(n.x) > 0.55 and z > 0.22: p.material_index = 1     # paneles laterales azules
    shoes.append(sh)
    print(f"zapatilla {side}: {C.tris(sh)} tris")

# los pies descalzos quedan adentro de la zapatilla -> fuera
C.remove_hidden(body, [shirt, col] + shoes, keep=lambda p: p.z > 0.8)

# --- facetado
S.flatten(body, 6000)
S.flatten(shirt, 4000)
for o in [col] + shoes:
    S.flatten(o)
tot = sum(C.tris(o) for o in [body, shirt, col] + shoes)
print(f"total estilo: {tot} tris (body {C.tris(body)}, remera {C.tris(shirt)})")
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(C.ART, "seh_stage2b.blend"))
bpy.data.objects["Weapon"].hide_render = True
C.render_views(os.path.join(out_dir, "seh_style"), [body, shirt, col] + shoes, engine="BLENDER_EEVEE",
               views=(("front", 0), ("threequarter", 35), ("side", 90)))
