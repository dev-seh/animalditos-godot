"""Etapa 1 de Seh: importa SehWithSword.fbx + el esqueleto Mixamo de anim_Run.fbx, los alinea,
separa la malla por material y guarda art_src/seh_stage1.blend (+ renders de control).
Uso: blender -b --factory-startup --python tools/blender/seh_prepare.py -- <dir_renders>
"""
import bpy, os, sys
sys.path.insert(0, os.path.dirname(__file__))
import common as C
from mathutils import Vector, Matrix

out_dir = C.args()[0] if C.args() else C.ART
os.makedirs(out_dir, exist_ok=True)
C.reset()

chibi = [o for o in C.import_fbx(os.path.join(C.PROJECT, "assets/characters/seh/SehWithSword.fbx")) if o.type == "MESH"][0]
chibi.name = "SehSrc"
C.apply_transforms(chibi)

mix = C.import_fbx(os.path.join(C.PROJECT, "assets/characters/seh/anim_Run.fbx"))
arm = [o for o in mix if o.type == "ARMATURE"][0]
arm.name = "Armature"
arm.animation_data_clear()
for pb in arm.pose.bones:
    pb.matrix_basis = Matrix()
ref_meshes = [o for o in mix if o.type == "MESH"]
C.select_only([arm] + ref_meshes, arm)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for i, m in enumerate(ref_meshes):
    m.name = f"MixRef{i}"
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)

# separar el arma (Material.005) y el resto por material
parts = C.separate_by_material(chibi)
names = {"Material.001": "SehBody", "Material.002": "SehCig", "Material.003": "SehShirt", "Material.005": "Weapon"}
for p in parts:
    mn = p.data.materials[0].name if p.data.materials else "?"
    p.name = names.get(mn, "Seh_" + mn)
body_parts = [p for p in parts if p.name != "Weapon"]

# alinear: misma altura que la malla Mixamo, centrado en XY, pies en el mismo piso (Z arriba)
rlo, rhi = C.world_bbox(ref_meshes)
lo, hi = C.world_bbox(body_parts)
k = (rhi.z - rlo.z) / (hi.z - lo.z)
rc = Vector(((rlo.x + rhi.x) / 2, (rlo.y + rhi.y) / 2, rlo.z))
c = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
align = Matrix.Translation(rc) @ Matrix.Scale(k, 4) @ Matrix.Translation(-c)
for p in parts:
    p.matrix_world = align @ p.matrix_world
    C.apply_transforms(p)
print(f"escala chibi -> mixamo: {k:.4f}")
print("ref bbox", rlo, rhi)
print("chibi bbox", C.world_bbox(body_parts))
for p in parts:
    print(f"  {p.name:12} tris={C.tris(p)}")

for m in ref_meshes:
    m.hide_render = True
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(C.ART, "seh_stage1.blend"))

# render de control: chibi en rayos X + articulaciones Mixamo
marks = C.bone_markers(arm, radius=0.025)
C.render_views(os.path.join(out_dir, "seh_fit"), body_parts + marks, xray=True,
               views=(("front", 0), ("side", 90)))
