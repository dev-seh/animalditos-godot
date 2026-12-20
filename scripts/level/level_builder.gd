## Arma el mapa de cada tema en tiempo de ejecución (docs/niveles.md §5). Dos esqueletos:
## - grilla: manzanas + calles (barrio real, circuito, laberinto, bazar, autopista, anillo...). Cambia qué hay
##   en cada manzana (_kind_at) y qué tramos de calle se cierran.
## - redondo: centro, anillos y radiales (mandala) o explanada con columnas (arena, Cobani-verso).
## Los mundos reales usan Low Poly Road Pack + Props.fbx; los digitales, cajas con los shaders de WorldSkin.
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
var map := {}                    ## bloque "map" del tema (type, street, closed, gates...)

## Qué mapas son digitales (piso y manzanas de luz) y cuáles usan el barrio real.
const REAL_MAPS := [&"barrio", &"postdata"]
const ROUND_MAPS := [&"mandala", &"arena", &"cobani"]

var player_start: Vector3
var spawn_points: Array[Vector3] = []          ## esquinas (para polis)
var escape_candidates: Array[Transform3D] = [] ## paradas de colectivo
var car_loops: Array[Curve3D] = []             ## recorridos de patrulleros
var plazas: Array[Vector2i] = []               ## manzanas que son plaza
var footprints: Array[Dictionary] = []         ## {xf, size, color}: lo que dibuja el minimapa
var radius: float = 0.0                        ## mapas redondos: hasta dónde se puede caminar
var closed := {}                               ## tramos de calle cortados: Vector3i(ix, iz, eje) -> Node3D
var gates: Array[Vector3i] = []                ## cuáles de esos son atajos que se abren a mitad del tema
var mailbox_spots: Array[Vector3] = []         ## esquinas opuestas (entregas)
var spinners: Array[Node3D] = []               ## lo que gira con el tema (centro fractal)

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
var _lamp_glows: Array[MeshInstance3D] = []
var _lamp_off: Array[float] = []          ## seg que le faltan para volver a prenderse
var _lamp_mat: StandardMaterial3D
var lamp_positions: Array[Vector3] = []   ## pie de cada farol (global)
var lamp_energy_mult: float = 1.0         ## la noche los sube

@onready var nav: NavigationRegion3D = $Navigation

func map_type() -> StringName:
	return StringName(map.get("type", "barrio"))

func is_round() -> bool:
	return map_type() in ROUND_MAPS

func is_real() -> bool:
	return map_type() in REAL_MAPS

## ¿Hay casas reales que puedan tapar al jugador? (los bloques digitales se recortan en el shader)
func has_houses() -> bool:
	return is_real() or map_type() == &"partido" or map_type() == &"casa"

func _ready() -> void:
	add_to_group(&"level")
	_rng.seed = level_seed
	if map.has("street"):
		street_width = float(map.street)
	block_size = float(map.get("pitch", 45.0)) - street_width  # 1 cuadra = 45 m = 2 compases de sprint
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
	if is_round():
		return Vector2(radius, radius)
	return Vector2(blocks_x * pitch() * 0.5 + street_width * 0.5, blocks_z * pitch() * 0.5 + street_width * 0.5)

# -----------------------------------------------------------------------------

## ¿Está adentro del mapa? (los redondos no son cuadrados)
func contains(p: Vector3, margin: float = 3.0) -> bool:
	if is_round():
		return Vector2(p.x, p.z).length() < radius - margin
	var he := half_extent()
	return absf(p.x) < he.x - margin and absf(p.z) < he.y - margin

## ¿Se puede llegar caminando? Los edificios son huecos para el navmesh: adentro queda piso "caminable" sin salida.
func reachable(p: Vector3) -> bool:
	var map_rid := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map_rid) == 0:
		return true
	var path := NavigationServer3D.map_get_path(map_rid, player_start, p, true)
	return not path.is_empty() and Vector2(path[-1].x - p.x, path[-1].z - p.z).length() < 1.5

func _build() -> void:
	if is_round():
		_build_round()
		return
	_build_ground()
	if is_real():
		_build_streets(0)
	elif map_type() == &"partido":
		_build_streets(blocks_x / 2)   # la mitad izquierda sigue siendo de asfalto
	elif map_type() == &"casa":
		_build_home_streets()
	plazas = _pick_plazas()
	if map_type() == &"anillo":
		_build_ring_core()
	else:
		for bx in blocks_x:
			for bz in blocks_z:
				_build_block(bx, bz)
	_build_escape_candidates()
	_build_car_loops()
	for ix in blocks_x + 1:
		for iz in blocks_z + 1:
			if map_type() == &"anillo" and ix > 0 and ix < blocks_x and iz > 0 and iz < blocks_z:
				continue  # el medio del anillo es macizo
			spawn_points.append(Vector3(street_line_x(ix), STREET_Y, street_line_z(iz)))
	var hx := blocks_x * pitch() * 0.5
	var hz := blocks_z * pitch() * 0.5
	mailbox_spots = [Vector3(-hx, STREET_Y, -hz), Vector3(hx, STREET_Y, hz), Vector3(hx, STREET_Y, -hz), Vector3(-hx, STREET_Y, hz)]
	_close_segments()
	match map_type():
		&"autopista", &"casa":   # se juega a lo largo: se arranca en una punta
			player_start = Vector3(street_line_x(blocks_x / 2), STREET_Y, street_line_z(blocks_z) - 2.0)
		&"anillo":
			player_start = Vector3(street_line_x(blocks_x), STREET_Y, street_line_z(blocks_z / 2))
		_:
			player_start = Vector3(street_line_x(blocks_x / 2), STREET_Y, street_line_z(blocks_z / 2))

