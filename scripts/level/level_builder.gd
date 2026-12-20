## Arma el barrio en tiempo de ejecución: grilla de manzanas con calles del Low Poly Road Pack,
## casas/árboles/faroles sacados de Props.fbx, paradas de colectivo candidatas y navmesh.
## Cambiando `seed` o el tamaño de la grilla sale otro barrio.
class_name LevelBuilder
extends Node3D

signal built

const ROAD_DIR := "res://assets/city/"
const PROPS := preload("res://assets/busstop/Props.fbx")
const ROAD_TEX := preload("res://assets/city/Road Colorscheme.png")
const STREET_Y := 0.25       ## altura de la superficie de calle
const SIDEWALK_Y := 0.3      ## altura de las veredas (visual)

@export var blocks_x: int = 4
@export var blocks_z: int = 4
@export var block_size: float = 30.0
@export var street_width: float = 15.0
@export var level_seed: int = 7
@export var plaza_count: int = 3

var player_start: Vector3
var spawn_points: Array[Vector3] = []          ## esquinas (para polis)
var escape_candidates: Array[Transform3D] = [] ## paradas de colectivo
var car_loops: Array[Curve3D] = []             ## recorridos de patrulleros

var _rng := RandomNumberGenerator.new()
var _props_root: Node3D
var _prop_cache := {}
var _tile_cache := {}
var _road_mat: StandardMaterial3D
## Faroles que laten con el beat (fuera del NavigationRegion para no meterse en el horneado).
const LAMP_HEIGHT := 5.3
const LAMP_ENERGY := 1.2
var _lamps: Node3D
var _lamp_lights: Array[OmniLight3D] = []
var _lamp_mat: StandardMaterial3D
var lamp_positions: Array[Vector3] = []   ## pie de cada farol (global)
var lamp_energy_mult: float = 1.0         ## la noche los sube

@onready var nav: NavigationRegion3D = $Navigation

func _ready() -> void:
	_rng.seed = level_seed
	_props_root = PROPS.instantiate()
	_build()
	_get_prop("Bus")  # se usa después, al escapar
	_props_root.free()
	_props_root = null
	_bake_navigation()

func pitch() -> float:
	return block_size + street_width

## Centro de la línea de calle i (0..blocks) en el eje X o Z.
func street_line_x(i: int) -> float:
	return (i - blocks_x * 0.5) * pitch()

func street_line_z(i: int) -> float:
	return (i - blocks_z * 0.5) * pitch()

func half_extent() -> Vector2:
	return Vector2(blocks_x * pitch() * 0.5 + street_width * 0.5, blocks_z * pitch() * 0.5 + street_width * 0.5)

# -----------------------------------------------------------------------------

func _build() -> void:
	_build_ground()
	_build_streets()
	var plazas := _pick_plazas()
	for bx in blocks_x:
		for bz in blocks_z:
			var c := Vector3(street_line_x(bx) + pitch() * 0.5, 0, street_line_z(bz) + pitch() * 0.5)
			if Vector2i(bx, bz) in plazas:
				_build_plaza(c)
			else:
				_build_house_block(c)
	_build_escape_candidates()
	_build_car_loops()
	for ix in blocks_x + 1:
		for iz in blocks_z + 1:
			spawn_points.append(Vector3(street_line_x(ix), STREET_Y, street_line_z(iz)))
	player_start = Vector3(street_line_x(blocks_x / 2), STREET_Y, street_line_z(blocks_z / 2))

func _pick_plazas() -> Array[Vector2i]:
	var all: Array[Vector2i] = []
	for bx in blocks_x:
		for bz in blocks_z:
			all.append(Vector2i(bx, bz))
	for i in range(all.size() - 1, 0, -1):  # Fisher-Yates con el RNG sembrado
		var j := _rng.randi_range(0, i)
		var t := all[i]; all[i] = all[j]; all[j] = t
	return all.slice(0, plaza_count)

