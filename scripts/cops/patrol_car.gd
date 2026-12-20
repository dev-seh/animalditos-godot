## Patrullero que recorre un circuito de calles con sirena. Te ve con un cono hacia adelante
## y, si te toca, te "levanta".
class_name PatrolCar
extends Node3D

@export var cruise_speed: float = 11.0
@export var brake_speed: float = 3.0
@export var view_distance: float = 26.0
@export var fov_degrees: float = 70.0
@export var catch_radius: float = 2.6
@export var model_scene: PackedScene = preload("res://assets/vehicles/PoliceCar_01.fbx")
@export var model_scale: float = 3.0

var curve: Curve3D
var distance: float = 0.0
var _speed: float = 0.0
var _blind_left: float = 0.0
var _siren_t: float = 0.0
var _red: OmniLight3D
var _blue: OmniLight3D

func setup(path: Curve3D, start_offset: float) -> void:
	curve = path
	distance = start_offset

func _ready() -> void:
	add_to_group("patrol_cars")
	var model: Node3D = model_scene.instantiate()
	model.scale = Vector3.ONE * model_scale
	add_child(model)
	_red = _make_light(Color(1, 0.1, 0.1), Vector3(-0.5, 2.3, 0))
	_blue = _make_light(Color(0.15, 0.3, 1), Vector3(0.5, 2.3, 0))
	# colisión para que el jugador no lo atraviese
	var body := AnimatableBody3D.new()
	body.collision_layer = 8
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.1, 1.6, 4.4)
	cs.shape = box
	cs.position.y = 0.8
	body.add_child(cs)
	add_child(body)
	if curve:
		_snap(0.0)

## El humo le tapa el parabrisas: frena y no ve.
func blind(seconds: float) -> void:
	_blind_left = seconds

func is_blind() -> bool:
	return _blind_left > 0.0

func _make_light(c: Color, pos: Vector3) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = 4.0
	l.omni_range = 9.0
	l.position = pos
	add_child(l)
	return l

func _physics_process(delta: float) -> void:
	if curve == null:
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	var target := cruise_speed
	_blind_left = maxf(_blind_left - delta, 0.0)
	if _blind_left > 0.0:
		target = 0.0
	elif player and GameState.playing():
		var to := player.global_position - global_position
		var ahead := to.dot(global_transform.basis.z)  # +Z es el frente
		if ahead > 0.0 and ahead < 9.0 and absf(to.dot(global_transform.basis.x)) < 2.5:
			target = brake_speed
		if _sees(player):
			GameState.report_seen(player.global_position)
		if to.length() < catch_radius:
			GameState.catch_player("Te levantó el patrullero")
	if not GameState.playing():
		target = 0.0
	_speed = move_toward(_speed, target, 12.0 * delta)
	_snap(_speed * delta)
	_siren_t += delta * 6.0
	var on := fmod(_siren_t, 2.0) < 1.0
	_red.visible = on
	_blue.visible = not on

func _snap(advance: float) -> void:
	var length := curve.get_baked_length()
	distance = fposmod(distance + advance, length)
	var p := curve.sample_baked(distance)
	var ahead := curve.sample_baked(fposmod(distance + 2.0, length))
	global_position = p
	if p.distance_to(ahead) > 0.01:
		var dir := (ahead - p).normalized()
		var yaw := atan2(dir.x, dir.z)
		rotation.y = lerp_angle(rotation.y, yaw, 0.25)

func _sees(player: Player) -> bool:
	var eye := global_position + Vector3(0, 1.4, 0)
	var dist := view_distance * (0.3 if player.is_hidden() else 1.0)
	if not Cop.in_vision_cone(eye, global_transform.basis.z, player.chest_position(), fov_degrees, dist):
		return false
	return Cop.clear_sight(get_world_3d(), eye, player.chest_position())
