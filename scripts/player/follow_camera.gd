## Cámara que sigue al jugador, con un preset por tema (docs/niveles.md §2) y una capa "psico" que crece con el viaje.
## "clasica" es el encuadre que eligió el usuario (38°, 11 m; se abre a 14.5 m si te persiguen): los demás
## presets se calculan para que siempre se vean MIN_AHEAD metros adelante (vista del poli + un beat de sprint).
class_name FollowCamera
extends Node3D

const MIN_AHEAD := 23.0
## distance / chase = metros (normal / perseguido), pitch y yaw en grados, ahead = seg de look-ahead.
const PRESETS := {
	&"clasica": {"distance": 11.0, "chase": 14.5, "pitch": 38.0, "fov": 50.0, "yaw": 0.0, "ahead": 0.35, "smoothing": 6.0},
	&"alta": {"distance": 22.0, "chase": 23.5, "pitch": 55.0, "fov": 56.0, "yaw": 0.0, "ahead": 0.3, "smoothing": 5.0},
	&"baja": {"distance": 8.5, "chase": 11.0, "pitch": 25.0, "fov": 58.0, "yaw": 0.0, "ahead": 0.4, "smoothing": 6.0},
	&"lejana": {"distance": 19.0, "chase": 20.0, "pitch": 36.0, "fov": 48.0, "yaw": 0.0, "ahead": 0.3, "smoothing": 3.0},
	&"riel": {"distance": 18.0, "chase": 20.0, "pitch": 33.0, "fov": 58.0, "yaw": 90.0, "ahead": 0.7, "smoothing": 4.5},
	&"arena": {"distance": 13.0, "chase": 14.0, "pitch": 30.0, "fov": 58.0, "yaw": 0.0, "ahead": 0.2, "smoothing": 5.0},
	&"persecucion": {"distance": 18.0, "chase": 21.0, "pitch": 36.0, "fov": 60.0, "yaw": 0.0, "ahead": 0.55, "smoothing": 6.0},
}
const ARENA_MAX := 26.0

@export var target: Node3D
@export var distance: float = 11.0
@export_range(15.0, 89.0) var pitch_degrees: float = 38.0
@export var focus_height: float = 1.1     ## mira al pecho, no a los pies
@export var chase_distance: float = 14.5  ## se abre a esto mientras te persiguen
@export var zoom_smoothing: float = 1.5
@export var yaw_degrees: float = 0.0
@export var smoothing: float = 6.0
@export var look_ahead: float = 0.35      ## segundos de velocidad que adelanta el encuadre
@export var look_ahead_smoothing: float = 3.0
@export var deadzone: float = 0.5         ## metros que te movés sin que la cámara reaccione
@export var shake_decay: float = 1.4      ## trauma que se pierde por segundo
@export var max_shake: Vector2 = Vector2(0.55, 0.4)  ## metros de h_offset / v_offset
@export var beat_kick_fov: float = 1.2    ## grados que "late" la cámara en cada compás
@export var dash_kick_fov: float = 3.5    ## grados que se abre la cámara en cada pasito (sensación de velocidad)

const PSYCHO_ROLL := 6.0      ## grados a cada lado con el viaje a 1
const PSYCHO_FOV := 4.0
const EDGE := 7.0             ## la vista se frena a esta distancia del borde del mapa
const OCCLUSION_PITCH := 24.0 ## cuánto sube si una casa te tapa

var trauma: float = 0.0
var pulse: float = 1.0        ## feel.pulse del tema
var psycho: float = 0.0       ## 0..1 (lo pone el juego: viaje² )
var second: Node3D            ## arena: encuadra también a este (el jefe)
var level: LevelBuilder
var preset: StringName = &"clasica"
var _shake_t: float = 0.0
var _base_fov: float = 50.0
var _kick: float = 0.0
var _dash_kick: float = 0.0
var _punch: float = 0.0
var _zoom: float = -1.0       ## distancia actual (suavizada entre distance y chase_distance)
var _ahead: Vector3 = Vector3.ZERO
var _anchor: Vector3          ## objetivo después de la zona muerta
var _lift: float = 0.0        ## grados extra de inclinación por oclusión
var _roll: float = 0.0
var _tw: Tween
var _reveal_left: float = 0.0
var _reveal_at: Vector3

