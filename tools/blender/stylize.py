"""Herramientas de estilo low-poly para los personajes (ver la referencia del usuario):
materiales lisos, selección de caras por color de textura, franjas, cuello polo, zapatillas,
pelo de pinchos, facetado y pesos para piezas nuevas."""
import bpy, bmesh, math
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
import common as C


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def flat_material(name, srgb):
    """Material liso (sin textura). srgb: (r, g, b) 0..255 o 0..1."""
    m = bpy.data.materials.get(name)
    if m: return m
    rgb = [x / 255 if max(srgb) > 1 else x for x in srgb]
    lin = [srgb_to_linear(x) for x in rgb]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*lin, 1)
    bsdf.inputs["Roughness"].default_value = 1.0
    m.diffuse_color = (*lin, 1)
    return m


def _texture(mat):
    if not mat or not mat.use_nodes: return None
    for n in mat.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image:
            im = n.image
            w, h = im.size
            px = np.empty(w * h * 4, dtype=np.float32)
            im.pixels.foreach_get(px)
            return px.reshape(h, w, 4)
    return None


def face_colors(ob):
    """Color (sRGB 0..1) de la textura en el centro UV de cada cara: lista de (rgb o None)."""
    me = ob.data
    uv = me.uv_layers.active.data if me.uv_layers.active else None
    tex = [_texture(s.material) for s in ob.material_slots]
    out = []
    for p in me.polygons:
        t = tex[p.material_index] if p.material_index < len(tex) else None
        if t is None or uv is None:
            out.append(None); continue
        u = sum(uv[i].uv[0] for i in p.loop_indices) / p.loop_total
        v = sum(uv[i].uv[1] for i in p.loop_indices) / p.loop_total
        h, w = t.shape[:2]
        x = int((u % 1.0) * (w - 1)); y = int((v % 1.0) * (h - 1))
        out.append(tuple(t[y, x, :3]))
    return out


def assign_faces(ob, face_idx, mat):
    if mat.name not in [m.name for m in ob.data.materials if m]:
        ob.data.materials.append(mat)
    mi = [m.name if m else None for m in ob.data.materials].index(mat.name)
    for i in face_idx:
        ob.data.polygons[i].material_index = mi
    return mi


def world_center(ob, p):
    return ob.matrix_world @ p.center


def bands(ob, face_idx, axis, edges, mats):
    """Asigna mats[k] a las caras cuyo centro (coord axis) cae en la franja k definida por edges."""
    groups = [[] for _ in mats]
    for i in face_idx:
        c = world_center(ob, ob.data.polygons[i])[axis]
        k = sum(1 for e in edges if c > e)
        groups[min(k, len(mats) - 1)].append(i)
    for g, m in zip(groups, mats):
        if g: assign_faces(ob, g, m)


def flatten(ob, target=None):
    if target: C.decimate_to(ob, target)
    C.select_only([ob])
    for m in list(ob.modifiers):
        if m.type == "NODES" and "Smooth" in m.name:
            ob.modifiers.remove(m)
    bpy.ops.object.shade_flat()