func block_center(bx: int, bz: int) -> Vector3:
	return Vector3(street_line_x(bx) + pitch() * 0.5, 0, street_line_z(bz) + pitch() * 0.5)

## Qué hay en cada manzana según el mapa.
func _kind_at(bx: int, bz: int) -> StringName:
	if has_garage() and bx == 1 and bz == 0:
		return &"lot"   # el terreno del garaje
	var plaza := Vector2i(bx, bz) in plazas
	match map_type():
		&"partido":
			if bx < blocks_x / 2:
				return &"plaza" if plaza else &"house"
			return &"garden" if plaza else &"chip"
		&"bazar": return &"plaza" if plaza else &"stalls"
		&"autopista": return &"crowd"
		&"circuito": return &"garden" if plaza else &"chip"
		&"laberinto": return &"garden" if plaza else &"code"
		&"orilla": return &"zen"
		&"llanura": return &"garden" if plaza else &"pixel"
		&"cristal": return &"garden" if plaza else &"crystal"
		&"casa":  # de la red (al sur) a casa (al norte)
			var k := float(bz) / maxf(blocks_z - 1, 1)
			if k < 0.45:
				return &"plaza" if plaza else &"house"
			return &"garden" if plaza else &"chip"
	return &"plaza" if plaza else &"house"

func has_garage() -> bool:
	return bool(map.get("garage", false))

func _build_block(bx: int, bz: int) -> void:
	var c := block_center(bx, bz)
	var kind := _kind_at(bx, bz)
	footprints.append({"xf": Transform3D(Basis.IDENTITY, c), "size": Vector2.ONE * block_size, "color": _map_color(kind)})
	match kind:
		&"house": _build_house_block(c, map_type() == &"postdata" and (bx + bz) % 2 == 1)
		&"plaza": _build_plaza(c)
		&"lot":
			var lot := Node3D.new()
			lot.position = c
			nav.add_child(lot)
			_add_slab(lot, Color(0.45, 0.55, 0.36))
		_: _build_digital_block(c, kind)

static func _map_color(kind: StringName) -> Color:
	match kind:
		&"house": return Color(0.62, 0.58, 0.54)
		&"plaza": return Color(0.3, 0.5, 0.26)
		&"garden", &"zen": return Color(0.18, 0.5, 0.48)
		&"crystal": return Color(0.45, 0.4, 0.7)
		&"stalls", &"crowd": return Color(0.55, 0.36, 0.5)
		&"pixel": return Color(0.36, 0.34, 0.42)
	return Color(0.24, 0.24, 0.4)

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
	_build_floor_visual(he)
	# bordes invisibles (el mapa termina en la última calle)
	for side in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var along_x: bool = side.z != 0
		_border_wall(Vector3(side.x * (he.x + 1), 3, side.z * (he.y + 1)), Vector3(he.x * 2 + 4 if along_x else 2.0, 6, he.y * 2 + 4 if not along_x else 2.0), 0.0)

func _border_wall(pos: Vector3, size: Vector3, yaw: float) -> void:
	var wall := StaticBody3D.new()
	var ws := CollisionShape3D.new()
	var wb := BoxShape3D.new()
	wb.size = size
	ws.shape = wb
	wall.position = pos
	wall.rotation.y = yaw
	wall.add_child(ws)
	add_child(wall)  # fuera del navmesh a propósito

