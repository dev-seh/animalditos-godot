"""Modelos low-poly de Seh y Briz hechos desde cero según la referencia del usuario
(art_src/ref/referencia.png, vista frontal en pose T). Todas las medidas salen de esa imagen:
z = (830 - y_px) * K, x = (x_px - centro) * K, con K = 9.4 / 795 (altura total 9.4 unidades).

Se usa el esqueleto Mixamo de cada personaje (assets/characters/<c>/anim_Run.fbx): las articulaciones
se TRASLADAN a la anatomía nueva (sin rotar huesos) para que las animaciones sigan sirviendo.
Pesos: por distancia a los segmentos de hueso, limitando qué huesos puede usar cada pieza.
Exporta art_src/<c>_rigged.glb y guarda art_src/<c>_lowpoly.blend.
Uso: blender -b --factory-startup --python tools/blender/build_lowpoly.py -- <seh|briz> [dir_renders]
"""
import bpy, bmesh, os, sys, math
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
import common as C
import stylize as S
from mathutils import Vector, Matrix

A = C.args()
WHO = A[0] if A else "seh"
OUT = A[1] if len(A) > 1 else C.ART
os.makedirs(OUT, exist_ok=True)
REF = os.path.join(C.ART, "ref", "referencia.png")
P = "mixamorig:"
V = Vector

# ------------------------------------------------------------------ primitivas
PARTS = []   # (objeto, huesos permitidos)

def mat(name, rgb):
    return S.flat_material(name, rgb)

def loft(name, rings, mats, bones, bevel=0.0, caps=(True, True), seg_mats=None):
    """Malla por anillos (listas de Vector con la misma cantidad de puntos).
    seg_mats[i]: índice de material del tramo entre el anillo i y el i+1."""
    if not isinstance(mats, (list, tuple)): mats = [mats]
    bm = bmesh.new()
    vr = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(rings[0])
    for i in range(len(vr) - 1):
        for j in range(n):
            f = bm.faces.new((vr[i][j], vr[i][(j + 1) % n], vr[i + 1][(j + 1) % n], vr[i + 1][j]))
            f.material_index = seg_mats[i] if seg_mats else 0
    if caps[0]:
        f = bm.faces.new(list(reversed(vr[0]))); f.material_index = seg_mats[0] if seg_mats else 0
    if caps[1]:
        f = bm.faces.new(vr[-1]); f.material_index = seg_mats[-1] if seg_mats else 0
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, offset_type="OFFSET", segments=1,
                        profile=0.5, affect="EDGES", clamp_overlap=True)
    ob = S.new_object(name, bm, list(mats))
    PARTS.append((ob, bones))
    return ob

def rect_z(cx, cy, z, hx, hy):
    return [V((cx - hx, cy - hy, z)), V((cx + hx, cy - hy, z)), V((cx + hx, cy + hy, z)), V((cx - hx, cy + hy, z))]

def oct_z(cx, cy, z, rx, ry, n=8):
    return [V((cx + math.cos(a) * rx, cy + math.sin(a) * ry, z))
            for a in [math.pi / n + i * 2 * math.pi / n for i in range(n)]]

def rect_x(xb, xt, cy, hy, zb, zt):
    """Anillo en el plano YZ (para mangas/brazos); xb/xt: x de la arista de abajo/arriba (bocamanga inclinada)."""
    return [V((xb, cy - hy, zb)), V((xb, cy + hy, zb)), V((xt, cy + hy, zt)), V((xt, cy - hy, zt))]

def ngon_x(x, cy, cz, r, n=8):
    return [V((x, cy + math.cos(a) * r, cz + math.sin(a) * r)) for a in [i * 2 * math.pi / n for i in range(n)]]

def box(name, lo, hi, m, bones, bevel=0.0):
    lo, hi = V(lo), V(hi)
    cx, cy = (lo.x + hi.x) / 2, (lo.y + hi.y) / 2
    hx, hy = (hi.x - lo.x) / 2, (hi.y - lo.y) / 2
    return loft(name, [rect_z(cx, cy, lo.z, hx, hy), rect_z(cx, cy, hi.z, hx, hy)], m, bones, bevel)