func _build_ground() -> void:
	var he := half_extent()
	# piso de colisión único a la altura de la calle
	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(he.x * 2 + 60, 1.0, he.y * 2 + 60)
	shape.shape = box
	shape.position = Vector3(0, STREET_Y - 0.5, 0)
	floor_body.add_child(shape)
	nav.add_child(floor_body)
	# pasto alrededor
	var grass := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(he.x * 2 + 200, he.y * 2 + 200)
	grass.mesh = pm
	grass.position.y = STREET_Y - 0.35
	grass.material_override = _flat_mat(Color(0.33, 0.45, 0.25))
	add_child(grass)
	# bordes invisibles (el mapa termina en la última calle)
	for side in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var wall := StaticBody3D.new()
		var ws := CollisionShape3D.new()
		var wb := BoxShape3D.new()
		var along_x: bool = side.z != 0
		wb.size = Vector3(he.x * 2 + 4 if along_x else 2, 6, he.y * 2 + 4 if not along_x else 2)
		ws.shape = wb
		wall.position = Vector3(side.x * (he.x + 1), 3, side.z * (he.y + 1))
		wall.add_child(ws)
		add_child(wall)  # fuera del navmesh a propósito

func _build_streets() -> void:
	var streets := Node3D.new()
	streets.name = "Streets"
	add_child(streets)
	for ix in blocks_x + 1:
		for iz in blocks_z + 1:
			_place_tile(streets, "Road Cross Road", Vector3(street_line_x(ix), 0, street_line_z(iz)), 0.0)
	var seg := pitch() - street_width  # largo entre esquinas (= block_size)
	var pieces := int(round(seg / 10.0))
	for ix in blocks_x + 1:
		for iz in blocks_z:
			var z0 := street_line_z(iz) + street_width * 0.5
			for k in pieces:
				_place_tile(streets, "Road Straight 2", Vector3(street_line_x(ix), 0, z0 + 5.0 + k * 10.0), 0.0)
	for iz in blocks_z + 1:
		for ix in blocks_x:
			var x0 := street_line_x(ix) + street_width * 0.5
			for k in pieces:
				_place_tile(streets, "Road Straight 2", Vector3(x0 + 5.0 + k * 10.0, 0, street_line_z(iz)), PI * 0.5)

func _build_house_block(c: Vector3) -> void:
	var block := Node3D.new()
	block.name = "Block"
	block.position = c
	nav.add_child(block)
	_add_slab(block, Color(0.62, 0.6, 0.56))
	var q := block_size * 0.25
	var empty := _rng.randi_range(-1, 3)  # a veces una casa menos -> patio con árbol
	var i := 0
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var p := Vector3(sx * q, SIDEWALK_Y, sz * q)
			if i == empty:
				spawn_prop(block, "Tree_02" if _rng.randf() < 0.5 else "Tree", p, _rng.randf() * TAU, 1.0, 0.5)
				_add_hide_zone(block, p, 3.0)
			else:
				var yaw: float = [0.0, PI * 0.5, PI, PI * 1.5][_rng.randi_range(0, 3)]
				spawn_prop(block, "House", p, yaw, 0.68, -1.0)
			i += 1
	# faroles en dos esquinas
	for corner in [Vector3(-1, 0, -1), Vector3(1, 0, 1)]:
		var lp: Vector3 = corner * (block_size * 0.5 - 0.8)
		lp.y = SIDEWALK_Y
		spawn_prop(block, "Lamppost", lp, 0.0, 0.55, 0.15)
		_add_beat_lamp(c + lp)

func _build_plaza(c: Vector3) -> void:
	var block := Node3D.new()
	block.name = "Plaza"
	block.position = c
	nav.add_child(block)
	_add_slab(block, Color(0.36, 0.52, 0.28))
	var trees := ["Tree", "Tree_02", "Tree_03", "Tree_01"]
	for n in 7:
		var p := Vector3(_rng.randf_range(-12, 12), SIDEWALK_Y, _rng.randf_range(-12, 12))
		spawn_prop(block, trees[_rng.randi_range(0, 2)], p, _rng.randf() * TAU, _rng.randf_range(0.8, 1.2), 0.5)
	# arbustos = escondites
	for n in 4:
		var p := Vector3(_rng.randf_range(-10, 10), SIDEWALK_Y, _rng.randf_range(-10, 10))
		var plants := ["Plants", "Plants_01", "Plants_02"]
		for k in 3:
			var off := Vector3(_rng.randf_range(-1.2, 1.2), 0, _rng.randf_range(-1.2, 1.2))
			spawn_prop(block, plants[k], p + off, _rng.randf() * TAU, 1.3, 0.0)
		_add_hide_zone(block, p, 2.6)

