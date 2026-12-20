"""Briz: limpieza + estilo de la referencia low-poly, conservando su rig Mixamo.
Lee assets/characters/briz/anim_Run.fbx (el modelo que usa el juego) y exporta art_src/briz_rigged.glb.
 - limpieza: merge/sueltos, borra lo tapado por la remera, decima cada pieza
 - estilo: sin faso en la boca, pelo de pinchos (en vez de los rulos), piel durazno, cuello negro,
   medias rojas con rayas blancas, zapatillas con suela y rayas blancas, facetado
 - pesos: los de Mixamo (limitados a 4); piezas nuevas: pelo rígido a Head, cuello desde la remera
Uso: blender -b --factory-startup --python tools/blender/briz_build.py -- <dir_renders>
"""
import bpy, bmesh, os, sys, math
sys.path.insert(0, os.path.dirname(__file__))
import common as C
import stylize as S
from common import basic_clean, remove_hidden, decimate_to, push_under
from mathutils import Matrix, Vector

ARGS = C.args()
STYLED = "--styled" in ARGS          # sin esto: modelo original limpio (texturas y rulos originales)
ARGS = [a for a in ARGS if a != "--styled"]
out_dir = ARGS[0] if ARGS else C.ART
os.makedirs(out_dir, exist_ok=True)
SKIN = (250, 206, 176)
RED = (214, 40, 40)
WHITE = (240, 240, 236)
BLACK = (22, 22, 26)

C.reset()
objs = C.import_fbx(os.path.join(C.PROJECT, "assets/characters/briz/anim_Run.fbx"))
arm = [o for o in objs if o.type == "ARMATURE"][0]
arm.name = "Armature"
arm.animation_data_clear()
for pb in arm.pose.bones: pb.matrix_basis = Matrix()
for a in list(bpy.data.actions): bpy.data.actions.remove(a)
meshes = [o for o in objs if o.type == "MESH"]
C.select_only([arm] + meshes, arm)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
names = {"Cube": "BrizBody", "Plane": "BrizShirt", "Cylinder": "BrizCig"}
for m in meshes:
    m.name = names.get(m.name.split(".")[0], m.name)
body, shirt = bpy.data.objects["BrizBody"], bpy.data.objects["BrizShirt"]
before = sum(C.tris(o) for o in meshes)
print(f"[antes] {before} tris")
bpy.data.objects.remove(bpy.data.objects["BrizCig"])   # el faso de la boca: ahora es el arma

def bone_head(name):
    return arm.matrix_world @ arm.data.bones["mixamorig:" + name].head_local

# ---------------- limpieza
for o in (body, shirt):
    basic_clean(o)
shoulder_x = abs(bone_head("LeftArm").x)
remove_hidden(body, [shirt], keep=lambda p: abs(p.x) > shoulder_x)
decimate_to(shirt, 3200)
push_under(body, shirt)

C.select_only([body])
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.separate(type="LOOSE"); bpy.ops.object.mode_set(mode="OBJECT")
pieces = sorted(bpy.context.selected_objects, key=C.tris, reverse=True)

if STYLED:
    # los rulos (piezas negras arriba de la cabeza; los anteojos están adelante y más abajo) y los
    # pedacitos de cuero cabelludo que quedaban entre los rulos -> se reemplazan por el pelo nuevo
    def dominant_dark(p):
        cols = [c for c in S.face_colors(p) if c is not None]
        return cols and sum(1 for c in cols if max(c) < 0.25) / len(cols) > 0.7
    hair_lo, hair_hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    keep = []
    for p in pieces:
        lo, hi = C.world_bbox([p])
        glasses = hi.y < -0.25 and lo.z < 8.45
        curl = lo.z > 7.8 and dominant_dark(p) and not glasses
        scalp_bit = lo.z > 8.45 and C.tris(p) < 20
        if curl or scalp_bit:
            if curl:
                hair_lo = Vector(map(min, hair_lo, lo)); hair_hi = Vector(map(max, hair_hi, hi))
            bpy.data.objects.remove(p)
        else:
            keep.append(p)
    print(f"rulos/pedacitos borrados: {len(pieces) - len(keep)}; caja del pelo {hair_lo} {hair_hi}")
    pieces = keep