def tube_z(name, cx, cy, z0, z1, r0, r1, m, bones, n=8):
    return loft(name, [oct_z(cx, cy, z0, r0, r0, n), oct_z(cx, cy, z1, r1, r1, n)], m, bones)

def prism_front(name, pts2d, y, depth, m, bones):
    """Polígono (x, z) extruido en Y (para la V de la camiseta, cuellos, etc.)."""
    front = [V((x, y, z)) for x, z in pts2d]
    back = [V((x, y + depth, z)) for x, z in pts2d]
    return loft(name, [front, back], m, bones)

def decal(name, crop_px, center, size, normal_y=-1, tilt=0.0, bones=None):
    """Plano con un recorte de la referencia como textura (logos)."""
    x0, y0, x1, y1 = crop_px
    im = bpy.data.images.get("_ref") or bpy.data.images.load(REF)
    im.name = "_ref"
    w, h = im.size
    px = np.array(im.pixels[:]).reshape(h, w, 4)
    crop = px[h - y1:h - y0, x0:x1].copy()
    img = bpy.data.images.new("decal_" + name, crop.shape[1], crop.shape[0], alpha=True)
    img.pixels = crop.ravel()
    path = os.path.join(C.ART, "ref", f"decal_{WHO}_{name}.png")
    img.filepath_raw = path; img.file_format = "PNG"; img.save()
    img = bpy.data.images.load(path, check_existing=False); img.name = f"decal_{WHO}_{name}"
    m = bpy.data.materials.new("Decal_" + name); m.use_nodes = True
    t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = img
    bsdf = m.node_tree.nodes["Principled BSDF"]
    m.node_tree.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 1.0
    sx, sz = size
    c = V(center)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    vs = [bm.verts.new(c + V((dx * sx / 2, 0, dz * sz / 2))) for dx, dz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    if tilt:
        for v in vs:  # inclinar hacia atrás alrededor del centro (superficies que se van hacia arriba)
            v.co.y += (v.co.z - c.z) * tilt
    f = bm.faces.new(vs if normal_y < 0 else list(reversed(vs)))
    for loop, (u, vv) in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1)) if normal_y < 0 else ((0, 1), (1, 1), (1, 0), (0, 0))):
        loop[uv].uv = (u, vv)
    ob = S.new_object("Decal_" + name, bm, [m])
    PARTS.append((ob, bones))
    return ob

def mirror(fn):
    """fn(sgn, side) construye una pieza del lado izquierdo (+x) o derecho (-x)."""
    for sgn, side in ((1, "Left"), (-1, "Right")):
        fn(sgn, side)

# ------------------------------------------------------------------ esqueleto
def load_armature(joints):
    objs = C.import_fbx(os.path.join(C.PROJECT, f"assets/characters/{WHO}/anim_Run.fbx"))
    arm = [o for o in objs if o.type == "ARMATURE"][0]
    arm.name = "Armature"
    arm.animation_data_clear()
    for pb in arm.pose.bones: pb.matrix_basis = Matrix()
    for a in list(bpy.data.actions): bpy.data.actions.remove(a)
    meshes = [o for o in objs if o.type == "MESH"]
    C.select_only([arm] + meshes, arm)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for m in meshes: bpy.data.objects.remove(m)
    C.select_only([arm])
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in arm.data.edit_bones: eb.use_connect = False
    for eb in arm.data.edit_bones:
        d = V(joints[eb.name[len(P):]]) - eb.head
        eb.head += d; eb.tail += d
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm

def full_joints(j):
    out = dict(j)
    for k, (x, y, z) in list(j.items()):
        if k.startswith("Left"): out["Right" + k[4:]] = (-x, y, z)
    return out

CHAIN = {"Hips": "Spine", "Spine": "Spine1", "Spine1": "Spine2", "Spine2": "Neck", "Neck": "Head",
         "Head": "HeadTop_End"}
for s in ("Left", "Right"):
    CHAIN.update({s + "Shoulder": s + "Arm", s + "Arm": s + "ForeArm", s + "ForeArm": s + "Hand",
                  s + "Hand": s + "HandTip", s + "UpLeg": s + "Leg", s + "Leg": s + "Foot",
                  s + "Foot": s + "ToeBase", s + "ToeBase": s + "Toe_End"})

def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length