func _build_escape_candidates() -> void:
	# una parada a mitad de manzana sobre cada calle del borde del mapa.
	# El transform queda en el cordón, con +Z local mirando hacia la calle.
	var defs := [
		[Vector2i(1, 0), Vector3(0, 0, -1)],
		[Vector2i(blocks_x - 2, blocks_z - 1), Vector3(0, 0, 1)],
		[Vector2i(0, blocks_z - 2), Vector3(-1, 0, 0)],
		[Vector2i(blocks_x - 1, 1), Vector3(1, 0, 0)],
	]
	for d in defs:
		var b: Vector2i = d[0]
		var out: Vector3 = d[1]
		var center := Vector3(street_line_x(b.x) + pitch() * 0.5, 0, street_line_z(b.y) + pitch() * 0.5)
		var curb := center + out * (block_size * 0.5)
		curb.y = STREET_Y
		var yaw := atan2(out.x, out.z)
		var xf := Transform3D(Basis(Vector3.UP, yaw), curb)
		escape_candidates.append(xf)
		# la parada y el cartel quedan sobre la vereda
		spawn_prop(self, "Bus_stop", xf * Vector3(0, SIDEWALK_Y - STREET_Y, -1.0), yaw + PI, 1.0, 0.0)
		spawn_prop(self, "Bus_stop_sign", xf * Vector3(3.0, SIDEWALK_Y - STREET_Y, -0.4), yaw, 1.0, 0.0)

func _build_car_loops() -> void:
	# anillo exterior (sentido horario) y anillo interior (antihorario), por el carril derecho
	var lane := 3.5
	for ring in [[0, blocks_x, 0, blocks_z, lane], [1, blocks_x - 1, 1, blocks_z - 1, -lane]]:
		if ring[1] <= ring[0] or ring[3] <= ring[2]:
			continue
		var off: float = ring[4]
		var x0: float = street_line_x(ring[0]) + off
		var x1: float = street_line_x(ring[1]) - off
		var z0: float = street_line_z(ring[2]) + off
		var z1: float = street_line_z(ring[3]) - off
		var curve := Curve3D.new()
		var pts := [Vector3(x0, STREET_Y, z0), Vector3(x1, STREET_Y, z0), Vector3(x1, STREET_Y, z1), Vector3(x0, STREET_Y, z1)]
		if off < 0.0:
			pts.reverse()
		for p in pts:
			curve.add_point(p)
		curve.add_point(pts[0])
		car_loops.append(curve)

# --- helpers ------------------------------------------------------------------

func _place_tile(parent: Node3D, tile: String, center: Vector3, yaw: float) -> void:
	if not _tile_cache.has(tile):
		var ps: PackedScene = load(ROAD_DIR + tile + ".dae")
		var tmp := ps.instantiate()
		_tile_cache[tile] = {"scene": ps, "aabb": _local_aabb(tmp)}
		tmp.free()
	var info: Dictionary = _tile_cache[tile]
	var n: Node3D = info.scene.instantiate()
	var a: AABB = info.aabb
	var basis := Basis(Vector3.UP, yaw)
	var cxz := basis * Vector3(a.get_center().x, 0, a.get_center().z)
	n.transform = Transform3D(basis, center - cxz + Vector3(0, STREET_Y - a.end.y, 0))
	if _road_mat == null:
		_road_mat = StandardMaterial3D.new()
		_road_mat.albedo_texture = ROAD_TEX
		_road_mat.roughness = 0.9
		_road_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for m in n.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_override = _road_mat
	parent.add_child(n)

func _add_slab(block: Node3D, color: Color) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(block_size, 0.3, block_size)
	m.mesh = bm
	m.position.y = SIDEWALK_Y - 0.15
	m.material_override = _flat_mat(color)
	block.add_child(m)

## Agrega un prop de Props.fbx normalizado (centrado, apoyado en el piso).
## collider_radius < 0 -> caja del tamaño del prop; 0 -> sin colisión; > 0 -> cilindro.
func spawn_prop(parent: Node3D, prop: String, pos: Vector3, yaw: float, prop_scale: float, collider_radius: float) -> Node3D:
	var info := _get_prop(prop)
	if info.is_empty():
		return null
	var holder := Node3D.new()
	holder.name = prop
	holder.position = pos
	holder.rotation.y = yaw
	holder.scale = Vector3.ONE * prop_scale
	var mesh_node: Node3D = info.node.duplicate()
	mesh_node.transform = info.xf
	holder.add_child(mesh_node)
	var a: AABB = info.aabb
	if collider_radius != 0.0:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		if collider_radius < 0.0:
			var b := BoxShape3D.new()
			b.size = a.size
			cs.shape = b
			cs.position = Vector3(0, a.size.y * 0.5, 0)
		else:
			var cyl := CylinderShape3D.new()
			cyl.radius = collider_radius / prop_scale
			cyl.height = a.size.y
			cs.shape = cyl
			cs.position = Vector3(0, a.size.y * 0.5, 0)
		body.add_child(cs)
		holder.add_child(body)
	parent.add_child(holder)
	return holder

