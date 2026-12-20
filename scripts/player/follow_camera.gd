## Cámara 3/4 cenital que sigue a un objetivo con suavizado y un poco de "look-ahead".
class_name FollowCamera
extends Node3D

@export var target: Node3D
@export var distance: float = 17.0
@export_range(20.0, 89.0) var pitch_degrees: float = 55.0
@export var yaw_degrees: float = 0.0
@export var smoothing: float = 6.0
@export var look_ahead: float = 0.35  ## segundos de velocidad que adelanta el encuadre
@export var shake_decay: float = 1.4    ## trauma que se pierde por segundo
@export var max_shake: Vector2 = Vector2(0.55, 0.4)  ## metros de h_offset / v_offset
@export var beat_kick_fov: float = 1.2  ## grados que "late" la cámara en cada compás
@export var dash_kick_fov: float = 3.5  ## grados que se abre la cámara en cada pasito (sensación de velocidad)

var trauma: float = 0.0
var _shake_t: float = 0.0
var _base_fov: float = 75.0
var _kick: float = 0.0
var _dash_kick: float = 0.0
var _ahead: Vector3 = Vector3.ZERO  ## look-ahead suavizado: al dar vuelta no pega un latigazo
@export var look_ahead_smoothing: float = 3.0

@onready var camera: Camera3D = $Camera3D

func _ready() -> void:
	top_level = true
	_apply_offset()
	if target:
		global_position = target.global_position
	_base_fov = camera.fov
	Music.bar.connect(_on_bar)

## Temblor: el trauma se suma y decae; el desplazamiento es trauma² (golpes chicos casi no mueven).
func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)

## Pasito: la cámara se abre un toque y vuelve (ease-out).
func dash_kick(strength: float = 1.0) -> void:
	_dash_kick = maxf(_dash_kick, strength)

func _on_bar(_n: int) -> void:
	if bool(Progress.settings.beat_pulse) and GameState.playing():
		_kick = 1.0

func _process(delta: float) -> void:
	var real_dt := delta / maxf(Engine.time_scale, 0.0001)
	_kick = maxf(_kick - real_dt * 5.0, 0.0)
	_dash_kick = maxf(_dash_kick - real_dt * 3.0, 0.0)
	var motion := float(Progress.settings.shake)  # "reducir movimiento" también apaga esto
	camera.fov = _base_fov - beat_kick_fov * _kick * _kick + dash_kick_fov * motion * _dash_kick * _dash_kick
	if trauma <= 0.0:
		return
	trauma = maxf(trauma - shake_decay * real_dt, 0.0)
	var k := trauma * trauma * float(Progress.settings.shake)
	_shake_t += real_dt * 28.0
	camera.h_offset = max_shake.x * k * sin(_shake_t * 1.7)
	camera.v_offset = max_shake.y * k * sin(_shake_t * 2.3 + 1.0)
	if trauma == 0.0:
		camera.h_offset = 0.0
		camera.v_offset = 0.0

func _apply_offset() -> void:
	var pitch := deg_to_rad(pitch_degrees)
	rotation = Vector3(0, deg_to_rad(yaw_degrees), 0)
	camera.position = Vector3(0, sin(pitch), cos(pitch)) * distance
	camera.rotation = Vector3(-pitch, 0, 0)

func _physics_process(delta: float) -> void:
	if target == null:
		return
	var want := Vector3.ZERO
	if target is CharacterBody3D:
		var v: Vector3 = (target as CharacterBody3D).velocity
		want = Vector3(v.x, 0, v.z) * look_ahead
	_ahead = _ahead.lerp(want, 1.0 - exp(-look_ahead_smoothing * delta))
	var goal := target.global_position + _ahead
	global_position = global_position.lerp(goal, 1.0 - exp(-smoothing * delta))