def weight_parts(arm, joints):
    J = {k: V(v) for k, v in joints.items()}
    for ob, bones in PARTS:
        ob.vertex_groups.clear()
        groups = {b: ob.vertex_groups.new(name=P + b) for b in bones}
        segs = {b: (J[b], J[CHAIN[b]]) for b in bones}
        for v in ob.data.vertices:
            p = ob.matrix_world @ v.co
            if len(bones) == 1:
                groups[bones[0]].add([v.index], 1.0, "REPLACE"); continue
            d = sorted(((seg_dist(p, *segs[b]), b) for b in bones))[:3]
            ws = [(1.0 / (dd + 0.05) ** 4, b) for dd, b in d]
            tot = sum(w for w, _ in ws)
            for w, b in ws:
                if w / tot > 0.02: groups[b].add([v.index], w / tot, "REPLACE")
        S.tidy_weights(ob)

NO_SUB = ("Decal_", "Lens", "Bridge", "Temple", "Rivet", "Stripe", "Laces", "Flap", "VFront", "VBack", "HairSpikes",
          "Mouth", "CapButton")
SUB1 = ("Sole", "Brim", "Headband", "Visor", "Heel", "CollarBand", "Mustache", "Goatee")

def subdivide_parts(sharp_deg=48):
    """Redondea las piezas grandes (Catmull-Clark) y deja facetas sólo en los detalles."""
    dg = bpy.context.evaluated_depsgraph_get()
    for ob, _ in PARTS:
        n = ob.name
        lvl = 0 if any(k in n for k in NO_SUB) else 1 if any(k in n for k in SUB1) else 2
        if lvl:
            m = ob.modifiers.new("sub", "SUBSURF"); m.levels = m.render_levels = lvl
            m.boundary_smooth = "PRESERVE_CORNERS"
            dg.update()
            new = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
            ob.modifiers.clear(); old = ob.data; ob.data = new; bpy.data.meshes.remove(old)
        bm = bmesh.new(); bm.from_mesh(ob.data)
        for f in bm.faces: f.smooth = lvl > 0
        for e in bm.edges:
            e.smooth = not (len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(sharp_deg))
        bm.to_mesh(ob.data); bm.free()

def finish(arm, joints):
    subdivide_parts()
    weight_parts(arm, joints)
    objs = [o for o, _ in PARTS]
    for o in objs:  # misma capa UV en todas las piezas, si no al unir se pierden las de los logos
        if "UVMap" not in o.data.uv_layers: o.data.uv_layers.new(name="UVMap")
    C.select_only(objs, objs[0]); bpy.ops.object.join()
    body = bpy.context.active_object; body.name = "Body"
    body.parent = arm
    mod = body.modifiers.new("Armature", "ARMATURE"); mod.object = arm
    print(f"{WHO}: {C.tris(body)} tris, {len(body.data.materials)} materiales")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(C.ART, f"{WHO}_lowpoly.blend"))
    C.select_only([arm, body], arm)
    bpy.ops.export_scene.gltf(filepath=os.path.join(C.ART, f"{WHO}_rigged.glb"), export_format="GLB",
                              use_selection=True, export_animations=False, export_skins=True,
                              export_yup=True, export_apply=False)
    print("exportado", f"{WHO}_rigged.glb")
    return body

# ------------------------------------------------------------------ medidas
K = 9.4 / 795.0
def z_(y): return (830 - y) * K

