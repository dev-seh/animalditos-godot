"""Utilidades compartidas por los scripts de Blender (importar con sys.path)."""
import bpy, bmesh, os, sys, math
from mathutils import Vector
from mathutils.bvhtree import BVHTree

PROJECT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ART = os.path.join(PROJECT, "art_src")


def args():
    return sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_fbx(path, **kw):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path, **kw)
    return [o for o in bpy.data.objects if o not in before]


def select_only(objs, active=None):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active or (objs[0] if objs else None)


def apply_transforms(ob):
    select_only([ob])
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def world_bbox(objs):
    lo = Vector((1e9,) * 3); hi = Vector((-1e9,) * 3)
    for o in objs:
        if o.type == "MESH":
            pts = [o.matrix_world @ v.co for v in o.data.vertices]
        else:
            pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
        for w in pts:
            lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
    return lo, hi


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def separate_by_material(ob):
    select_only([ob])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.separate(type="MATERIAL")
    bpy.ops.object.mode_set(mode="OBJECT")
    parts = list(bpy.context.selected_objects)
    for p in parts:  # cada parte queda sólo con su material
        used = {poly.material_index for poly in p.data.polygons}
        if len(used) == 1:
            idx = used.pop()
            mat = p.material_slots[idx].material
            p.data.materials.clear()
            p.data.materials.append(mat)
            for poly in p.data.polygons:
                poly.material_index = 0
    return parts


def render_views(path_prefix, objs, views=(("front", 0), ("side", 90)), engine="BLENDER_WORKBENCH",
                 xray=False, res=768, extra_dist=2.0):
    scene = bpy.context.scene
    lo, hi = world_bbox(objs)
    center = (lo + hi) / 2; size = (hi - lo).length
    cam_data = bpy.data.cameras.new("RCam"); cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(hi - lo) * 1.1; cam_data.clip_end = size * 10
    cam = bpy.data.objects.new("RCam", cam_data); scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.engine = engine
    scene.render.resolution_x = scene.render.resolution_y = res
    scene.render.film_transparent = True
    if engine == "BLENDER_WORKBENCH":
        sh = scene.display.shading
        sh.light = "STUDIO"; sh.color_type = "TEXTURE"
        sh.show_xray = xray; sh.xray_alpha = 0.35
    else:
        if not any(o.type == "LIGHT" for o in scene.objects):
            sun = bpy.data.objects.new("RSun", bpy.data.lights.new("RSun", "SUN"))
            sun.data.energy = 3; sun.rotation_euler = (math.radians(50), 0, math.radians(30))
            scene.collection.objects.link(sun)
        if scene.world is None:
            scene.world = bpy.data.worlds.new("W")
        scene.world.use_nodes = True
        bg = scene.world.node_tree.nodes.get("Background")
        if bg:
            bg.inputs[0].default_value = (0.8, 0.8, 0.85, 1); bg.inputs[1].default_value = 0.9
    out = []
    for label, ang in views:
        a = math.radians(ang)
        d = Vector((math.sin(a), -math.cos(a), 0.1)).normalized()
        cam.location = center + d * size * extra_dist
        cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = f"{path_prefix}_{label}.png"
        bpy.ops.render.render(write_still=True)
        out.append(scene.render.filepath)
    bpy.data.objects.remove(cam)
    return out


def bone_markers(arm, radius=0.03, names=None):
    """Esferas en las cabezas de los huesos (para ver el esqueleto en renders)."""
    mat = bpy.data.materials.get("Marker") or bpy.data.materials.new("Marker")
    mat.diffuse_color = (1, 0.1, 0.1, 1)
    made = []
    for b in arm.data.bones:
        if names and b.name not in names: continue
        bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, location=arm.matrix_world @ b.head_local,
                                             segments=8, ring_count=6)
        s = bpy.context.active_object; s.name = "MK_" + b.name
        s.data.materials.append(mat); s.color = (1, 0.1, 0.1, 1)
        made.append(s)
    return made


# ---- limpieza de mallas ----