@onready var camera: Camera3D = $Camera3D

func _ready() -> void:
	top_level = true
	_apply_offset()
	if target:
		global_position = target.global_position
	_base_fov = camera.fov
	Music.bar.connect(_on_bar)

## Metros que se ven adelante del jugador, por el borde de arriba de la pantalla (INF = se ve el horizonte).
static func view_ahead(p: Dictionary) -> float:
	var pitch := deg_to_rad(float(p.pitch))
	var top := pitch - deg_to_rad(float(p.fov)) * 0.5
	if top <= 0.01:
		return INF
	var h := 1.1 + sin(pitch) * float(p.distance)
	return h / tan(top) - cos(pitch) * float(p.distance)

## Metros a cada costado a la altura del jugador (16:9). En "riel" se corre de costado: éste es el que vale.
static func view_side(p: Dictionary) -> float:
	return tan(deg_to_rad(float(p.fov)) * 0.5) * 16.0 / 9.0 * float(p.distance)

## Cambia de encuadre; secs > 0 = transición suave (nunca un latigazo).
func set_preset(id: StringName, overrides := {}, secs: float = 0.0) -> void:
	preset = id
	var p: Dictionary = PRESETS.get(id, PRESETS[&"clasica"]).duplicate()
	p.merge(overrides, true)
	look_ahead = p.ahead
	smoothing = p.smoothing
	if _tw: _tw.kill()
	if secs <= 0.0:
		distance = p.distance
		chase_distance = p.chase
		pitch_degrees = p.pitch
		yaw_degrees = p.yaw
		_base_fov = p.fov
		_apply_offset()
		return
	_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_property(self, "distance", p.distance, secs)
	_tw.tween_property(self, "chase_distance", p.chase, secs)
	_tw.tween_property(self, "pitch_degrees", p.pitch, secs)
	_tw.tween_property(self, "yaw_degrees", p.yaw, secs)
	_tw.tween_property(self, "_base_fov", p.fov, secs)

## Presentación del tema: arranca mostrando el mundo desde lejos y baja hasta el jugador.
func intro(secs: float) -> void:
	if float(Progress.settings.shake) <= 0.0:
		return
	var d := distance
	var p := pitch_degrees
	var y := yaw_degrees
	distance = maxf(d * 3.2, 46.0)
	pitch_degrees = 17.0
	yaw_degrees = y - 38.0
	_apply_offset()
	if _tw: _tw.kill()
	_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_property(self, "distance", d, secs)
	_tw.tween_property(self, "pitch_degrees", p, secs)
	_tw.tween_property(self, "yaw_degrees", y, secs)

## Muestra un punto del mapa un ratito (se abre la parada, entra el jefe) sin sacarte el control.
func reveal(at: Vector3, secs: float = 1.1) -> void:
	_reveal_at = at
	_reveal_left = secs

## Temblor: el trauma se suma y decae; el desplazamiento es trauma² (golpes chicos casi no mueven).
func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)

## Pasito: la cámara se abre un toque y vuelve (ease-out).
func dash_kick(strength: float = 1.0) -> void:
	_dash_kick = maxf(_dash_kick, strength)

## Impacto grande: zoom corto hacia adentro.
func punch(strength: float = 1.0) -> void:
	_punch = maxf(_punch, strength)

func _on_bar(_n: int) -> void:
	if bool(Progress.settings.beat_pulse) and GameState.playing():
		_kick = 1.0