# ------------------------------------------------------------------ SEH
def build_seh():
    cx_px = 440
    def x_(px): return (px - cx_px) * K
    J = full_joints({
        "Hips": (0, 0.05, 3.7), "Spine": (0, 0.05, 4.35), "Spine1": (0, 0.05, 5.0), "Spine2": (0, 0.05, 5.7),
        "Neck": (0, 0.05, 6.95), "Head": (0, 0.0, 7.25), "HeadTop_End": (0, 0.0, 9.4),
        "LeftShoulder": (0.4, 0.05, 6.6), "LeftArm": (1.3, 0.05, 6.5), "LeftForeArm": (2.55, 0.05, 6.45),
        "LeftHand": (3.5, 0.05, 6.44), "LeftHandTip": (4.06, 0.05, 6.44),
        "LeftUpLeg": (0.72, 0.05, 3.45), "LeftLeg": (0.74, 0.05, 1.95), "LeftFoot": (0.74, 0.15, 0.7),
        "LeftToeBase": (0.74, -0.55, 0.15), "LeftToe_End": (0.74, -1.0, 0.12),
    })
    arm = load_armature({k: v for k, v in J.items() if "HandTip" not in k})
    skin = mat("Skin", (240, 186, 150)); white = mat("ShirtWhite", (236, 234, 238))
    blue = mat("Blue", (38, 100, 205)); black = mat("Black", (24, 24, 29)); dark = mat("Dark", (14, 13, 16))
    capk = mat("CapBlack", (26, 25, 31)); hairc = mat("Hair", (48, 36, 32)); sole = mat("Sole", (214, 214, 218))
    navy = mat("Navy", (30, 45, 100))
    TOR = ["Hips", "Spine", "Spine1", "Spine2"]

    # torso de la camiseta (caja con hombros caídos)
    hy = 0.82
    loft("Torso", [rect_z(0, 0.05, z_(495), 1.30, hy), rect_z(0, 0.05, 5.6, 1.32, hy + 0.04),
                   rect_z(0, 0.05, 6.82, 1.30, hy - 0.04), rect_z(0, 0.05, 7.0, 0.85, 0.6)],
         white, TOR + ["LeftShoulder", "RightShoulder"], bevel=0.1)
    front = 0.05 - hy - 0.06
    # V azul adelante y atrás
    vband = [(-1.26, 6.74), (-0.6, 6.86), (0, z_(295)), (0.6, 6.86), (1.26, 6.74), (1.26, 6.38), (0, z_(360)), (-1.26, 6.38)]
    prism_front("VFront", vband, front - 0.02, 0.03, blue, TOR)
    prism_front("VBack", vband, 0.05 + hy + 0.03, 0.03, blue, TOR)
    # logos (recortes de la referencia)
    decal("A", (355, 252, 397, 292), (x_(376), front - 0.03, z_(272)), (0.5, 0.47), bones=TOR)
    decal("Escudo", (487, 249, 533, 299), (x_(510), front - 0.03, z_(274)), (0.54, 0.59), bones=TOR)

    def sleeve(sgn, side):
        s = sgn
        rings = [rect_x(s * 1.05, s * 1.05, 0.05, 0.78, 5.55, 6.98),
                 rect_x(s * 2.02, s * 2.36, 0.05, 0.73, z_(370), z_(268)),
                 rect_x(s * 2.25, s * 2.62, 0.05, 0.72, z_(378), z_(262))]
        loft(side + "Sleeve", rings, [white, blue], ["Spine2", side + "Shoulder", side + "Arm"],
             bevel=0.06, seg_mats=[0, 1])
        # brazo + mano tipo paleta con pulgar
        loft(side + "ArmSkin", [ngon_x(s * 1.7, 0.05, 6.44, 0.2), ngon_x(s * 2.4, 0.05, 6.44, 0.19), ngon_x(s * 3.0, 0.05, 6.44, 0.165), ngon_x(s * 3.35, 0.05, 6.44, 0.135), ngon_x(s * 3.62, 0.05, 6.44, 0.135)],
             skin, caps=(False, False), bones= [side + "Arm", side + "ForeArm", side + "Hand"])
        box(side + "Hand", (min(s * 3.42, s * 4.06), -0.07, 6.3), (max(s * 3.42, s * 4.06), 0.17, 6.6),
            skin, [side + "Hand"], bevel=0.05)
        box(side + "Thumb", (min(s * 3.45, s * 3.75), -0.25, 6.42), (max(s * 3.45, s * 3.75), -0.05, 6.58),
            skin, [side + "Hand"], bevel=0.03)
    mirror(sleeve)

    # cuello polo azul
    loft("CollarBand", [oct_z(0, 0.05, 6.86, 0.5, 0.56), oct_z(0, 0.05, 7.17, 0.48, 0.54)], blue, ["Spine2", "Neck"],
         caps=(False, False))
    def flap(sgn, side):
        pts = [(sgn * 0.04, 6.98), (sgn * 0.5, 7.02), (sgn * 0.62, 6.78), (sgn * 0.1, 6.62)]
        if sgn < 0: pts = list(reversed(pts))
        prism_front(side + "Flap", pts, front - 0.05, 0.05, blue, ["Spine2", "Neck"])
    mirror(flap)

    # cabeza (octógonos apilados), orejas, nariz, bigote, barba
    loft("Head", [oct_z(0, -0.05, z_(207), 0.42, 0.5), oct_z(0, -0.02, 7.62, 0.62, 0.72),
                  oct_z(0, 0, 8.0, 0.67, 0.78), oct_z(0, 0, 8.4, 0.66, 0.76), oct_z(0, 0, 8.62, 0.55, 0.66)],
         skin, ["Head"])
    tube_z("Neck", 0, 0.05, 6.85, 7.45, 0.33, 0.31, skin, ["Neck", "Head"])
    mirror(lambda s, side: box(side + "Ear", (min(s * 0.62, s * 0.92), -0.05, 7.69), (max(s * 0.62, s * 0.92), 0.18, 8.23),
                               skin, ["Head"], bevel=0.04))
    loft("Nose", [rect_z(0, -0.74, 7.68, 0.1, 0.06), rect_z(0, -0.8, 7.85, 0.07, 0.05)], skin, ["Head"])
    box("Mustache", (-0.2, -0.86, z_(186)), (0.2, -0.76, z_(177)), hairc, ["Head"], bevel=0.02)
    loft("Goatee", [rect_z(0, -0.62, z_(228), 0.03, 0.08), rect_z(0, -0.66, z_(196), 0.15, 0.09)], hairc, ["Head"])
    # anteojos
    mirror(lambda s, side: box(side + "Lens", (min(s * 0.06, s * 0.71), -0.92, z_(168)), (max(s * 0.06, s * 0.71), -0.8, z_(128)),
                               dark, ["Head"], bevel=0.04))
    box("Bridge", (-0.08, -0.9, 8.1), (0.08, -0.82, 8.18), dark, ["Head"])
    mirror(lambda s, side: box(side + "Temple", (min(s * 0.66, s * 0.72), -0.8, 8.12), (max(s * 0.66, s * 0.72), 0.25, 8.2),
                               dark, ["Head"]))
    # gorra: copa, visera (borde blanco abajo), botón, logo
    loft("Cap", [oct_z(0, 0, z_(112), 0.8, 0.86), oct_z(0, 0, z_(70), 0.77, 0.82), oct_z(0, 0.02, z_(45), 0.55, 0.6),
                 oct_z(0, 0.03, z_(36), 0.2, 0.22)], capk, ["Head"])
    box("BrimTop", (-0.72, -1.45, z_(118)), (0.72, -0.5, z_(110)), capk, ["Head"], bevel=0.03)
    box("BrimUnder", (-0.73, -1.47, z_(130)), (0.73, -0.5, z_(118)), white, ["Head"], bevel=0.03)
    box("CapButton", (-0.07, -0.05, 9.36), (0.07, 0.11, 9.44), capk, ["Head"])
    decal("Gorra", (403, 52, 477, 108), (0, -0.87, z_(80)), (0.88, 0.66), tilt=0.35, bones=["Head"])

    # short: dos piernas anchas con puño, y cintura
    SH = ["Hips", "LeftUpLeg", "RightUpLeg"]
    box("Waist", (-1.22, 0.05 - 0.85, z_(540)), (1.22, 0.05 + 0.85, z_(495)), black, SH, bevel=0.06)
    def leg(sgn, side):
        s = sgn
        def r(z, x0, x1, hy):
            a, b = sorted((s * x0, s * x1)); return rect_z((a + b) / 2, 0.05, z, (b - a) / 2, hy)
        loft(side + "Shorts", [r(z_(530), 0.0, 1.21, 0.84), r(z_(600), 0.0, 1.44, 0.86),
                               r(z_(640), 0.06, 1.46, 0.8), r(z_(645), 0.12, 1.36, 0.72), r(z_(686), 0.14, 1.32, 0.7)],
             [black, dark], ["Hips", side + "UpLeg", side + "Leg"], bevel=0.05, seg_mats=[0, 0, 1, 1])
        loft(side + "Shin", [oct_z(s * 0.72, 0.1, z, r, r) for z, r in ((0.45, 0.26), (1.0, 0.27), (1.5, 0.31), (2.3, 0.33))],
             skin, [side + "Leg", side + "Foot"], caps=(False, False))
        # zapatilla blanca: suela gris, capellada blanca, cordones y talón azul
        ft = [side + "Foot", side + "ToeBase"]
        loft(side + "Sole", [rect_z(s * 0.74, -0.27, 0.0, 0.47, 0.8), rect_z(s * 0.74, -0.27, z_(805), 0.47, 0.8)],
             sole, ft, bevel=0.05)
        loft(side + "Shoe", [rect_z(s * 0.74, -0.27, z_(805), 0.45, 0.77), rect_z(s * 0.74, -0.22, 0.6, 0.43, 0.7),
                             rect_z(s * 0.74, 0.08, 0.86, 0.38, 0.38)], white, ft, bevel=0.06)
        box(side + "Laces", (s * 0.74 - 0.26, -0.55, 0.6), (s * 0.74 + 0.26, -0.15, 0.82), navy, ft, bevel=0.03)
        box(side + "Heel", (s * 0.74 - 0.46, 0.25, 0.3), (s * 0.74 + 0.46, 0.55, 0.78), blue, ft, bevel=0.03)
    mirror(leg)
    finish(arm, J)