decimate_to(pieces[0], 4500)
if not STYLED:
    # anteojos un poco más abajo (sobre la nariz) para que entren las cejas debajo de la vincha
    for p in pieces:
        lo, hi = C.world_bbox([p])
        if hi.y < -0.25 and 7.9 < lo.z < 8.45 and hi.z < 8.7 and (hi.x - lo.x) > 0.6:
            print("anteojos:", p.name, lo, hi)
            for v in p.data.vertices:
                v.co = p.matrix_world.inverted() @ ((p.matrix_world @ v.co) + Vector((0, -0.05, -0.12)))
if not STYLED:   # rulos originales: 1.9k tris cada uno, con ~550 alcanza
    for p in pieces[1:]:
        if C.tris(p) > 800: decimate_to(p, int(C.tris(p) * 0.3))
C.select_only(pieces, pieces[0]); bpy.ops.object.join()
body = bpy.context.active_object; body.name = "BrizBody"

if STYLED:
    # ---------------- estilo
    skin = S.flat_material("Skin", SKIN)
    red, white, black = S.flat_material("SockRed", RED), S.flat_material("StripeWhite", WHITE), S.flat_material("Black", BLACK)
    cols = S.face_colors(body)
    is_skin = lambda c: c is not None and min(c) > 0.55 and c[0] > 0.85 and c[0] - c[2] > 0.08 and c[1] > 0.6
    S.assign_faces(body, [i for i, c in enumerate(cols) if is_skin(c)], skin)

    # medias y zapatillas: cortes horizontales para franjas nítidas (sólo afectan las piernas a esa altura)
    sock = [i for i, c in enumerate(cols) if c is not None and c[0] > 0.8 and 0.1 < c[1] < 0.45 and c[2] < 0.35]
    zs = [(body.matrix_world @ body.data.polygons[i].center).z for i in sock]
    s_lo, s_hi = (min(zs), max(zs)) if zs else (1.1, 1.4)
    foot_z = bone_head("LeftFoot").z
    print(f"medias: {len(sock)} caras, z {s_lo:.2f}..{s_hi:.2f}; tobillo {foot_z:.2f}")
    bm = bmesh.new(); bm.from_mesh(body.data)
    legs = [f for f in bm.faces if (body.matrix_world @ f.calc_center_median()).z < s_hi + 0.3]
    cuts = [0.12, s_hi - 0.09, s_hi - 0.16, s_hi - 0.24, s_hi - 0.31]
    for z in cuts:
        geom = list({*[v for f in legs for v in f.verts], *[e for f in legs for e in f.edges], *legs})
        res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, z), plane_no=(0, 0, 1))
        legs = [f for f in bm.faces if (body.matrix_world @ f.calc_center_median()).z < s_hi + 0.3]
    bm.to_mesh(body.data); bm.free()
    mi = {m.name: i for i, m in enumerate(body.data.materials)}
    for m in (red, white, black):
        if m.name not in mi:
            body.data.materials.append(m); mi[m.name] = len(body.data.materials) - 1
    cols = S.face_colors(body)
    for p, c in zip(body.data.polygons, cols):
        z = (body.matrix_world @ p.center).z
        if s_lo - 0.08 <= z <= s_hi + 0.02 and c is not None and c[0] > 0.6 and c[2] < 0.4:
            # media: roja con dos rayas blancas arriba
            p.material_index = mi["StripeWhite"] if (cuts[2] < z < cuts[1] or cuts[4] < z < cuts[3]) else mi["SockRed"]
        elif z < s_lo and c is not None and max(c) < 0.3:
            if z < 0.12 or p.normal.z < -0.6:
                p.material_index = mi["StripeWhite"]       # suela
            elif abs(p.normal.x) > 0.5 and z > 0.2:
                y = (body.matrix_world @ p.center).y
                if int((y + 2.0) / 0.14) % 2 == 0:
                    p.material_index = mi["StripeWhite"]   # rayas laterales
                else:
                    p.material_index = mi["Black"]
            else:
                p.material_index = mi["Black"]

    # cuello negro sobre el escote de la remera
    sv = [shirt.matrix_world @ v.co for v in shirt.data.vertices]
    ztop = max(p.z for p in sv if abs(p.x) < 1.0)
    neck = [p for p in sv if abs(p.x) < 1.0 and p.z > ztop - 0.22]
    nc = sum(neck, Vector()) / len(neck)
    rx = sum(abs(p.x - nc.x) for p in neck) / len(neck) * 1.35
    ry = sum(abs(p.y - nc.y) for p in neck) / len(neck) * 1.35
    print(f"escote: {nc} radios {rx:.2f} {ry:.2f}")
    col = S.collar(nc, rx, ry, ztop - 0.08, black, up=0.22, fold=1.7, drop=0.1)

    # pelo de pinchos sobre la caja que ocupaban los rulos
    hc = (hair_lo + hair_hi) / 2
    radii = (hair_hi - hair_lo) / 2
    hair = S.make_spiky_hair(Vector((hc.x, hc.y, hair_lo.z + radii.z * 0.6)),
                             (radii.x * 0.95, radii.y * 0.95, radii.z * 0.9), black,
                             n=30, length=0.42, base=0.2, min_z=0.05, tilt_back=0.35)

    # facetado
    for o, t in ((body, None), (shirt, None), (col, None), (hair, None)):
        S.flatten(o, t)

