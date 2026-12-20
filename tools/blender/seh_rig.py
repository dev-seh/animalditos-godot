"""Etapa 3 de Seh: encaja el esqueleto Mixamo en el chibi, calcula pesos y exporta.
Lee art_src/seh_stage2.blend (limpio) o seh_stage2b.blend (con estilo, ver seh_style.py); guarda seh_stage3.blend, art_src/seh_rigged.glb y art_src/seh_joints.json.
 - los huesos sólo se TRASLADAN (misma rotación de reposo) para que las animaciones Mixamo sigan sirviendo
 - cuerpo: pesos automáticos (bone heat); accesorios de la cabeza y el pucho: 100% Head
 - remera: pesos transferidos del cuerpo (cara más cercana interpolada) y suavizados
Uso: blender -b art_src/seh_stage2b.blend --python tools/blender/seh_rig.py -- <dir_renders>
"""
import bpy, os, sys, json, math
sys.path.insert(0, os.path.dirname(__file__))
import common as C
import stylize as S
from mathutils import Vector

out_dir = C.args()[0] if C.args() else C.ART
os.makedirs(out_dir, exist_ok=True)
P = "mixamorig:"

# Articulaciones del chibi medidas por secciones de la malla (Blender: Z arriba, frente = -Y).
# Lado izquierdo (x > 0); el derecho se espeja.
JOINTS = {
    "Hips": (0, 0.05, 3.6), "Spine": (0, 0.05, 4.2), "Spine1": (0, 0.05, 4.9), "Spine2": (0, 0.05, 5.6),
    "Neck": (0, 0.08, 6.95), "Head": (0, 0.05, 7.3), "HeadTop_End": (0, 0.0, 9.45),
    "LeftShoulder": (0.45, 0.05, 6.7), "LeftArm": (1.3, 0.12, 6.55), "LeftForeArm": (2.3, 0.08, 6.46),
    "LeftHand": (3.2, 0.05, 6.37),
    "LeftUpLeg": (0.72, 0.08, 3.3), "LeftLeg": (0.74, 0.12, 1.75), "LeftFoot": (0.75, 0.15, 0.45),
    "LeftToeBase": (0.75, -0.5, 0.1), "LeftToe_End": (0.75, -0.92, 0.08),
}
for k, (x, y, z) in list(JOINTS.items()):
    if k.startswith("Left"):
        JOINTS["Right" + k[4:]] = (-x, y, z)

arm = bpy.data.objects["Armature"]
original = {b.name: list(b.head_local) for b in arm.data.bones}

C.select_only([arm])
bpy.ops.object.mode_set(mode="EDIT")
for eb in arm.data.edit_bones:
    eb.use_connect = False
for eb in arm.data.edit_bones:
    key = eb.name[len(P):]
    if key not in JOINTS: raise SystemExit(f"falta articulación para {eb.name}")
    d = Vector(JOINTS[key]) - eb.head
    eb.head += d; eb.tail += d   # traslación pura: no cambia la rotación de reposo
bpy.ops.object.mode_set(mode="OBJECT")
fitted = {b.name: list(b.head_local) for b in arm.data.bones}

body, shirt = bpy.data.objects["SehBody"], bpy.data.objects["SehShirt"]
collar = bpy.data.objects.get("Acc_Collar")   # sólo en la versión con estilo (stage2b)
shoes = [o for o in bpy.data.objects if o.name.startswith("Acc_Shoe")]
if "SehCig" in bpy.data.objects:                 # sin pipa/pucho en la boca: el faso es el arma
    bpy.data.objects.remove(bpy.data.objects["SehCig"])
for o in [x for x in [body, shirt, collar] if x] + shoes:
    o.vertex_groups.clear()
    for m in list(o.modifiers):
        if m.type == "ARMATURE": o.modifiers.remove(m)

# accesorios de la cabeza (piezas sueltas enteras por encima del cuello) -> rígidos a Head
C.select_only([body])
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.separate(type="LOOSE"); bpy.ops.object.mode_set(mode="OBJECT")
pieces = list(bpy.context.selected_objects)
neck_z = JOINTS["Head"][2] - 0.1
rigid = [p for p in pieces if min((p.matrix_world @ v.co).z for v in p.data.vertices) > neck_z]
soft = [p for p in pieces if p not in rigid]
print("piezas rígidas (Head):", [(p.name, C.tris(p)) for p in rigid])
print("piezas con pesos automáticos:", [(p.name, C.tris(p)) for p in soft])
C.select_only(soft, soft[0]); bpy.ops.object.join(); body = bpy.context.active_object; body.name = "SehBody"

def rigid_to(o, bone):
    vg = o.vertex_groups.new(name=bone)
    vg.add(range(len(o.data.vertices)), 1.0, "REPLACE")