# ------------------------------------------------------------------ BRIZ
def build_briz():
    cx_px = 440
    def x_(px): return (px - cx_px) * K
    J = full_joints({
        "Hips": (0, 0.05, 3.7), "Spine": (0, 0.05, 4.35), "Spine1": (0, 0.05, 5.05), "Spine2": (0, 0.05, 5.9),
        "Neck": (0, 0.05, 7.3), "Head": (0, 0.0, 7.6), "HeadTop_End": (0, 0.0, 9.4),
        "LeftShoulder": (0.45, 0.05, 7.05), "LeftArm": (1.35, 0.05, 6.95), "LeftForeArm": (2.7, 0.05, 6.92),
        "LeftHand": (3.85, 0.05, 6.92), "LeftHandTip": (4.47, 0.05, 6.92),
        "LeftUpLeg": (0.7, 0.05, 3.45), "LeftLeg": (0.72, 0.05, 1.95), "LeftFoot": (0.72, 0.15, 0.72),
        "LeftToeBase": (0.72, -0.55, 0.15), "LeftToe_End": (0.72, -1.0, 0.12),
    })
    arm = load_armature({k: v for k, v in J.items() if "HandTip" not in k})
    skin = mat("Skin", (250, 196, 172)); red = mat("Red", (214, 38, 46)); black = mat("Black", (24, 22, 26))
    dark = mat("Dark", (12, 11, 13)); white = mat("White", (236, 236, 240)); hair = mat("Hair", (20, 19, 22))
    TOR = ["Hips", "Spine", "Spine1", "Spine2"]
    hy = 0.68

    # torso rojo con paneles laterales negros (cortes en x = ±0.97)
    t = loft("Torso", [rect_z(0, 0.05, z_(500), 1.29, hy), rect_z(0, 0.05, 7.2, 1.29, hy),
                       rect_z(0, 0.05, z_(205), 0.95, 0.52)], [red, black], TOR + ["LeftShoulder", "RightShoulder"],
             bevel=0.06)
    bm = bmesh.new(); bm.from_mesh(t.data)
    for x in (-1.12, -0.97, -0.5, 0.0, 0.5, 0.97, 1.12):
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(x, 0, 0), plane_no=(1, 0, 0))
    for f in bm.faces:
        if abs(f.calc_center_median().x) > 0.97: f.material_index = 1
    bm.to_mesh(t.data); bm.free()

    def sleeve(sgn, side):
        s = sgn
        rings = [rect_x(s * 1.1, s * 1.1, 0.05, 0.66, 5.9, 7.4), rect_x(s * 1.55, s * 1.55, 0.05, 0.65, 5.86, 7.38),
                 rect_x(s * 2.26, s * 2.48, 0.05, 0.64, z_(340), z_(212)), rect_x(s * 2.36, s * 2.62, 0.05, 0.64, z_(345), z_(210))]
        loft(side + "Sleeve", rings, [red, black], ["Spine2", side + "Shoulder", side + "Arm"], bevel=0.05,
             seg_mats=[1, 0, 1])
        loft(side + "ArmSkin", [ngon_x(s * 1.8, 0.05, 6.92, 0.21), ngon_x(s * 2.6, 0.05, 6.92, 0.2), ngon_x(s * 3.3, 0.05, 6.92, 0.175), ngon_x(s * 3.72, 0.05, 6.92, 0.145), ngon_x(s * 3.98, 0.05, 6.92, 0.145)],
             skin, caps=(False, False), bones= [side + "Arm", side + "ForeArm", side + "Hand"])
        box(side + "Hand", (min(s * 3.78, s * 4.47), -0.07, 6.76), (max(s * 3.78, s * 4.47), 0.17, 7.08),
            skin, [side + "Hand"], bevel=0.05)
        box(side + "Thumb", (min(s * 3.8, s * 4.12), -0.27, 6.9), (max(s * 3.8, s * 4.12), -0.05, 7.06),
            skin, [side + "Hand"], bevel=0.03)
    mirror(sleeve)

    front = 0.05 - hy - 0.06
    # cuello polo negro con V
    loft("CollarBand", [oct_z(0, 0.05, z_(225), 0.44, 0.5), oct_z(0, 0.05, z_(190), 0.4, 0.46)], black,
         ["Spine2", "Neck"], caps=(False, False))
    def flap(sgn, side):
        pts = [(sgn * 0.03, z_(200)), (sgn * 0.5, z_(196)), (sgn * 0.58, z_(222)), (sgn * 0.05, z_(234))]
        if sgn < 0: pts = list(reversed(pts))
        prism_front(side + "Flap", pts, front - 0.05, 0.05, black, ["Spine2", "Neck"])
    mirror(flap)

    # cabeza
    loft("Head", [oct_z(0, -0.04, z_(198), 0.34, 0.45), oct_z(0, -0.02, 7.72, 0.5, 0.64),
                  oct_z(0, 0, 8.1, 0.54, 0.7), oct_z(0, 0, 8.55, 0.53, 0.68), oct_z(0, 0.02, 8.85, 0.46, 0.6)],
         skin, ["Head"])
    tube_z("Neck", 0, 0.05, 7.1, 7.8, 0.28, 0.27, skin, ["Neck", "Head"])
    mirror(lambda s, side: box(side + "Ear", (min(s * 0.5, s * 0.69), -0.02, z_(152)), (max(s * 0.5, s * 0.69), 0.18, z_(115)),
                               skin, ["Head"], bevel=0.04))
    loft("Nose", [rect_z(0, -0.62, 7.98, 0.09, 0.06), rect_z(0, -0.68, 8.12, 0.06, 0.05)], skin, ["Head"])
    box("Mouth", (-0.13, -0.68, 7.8), (0.13, -0.6, 7.85), mat("Lips", (150, 70, 60)), ["Head"])
    mirror(lambda s, side: box(side + "Lens", (min(s * 0.05, s * 0.54), -0.8, z_(140)), (max(s * 0.05, s * 0.54), -0.69, z_(106)),
                               dark, ["Head"], bevel=0.04))
    box("Bridge", (-0.07, -0.78, 8.32), (0.07, -0.7, 8.4), dark, ["Head"])
    mirror(lambda s, side: box(side + "Temple", (min(s * 0.52, s * 0.58), -0.7, 8.32), (max(s * 0.52, s * 0.58), 0.25, 8.4),
                               dark, ["Head"]))
    # vincha roja con remaches blancos y visera hacia el costado
    loft("Headband", [oct_z(0, 0.0, z_(112), 0.6, 0.76), oct_z(0, 0.0, z_(85), 0.6, 0.76)], red, ["Head"], bevel=0.02)
    for x in (-0.17, 0.17):
        box(f"Rivet{x}", (x - 0.04, -0.79, z_(102)), (x + 0.04, -0.75, z_(94)), white, ["Head"])
    loft("Visor", [rect_z(0.8, -0.15, z_(122), 0.25, 0.48), rect_z(1.0, -0.18, z_(108), 0.16, 0.4)], red, ["Head"],
         bevel=0.02)
    # pelo: casquete + mechones en punta (pirámides de 4 lados)
    loft("HairCap", [oct_z(0, 0.02, z_(88), 0.62, 0.77), oct_z(0, 0.04, z_(62), 0.6, 0.74), oct_z(0, 0.05, z_(42), 0.42, 0.52)],
         hair, ["Head"])
    bm = bmesh.new()
    spikes = [(-0.45, -0.45), (-0.15, -0.55), (0.15, -0.55), (0.45, -0.45), (-0.55, -0.1), (-0.25, -0.2), (0.05, -0.25),
              (0.3, -0.15), (0.55, -0.1), (-0.4, 0.25), (-0.1, 0.15), (0.2, 0.2), (0.45, 0.3), (-0.2, 0.5), (0.15, 0.55)]
    for i, (x, y) in enumerate(spikes):
        zb = 9.0 - 0.25 * (x * x + y * y)
        out = V((x * 0.8, y * 0.6, 1.0)).normalized()
        base = V((x, y + 0.05, zb))
        tt = out.orthogonal().normalized(); bb = out.cross(tt)
        r = 0.2 + 0.04 * (i % 3)
        ring = [bm.verts.new(base + (tt * math.cos(a) + bb * math.sin(a)) * r) for a in (0.3, 1.87, 3.44, 5.01)]
        tip = bm.verts.new(base + out * (0.32 + 0.06 * (i % 2)))
        for k in range(4): bm.faces.new((ring[k], ring[(k + 1) % 4], tip))
        bm.faces.new(list(reversed(ring)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    PARTS.append((S.new_object("HairSpikes", bm, [hair]), ["Head"]))

    # short
    SH = ["Hips", "LeftUpLeg", "RightUpLeg"]
    box("Waist", (-1.1, 0.05 - 0.78, z_(545)), (1.1, 0.05 + 0.78, z_(500)), black, SH, bevel=0.05)
    def leg(sgn, side):
        s = sgn
        def r(z, x0, x1, hy):
            a, b = sorted((s * x0, s * x1)); return rect_z((a + b) / 2, 0.05, z, (b - a) / 2, hy)
        loft(side + "Shorts", [r(z_(535), 0.0, 1.1, 0.76), r(z_(610), 0.0, 1.28, 0.78), r(z_(648), 0.12, 1.22, 0.7),
                               r(z_(652), 0.3, 1.12, 0.5), r(z_(686), 0.32, 1.1, 0.48)],
             [black, dark], ["Hips", side + "UpLeg", side + "Leg"], bevel=0.05, seg_mats=[0, 0, 1, 1])
        # media roja con dos rayas blancas
        sx = s * 0.7
        zs = [0.45, z_(733), z_(726), z_(720), z_(711), 2.3]
        loft(side + "Sock", [oct_z(sx, 0.1, z, 0.27 + 0.03 * (z - 0.8), 0.27 + 0.03 * (z - 0.8), 8) for z in zs],
             [red, white], [side + "Leg", side + "Foot"], seg_mats=[0, 1, 0, 1, 0], caps=(False, False))
        # zapatilla negra: suela blanca, tres rayas blancas a los costados
        ft = [side + "Foot", side + "ToeBase"]
        loft(side + "Sole", [rect_z(s * 0.74, -0.27, 0.0, 0.48, 0.8), rect_z(s * 0.74, -0.27, z_(810), 0.48, 0.8)],
             white, ft, bevel=0.05)
        loft(side + "Shoe", [rect_z(s * 0.74, -0.27, z_(810), 0.46, 0.77), rect_z(s * 0.74, -0.22, 0.62, 0.44, 0.7),
                             rect_z(s * 0.74, 0.08, 0.88, 0.38, 0.38)], black, ft, bevel=0.06)
        for k in range(3):
            y0 = -0.45 + k * 0.22
            for xs in (s * 0.74 + 0.455, s * 0.74 - 0.455):
                loft(side + f"ShoeStripe{k}{xs:.2f}",
                     [[V((xs - 0.015, y0, 0.3)), V((xs + 0.015, y0, 0.3)), V((xs + 0.015, y0 + 0.08, 0.3)), V((xs - 0.015, y0 + 0.08, 0.3))],
                      [V((xs - 0.015, y0 + 0.2, 0.68)), V((xs + 0.015, y0 + 0.2, 0.68)), V((xs + 0.015, y0 + 0.28, 0.68)), V((xs - 0.015, y0 + 0.28, 0.68))]],
                     white, ft)
    mirror(leg)
    finish(arm, J)


C.reset()
{"seh": build_seh, "briz": build_briz}[WHO]()
