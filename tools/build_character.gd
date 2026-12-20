## Arma el modelo jugable de un personaje a partir del .glb exportado por tools/blender/*_rig.py.
##  - El esqueleto sale del FBX de Mixamo (mismas rotaciones de reposo -> las anims.res siguen sirviendo);
##    sólo se mueven las articulaciones a donde quedaron en el .glb (encajadas en la malla).
##  - La malla se re-mapea a ese esqueleto por nombre de hueso.
## Uso: godot --headless --path . -s tools/build_character.gd -- <seh|briz|oink>
## Salida: res://assets/characters/<c>/<c>_model.tscn (+ <c>_body.res)
extends SceneTree

const WEAPON := "res://assets/characters/weapon.res"
const HAND := "mixamorig_RightHand"
const TOON := preload("res://assets/shaders/toon.gdshader")
const OUTLINE := preload("res://assets/shaders/toon_outline.gdshader")
## false: deja los materiales importados (StandardMaterial3D) tal cual. También: -- <c> --no-toon
var toon := true
const CONFIG := {
	"seh": {"glb": "res://assets/characters/seh/seh_rigged.glb", "skeleton": "res://assets/characters/seh/anim_Run.fbx",
		"weapon_out": "res://assets/characters/seh/seh_weapon.res"},
	"briz": {"glb": "res://assets/characters/briz/briz_rigged.glb", "skeleton": "res://assets/characters/briz/anim_Run.fbx",
		"weapon_out": "res://assets/characters/briz/briz_weapon.res"},
	# poli chancho: sin arma, esqueleto Mixamo de Seh (usa sus animaciones)
	"oink": {"glb": "res://assets/characters/oink/oink_rigged.glb", "skeleton": "res://assets/characters/seh/anim_Run.fbx"},
}

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var who: String = args[0] if args.size() > 0 else "seh"
	toon = not args.has("--no-toon")
	var cfg: Dictionary = CONFIG[who]
	var dir := "res://assets/characters/%s/" % who

	var src: Node = load(cfg.skeleton).instantiate()
	var s: Skeleton3D = src.find_child("Skeleton3D", true, false)
	var glb: Node = load(cfg.glb).instantiate()
	var g: Skeleton3D = glb.find_child("Skeleton3D", true, false)
	var body: MeshInstance3D = null
	for m in glb.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).skin != null: body = m
	assert(body != null, "el .glb no tiene una malla con skin")

	# 1) chequeo: mismas bases de reposo (si no, las animaciones no encajan)
	var worst := 0.0
	for b in s.get_bone_count():
		var gb := g.find_bone(s.get_bone_name(b))
		assert(gb >= 0, "falta el hueso %s en el .glb" % s.get_bone_name(b))
		var bs := s.get_bone_global_rest(b).basis.orthonormalized()
		var bg := g.get_bone_global_rest(gb).basis.orthonormalized()
		for k in 3: worst = maxf(worst, (bs[k] - bg[k]).length())
	print("máx. diferencia de base de reposo: %.5f" % worst)
	if worst > 0.02:
		push_error("Las rotaciones de reposo del .glb no coinciden con Mixamo; revisar el export.")

	# 2) esqueleto nuevo: bases de Mixamo, posiciones del .glb
	var n := Skeleton3D.new()
	n.name = "Skeleton3D"
	for b in s.get_bone_count(): n.add_bone(s.get_bone_name(b))
	var glob: Array[Transform3D] = []
	for b in s.get_bone_count():
		var gb := g.find_bone(s.get_bone_name(b))
		glob.append(Transform3D(s.get_bone_global_rest(b).basis, g.get_bone_global_rest(gb).origin))
	for b in s.get_bone_count():
		var p := s.get_bone_parent(b)
		n.set_bone_parent(b, p)
		var local := glob[b] if p < 0 else glob[p].affine_inverse() * glob[b]
		n.set_bone_rest(b, local)
		n.set_bone_pose(b, local)

	# 3) malla: índices de bind del .glb -> índice de hueso del esqueleto nuevo (por nombre)
	var gskin := body.skin
	var remap := PackedInt32Array()
	for i in gskin.get_bind_count():
		var bname := gskin.get_bind_name(i)
		if bname == "": bname = g.get_bone_name(gskin.get_bind_bone(i))
		var idx := n.find_bone(bname)
		assert(idx >= 0, "bind sin hueso: %s" % bname)
		remap.append(idx)
	# la malla del .glb está en espacio de bind del esqueleto del .glb == espacio del esqueleto nuevo
	# (mismas posiciones de articulación), así que los vértices se copian tal cual
	var mesh_to_skel := _global(g).affine_inverse() * _global(body)
	var out := ArrayMesh.new()
	var tris := 0
	for si in body.mesh.get_surface_count():
		var arr := body.mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var nv := PackedVector3Array()
		for v in verts: nv.append(mesh_to_skel * v)
		var nb := PackedInt32Array()
		for x in bones: nb.append(remap[x])
		if cfg.has("weapon_out"):
			var nw: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			for side in ["Right", "Left"]: _make_fist(n, side, nv, nb, nw)
			arr[Mesh.ARRAY_WEIGHTS] = nw
		arr[Mesh.ARRAY_VERTEX] = nv
		arr[Mesh.ARRAY_BONES] = nb
		tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(si, _material(body.mesh.surface_get_material(si)))
	var skin := Skin.new()
	for b in n.get_bone_count():
		skin.add_named_bind(n.get_bone_name(b), n.get_bone_global_rest(b).affine_inverse())
	var mesh_path := dir + who + "_body.res"
	ResourceSaver.save(out, mesh_path)
	out = load(mesh_path)
	var outline: ArrayMesh = null
	if toon:
		outline = _outline_mesh(out)
		ResourceSaver.save(outline, dir + who + "_outline.res")
		outline = load(dir + who + "_outline.res")

	# 4) escena: raíz / Skeleton3D / Body + AnimationPlayer (los paths de anims.res son "Skeleton3D:hueso")
	var root := Node3D.new()
	root.name = who.capitalize()
	root.add_child(n); n.owner = root
	var mi := MeshInstance3D.new()
	mi.name = "Body"; mi.mesh = out; mi.skin = skin; mi.skeleton = NodePath("..")
	n.add_child(mi); mi.owner = root
	if outline:
		# contorno aparte: las normales del cuerpo son planas (facetado) y el casco se abriría en las aristas
		var ol := MeshInstance3D.new()
		ol.name = "Outline"; ol.mesh = outline; ol.skin = skin; ol.skeleton = NodePath("..")
		ol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(ol); ol.owner = root
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	root.add_child(ap); ap.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	var scene_path := dir + who + "_model.tscn"
	var err := ResourceSaver.save(ps, scene_path)
	var hips := n.get_bone_global_rest(n.find_bone("mixamorig_Hips")).origin.y
	var aabb := out.get_aabb()
	print("%s: %d tris, %d superficies, altura %.3f, cadera %.3f -> %s (err=%d)" % [
		who, tris, out.get_surface_count(), aabb.size.y, hips, scene_path, err])

	# 5) arma: weapon.res está en espacio de la mano del esqueleto Mixamo original; si la mano se movió,
	#    se guarda una copia corregida para este personaje (misma posición respecto de la malla)
	if cfg.has("weapon_out"):
		var hand := s.find_bone(HAND)
		var fix := n.get_bone_global_rest(hand).affine_inverse() * s.get_bone_global_rest(hand)
		var wsrc: ArrayMesh = load(WEAPON)
		var wout := ArrayMesh.new()
		for si in wsrc.get_surface_count():
			var arr := wsrc.surface_get_arrays(si)
			var wv := PackedVector3Array()
			for v in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array): wv.append(fix * v)
			arr[Mesh.ARRAY_VERTEX] = wv
			wout.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			wout.surface_set_material(si, _material(wsrc.surface_get_material(si)))
		print("arma: corrida %s en espacio de la mano -> %s (err=%d)" % [
			fix.origin, cfg.weapon_out, ResourceSaver.save(wout, cfg.weapon_out)])
	root.free(); src.free(); glb.free()
	quit()

