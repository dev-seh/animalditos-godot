"""Render de presentación en pose T (frente, fondo blanco).
Uso: blender -b <archivo.blend> --python tools/blender/render_tpose.py -- <salida.png> [resolución]
"""
import bpy, os, sys, math
sys.path.insert(0, os.path.dirname(__file__))
import common as C
from mathutils import Vector, Matrix

a = C.args()
out = a[0]; res = int(a[1]) if len(a) > 1 else 1536
scene = bpy.context.scene
for o in scene.objects:
    if o.type == "ARMATURE":
        o.data.pose_position = "REST"
        o.animation_data_clear()
    if o.type == "MESH" and o.name != "Body":
        o.hide_render = True          # arma suelta, referencias, marcadores
    if o.type in {"LIGHT", "CAMERA"}:
        bpy.data.objects.remove(o)
body = bpy.data.objects["Body"]

lo, hi = C.world_bbox([body]); center = (lo + hi) / 2; size = hi - lo
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
cam.data.type = "ORTHO"; cam.data.ortho_scale = max(size.x, size.z) * 1.08; cam.data.clip_end = 1000
cam.location = center + Vector((0, -50, 0))
cam.rotation_euler = (math.radians(90), 0, 0)
scene.collection.objects.link(cam); scene.camera = cam

def sun(name, energy, rot):
    l = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
    l.data.energy = energy; l.rotation_euler = [math.radians(r) for r in rot]
    scene.collection.objects.link(l)
sun("Key", 3.0, (55, 0, -30))
sun("Fill", 1.0, (70, 0, 60))
sun("Rim", 1.5, (110, 0, 180))

scene.world = scene.world or bpy.data.worlds.new("W")
scene.world.use_nodes = True
bg = scene.world.node_tree.nodes["Background"]
bg.inputs[0].default_value = (1, 1, 1, 1); bg.inputs[1].default_value = 0.6

r = scene.render
r.engine = "BLENDER_EEVEE"
r.resolution_x = res; r.resolution_y = res; r.resolution_percentage = 100
r.film_transparent = True
r.image_settings.file_format = "PNG"
scene.view_settings.view_transform = "Standard"
r.filepath = out
bpy.ops.render.render(write_still=True)
print("render:", out)
