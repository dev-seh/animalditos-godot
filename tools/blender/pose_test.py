"""Renderiza el modelo rigueado con animaciones Mixamo reales para revisar deformaciones.
Uso: blender -b <blend con Armature + Body> --python tools/blender/pose_test.py -- <seh|briz> <prefijo_salida>
"""
import bpy, os, sys
sys.path.insert(0, os.path.dirname(__file__))
import common as C

who, prefix = C.args()[:2]
arm, body = bpy.data.objects["Armature"], bpy.data.objects["Body"]
for o in bpy.data.objects:
    if o.type == "MESH" and o is not body: o.hide_render = True
for anim_file, frames in (("anim_Fast Run.fbx", (5, 12)), ("anim_Look Behind Run.fbx", (10,)), ("anim_Run.fbx", (8,))):
    path = os.path.join(C.PROJECT, f"assets/characters/{'seh' if who == 'oink' else who}", anim_file)
    if not os.path.exists(path): continue
    new = C.import_fbx(path)
    act = [o for o in new if o.type == "ARMATURE"][0].animation_data.action
    for o in new: bpy.data.objects.remove(o)
    arm.animation_data_create(); arm.animation_data.action = act
    if hasattr(arm.animation_data, "action_slot") and act.slots:
        arm.animation_data.action_slot = act.slots[0]
    try:
        curves = act.fcurves
    except AttributeError:
        curves = [fc for l in act.layers for st in l.strips for bag in st.channelbags for fc in bag.fcurves]
    for fc in curves:
        if fc.data_path.endswith("location"): fc.mute = True
    for fr in frames:
        bpy.context.scene.frame_set(fr)
        C.render_views(f"{prefix}_{anim_file[5:-4].replace(' ', '')}_{fr}", [body], engine="BLENDER_EEVEE",
                       views=(("front", 0), ("threequarter", 35), ("side", 90)))
print("poses listas")