func _get_prop(prop: String) -> Dictionary:
	if _prop_cache.has(prop):
		return _prop_cache[prop]
	if _props_root == null:
		return {}
	var src := _props_root.find_child(prop, false, false) as Node3D
	if src == null:
		push_warning("Prop no encontrado: " + prop)
		_prop_cache[prop] = {}
		return {}
	var basis_only := Transform3D(src.transform.basis, Vector3.ZERO)
	var a := AABB()
	if src is MeshInstance3D:
		a = basis_only * (src as MeshInstance3D).get_aabb()
	# re-centrar: centro en XZ, base en y=0
	var xf := basis_only
	xf.origin = Vector3(-a.get_center().x, -a.position.y, -a.get_center().z)
	var node := src.duplicate()
	_prop_cache[prop] = {"node": node, "xf": xf, "aabb": AABB(Vector3(-a.size.x * 0.5, 0, -a.size.z * 0.5), a.size)}
	return _prop_cache[prop]

func _add_beat_lamp(pos: Vector3) -> void:
	if _lamps == null:
		_lamps = Node3D.new()
		_lamps.name = "BeatLamps"
		add_child(_lamps)
		_lamp_mat = StandardMaterial3D.new()
		_lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lamp_mat.albedo_color = Color(1.0, 0.85, 0.55)
	var glow := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.28
	sphere.height = 0.56
	glow.mesh = sphere
	glow.material_override = _lamp_mat
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.position = pos + Vector3(0, LAMP_HEIGHT, 0)
	_lamps.add_child(glow)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.5)
	light.omni_range = 8.0
	light.light_energy = LAMP_ENERGY
	light.position = glow.position - Vector3(0, 0.3, 0)
	_lamps.add_child(light)
	_lamp_lights.append(light)
	lamp_positions.append(pos)

## Calidad baja: los faroles quedan como esferas brillantes, sin luz real (son la mayor parte de las luces).
func set_lamp_lights(on: bool) -> void:
	for l in _lamp_lights:
		l.visible = on

## Un solo _process para todos los faroles: suben de golpe en el beat y bajan hasta el siguiente.
func _process(_delta: float) -> void:
	if _lamp_lights.is_empty():
		return
	var k := Music.beat_pulse(5.0) if bool(Progress.settings.beat_pulse) else 0.0
	var e := LAMP_ENERGY * lamp_energy_mult * (0.55 + 1.3 * k)
	if _lamp_lights[0].visible:
		for l in _lamp_lights:
			l.light_energy = e
	_lamp_mat.albedo_color = Color(1.0, 0.85, 0.55).lerp(Color(1.0, 1.0, 0.9), k)

func _exit_tree() -> void:
	for info in _prop_cache.values():
		if not info.is_empty() and is_instance_valid(info.node):
			info.node.free()

func _add_hide_zone(parent: Node3D, pos: Vector3, radius: float) -> void:
	var zone := HideZone.new()
	zone.position = pos
	zone.radius = radius
	parent.add_child(zone)

static func _local_aabb(root: Node) -> AABB:
	var result := AABB()
	var first := true
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var c: Node = m
		while c != null and c != root.get_parent():
			if c is Node3D:
				xf = (c as Node3D).transform * xf
			c = c.get_parent()
		var b := xf * (m as MeshInstance3D).get_aabb()
		result = b if first else result.merge(b)
		first = false
	return result

static func _flat_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.95
	return m

# --- navegación ---------------------------------------------------------------

func _bake_navigation() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 2.0
	nm.agent_max_climb = 0.25
	var he := half_extent()
	nm.filter_baking_aabb = AABB(Vector3(-he.x, -1, -he.y), Vector3(he.x * 2, 8, he.y * 2))
	nav.navigation_mesh = nm
	nav.bake_finished.connect(func(): built.emit(), CONNECT_ONE_SHOT)
	nav.bake_navigation_mesh(true)