def new_object(name, bm, mats):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    for m in mats: me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def convex_hull_object(name, points, mat, inflate=1.0, center=None):
    bm = bmesh.new()
    c = center if center is not None else sum(points, Vector()) / len(points)
    verts = [bm.verts.new(c + (p - c) * inflate) for p in points]
    res = bmesh.ops.convex_hull(bm, input=verts)
    # borrar lo que no quedó en el casco
    unused = list({g for g in res["geom_interior"] + res["geom_unused"] if isinstance(g, bmesh.types.BMVert)})
    bmesh.ops.delete(bm, geom=unused, context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_object(name, bm, [mat])


def boundary_loops(ob):
    """Lazos de aristas de borde (listas de posiciones en mundo)."""
    bm = bmesh.new(); bm.from_mesh(ob.data); bm.transform(ob.matrix_world)
    bedges = {e for e in bm.edges if e.is_boundary}
    loops = []
    while bedges:
        e = bedges.pop(); chain = [e.verts[0], e.verts[1]]
        grow = True
        while grow:
            grow = False
            v = chain[-1]
            for e2 in v.link_edges:
                if e2 in bedges:
                    bedges.discard(e2); chain.append(e2.other_vert(v)); grow = True; break
        loops.append([v.co.copy() for v in chain])
    bm.free()
    return loops


def collar(center, rx, ry, z0, mat, segs=20, gap_deg=28, up=0.2, fold=1.5, drop=0.06, th=0.05):
    """Cuello doblado: sube desde el escote y cae hacia afuera sobre los hombros; abierto adelante (-Y)."""
    bm = bmesh.new()
    rings = []
    angs = []
    for i in range(segs + 1):
        a0 = math.radians(-90 + gap_deg); a1 = math.radians(270 - gap_deg)
        angs.append(a0 + (a1 - a0) * i / segs)
    for (k, dz) in ((1.0, 0.0), (1.08, up), (fold, -drop)):
        rings.append([bm.verts.new(Vector((center.x + math.cos(a) * rx * k, center.y + math.sin(a) * ry * k, z0 + dz)))
                      for a in angs])
    for r in range(2):
        for i in range(segs):
            bm.faces.new((rings[r][i], rings[r][i + 1], rings[r + 1][i + 1], rings[r + 1][i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = new_object("Acc_Collar", bm, [mat])
    C.select_only([ob])
    m = ob.modifiers.new("Solid", "SOLIDIFY"); m.thickness = th; m.offset = 0
    bpy.ops.object.modifier_apply(modifier=m.name)
    return ob


def fib_hemisphere(n, min_z=0.0):
    pts = []
    g = math.pi * (3 - math.sqrt(5))
    i = 0; k = 0
    while len(pts) < n and k < n * 10:
        z = 1 - (k + 0.5) / (n * 2.2); r = math.sqrt(max(0, 1 - z * z))
        if z >= min_z: pts.append(Vector((math.cos(g * k) * r, math.sin(g * k) * r, z)))
        k += 1
    return pts


def make_spiky_hair(center, radii, mat, n=26, length=0.55, base=0.32, min_z=0.15, tilt_back=0.25, cap=True):
    """Pelo de pinchos: casquete elipsoidal + conos de 5 lados apuntando hacia afuera/arriba."""
    bm = bmesh.new()
    rx, ry, rz = radii
    if cap:
        res = bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=1.0)
        for v in bm.verts:
            v.co = Vector((v.co.x * rx, v.co.y * ry, v.co.z * rz)) + center
        low = [v for v in bm.verts if v.co.z < center.z + rz * (min_z - 0.1)]
        bmesh.ops.delete(bm, geom=low, context="VERTS")
    for d in fib_hemisphere(n, min_z):
        d = (d + Vector((0, tilt_back, 0))).normalized()
        p = center + Vector((d.x * rx, d.y * ry, d.z * rz)) * 0.92
        out = Vector((d.x / rx, d.y / ry, d.z / rz)).normalized()
        tip = p + out * length + Vector((0, 0, length * 0.25))
        t = out.orthogonal().normalized(); b = out.cross(t)
        ring = [bm.verts.new(p + (t * math.cos(a) + b * math.sin(a)) * base)
                for a in [i * 2 * math.pi / 5 for i in range(5)]]
        tv = bm.verts.new(tip)
        for i in range(5):
            bm.faces.new((ring[i], ring[(i + 1) % 5], tv))
        bm.faces.new(list(reversed(ring)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_object("Hair_Spiky", bm, [mat])


def transfer_weights(dst, src):
    for vg in src.vertex_groups:
        if vg.name not in dst.vertex_groups: dst.vertex_groups.new(name=vg.name)
    dt = dst.modifiers.new("WT", "DATA_TRANSFER")
    dt.object = src; dt.use_vert_data = True; dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "POLYINTERP_NEAREST"
    dt.layers_vgroup_select_src = "ALL"; dt.layers_vgroup_select_dst = "NAME"
    C.select_only([dst]); bpy.ops.object.modifier_apply(modifier=dt.name)


def rigid(ob, bone):
    ob.vertex_groups.clear()
    vg = ob.vertex_groups.new(name=bone)
    vg.add(range(len(ob.data.vertices)), 1.0, "REPLACE")


def tidy_weights(o, smooth=0):
    C.select_only([o])
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    if smooth:
        bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.5, repeat=smooth)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    bpy.ops.object.vertex_group_clean(group_select_mode="ALL", limit=0.01)
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")


# ------------------------------------------------------------------ remeras que no se deformen
SHIRT_REMAP = {  # hueso -> [(hueso destino, fracción)]; lo que no figura se conserva
    "UpLeg": [("Hips", 0.6), ("UpLeg", 0.4)],   # el ruedo sigue un poco al muslo
    "Leg": [("Hips", 1.0)], "Foot": [("Hips", 1.0)], "ToeBase": [("Hips", 1.0)],
    "ForeArm": [("Arm", 1.0)], "Hand": [("Arm", 1.0)],  # mangas cortas: sólo el brazo
    "Head": [("Neck", 1.0)],
}

def fix_shirt_weights(o, smooth=6, prefix="mixamorig:"):
    """Reparte los pesos de la remera sólo entre torso, hombros, brazos y cuello (más un poco de muslo),
    para que el ruedo no lo arrastren las piernas ni las mangas se estiren con los antebrazos."""
    names = {vg.index: vg.name for vg in o.vertex_groups}
    def side_key(n):
        b = n[len(prefix):] if n.startswith(prefix) else n
        for s in ("Left", "Right"):
            if b.startswith(s): return s, b[len(s):]
        return "", b
    new = []
    for v in o.data.vertices:
        acc = {}
        for g in v.groups:
            side, base = side_key(names[g.group])
            for dst, f in SHIRT_REMAP.get(base, [(base, 1.0)]):
                dn = prefix + ((side if dst not in ("Hips", "Neck") else "") + dst)
                acc[dn] = acc.get(dn, 0.0) + g.weight * f
        new.append(acc)
    for vg in list(o.vertex_groups):
        vg.remove(range(len(o.data.vertices)))
    for i, acc in enumerate(new):
        for n, w in acc.items():
            if w <= 0: continue
            vg = o.vertex_groups.get(n) or o.vertex_groups.new(name=n)
            vg.add([i], w, "REPLACE")
    # el suavizado sólo puede mover peso entre los grupos que quedaron
    tidy_weights(o, smooth=smooth)


def conform_under(body, shirt, depth=0.4, z_min=None):
    """Los vértices del cuerpo que quedan DEBAJO de la remera (a menos de `depth`) toman, con
    transición suave, los pesos de la remera: así el short/la panza no la atraviesan al moverse."""
    from mathutils.bvhtree import BVHTree
    from mathutils.kdtree import KDTree
    bm = bmesh.new(); bm.from_mesh(shirt.data); bm.transform(shirt.matrix_world)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bvh = BVHTree.FromBMesh(bm)
    center = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
    kd = KDTree(len(bm.verts))
    for v in bm.verts: kd.insert(v.co, v.index)
    kd.balance(); bm.free()
    sn = {vg.index: vg.name for vg in shirt.vertex_groups}
    sw = [{sn[g.group]: g.weight for g in v.groups} for v in shirt.data.vertices]
    bn = {vg.index: vg.name for vg in body.vertex_groups}
    changed = 0
    for v in body.data.vertices:
        p = body.matrix_world @ v.co
        if z_min is not None and p.z < z_min: continue
        loc, nrm, fi, d = bvh.find_nearest(p, depth)
        if loc is None: continue
        if nrm.dot(loc - center) < 0: nrm = -nrm        # normal hacia afuera del cuerpo
        if (p - loc).dot(nrm) > 0: continue             # está afuera de la remera
        t = 1.0 - d / depth; t = t * t * (3 - 2 * t)
        near = kd.find_n(loc, 3)
        tgt, tot = {}, 0.0
        for co, idx, dist in near:
            w = 1.0 / (dist + 1e-4); tot += w
            for n, x in sw[idx].items(): tgt[n] = tgt.get(n, 0.0) + x * w
        tgt = {n: x / tot for n, x in tgt.items()}
        cur = {bn[g.group]: g.weight for g in v.groups}
        mix = {n: cur.get(n, 0.0) * (1 - t) + tgt.get(n, 0.0) * t for n in set(cur) | set(tgt)}
        for g in list(v.groups):
            body.vertex_groups[g.group].remove([v.index])
        for n, x in mix.items():
            if x > 0.005:
                vg = body.vertex_groups.get(n) or body.vertex_groups.new(name=n)
                vg.add([v.index], x, "REPLACE")
        changed += 1
    print(f"conform_under: {changed} vértices del cuerpo siguen a la remera")
    tidy_weights(body)


# ------------------------------------------------------------------ rasgos de la cara
def face_strip(name, target, pts, widths, mat, offset=0.014, from_y=-6.0):
    """Trazo (cejas, boca) proyectado sobre la cara: pts = [(x, z)] vistos de frente (frente = -Y),
    widths = ancho en cada punto. Cada vértice se proyecta con un rayo +Y sobre `target`."""
    bm0 = bmesh.new(); bm0.from_mesh(target.data); bm0.transform(target.matrix_world)
    bvh = BVHTree.FromBMesh(bm0); bm0.free()
    def hit(x, z):
        loc, nrm, _, _ = bvh.ray_cast(Vector((x, from_y, z)), Vector((0, 1, 0)))
        if loc is None: raise RuntimeError(f"{name}: el rayo no toca la cara en ({x:.2f}, {z:.2f})")
        if nrm.y > 0: nrm = -nrm
        return loc + nrm * offset
    bm = bmesh.new()
    rows = []
    for i, ((x, z), w) in enumerate(zip(pts, widths)):
        a = Vector(pts[max(i - 1, 0)]); b = Vector(pts[min(i + 1, len(pts) - 1)])
        t = (b - a).normalized(); n = Vector((-t.y, t.x)) * (w / 2)
        rows.append((bm.verts.new(hit(x + n.x, z + n.y)), bm.verts.new(hit(x - n.x, z - n.y))))
    for (a0, a1), (b0, b1) in zip(rows, rows[1:]):
        f = bm.faces.new((a1, b1, b0, a0))
        if f.normal.y > 0: f.normal_flip()
    ob = new_object(name, bm, [mat])
    return ob
