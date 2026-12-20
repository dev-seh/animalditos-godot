"""Desglose por material e isla de malla (tris, tamaño) de un .blend/.fbx.
Uso: blender -b --factory-startup --python tools/blender/parts.py -- <archivo> [objeto]
"""
import bpy, bmesh, sys
from collections import defaultdict

argv = sys.argv[sys.argv.index("--") + 1:]
src = argv[0]
only = argv[1] if len(argv) > 1 else None
if src.lower().endswith(".blend"):
    bpy.ops.wm.open_mainfile(filepath=src, load_ui=False)
else:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=src)

for ob in bpy.data.objects:
    if ob.type != "MESH" or (only and ob.name != only): continue
    bm = bmesh.new(); bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    per_mat = defaultdict(int)
    for f in bm.faces: per_mat[f.material_index] += len(f.verts) - 2
    print(f"== {ob.name}")
    for i, n in sorted(per_mat.items()):
        mn = ob.material_slots[i].material.name if i < len(ob.material_slots) and ob.material_slots[i].material else "?"
        print(f"  mat[{i}] {mn:20} tris={n}")
    # islas por caras
    seen = set(); islands = []
    for f in bm.faces:
        if f.index in seen: continue
        stack = [f]; faces = []
        while stack:
            x = stack.pop()
            if x.index in seen: continue
            seen.add(x.index); faces.append(x)
            for e in x.edges:
                stack.extend(g for g in e.link_faces if g.index not in seen)
        tris = sum(len(g.verts) - 2 for g in faces)
        cs = [v.co for g in faces for v in g.verts]
        lo = [min(c[k] for c in cs) for k in range(3)]; hi = [max(c[k] for c in cs) for k in range(3)]
        mats = sorted({g.material_index for g in faces})
        islands.append((tris, mats, [round(hi[k] - lo[k], 3) for k in range(3)], [round((hi[k] + lo[k]) / 2, 3) for k in range(3)]))
    islands.sort(reverse=True)
    print(f"  islas: {len(islands)}; mayores:")
    for t, m, sz, c in islands[:15]:
        print(f"   tris={t:>7} mats={m} size={sz} center={c}")
    small = [i for i in islands if i[0] <= 4]
    print(f"  islas de <=4 tris: {len(small)}")
    bm.free()