# ---------------- cara: cejas y media sonrisa (rígidas a la cabeza)
face = []
if not STYLED:
    brow = S.flat_material("Brow", (34, 24, 22)); lip = S.flat_material("Mouth", (120, 44, 44))
    face.append(S.face_strip("BrowL", body, [(0.07, 8.37), (0.22, 8.42), (0.40, 8.41)], [0.06, 0.08, 0.05], brow))
    face.append(S.face_strip("BrowR", body, [(-0.07, 8.35), (-0.22, 8.39), (-0.40, 8.43)], [0.06, 0.08, 0.05], brow))
    face.append(S.face_strip("Smirk", body, [(-0.13, 7.805), (-0.04, 7.79), (0.06, 7.80), (0.15, 7.84), (0.18, 7.86)],
                             [0.025, 0.035, 0.035, 0.03, 0.02], lip))
    for f in face: S.rigid(f, "mixamorig:Head")

# ---------------- pesos
if STYLED:
    S.rigid(hair, "mixamorig:Head")
    S.transfer_weights(col, shirt)
    extra = [col, hair]
else:
    extra = []
for o in [body] + extra[:1]:
    S.tidy_weights(o)
S.fix_shirt_weights(shirt)
S.conform_under(body, shirt)

C.select_only([body, shirt] + extra + face, body); bpy.ops.object.join()
body = bpy.context.active_object; body.name = "Body"
for m in list(body.modifiers):
    if m.type == "ARMATURE": body.modifiers.remove(m)
body.parent = arm
mod = body.modifiers.new("Armature", "ARMATURE"); mod.object = arm
after = C.tris(body)
print(f"[después] {after} tris, materiales {[m.name for m in body.data.materials]}")
print(f"REDUCCION {before} -> {after} ({100 * (1 - after / before):.1f}% menos)")
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(C.ART, "briz_clean.blend"))

C.select_only([arm, body], arm)
bpy.ops.export_scene.gltf(filepath=os.path.join(C.ART, "briz_rigged.glb"), export_format="GLB",
                          use_selection=True, export_animations=False, export_skins=True,
                          export_yup=True, export_apply=False)
print("exportado briz_rigged.glb")
C.render_views(os.path.join(out_dir, "briz_style"), [body], engine="BLENDER_EEVEE",
               views=(("front", 0), ("threequarter", 35), ("back", 180)))
