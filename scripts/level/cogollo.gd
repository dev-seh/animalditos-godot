## Lo que se junta en cada tema (cogollo, paquete de datos, alhaja o recuerdo): brilla, gira y late con el beat del tema. Lo agarrás pasando por encima.
class_name Cogollo
extends Area3D

signal collected(c: Cogollo)
signal dried(c: Cogollo)

const DRY := Color(0.55, 0.38, 0.18)
var dry_beats: int = 0   ## > 0: se seca después de esa cantidad de beats (tema "La Cosa Verde Seca")
var _beats_alive: int = 0
var _mat: StandardMaterial3D

const GREEN := Color(0.45, 1.0, 0.35)

var kind: StringName = &"cogollo"
var taken: bool = false
var magnet_hit: int = -1   ## >= 0: lo chupó el imán de un pasito con esa nota (Music.Hit)
var _bud: Node3D
var _ring: MeshInstance3D
var _pop: Tween
var _t: float = 0.0

func _ready() -> void:
	add_to_group("cogollos")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # no se mueve; el brote gira en _process
	collision_layer = 0
	collision_mask = 2  # jugador
	monitorable = false
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 1.4
	sh.height = 3.0
	cs.shape = sh
	cs.position.y = 1.5
	add_child(cs)
	_build_visual()
	body_entered.connect(_on_body_entered)
	Music.beat.connect(_on_beat)
	# aparece con un "pop"
	_bud.scale = Vector3.ONE * 0.01
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_bud, "scale", Vector3.ONE, 0.45)

func _build_visual() -> void:
	_bud = Node3D.new()
	_bud.position.y = 1.3
	add_child(_bud)
	# materiales compartidos: crear uno nuevo por cogollo hacía que Godot recompilara el shader
	# (~60 ms) cada vez que no quedaba ninguno vivo. El del brote se duplica sólo si se va a secar.
	_mat = _shared(&"bud") if dry_beats <= 0 else _shared(&"bud").duplicate()
	var mat := _mat
	var hair := _shared(&"hair")
	if kind != &"cogollo":
		_build_item()
		_build_marks()
		return
	# cuerpo: conos superpuestos (forma de cogollo) + "pelitos" naranjas
	for i in 4:
		var mi := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.42 - i * 0.07
		cone.height = 0.7
		cone.radial_segments = 7
		mi.mesh = cone
		mi.material_override = mat
		mi.position = Vector3(0, i * 0.28, 0)
		mi.rotation.y = i * 0.9
		_bud.add_child(mi)
	for i in 6:
		var h := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.06
		s.height = 0.12
		h.mesh = s
		h.material_override = hair
		var a := i * TAU / 6.0
		h.position = Vector3(cos(a) * 0.28, 0.2 + (i % 3) * 0.25, sin(a) * 0.28)
		_bud.add_child(h)
	_build_marks()

const ITEM_COLORS := {&"paquete": Color(0.4, 0.8, 1.0), &"alhaja": Color(1.0, 0.8, 0.3), &"recuerdo": Color(1.0, 0.7, 0.5)}

func item_color() -> Color:
	return ITEM_COLORS.get(kind, GREEN)

func _part(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	_bud.add_child(mi)

func _build_item() -> void:
	var main := _shared(StringName(String(kind) + "_main"))
	_mat = main
	match kind:
		&"paquete":   # cubo de datos: cajita con cinta
			var b := BoxMesh.new()
			b.size = Vector3.ONE * 0.75
			_part(b, main, Vector3(0, 0.4, 0))
			var tape := BoxMesh.new()
			tape.size = Vector3(0.2, 0.8, 0.8)
			_part(tape, _shared(&"ring"), Vector3(0, 0.4, 0))
		&"alhaja":    # gema: dos conos facetados
			var up := CylinderMesh.new()
			up.top_radius = 0.32
			up.bottom_radius = 0.55
			up.height = 0.3
			up.radial_segments = 6
			_part(up, main, Vector3(0, 0.65, 0))
			var down := CylinderMesh.new()
			down.top_radius = 0.55
			down.bottom_radius = 0.0
			down.height = 0.7
			down.radial_segments = 6
			_part(down, main, Vector3(0, 0.15, 0))
		_:            # recuerdo: un casete
			var c := BoxMesh.new()
			c.size = Vector3(1.1, 0.7, 0.16)
			_part(c, main, Vector3(0, 0.4, 0))
			var reel := CylinderMesh.new()
			reel.top_radius = 0.14
			reel.bottom_radius = 0.14
			reel.height = 0.2
			for x in [-0.25, 0.25]:
				_part(reel, _shared(&"hair"), Vector3(x, 0.45, 0), Vector3(PI * 0.5, 0, 0))

func _build_marks() -> void:
	var light := OmniLight3D.new()
	light.light_color = item_color()
	light.light_energy = 1.6
	light.omni_range = 5.0
	light.position.y = 1.5
	add_child(light)
	# aro en el piso que late con el beat
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.1
	torus.outer_radius = 1.3
	_ring.mesh = torus
	_ring.material_override = _shared(&"ring" if kind == &"cogollo" else StringName(String(kind) + "_ring"))
	_ring.position.y = 0.12
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	# haz de luz para verlo de lejos
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.25
	cyl.bottom_radius = 0.25
	cyl.height = 14.0
	beam.mesh = cyl
	beam.material_override = _shared(&"beam" if kind == &"cogollo" else StringName(String(kind) + "_beam"))
	beam.position.y = 7.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)