## Piso digital (opaco) o pasto + grilla de neón por arriba del asfalto, según el mapa.
func _build_floor_visual(he: Vector2) -> void:
	var m := 120.0   # lo que sigue el piso más allá del mapa
	var all := Rect2(-he.x - m, -he.y - m, (he.x + m) * 2.0, (he.y + m) * 2.0)
	var real := Rect2()   # parte con asfalto: las calles del pack quedan hundidas, el piso digital las taparía
	match map_type():
		&"partido":
			real = Rect2(all.position, Vector2(-all.position.x + street_width * 0.5, all.size.y))
		&"casa":
			var split := street_line_z(int(blocks_z * 0.45) + 1) + street_width * 0.5
			real = Rect2(all.position, Vector2(all.size.x, split - all.position.y))
	if is_real():
		real = all
	if real.size.x < all.size.x or real.size.y < all.size.y:
		var dig := all
		if map_type() == &"partido":
			dig = Rect2(real.end.x, all.position.y, all.end.x - real.end.x, all.size.y)
		elif map_type() == &"casa":
			dig = Rect2(all.position.x, real.end.y, all.size.x, all.end.y - real.end.y)
		_plane(dig.size, STREET_Y - 0.04, WorldSkin.mat(&"floor"), _flat_center(dig))
	if real.size == Vector2.ZERO:
		return
	_plane(real.size, STREET_Y - 0.35, _flat_mat(Color(0.33, 0.45, 0.25)), _flat_center(real))
	# la grilla va arriba del asfalto, sólo adentro del mapa
	var grid := real.intersection(Rect2(-he, he * 2.0))
	_plane(grid.size, STREET_Y + 0.03, WorldSkin.mat(&"overlay"), _flat_center(grid))

static func _flat_center(r: Rect2) -> Vector3:
	return Vector3(r.get_center().x, 0, r.get_center().y)