C.select_only([body, arm], arm)
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
empty = [vg.name for vg in body.vertex_groups if not any(vg.index in [g.group for g in v.groups] for v in body.data.vertices[:1])]
unweighted = sum(1 for v in body.data.vertices if not any(g.weight > 0 for g in v.groups))
print(f"cuerpo: {len(body.vertex_groups)} grupos, {unweighted} vértices sin peso")

for o in rigid:
    rigid_to(o, P + "Head")

# remera: transferir del cuerpo
for vg in body.vertex_groups:
    shirt.vertex_groups.new(name=vg.name)
dt = shirt.modifiers.new("WT", "DATA_TRANSFER")
dt.object = body; dt.use_vert_data = True; dt.data_types_verts = {"VGROUP_WEIGHTS"}
dt.vert_mapping = "POLYINTERP_NEAREST"
dt.layers_vgroup_select_src = "ALL"; dt.layers_vgroup_select_dst = "NAME"
C.select_only([shirt]); bpy.ops.object.modifier_apply(modifier=dt.name)

def tidy(o, smooth=0):
    C.select_only([o])
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    if smooth:
        bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.5, repeat=smooth)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    bpy.ops.object.vertex_group_clean(group_select_mode="ALL", limit=0.01)
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")

tidy(body, smooth=2)
tidy(shirt, smooth=2)
S.fix_shirt_weights(shirt)
S.conform_under(body, shirt)

# cuello: sigue a la remera
if collar:
    S.transfer_weights(collar, shirt)
    tidy(collar, smooth=2)

# zapatillas: rígidas al pie, la punta pasa a ToeBase (el frente es -Y)
def shoe_weights(o, side):
    o.vertex_groups.clear()
    foot = o.vertex_groups.new(name=P + side + "Foot"); toe = o.vertex_groups.new(name=P + side + "ToeBase")
    y0, y1 = JOINTS["LeftFoot"][1] - 0.35, JOINTS["LeftToeBase"][1] - 0.05
    for v in o.data.vertices:
        y = (o.matrix_world @ v.co).y
        t = min(1.0, max(0.0, (y0 - y) / (y0 - y1))); t = t * t * (3 - 2 * t)
        if 1 - t > 0.001: foot.add([v.index], 1 - t, "REPLACE")
        if t > 0.001: toe.add([v.index], t, "REPLACE")
for sh in shoes:
    shoe_weights(sh, "Left" if sh.name.endswith("L") else "Right")

# unir todo en una sola malla "Body" con armature
parts = [x for x in [body, shirt, collar] if x] + shoes + rigid
C.select_only(parts, body); bpy.ops.object.join()
body = bpy.context.active_object; body.name = "Body"
for m in list(body.modifiers):
    if m.type == "ARMATURE": body.modifiers.remove(m)
body.parent = arm
mod = body.modifiers.new("Armature", "ARMATURE"); mod.object = arm
print(f"Body final: {C.tris(body)} tris, {len(body.data.materials)} materiales: {[m.name for m in body.data.materials]}")

for o in list(bpy.data.objects):
    if o.name.startswith("MixRef"):
        bpy.data.objects.remove(o)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(C.ART, "seh_stage3.blend"))

with open(os.path.join(C.ART, "seh_joints.json"), "w") as f:
    json.dump({"original": original, "fitted": fitted}, f, indent=1)

# export glTF (sin animaciones ni arma)
C.select_only([arm, body], arm)
bpy.ops.export_scene.gltf(filepath=os.path.join(C.ART, "seh_rigged.glb"), export_format="GLB",
                          use_selection=True, export_animations=False, export_skins=True,
                          export_all_influences=False, export_yup=True, export_apply=False)
print("exportado seh_rigged.glb")

# prueba de deformación con animaciones Mixamo reales (sin la traslación de la cadera)
bpy.data.objects["Weapon"].hide_render = True
for anim_file, frames in (("anim_Fast Run.fbx", (5, 12)), ("anim_Look Behind Run.fbx", (10,))):
    new = C.import_fbx(os.path.join(C.PROJECT, "assets/characters/seh", anim_file))
    src_arm = [o for o in new if o.type == "ARMATURE"][0]
    act = src_arm.animation_data.action
    for o in new: bpy.data.objects.remove(o)
    arm.animation_data_create(); arm.animation_data.action = act
    if hasattr(arm.animation_data, "action_slot") and act.slots:
        arm.animation_data.action_slot = act.slots[0]
    try:
        curves = act.fcurves
    except AttributeError:
        curves = [fc for layer in act.layers for strip in layer.strips for bag in strip.channelbags for fc in bag.fcurves]
    for fc in curves:
        if fc.data_path.endswith("location"): fc.mute = True
    for fr in frames:
        bpy.context.scene.frame_set(fr)
        C.render_views(os.path.join(out_dir, f"seh_pose_{anim_file[5:-4].replace(' ', '')}_{fr}"), [body],
                       engine="BLENDER_EEVEE", views=(("threequarter", 35), ("side", 90)))