static var _materials := {}

## Materiales de todos los cogollos (viven todo el juego: mantienen compilado su shader).
static func _shared(id: StringName) -> StandardMaterial3D:
	if _materials.has(id):
		return _materials[id]
	var m := StandardMaterial3D.new()
	match id:
		&"bud":
			m.albedo_color = Color(0.3, 0.75, 0.25)
			m.emission_enabled = true
			m.emission = GREEN
			m.emission_energy_multiplier = 1.2
			m.roughness = 0.6
		&"hair":
			m.albedo_color = Color(0.95, 0.6, 0.25)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.55, 0.2)
			m.emission_energy_multiplier = 0.8
		&"ring", &"beam":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(GREEN, 0.55 if id == &"ring" else 0.18)
		_:   # "<item>_main" | "<item>_ring" | "<item>_beam"
			var parts := String(id).split("_")
			var col: Color = ITEM_COLORS.get(StringName(parts[0]), GREEN)
			if parts[1] == "main":
				m.albedo_color = col
				m.emission_enabled = true
				m.emission = col
				m.emission_energy_multiplier = 0.9
				m.roughness = 0.3
			else:
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.albedo_color = Color(col, 0.55 if parts[1] == "ring" else 0.18)
	_materials[id] = m
	return m

func _process(delta: float) -> void:
	if taken:
		return
	_t += delta
	_bud.rotation.y += delta * 1.5
	_bud.position.y = 1.3 + sin(_t * 2.0) * 0.12
	var ph := Music.beat_phase() if Music.is_playing() else 0.5
	var s := 1.0 + 0.35 * exp(-ph * 6.0)
	_ring.scale = Vector3(s, 1.0, s)

func _on_beat(n: int) -> void:
	if taken:
		return
	if dry_beats > 0:
		_beats_alive += 1
		var k := clampf(float(_beats_alive) / dry_beats, 0.0, 1.0)
		_mat.albedo_color = Color(0.3, 0.75, 0.25).lerp(DRY, k)
		_mat.emission = GREEN.lerp(DRY, k)
		if _beats_alive >= dry_beats:
			_dry_out()
			return
	if not bool(Progress.settings.beat_pulse):
		return
	if _pop: _pop.kill()
	_bud.scale = Vector3(1.18, 0.85, 1.18) if n % 2 == 0 else Vector3(1.08, 0.94, 1.08)
	_pop = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop.tween_property(_bud, "scale", Vector3.ONE, 0.22)

## Cuánto le falta para secarse (1 = fresco, 0 = seco). Sin secado, siempre 1.
func freshness() -> float:
	return 1.0 if dry_beats <= 0 else clampf(1.0 - float(_beats_alive) / dry_beats, 0.0, 1.0)

func _dry_out() -> void:
	taken = true
	dried.emit(self)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_bud, "scale", Vector3(1.2, 0.05, 1.2), 0.5)
	tw.tween_property(_ring, "scale", Vector3(0.01, 1, 0.01), 0.5)
	tw.chain().tween_callback(queue_free)

## El imán del pasito: cuenta ya (el juego no espera al vuelo) y el brote vuela hacia el jugador.
func attract(p: Player, hit: int) -> void:
	if taken or GameState.game_over:
		return
	taken = true
	magnet_hit = hit
	collected.emit(self)
	if _pop: _pop.kill()
	var from := _bud.global_position
	var fly := func(k: float) -> void:
		if is_instance_valid(p):
			_bud.global_position = from.lerp(p.chest_position(), k)
		_bud.scale = Vector3.ONE * lerpf(1.0, 0.2, k)
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_method(fly, 0.0, 1.0, 0.18)
	tw.parallel().tween_property(_ring, "scale", Vector3(0.01, 1, 0.01), 0.18)
	tw.tween_callback(queue_free)

func _on_body_entered(b: Node3D) -> void:
	if taken or not (b is Player) or GameState.game_over:
		return
	taken = true
	collected.emit(self)
	if _pop: _pop.kill()
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_bud, "position:y", 3.0, 0.3)
	tw.tween_property(_bud, "scale", Vector3.ONE * 0.01, 0.3)
	tw.tween_property(_ring, "scale", Vector3(3, 1, 3), 0.3)
	tw.chain().tween_callback(queue_free)