func _process(delta: float) -> void:
	var real_dt := delta / maxf(Engine.time_scale, 0.0001)
	_kick = maxf(_kick - real_dt * 5.0, 0.0)
	_dash_kick = maxf(_dash_kick - real_dt * 3.0, 0.0)
	_punch = maxf(_punch - real_dt * 2.5, 0.0)
	var motion := float(Progress.settings.shake)  # "reducir movimiento" también apaga esto
	var bars := Music.beat_float() / Music.BEATS_PER_BAR if Music.is_playing() else 0.0
	var psy := psycho * motion
	camera.fov = clampf(_base_fov - beat_kick_fov * pulse * _kick * _kick + dash_kick_fov * motion * _dash_kick * _dash_kick \
			- 7.0 * motion * _punch * _punch + PSYCHO_FOV * psy * sin(bars * PI * 0.5), 20.0, 100.0)
	_roll = deg_to_rad(PSYCHO_ROLL) * psy * sin(bars * PI)
	camera.rotation.z = _roll
	if trauma <= 0.0:
		return
	trauma = maxf(trauma - shake_decay * real_dt, 0.0)
	var k := trauma * trauma * motion
	_shake_t += real_dt * 28.0
	camera.h_offset = max_shake.x * k * sin(_shake_t * 1.7)
	camera.v_offset = max_shake.y * k * sin(_shake_t * 2.3 + 1.0)
	if trauma == 0.0:
		camera.h_offset = 0.0
		camera.v_offset = 0.0

func _apply_offset(dist: float = -1.0) -> void:
	if dist < 0.0:
		dist = distance
		_zoom = distance
	var pitch := deg_to_rad(minf(pitch_degrees + _lift, 80.0))
	rotation = Vector3(0, deg_to_rad(yaw_degrees), 0)
	camera.position = Vector3(0, focus_height, 0) + Vector3(0, sin(pitch), cos(pitch)) * dist
	camera.rotation = Vector3(-pitch, 0, _roll)

func _physics_process(delta: float) -> void:
	if target == null:
		return
	var want := Vector3.ZERO
	if target is CharacterBody3D:
		var v: Vector3 = (target as CharacterBody3D).velocity
		want = Vector3(v.x, 0, v.z) * look_ahead
	_ahead = _ahead.lerp(want, 1.0 - exp(-look_ahead_smoothing * delta))
	# zona muerta: los pasitos chicos no mueven el encuadre
	var off := target.global_position - _anchor
	if off.length() > 20.0:
		_anchor = target.global_position  # reapareció o recién arranca: corte, no latigazo
	elif off.length() > deadzone:
		_anchor += off.normalized() * (off.length() - deadzone)
	var goal := _anchor + _ahead
	goal.y = lerpf(0.0, target.global_position.y, 0.4)  # en los rebotes acompaña a medias
	if _zoom >= 0.0 and target is Player:
		var want_zoom := chase_distance if (target as Player).chased else distance
		if is_instance_valid(second):
			var sep := second.global_position - target.global_position
			sep.y = 0.0
			goal += (sep * 0.35).limit_length(9.0)
			want_zoom = minf(distance + sep.length() * 0.38, ARENA_MAX)
		var tweening := _tw != null and _tw.is_running()
		_zoom = distance if tweening else lerpf(_zoom, want_zoom, 1.0 - exp(-zoom_smoothing * delta))
		_update_lift(delta)
		_apply_offset(_zoom)
	if _reveal_left > 0.0:
		_reveal_left -= delta
		goal = goal.lerp(_reveal_at, 0.55)
	goal = _clamp_to_map(goal)
	global_position = global_position.lerp(goal, 1.0 - exp(-smoothing * delta))

func _clamp_to_map(p: Vector3) -> Vector3:
	if level == null:
		return p
	if level.is_round():
		var flat := Vector2(p.x, p.z).limit_length(level.radius - EDGE)
		return Vector3(flat.x, p.y, flat.y)
	var he := level.half_extent() - Vector2(EDGE, EDGE)
	return Vector3(clampf(p.x, -he.x, he.x), p.y, clampf(p.z, -he.y, he.y))

## Si una casa te tapa, la cámara sube hasta que se te vea (los bloques digitales se recortan solos en el shader).
func _update_lift(delta: float) -> void:
	var blocked := false
	if level and level.has_houses():
		var q := PhysicsRayQueryParameters3D.create((target as Player).chest_position(), camera.global_position, 1)
		blocked = not get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	_lift = lerpf(_lift, OCCLUSION_PITCH if blocked else 0.0, 1.0 - exp(-(5.0 if blocked else 1.2) * delta))