## Cierra la mano en puño (el esqueleto no tiene dedos y los dos llevan siempre el churro) y la pega entera al
## hueso de la mano (los pesos automáticos dejaban parte en el antebrazo y se quebraba la muñeca).
## Espacio de la mano en largos de antebrazo: x = nudillos, y = dedos, +z = palma. Ver PALM en weapon_pose.gd.
const FIST_Y := 0.45       # nudillos: desde acá se doblan los dedos
const FIST_Z := 0.05       # centro del grosor de la palma
const FIST_RADIUS := 0.3   # radio del doblez (churro + medio grosor de los dedos)
func _make_fist(s: Skeleton3D, side: String, verts: PackedVector3Array, bones: PackedInt32Array, weights: PackedFloat32Array) -> void:
	var hb := s.find_bone("mixamorig_%sHand" % side)
	var fb := s.find_bone("mixamorig_%sForeArm" % side)
	var rest := s.get_bone_global_rest(hb)
	var inv := rest.affine_inverse()
	var unit := rest.origin.distance_to(s.get_bone_global_rest(fb).origin)
	var per := bones.size() / verts.size()
	var count := 0
	for i in verts.size():
		var own := 0.0
		for k in per:
			if bones[i * per + k] == hb or bones[i * per + k] == fb: own += weights[i * per + k]
		var p := inv * verts[i] / unit
		if own < 0.5 or p.y < -0.15 or p.y > 1.3 or absf(p.x) > 0.8 or absf(p.z) > 0.8: continue
		var w := smoothstep(-0.15, 0.15, p.y)
		for k in per:
			bones[i * per + k] = [hb, fb][k] if k < 2 else 0
			weights[i * per + k] = [w, 1.0 - w][k] if k < 2 else 0.0
		if p.y > FIST_Y:
			var ang := (p.y - FIST_Y) / FIST_RADIUS
			var rad := FIST_RADIUS - (p.z - FIST_Z)
			verts[i] = rest * (Vector3(p.x, FIST_Y + rad * sin(ang), FIST_Z + FIST_RADIUS - rad * cos(ang)) * unit)
			count += 1
	print("puño %s: %d vértices doblados" % [side, count])

