"""Etapa 2 de Seh: limpieza de polígonos. Lee art_src/seh_stage1.blend y guarda seh_stage2.blend.
 - merge by distance, borrar sueltos/degenerados
 - borrar caras del cuerpo totalmente tapadas por la remera (test de visibilidad por rayos)
 - decimar cada pieza a su presupuesto de triángulos
Uso: blender -b art_src/seh_stage1.blend --python tools/blender/seh_clean.py -- <dir_renders>
"""
import bpy, bmesh, os, sys, math, random
sys.path.insert(0, os.path.dirname(__file__))
import common as C
from common import basic_clean, remove_hidden, decimate_to, push_under

out_dir = C.args()[0] if C.args() else C.ART
os.makedirs(out_dir, exist_ok=True)

# presupuesto de triángulos por pieza (las piezas sueltas del cuerpo se reparten proporcionalmente)
BUDGET = {"SehShirt": 6000, "SehBody": 9000, "SehCig": 252, "Weapon": 252}

def report(tag):
    objs = [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(("Seh", "Weapon"))]
    tot = sum(C.tris(o) for o in objs)
    print(f"[{tag}] total {tot} tris: " + ", ".join(f"{o.name}={C.tris(o)}" for o in objs))
    return tot

before = report("antes")
for n in BUDGET:
    basic_clean(bpy.data.objects[n])

body, shirt = bpy.data.objects["SehBody"], bpy.data.objects["SehShirt"]
cig = bpy.data.objects["SehCig"]
# remera: primero decimar (650k caras es demasiado para el test de rayos), después borrar su capa interna
decimate_to(shirt, int(BUDGET["SehShirt"] * 1.6))
remove_hidden(shirt, [body, cig])
remove_hidden(body, [shirt, cig], keep=lambda p: abs(p.x) > 1.25)  # brazos: se ven al balancearse

push_under(body, shirt)
# el cuerpo: decimar cada pieza suelta en proporción (gorra, anteojos, nariz... sin mezclar presupuestos)
C.select_only([body])
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.separate(type="LOOSE"); bpy.ops.object.mode_set(mode="OBJECT")
pieces = list(bpy.context.selected_objects)
total = sum(C.tris(p) for p in pieces)
for p in pieces:
    decimate_to(p, max(64, int(BUDGET["SehBody"] * C.tris(p) / total)))
C.select_only(pieces, pieces[0])
bpy.ops.object.join()
body = bpy.context.active_object; body.name = "SehBody"

for o in (body, shirt):
    C.select_only([o])
    bpy.ops.object.shade_auto_smooth(angle=math.radians(50))
after = report("después")
print(f"REDUCCION {before} -> {after} ({100 * (1 - after / before):.1f}% menos)")
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(C.ART, "seh_stage2.blend"))

bpy.data.objects["Weapon"].hide_render = True
C.render_views(os.path.join(out_dir, "seh_clean"), [body, shirt], engine="BLENDER_EEVEE",
               views=(("front", 0), ("threequarter", 35), ("back", 180)))
