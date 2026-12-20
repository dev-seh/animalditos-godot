"""Reporte de un .blend o .fbx: objetos, tris, materiales, rigs y problemas de malla.
Uso: blender -b --factory-startup --python tools/blender/inspect.py -- <archivo> <out_dir> [--render]
Nunca guarda el archivo de entrada.
"""
import bpy, bmesh, sys, os, json, math
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
src, out_dir = argv[0], argv[1]
do_render = "--render" in argv
os.makedirs(out_dir, exist_ok=True)
name = os.path.splitext(os.path.basename(src))[0].replace(" ", "_")

if src.lower().endswith(".blend"):
    bpy.ops.wm.open_mainfile(filepath=src, load_ui=False)
else:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=src)

def mesh_stats(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    me_eval = ob.evaluated_get(dg).to_mesh()
    tris_eval = sum(len(p.vertices) - 2 for p in me_eval.polygons)
    ob.evaluated_get(dg).to_mesh_clear()
    bm = bmesh.new(); bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    tris = sum(len(f.verts) - 2 for f in bm.faces)
    loose_v = sum(1 for v in bm.verts if not v.link_faces)
    loose_e = sum(1 for e in bm.edges if not e.link_faces)
    nonman = sum(1 for e in bm.edges if not e.is_manifold and e.link_faces)
    degen = sum(1 for f in bm.faces if f.calc_area() < 1e-10)
    # vértices duplicados (misma posición)
    seen, dup = {}, 0
    for v in bm.verts:
        k = tuple(round(c, 5) for c in v.co)
        if k in seen: dup += 1
        else: seen[k] = 1
    islands = 0
    visited = set()
    for v in bm.verts:
        if v.index in visited: continue
        islands += 1
        stack = [v]
        while stack:
            x = stack.pop()
            if x.index in visited: continue
            visited.add(x.index)
            stack.extend(e.other_vert(x) for e in x.link_edges)
    bm.free()
    return {
        "verts": len(ob.data.vertices), "tris": tris, "tris_evaluated": tris_eval,
        "loose_verts": loose_v, "loose_edges": loose_e, "nonmanifold_edges": nonman,
        "degenerate_faces": degen, "duplicate_verts": dup, "islands": islands,
        "uv_layers": [u.name for u in ob.data.uv_layers],
        "vertex_groups": len(ob.vertex_groups), "shape_keys": len(ob.data.shape_keys.key_blocks) if ob.data.shape_keys else 0,
    }

report = {"file": src, "scenes": [s.name for s in bpy.data.scenes], "objects": [], "materials": {}, "images": {}}
for ob in bpy.data.objects:
    e = {"name": ob.name, "type": ob.type, "parent": ob.parent.name if ob.parent else None,
         "hidden": ob.hide_get() if ob.name in bpy.context.view_layer.objects else "not_in_view_layer",
         "hide_render": ob.hide_render, "collections": [c.name for c in ob.users_collection],
         "location": list(ob.location), "scale": list(ob.scale),
         "dimensions": [round(d, 4) for d in ob.dimensions],
         "modifiers": [f"{m.type}:{m.name}" for m in ob.modifiers]}
    if ob.type == "MESH":
        e.update(mesh_stats(ob))
        e["materials"] = [s.material.name if s.material else None for s in ob.material_slots]
    if ob.type == "ARMATURE":
        e["bones"] = len(ob.data.bones)
        e["bone_sample"] = [b.name for b in ob.data.bones][:6]
    report["objects"].append(e)
for m in bpy.data.materials:
    if m.users == 0: continue
    imgs = []
    if m.use_nodes:
        imgs = [n.image.name for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image]
    report["materials"][m.name] = {"users": m.users, "images": imgs,
                                   "diffuse": [round(c, 3) for c in m.diffuse_color]}
for im in bpy.data.images:
    report["images"][im.name] = {"path": im.filepath, "size": list(im.size), "packed": bool(im.packed_file)}

total = sum(o.get("tris", 0) for o in report["objects"])
report["total_tris"] = total
with open(os.path.join(out_dir, name + ".json"), "w", encoding="utf-8") as f:
    json.dump(report, f, indent=1, ensure_ascii=False)

print(f"=== {src}\n total tris (base): {total}")
for o in report["objects"]:
    if o["type"] == "MESH":
        print(f" MESH {o['name']!r:40} tris={o['tris']:>7} eval={o['tris_evaluated']:>7} isl={o['islands']:>4} dup={o['duplicate_verts']:>5} "
              f"loose={o['loose_verts']}/{o['loose_edges']} nonman={o['nonmanifold_edges']} vg={o['vertex_groups']} "
              f"hid={o['hidden']}/{o['hide_render']} mods={o['modifiers']} mats={o['materials']}")
    else:
        print(f" {o['type']} {o['name']!r} parent={o['parent']} " + (f"bones={o.get('bones')} {o.get('bone_sample')}" if o['type']=='ARMATURE' else ""))

if do_render:
    scene = bpy.context.scene
    meshes = [o for o in scene.objects if o.type == "MESH" and not o.hide_render and o.visible_get()]
    if not meshes:
        meshes = [o for o in scene.objects if o.type == "MESH"]
    lo = Vector((1e9,) * 3); hi = Vector((-1e9,) * 3)
    for o in meshes:
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
    center = (lo + hi) / 2; size = (hi - lo).length
    cam_data = bpy.data.cameras.new("InspCam"); cam_data.type = "ORTHO"; cam_data.ortho_scale = max(hi - lo) * 1.15
    cam = bpy.data.objects.new("InspCam", cam_data); scene.collection.objects.link(cam)
    light = bpy.data.objects.new("InspSun", bpy.data.lights.new("InspSun", "SUN"))
    light.data.energy = 3; light.rotation_euler = (math.radians(50), 0, math.radians(30))
    scene.collection.objects.link(light)
    scene.camera = cam
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = scene.render.resolution_y = 768
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    if scene.world is None:
        scene.world = bpy.data.worlds.new("W")
    # z-up: frente = -Y
    for label, ang in (("front", 0), ("side", 90), ("threequarter", 35), ("back", 180)):
        a = math.radians(ang)
        d = Vector((math.sin(a), -math.cos(a), 0.15)).normalized()
        cam.location = center + d * size * 2
        cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam_data.clip_end = size * 5
        scene.render.filepath = os.path.join(out_dir, f"{name}_{label}.png")
        bpy.ops.render.render(write_still=True)
    print("renders en", out_dir)