func _global(node: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var c := node
	while c != null:
		if c is Node3D: t = (c as Node3D).transform * t
		c = c.get_parent()
	return t

## Material toon + contorno a partir del material importado (toma su textura y color).
func _material(src: Material) -> Material:
	if not toon or not (src is BaseMaterial3D):
		return src
	var base := src as BaseMaterial3D
	var m := ShaderMaterial.new()
	m.resource_name = base.resource_name
	m.shader = TOON
	m.set_shader_parameter("albedo_color", base.albedo_color)
	m.set_shader_parameter("use_texture", base.albedo_texture != null)
	if base.albedo_texture: m.set_shader_parameter("albedo_texture", base.albedo_texture)
	return m

## Copia de la malla con normales suavizadas (promedio por posición) y sólo el material de contorno.
func _outline_mesh(src: ArrayMesh) -> ArrayMesh:
	var acc := {}
	var all_arrays := []
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		all_arrays.append(arr)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in verts.size():
			var k := Vector3i((verts[i] * 1000.0).round())
			acc[k] = acc.get(k, Vector3.ZERO) + nrm[i]
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE
	var out := ArrayMesh.new()
	for arr in all_arrays:
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var sn := PackedVector3Array()
		for v in verts: sn.append((acc[Vector3i((v * 1000.0).round())] as Vector3).normalized())
		var o := []
		o.resize(Mesh.ARRAY_MAX)
		o[Mesh.ARRAY_VERTEX] = verts
		o[Mesh.ARRAY_NORMAL] = sn
		o[Mesh.ARRAY_BONES] = arr[Mesh.ARRAY_BONES]
		o[Mesh.ARRAY_WEIGHTS] = arr[Mesh.ARRAY_WEIGHTS]
		o[Mesh.ARRAY_INDEX] = arr[Mesh.ARRAY_INDEX]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, o)
		out.surface_set_material(out.get_surface_count() - 1, mat)
	return out