func _plane(size: Vector2, y: float, mat: Material, at: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.position = at + Vector3(0, y, 0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## Calles de asfalto. max_ix > 0: sólo las columnas 0..max_ix (la mitad real del mapa partido).
func _build_streets(max_ix: int, max_iz: int = -1) -> void:
	var nx := max_ix if max_ix > 0 else blocks_x
	var nz := max_iz if max_iz >= 0 else blocks_z
	var streets := Node3D.new()
	streets.name = "Streets"
	add_child(streets)
	var sw := street_width / 15.0   # las piezas del pack son de 15 m: calles angostas = escaladas
	for ix in nx + 1:
		for iz in nz + 1:
			_place_tile(streets, "Road Cross Road", Vector3(street_line_x(ix), 0, street_line_z(iz)), 0.0, Vector2(sw, sw))
	var pieces := int(round(block_size / 10.0))
	var step := block_size / pieces
	var sc := Vector2(sw, step / 10.0)
	for ix in nx + 1:
		for iz in nz:
			var z0 := street_line_z(iz) + street_width * 0.5
			for k in pieces:
				_place_tile(streets, "Road Straight 2", Vector3(street_line_x(ix), 0, z0 + (k + 0.5) * step), 0.0, sc)
	for iz in nz + 1:
		for ix in nx:
			var x0 := street_line_x(ix) + street_width * 0.5
			for k in pieces:
				_place_tile(streets, "Road Straight 2", Vector3(x0 + (k + 0.5) * step, 0, street_line_z(iz)), PI * 0.5, sc)

## Lowrider: el asfalto vuelve recién cerca de casa (al norte).
func _build_home_streets() -> void:
	_build_streets(0, int(blocks_z * 0.45) + 1)

## wired = media ciudad en wireframe (Postdata): la casa queda adentro de su contorno digital.
func _build_house_block(c: Vector3, wired: bool = false) -> void:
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
				var house := spawn_prop(block, "House", p, yaw, 0.68, -1.0)
				if house:
					_wire_house(block, house, wired)
			i += 1
	# faroles en dos esquinas (de noche, en las cuatro: son el peligro de N.D.S.)
	var corners := [Vector3(-1, 0, -1), Vector3(1, 0, 1)]
	if int(map.get("lamps", 2)) >= 4:
		corners.append_array([Vector3(1, 0, -1), Vector3(-1, 0, 1)])
	for corner in corners:
		var lp: Vector3 = corner * (block_size * 0.5 - 0.8)
		lp.y = SIDEWALK_Y
		spawn_prop(block, "Lamppost", lp, 0.0, 0.55, 0.15)
		_add_beat_lamp(c + lp)

## Contorno de neón alrededor de la casa: se prende solo a medida que sube el viaje.
func _wire_house(block: Node3D, house: Node3D, strong: bool) -> void:
	var a: AABB = _get_prop("House").aabb
	var size := a.size * house.scale.x + Vector3.ONE * 0.25
	var turned := absf(sin(house.rotation.y)) > 0.5
	if turned:
		size = Vector3(size.z, size.y, size.x)
	WorldSkin.make_box(block, &"wire", size, house.position + Vector3(0, size.y * 0.5, 0))
	if strong:  # el piso de arriba ya es puro holograma
		WorldSkin.make_box(block, &"wire", size * Vector3(0.7, 0.8, 0.7), house.position + Vector3(0, size.y * 1.45, 0), 0.4)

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

# --- manzanas digitales ----------------------------------------------------------

## Caja con colisión (entra en el navmesh) y piel de WorldSkin.
func _solid(parent: Node3D, mat_id: StringName, size: Vector3, pos: Vector3, yaw: float = 0.0) -> Node3D:
	var body := StaticBody3D.new()
	body.position = pos + Vector3(0, size.y * 0.5, 0)
	body.rotation.y = yaw
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	body.add_child(cs)
	parent.add_child(body)
	WorldSkin.make_box(body, mat_id, size, Vector3.ZERO)
	return body

func _build_digital_block(c: Vector3, kind: StringName) -> void:
	var block := Node3D.new()
	block.name = "Block_" + String(kind)
	block.position = c
	nav.add_child(block)
	var h := block_size * 0.5
	var y := STREET_Y
	match kind:
		&"chip":
			# microprocesador: base grande, patas y componentes; se camina entre los de arriba
			var n := _rng.randi_range(0, 2)
			if n == 0:
				_solid(block, &"block:chip", Vector3(block_size - 3, 2.4, block_size - 3), Vector3(0, y, 0))
				_solid(block, &"block:chip", Vector3(h, 2.2, h), Vector3(0, y + 2.4, 0))
			elif n == 1:   # cuatro chips con un pasillo en cruz (atajo)
				for sx in [-1, 1]:
					for sz in [-1, 1]:
						_solid(block, &"block:chip", Vector3(h - 4, _rng.randf_range(2.4, 4.5), h - 4), Vector3(sx * h * 0.5, y, sz * h * 0.5))
				_data_bush(block, Vector3(0, y, 0), 2.6)
			else:          # dos tiras de memoria
				for sx in [-1, 1]:
					_solid(block, &"block:chip", Vector3(h - 5, _rng.randf_range(2.6, 4.0), block_size - 3), Vector3(sx * h * 0.5, y, 0))
				_data_bush(block, Vector3(0, y, _rng.randf_range(-h * 0.5, h * 0.5)), 2.4)
			for k in 6:    # patas
				for s in [-1, 1]:
					WorldSkin.make_box(block, &"block:neon", Vector3(0.5, 0.25, 1.4), Vector3((k - 2.5) * block_size / 6.5, y + 0.12, s * (h - 0.9)))
		&"code":
			_solid(block, &"block:code", Vector3(block_size - 1, 4.2, block_size - 1), Vector3(0, y, 0))
		&"crystal":
			for k in 5:
				var a := k * TAU / 5.0 + _rng.randf() * 0.6
				var w := _rng.randf_range(5.0, 8.0)
				_solid(block, &"block:crystal", Vector3(w, _rng.randf_range(3.0, 7.5), w * 0.8), Vector3(cos(a), 0, sin(a)) * h * 0.58 + Vector3(0, y, 0), _rng.randf() * PI)
			_data_bush(block, Vector3(0, y, 0), 2.6)
		&"stalls":
			# tres filas de puestos con pasillos: mostrador macizo y toldo de luz
			for row in [-1, 0, 1]:
				for col in [-1, 0, 1]:
					if _rng.randf() < 0.12:
						_data_bush(block, Vector3(col * h * 0.62, y, row * h * 0.62), 2.2)
						continue
					var p := Vector3(col * h * 0.62, y, row * h * 0.62)
					_solid(block, &"block:neon", Vector3(5.2, 1.1, 2.6), p)
					WorldSkin.make_box(block, &"block:stall", Vector3(5.8, 0.18, 3.6), p + Vector3(0, 3.1, 0)).rotation.x = 0.12
					for sx in [-1, 1]:
						WorldSkin.make_box(block, &"block:neon", Vector3(0.12, 3.0, 0.12), p + Vector3(sx * 2.6, 1.5, 1.4))
		&"crowd":
			_solid(block, &"block:neon", Vector3(block_size, 0.9, block_size), Vector3(0, y, 0))
			_crowd(block, y + 0.9, h)
		&"zen":
			# jardín flotante: piedras, agua del piso y matas de luz para esconderse
			for k in 3:
				var p := Vector3(_rng.randf_range(-h, h) * 0.6, y, _rng.randf_range(-h, h) * 0.6)
				_solid(block, &"block:neon", Vector3(_rng.randf_range(3, 6), _rng.randf_range(1.2, 3.0), _rng.randf_range(3, 6)), p, _rng.randf() * PI)
			for k in 4:
				_data_bush(block, Vector3(_rng.randf_range(-h, h) * 0.75, y, _rng.randf_range(-h, h) * 0.75), 3.0)
		&"pixel":
			# casi no hay dónde esconderse: cubos sueltos y otros que flotan
			for k in _rng.randi_range(2, 4):
				var s := _rng.randf_range(1.6, 3.6)
				_solid(block, &"block:neon", Vector3.ONE * s, Vector3(_rng.randf_range(-h, h) * 0.8, y, _rng.randf_range(-h, h) * 0.8), _rng.randf() * PI)
			_floaters(block, 5, h)
		&"garden":
			for k in 4:
				_data_bush(block, Vector3(_rng.randf_range(-h, h) * 0.6, y, _rng.randf_range(-h, h) * 0.6), 2.8)
			_floaters(block, 3, h * 0.7)

## Mata de luz: el arbusto de la red (escondite).
func _data_bush(parent: Node3D, pos: Vector3, r: float) -> void:
	for k in 7:
		var a := k * TAU / 7.0
		var d := r * (0.35 if k % 2 == 0 else 0.75)
		WorldSkin.make_box(parent, &"wire", Vector3(0.5, _rng.randf_range(1.2, 2.2), 0.5), pos + Vector3(cos(a) * d, 0.8, sin(a) * d), a)
	_add_hide_zone(parent, pos, r)

func _floaters(parent: Node3D, n: int, spread: float) -> void:
	for k in n:
		var s := _rng.randf_range(0.6, 2.2)
		WorldSkin.make_box(parent, &"block:crystal", Vector3.ONE * s, Vector3(_rng.randf_range(-spread, spread), _rng.randf_range(5.0, 12.0), _rng.randf_range(-spread, spread)), _rng.randf() * PI)

## Público de siluetas que salta en el beat (un solo draw call por manzana).
func _crowd(parent: Node3D, y: float, h: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cap := CapsuleMesh.new()
	cap.radius = 0.38
	cap.height = 1.8
	cap.radial_segments = 8
	cap.rings = 2
	mm.mesh = cap
	mm.instance_count = 70
	for i in mm.instance_count:
		# cerca de los cordones: son los que miran pasar
		var along := _rng.randf_range(-h, h) * 0.94
		var depth := h - 0.8 - _rng.randf() * 5.0
		var side := i % 4
		var p: Vector3 = [Vector3(depth, 0, along), Vector3(-depth, 0, along), Vector3(along, 0, depth), Vector3(along, 0, -depth)][side]
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * _rng.randf_range(0.8, 1.15)), p + Vector3(0, y + 0.9, 0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = WorldSkin.mat(&"holo:crowd")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

## 1MG: el medio del anillo es una sola torre de datos; sólo se corre por afuera.
func _build_ring_core() -> void:
	var block := Node3D.new()
	block.name = "Core"
	nav.add_child(block)
	var size := Vector3(blocks_x * pitch() - street_width, 3.0, blocks_z * pitch() - street_width)
	_solid(block, &"block:code", size, Vector3(0, STREET_Y, 0))
	footprints.append({"xf": Transform3D.IDENTITY, "size": Vector2(size.x, size.z), "color": _map_color(&"code")})
	for k in 6:
		_solid(block, &"block:siren", Vector3(3, 6, 3), Vector3((k % 2 - 0.5) * 24.0, STREET_Y + 3.0, (k - 2.5) * 36.0))
	# matas contra la torre: los respiros de la maratón
	for k in 8:
		var s := -1.0 if k % 2 == 0 else 1.0
		_data_bush(block, Vector3(s * (size.x * 0.5 + 2.2), STREET_Y, (k - 3.5) * 28.0), 2.4)

# --- mapas redondos -----------------------------------------------------------------

func _build_round() -> void:
	var type := map_type()
	var r0 := float(map.get("center", 12.0))
	if type == &"mandala":
		radius = r0 + street_width * 2.0 + float(map.get("depth", 26.0))
	else:
		radius = float(map.get("radius", 52.0))
	_build_ground_round()
	var n := int(map.get("sides", 8))
	var block := Node3D.new()
	block.name = "Round"
	nav.add_child(block)
	if type == &"mandala":
		_solid_round(block, r0, 1.6)
		_fractal(Vector3(0, 6.5, 0), r0 * 0.55)
		var r1 := r0 + street_width
		var depth := float(map.get("depth", 26.0))
		for i in n:   # cada pétalo son dos cajas: angosta adentro, ancha afuera
			var a := (i + 0.5) * TAU / n
			for ring in 2:
				var rm := r1 + depth * (0.25 + 0.5 * ring)
				var w := TAU * (rm - depth * 0.25) / n - street_width * 0.75
				var at := Vector3(sin(a), 0, cos(a)) * rm
				var size := Vector3(maxf(w, 4.0), 2.6 + ring * 1.2, depth * 0.5 - 0.4)
				_solid(block, &"block:neon" if ring == 0 else &"block:chip", size, at + Vector3(0, STREET_Y, 0), a)
				footprints.append({"xf": Transform3D(Basis(Vector3.UP, a), at), "size": Vector2(size.x, size.z), "color": _map_color(&"chip")})
			var g := i * TAU / n   # en cada radial, un escondite
			if i % 2 == 0:
				_data_bush(block, Vector3(sin(g), 0, cos(g)) * (r1 + depth * 0.5) + Vector3(0, STREET_Y, 0), 2.4)
		for rr in [r0 + street_width * 0.5, radius - street_width * 0.5]:
			for i in n:
				var a := i * TAU / n
				spawn_points.append(Vector3(sin(a) * rr, STREET_Y, cos(a) * rr))
			car_loops.append(_circle_curve(rr))
		player_start = Vector3(0, STREET_Y, r0 + street_width * 0.5)
	else:
		var siren := type == &"cobani"
		for ring in [[0.34, 6], [0.68, 10]]:
			for i in ring[1]:
				var a: float = (i + 0.5) * TAU / ring[1]
				var at: Vector3 = Vector3(sin(a), 0, cos(a)) * radius * float(ring[0])
				var size := Vector3(3.6, 6.5 if siren else _rng.randf_range(3.5, 6.0), 3.6)
				_solid(block, &"block:siren" if siren else &"block:code", size, at + Vector3(0, STREET_Y, 0), a)
				footprints.append({"xf": Transform3D(Basis(Vector3.UP, a), at), "size": Vector2(size.x, size.z), "color": _map_color(&"chip")})
		for i in 6:
			var a := i * TAU / 6.0
			_data_bush(block, Vector3(sin(a), 0, cos(a)) * radius * 0.52 + Vector3(0, STREET_Y, 0), 2.6)
		for i in 10:
			var a := i * TAU / 10.0
			spawn_points.append(Vector3(sin(a), 0, cos(a)) * radius * 0.86 + Vector3(0, STREET_Y, 0))
		car_loops.append(_circle_curve(radius * 0.86))
		_fractal(Vector3(0, 13.0, -radius - 16.0), 11.0)   # de fondo: arriba del ring tapaba la pelea
		player_start = Vector3(0, STREET_Y, radius * 0.5)
	for i in 4:
		var a := i * TAU / 4.0 + TAU / 8.0
		var out := Vector3(sin(a), 0, cos(a))
		var curb := out * (radius - 2.0)
		curb.y = STREET_Y
		escape_candidates.append(Transform3D(Basis(Vector3.UP, a + PI), curb))
	mailbox_spots = [spawn_points[0], spawn_points[spawn_points.size() / 2]]

func _build_ground_round() -> void:
	var body := StaticBody3D.new()
	body.name = "Floor"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(radius * 2 + 60, 1.0, radius * 2 + 60)
	cs.shape = box
	cs.position.y = STREET_Y - 0.5
	body.add_child(cs)
	nav.add_child(body)
	_plane(Vector2.ONE * (radius * 2 + 240), STREET_Y - 0.02, WorldSkin.mat(&"floor"))
	var n := 28
	for i in n:
		var a := i * TAU / n
		var d := radius + 1.0
		_border_wall(Vector3(sin(a) * d, 3, cos(a) * d), Vector3(TAU * d / n + 1.0, 6, 2), a)

func _solid_round(parent: Node3D, r: float, height: float) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3(0, STREET_Y + height * 0.5, 0)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = height
	cs.shape = cyl
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * 0.92
	cm.bottom_radius = r
	cm.height = height
	mi.mesh = cm
	mi.material_override = WorldSkin.mat(&"block:chip")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	parent.add_child(body)

## Cajas encajadas que giran a distinta velocidad: el centro del mandala.
func _fractal(pos: Vector3, r: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # gira en _process
	add_child(root)
	for i in 4:
		var k := Node3D.new()
		k.rotation = Vector3(0.6 * i, 0.4 * i, 0.5 * i)
		root.add_child(k)
		WorldSkin.make_box(k, &"block:crystal" if i == 3 else &"wire", Vector3.ONE * r * (1.5 - i * 0.33), Vector3.ZERO)
		spinners.append(k)

func _circle_curve(r: float) -> Curve3D:
	var c := Curve3D.new()
	for i in 33:
		var a := i * TAU / 32.0
		c.add_point(Vector3(sin(a) * r, STREET_Y, cos(a) * r))
	return c

# --- tramos cerrados ------------------------------------------------------------------

## Corta calles internas sin encerrar a nadie: el mapa sigue conectado y cada esquina conserva
## `min_exits` salidas. Los bordes nunca se cortan (por ahí pasan los patrulleros y están las paradas).
func _close_segments() -> void:
	var want := int(map.get("closed", 0))
	if want <= 0:
		return
	var min_exits := int(map.get("min_exits", 2))
	var cand: Array[Vector3i] = []
	for ix in blocks_x + 1:
		for iz in blocks_z + 1:
			if ix < blocks_x and iz > 0 and iz < blocks_z:
				cand.append(Vector3i(ix, iz, 0))
			if iz < blocks_z and ix > 0 and ix < blocks_x:
				cand.append(Vector3i(ix, iz, 1))
	for i in range(cand.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t := cand[i]; cand[i] = cand[j]; cand[j] = t
	for key in cand:
		if closed.size() >= want:
			break
		closed[key] = null
		if not _graph_ok(min_exits):
			closed.erase(key)
	var gate_count := int(map.get("gates", 0))
	for key in closed:
		var along_x: bool = key.z == 0
		var a := Vector3(street_line_x(key.x), 0, street_line_z(key.y))
		var mid := a + (Vector3(pitch() * 0.5, 0, 0) if along_x else Vector3(0, 0, pitch() * 0.5))
		var gate := gates.size() < gate_count
		var size := Vector3(2.5 if along_x else street_width, 3.6, street_width if along_x else 2.5)
		closed[key] = _solid(nav, &"block:stall" if gate else (&"block:code" if map_type() == &"laberinto" else &"block:chip"), size, mid + Vector3(0, STREET_Y, 0))
		if gate:
			gates.append(key)

func _segment_open(ix: int, iz: int, axis: int) -> bool:
	return not closed.has(Vector3i(ix, iz, axis))

func _exits(ix: int, iz: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if ix < blocks_x and _segment_open(ix, iz, 0): out.append(Vector2i(ix + 1, iz))
	if ix > 0 and _segment_open(ix - 1, iz, 0): out.append(Vector2i(ix - 1, iz))
	if iz < blocks_z and _segment_open(ix, iz, 1): out.append(Vector2i(ix, iz + 1))
	if iz > 0 and _segment_open(ix, iz - 1, 1): out.append(Vector2i(ix, iz - 1))
	return out

## Todas las esquinas conectadas y con al menos `min_exits` salidas.
func _graph_ok(min_exits: int) -> bool:
	var seen := {Vector2i.ZERO: true}
	var queue: Array[Vector2i] = [Vector2i.ZERO]
	while not queue.is_empty():
		var n: Vector2i = queue.pop_back()
		var ex := _exits(n.x, n.y)
		if ex.size() < min_exits:
			return false
		for m in ex:
			if not seen.has(m):
				seen[m] = true
				queue.append(m)
	return seen.size() == (blocks_x + 1) * (blocks_z + 1)

## Abre los atajos (El que Adivina, a mitad del tema) y rehornea el navmesh en otro hilo.
func open_gates() -> Array[Vector3]:
	var where: Array[Vector3] = []
	for key in gates:
		var n: Node3D = closed.get(key)
		if is_instance_valid(n):
			where.append(n.global_position)
			n.free()
		closed.erase(key)
	gates.clear()
	if not where.is_empty():
		nav.bake_navigation_mesh(true)
	return where

func _build_escape_candidates() -> void:
	# una parada a mitad de manzana sobre cada calle del borde del mapa.
	# El transform queda en el cordón, con +Z local mirando hacia la calle.
	var defs := [
		[Vector2i(1, 0), Vector3(0, 0, -1)],
		[Vector2i(blocks_x - 2, blocks_z - 1), Vector3(0, 0, 1)],
		[Vector2i(0, blocks_z - 2), Vector3(-1, 0, 0)],
		[Vector2i(blocks_x - 1, 1), Vector3(1, 0, 0)],
	]
	if map_type() in [&"autopista", &"casa"]:
		defs = [defs[0]]   # la salida está en la otra punta
	elif map_type() == &"orilla":
		defs.remove_at(3)  # el este da al vacío
	if has_garage():
		defs[0] = [Vector2i(1, 0), Vector3(0, 0, 1)]   # el garaje mira al sur: se llega viéndolo de frente
	for d in defs:
		var b: Vector2i = d[0]
		var out: Vector3 = d[1]
		var center := Vector3(street_line_x(b.x) + pitch() * 0.5, 0, street_line_z(b.y) + pitch() * 0.5)
		var curb := center + out * (block_size * 0.5)
		curb.y = STREET_Y
		var yaw := atan2(out.x, out.z)
		var xf := Transform3D(Basis(Vector3.UP, yaw), curb)
		escape_candidates.append(xf)
		if has_garage() and escape_candidates.size() == 1:
			continue  # ahí va el garaje (giro lowrider)
		# la parada y el cartel quedan sobre la vereda
		spawn_prop(self, "Bus_stop", xf * Vector3(0, SIDEWALK_Y - STREET_Y, -1.0), yaw + PI, 1.0, 0.0)
		spawn_prop(self, "Bus_stop_sign", xf * Vector3(3.0, SIDEWALK_Y - STREET_Y, -0.4), yaw, 1.0, 0.0)

func _build_car_loops() -> void:
	# anillo exterior (sentido horario) y anillo interior (antihorario), por el carril derecho
	var lane := 3.5
	for ring in [[0, blocks_x, 0, blocks_z, lane], [1, blocks_x - 1, 1, blocks_z - 1, -lane]]:
		if ring[1] <= ring[0] or ring[3] <= ring[2]:
			continue
		if ring[0] == 1 and (int(map.get("closed", 0)) > 0 or map_type() == &"anillo"):
			continue  # por adentro hay calles cortadas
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

func _place_tile(parent: Node3D, tile: String, center: Vector3, yaw: float, sc: Vector2 = Vector2.ONE) -> void:
	if not _tile_cache.has(tile):
		var ps: PackedScene = load(ROAD_DIR + tile + ".dae")
		var tmp := ps.instantiate()
		_tile_cache[tile] = {"scene": ps, "aabb": _local_aabb(tmp)}
		tmp.free()
	var info: Dictionary = _tile_cache[tile]
	var n: Node3D = info.scene.instantiate()
	var a: AABB = info.aabb
	var basis := Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(sc.x, 1.0, sc.y))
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
	_lamp_glows.append(glow)
	_lamp_off.append(0.0)

func lamp_on(i: int) -> bool:
	return _lamp_off[i] <= 0.0

## N.D.S.: el humo apaga un farol por un rato.
func douse_lamp(i: int, secs: float) -> void:
	_lamp_off[i] = secs
	_lamp_glows[i].visible = false
	_lamp_lights[i].light_energy = 0.0

## Garaje de casa (Lowrider termina acá y El Tiempo Pasa arranca acá). +Z local mira a la calle.
static func make_garage(parent: Node3D, xf: Transform3D) -> Node3D:
	var root := StaticBody3D.new()
	root.name = "Garaje"
	root.transform = xf
	var wall := _flat_mat(Color(0.86, 0.8, 0.7))
	var roof := _flat_mat(Color(0.62, 0.3, 0.22))
	var lamp := StandardMaterial3D.new()
	lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.albedo_color = Color(1.0, 0.85, 0.55)
	var roof_mesh: MeshInstance3D
	for part in [
			[Vector3(0.5, 4.4, 9.0), Vector3(-4.6, 2.2, 0), wall], [Vector3(0.5, 4.4, 9.0), Vector3(4.6, 2.2, 0), wall],
			[Vector3(9.7, 4.4, 0.5), Vector3(0, 2.2, -4.5), wall], [Vector3(10.6, 0.5, 10.4), Vector3(0, 4.6, 0), roof],
			[Vector3(2.4, 0.2, 0.2), Vector3(0, 4.1, 4.7), lamp]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		mi.mesh = bm
		mi.position = part[1]
		mi.material_override = part[2]
		root.add_child(mi)
		if part[2] == roof:
			roof_mesh = mi
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = part[0]
		cs.shape = sh
		cs.position = part[1]
		root.add_child(cs)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.82, 0.55)
	l.light_energy = 3.0
	l.omni_range = 14.0
	l.position = Vector3(0, 3.2, 2.0)
	root.add_child(l)
	# cerca o adentro, el techo se esconde: si no, te tapa
	var zone := Area3D.new()
	zone.collision_layer = 0
	zone.collision_mask = 2
	var zs := CollisionShape3D.new()
	var zb := BoxShape3D.new()
	zb.size = Vector3(16, 6, 24)
	zs.shape = zb
	zs.position.y = 2.0
	zone.add_child(zs)
	root.add_child(zone)
	zone.body_entered.connect(func(b): if b is Player: roof_mesh.visible = false)
	zone.body_exited.connect(func(b): if b is Player: roof_mesh.visible = true)
	parent.add_child(root)
	return root

## Calidad baja: los faroles quedan como esferas brillantes, sin luz real (son la mayor parte de las luces).
func set_lamp_lights(on: bool) -> void:
	for l in _lamp_lights:
		l.visible = on

## Un solo _process para todos los faroles: suben de golpe en el beat y bajan hasta el siguiente.
func _process(_delta: float) -> void:
	for i in spinners.size():
		spinners[i].rotate_object_local(Vector3(0.3, 1.0, 0.2).normalized(), _delta * (0.25 + 0.2 * i) * (1.0 + 2.0 * Music.energy()))
	if _lamp_lights.is_empty():
		return
	var k := Music.beat_pulse(5.0) if bool(Progress.settings.beat_pulse) else 0.0
	var e := LAMP_ENERGY * lamp_energy_mult * (0.55 + 1.3 * k)
	for i in _lamp_lights.size():
		if _lamp_off[i] > 0.0:
			_lamp_off[i] -= _delta
			if _lamp_off[i] <= 0.0:
				_lamp_glows[i].visible = true
		elif _lamp_lights[i].visible:
			_lamp_lights[i].light_energy = e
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
	nm.agent_radius = float(map.get("agent_radius", 0.5))
	nm.agent_height = 2.0
	nm.agent_max_climb = 0.25
	var he := half_extent()
	nm.filter_baking_aabb = AABB(Vector3(-he.x, -1, -he.y), Vector3(he.x * 2, 8, he.y * 2))
	nav.navigation_mesh = nm
	nav.bake_finished.connect(func(): built.emit(), CONNECT_ONE_SHOT)
	nav.bake_navigation_mesh(true)