def basic_clean(ob, dist=1e-4):
    bm = bmesh.new(); bm.from_mesh(ob.data)
    n0 = len(bm.verts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    loose_e = [e for e in bm.edges if not e.link_faces]
    bmesh.ops.delete(bm, geom=loose_e, context="EDGES")
    bmesh.ops.dissolve_degenerate(bm, dist=dist * 0.1, edges=bm.edges)
    bm.to_mesh(ob.data); bm.free()
    print(f"  {ob.name}: merge/loose {n0} -> {len(ob.data.vertices)} verts")

def fibonacci_dirs(n):
    pts = []
    g = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        z = 1 - 2 * (i + 0.5) / n; r = math.sqrt(1 - z * z)
        pts.append(Vector((math.cos(g * i) * r, math.sin(g * i) * r, z)))
    return pts

def remove_hidden(ob, occluders, n_dirs=96, eps=0.01, min_dz=-0.3, keep=None):
    """Borra caras de ob desde las que ningún rayo (en el hemisferio de su normal) escapa al exterior.
    min_dz: sólo se prueban direcciones con z >= min_dz (la cámara del juego nunca mira desde abajo).
    keep(punto) -> True para no borrar nunca esa cara (p. ej. los brazos bajo la manga)."""
    dg = bpy.context.evaluated_depsgraph_get()
    bm_all = bmesh.new()
    for o in [ob] + occluders:
        tmp = bmesh.new(); tmp.from_mesh(o.data); tmp.transform(o.matrix_world)
        me = bpy.data.meshes.new("tmp"); tmp.to_mesh(me); tmp.free()
        bm_all.from_mesh(me); bpy.data.meshes.remove(me)
    tree = BVHTree.FromBMesh(bm_all)
    dirs = fibonacci_dirs(n_dirs)
    bm = bmesh.new(); bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    hidden = []
    for f in bm.faces:
        c = ob.matrix_world @ f.calc_center_median()
        if keep and keep(c): continue
        nrm = (ob.matrix_world.to_3x3() @ f.normal).normalized()
        # probamos desde el centro y desde los vértices: si algo ve afuera, la cara se queda
        samples = [c] + [ob.matrix_world @ v.co for v in f.verts]
        visible = False
        for s in samples:
            o = s + nrm * eps
            for d in dirs:
                if d.dot(nrm) <= 0.05 or d.z < min_dz: continue
                hit = tree.ray_cast(o, d)
                if hit[0] is None:
                    visible = True; break
            if visible: break
        if not visible: hidden.append(f)
    print(f"  {ob.name}: {len(hidden)} de {len(bm.faces)} caras ocultas -> borradas")
    bmesh.ops.delete(bm, geom=hidden, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(ob.data); bm.free(); bm_all.free()

def decimate_to(ob, target):
    t0 = tris(ob)
    if t0 <= target: return
    select_only([ob])
    m = ob.modifiers.new("Dec", "DECIMATE")
    m.decimate_type = "COLLAPSE"; m.ratio = target / t0; m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=m.name)
    print(f"  {ob.name}: decimate {t0} -> {tris(ob)}")

def push_under(ob, cover, reach=0.35, gap=0.04):
    """Vértices de ob que asoman por fuera de cover (la remera ya decimada): los mete por debajo."""
    bm = bmesh.new(); bm.from_mesh(cover.data); bm.transform(cover.matrix_world)
    tree = BVHTree.FromBMesh(bm); bm.free()
    mw = ob.matrix_world; inv = mw.inverted(); n3 = mw.to_3x3()
    moved = 0
    for v in ob.data.vertices:
        p = mw @ v.co; n = (n3 @ v.normal).normalized()
        if tree.ray_cast(p + n * 1e-4, n, reach)[0] is not None:
            continue  # ya está tapado
        hit = tree.ray_cast(p, -n, reach)[0]
        if hit is not None:
            v.co = inv @ (hit - n * gap); moved += 1
    print(f"  {ob.name}: {moved} vértices metidos bajo {cover.name}")

