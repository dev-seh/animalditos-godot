## Jugador: movimiento top-down relativo a la cámara, sprint con aguante y animaciones Mixamo.
class_name Player
extends CharacterBody3D

signal power_changed(value: float, max_value: float, smoking: bool)
signal stamina_changed(value: float, max_value: float, tired: bool)
signal dodged(cop: Cop)   ## le zafaste al manotazo de un poli con un pasito en ese beat
signal rhythm_hit(hit: int, error: float)  ## pasito juzgado (Music.Hit, seg respecto del beat)

## Sprint al ritmo: cada vez que APRETÁS sprint se juzga contra el beat.
## - En el beat: pasito (arranque corto), +combo, devuelve aguante, y el sprint queda "enganchado"
##   gratis hasta el beat siguiente aunque sueltes la tecla. Bombeando en tempo sprintás sin cansarte.
## - Fuera de tempo: sprint normal (gasta aguante). Sólo corta el combo si venías con uno.
## - Mantener apretado = sprint normal de siempre.
## - MARCHAS (GameState.gear): la racha de pasitos sube de marcha y cada marcha corre más. La 4 es FLOW.
## - El pasito es también el ESQUIVE: si un poli se tira en ese beat (anillo rojo), le zafás (ver Cop).
## - Y el IMÁN: el pasito chupa los cogollos que tenés cerca (más lejos si fue justo).
const DASH_TIME := 0.22         ## pasito en el beat: arranque corto
const DASH_SPEED_MULT := 1.4    ## × sprint_speed (+ DASH_GEAR_MULT por marcha)
const DASH_GEAR_MULT := 0.06
const DASH_STAMINA := 10.0      ## aguante que devuelve cada pasito en tempo
const RHYTHM_GRACE := 1.4       ## beats que dura el sprint gratis después de un pasito (llega al siguiente + ventana)
const GEAR_SPEED := [1.0, 1.0, 1.05, 1.1, 1.17]   ## × sprint al ritmo, por marcha
const FLOW_REGEN_MULT := 2.0
const MAGNET_RADIUS := {Music.Hit.GOOD: 3.5, Music.Hit.PERFECT: 5.5}
const ON_BEAT_BALL_COST := 0.5  ## la bola en el beat (o en FLOW) cuesta la mitad
const ON_BEAT_PICKUP_STAMINA := 25.0  ## agarrar un cogollo en el beat devuelve aguante

const DASH_SQUASH := Vector3(0.9, 0.9, 1.22)   ## se estira hacia adelante en el pasito

const GRAVITY := 20.0
const TURN_SPEED := 12.0
## Velocidad (m/s) a la que cada animación se ve "bien" a speed_scale 1. Ajustar a ojo.
const ANIM_NOMINAL := {
	"walk": 2.15, "jog": 5.4, "run": 7.4, "sprint": 5.1, "tired": 4.6, "look_back": 7.4,  # ×1.35 (personajes agrandados)
}
## Tope del speed_scale para clips de packs: más rápido que esto el ciclo se ve frenético (patinan un poco).
const PACK_ANIM_MAX_SCALE := 2.0

@export var stats: CharacterStats
## Cámara usada para orientar el input (si es null, se usa el eje del mundo).
@export var camera: Camera3D

var stamina: float = 100.0
var tired: bool = false
var sprinting: bool = false
var hide_zones: int = 0
var smoking: bool = false
var spraying: bool = false
var power: float = 0.0  ## se carga fumando
## true mientras algún poli está en persecución (lo maneja el spawner/polis).
var chased: bool = false
## Ganchos para los giros de cada tema.
var speed_mult: float = 1.0   ## × todas las velocidades (botín, zonas infectadas)
var regen_mult: float = 1.0   ## × recuperación de aguante (maratón)
var gravity_mult: float = 1.0 ## Piú Avanti: caés flotando
var ride: LowriderRide = null ## Lowrider: manejás en vez de correr
var boost_left: float = 0.0   ## seg de envión extra (aros, galletita completa)
const BOOST_MULT := 1.25
var hop_on_beat: float = 0.0  ## > 0: cada pasito en el beat te hace rebotar (lowrider)

var _model: Node3D
var _anim: AnimationPlayer
var _current_anim: StringName = &""
var _anim_nominal := {}  ## anim -> m/s, de los clips de packs (meta "hips_speed" × altura de cadera)
var _look_back_timer: float = 0.0
var _ball_cd: float = 0.0
var _aim_time: float = 0.0          ## segundos que sigue apuntando
var _aim_dir: Vector3 = Vector3.BACK
var _spray_empty: bool = false
var _stream: SmokeStream
var _weapon_pose: WeaponPose
var _puff_fx: CPUParticles3D
var _dash_left: float = 0.0
var _rhythm_left: float = 0.0  ## seg de sprint gratis/enganchado que quedan tras un pasito
var _dash_dir: Vector3 = Vector3.BACK
var _last_step_beat: int = -1000
var _last_step_hit: int = 0
var _threat_ring: MeshInstance3D
var _squash_tw: Tween
var _in_smoke: bool = false
var _in_smoke_tick: int = -1

@onready var visual: Node3D = $Visual

func _ready() -> void:
	add_to_group("player")
	if stats == null:
		stats = GameState.stats()
	stamina = stats.max_stamina
	_spawn_model()
	_puff_fx = SmokeFx.make(10, 0.8, 0.3, 0.05, 0.8)
	_puff_fx.position = Vector3(0, 2.0, 0.6)
	_puff_fx.emitting = false
	visual.add_child(_puff_fx)
	_stream = SmokeStream.new()
	add_child(_stream)
	_build_threat_ring()

## Anillo rojo a tus pies cuando un poli está por tirarse: se cierra justo en el beat del manotazo.
func _build_threat_ring() -> void:
	_threat_ring = MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 1.05
	t.outer_radius = 1.3
	t.rings = 32
	t.ring_segments = 6
	_threat_ring.mesh = t
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.albedo_color = Color(1.0, 0.2, 0.2, 0.0)
	_threat_ring.material_override = m
	_threat_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_threat_ring.position.y = 0.1
	_threat_ring.visible = false
	add_child(_threat_ring)

func _process(_delta: float) -> void:
	var tb := GameState.threat_beat
	if tb < 0 or not Music.is_playing() or not GameState.playing():
		_threat_ring.visible = false
		return
	var to := float(tb) - Music.beat_float()   # beats que faltan para el manotazo
	if to > 1.6 or to < -0.35:
		_threat_ring.visible = false
		return
	_threat_ring.visible = true
	var k := clampf(1.0 - to, 0.0, 1.0)          # 0 al avisar, 1 en el beat
	var s := lerpf(2.4, 0.9, k * k) if to > 0.0 else 0.9 + 0.6 * (-to / 0.35)
	_threat_ring.scale = Vector3(s, 1.0, s)
	var mat := _threat_ring.material_override as StandardMaterial3D
	var dodged_it := _last_step_beat == tb and _last_step_hit != Music.Hit.MISS
	mat.albedo_color = (Color(0.4, 1.0, 0.5) if dodged_it else Color(1.0, 0.2, 0.2))
	mat.albedo_color.a = (0.35 + 0.55 * k) if to > 0.0 else 0.9 * (1.0 + to / 0.35)

func _spawn_model() -> void:
	_model = stats.model_scene.instantiate()
	_model.scale = Vector3.ONE * stats.model_scale
	visual.add_child(_model)
	for c in _model.find_children("*", "Camera3D", true, false):
		c.queue_free()
	_attach_weapon()
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	# con interpolación de física, el esqueleto (y el arma pegada a la mano) se actualizan en el tick
	# de física: así el motor los interpola junto con el cuerpo y el arma no tiembla
	if _anim:
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	var skel := _model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel:
		skel.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	if _anim and stats.anim_library:
		_anim.add_animation_library(&"char", stats.anim_library)
		_calibrate_anims(skel)
		_play(&"idle", 0.0)

## Los clips de packs traen su velocidad en alturas de cadera por segundo (tools/build_anims.gd):
## en m/s es eso por la altura real de la cadera del modelo ya escalado.
func _calibrate_anims(skel: Skeleton3D) -> void:
	if skel == null:
		return
	var hips := skel.find_bone("mixamorig_Hips")
	if hips < 0:
		return
	var hips_h := skel.get_bone_global_rest(hips).origin.y * skel.global_basis.get_scale().y
	for n in stats.anim_library.get_animation_list():
		var a := stats.anim_library.get_animation(n)
		if a.has_meta(&"hips_speed") and float(a.get_meta(&"hips_speed")) > 0.0:
			_anim_nominal[String(n)] = float(a.get_meta(&"hips_speed")) * hips_h

func _attach_weapon() -> void:
	_weapon_pose = WeaponPose.attach(_model.find_child("Skeleton3D", true, false) as Skeleton3D, stats)

## ¿Está escondido? (en un arbusto/callejón o en humo, y sin sprintar).
## Sprintar al ritmo NO te delata: con pasitos en el beat cruzás los escondites sin que te vean.
func is_hidden() -> bool:
	if sprinting and not in_rhythm():
		return false
	if hide_zones > 0:
		return true
	# lo preguntan todos los polis en cada tick: se calcula una vez por tick de física
	var tick := Engine.get_physics_frames()
	if tick != _in_smoke_tick:
		_in_smoke_tick = tick
		_in_smoke = false
		for c in get_tree().get_nodes_in_group("smoke_clouds"):
			if (c as SmokeCloud).contains(global_position):
				_in_smoke = true
				break
	return _in_smoke

func chest_position() -> Vector3:
	return global_position + Vector3(0, 1.6, 0)

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * gravity_mult * delta
	elif velocity.y < 0.0:  # en el piso; si un rebote (lowrider) pidió subir, se respeta
		velocity.y = 0.0

	var input := Vector2.ZERO
	if GameState.playing():
		input = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var dir := Vector3(input.x, 0.0, input.y)
	if camera:
		dir = dir.rotated(Vector3.UP, camera.global_rotation.y)
	var amount := minf(input.length(), 1.0)

	if ride:
		ride.drive(delta, dir, amount)
		return
	_update_smoke(delta, dir)
	boost_left = maxf(boost_left - delta, 0.0)
	_rhythm_left = maxf(_rhythm_left - delta, 0.0)
	var in_rhythm := _rhythm_left > 0.0
	var wants_sprint := (Input.is_action_pressed(&"sprint") or in_rhythm) and amount > 0.1 and GameState.playing() and not smoking and _aim_time <= 0.0
	var st := step_stamina(stamina, tired, wants_sprint, delta, stats, (FLOW_REGEN_MULT if GameState.flow else 1.0) * regen_mult, 0.0 if in_rhythm else 1.0)
	stamina = st.stamina
	tired = st.tired
	sprinting = st.sprinting
	stamina_changed.emit(stamina, stats.max_stamina, tired)

	_dash_left = maxf(_dash_left - delta, 0.0)
	var gear_mult: float = GEAR_SPEED[GameState.gear] if in_rhythm else 1.0
	var target_speed: float
	if _dash_left > 0.0:
		target_speed = stats.sprint_speed * (DASH_SPEED_MULT + DASH_GEAR_MULT * GameState.gear) * gear_mult
		if amount > 0.1:
			_dash_dir = dir.normalized()
		dir = _dash_dir
		amount = 1.0
	elif smoking or spraying:
		target_speed = stats.walk_speed
	elif tired:
		target_speed = stats.tired_speed
	elif sprinting:
		target_speed = stats.sprint_speed * gear_mult
	elif Input.is_action_pressed(&"walk"):
		target_speed = stats.walk_speed
	else:
		target_speed = lerpf(stats.walk_speed, stats.run_speed, clampf((amount - 0.3) / 0.6, 0.0, 1.0))
	var target_vel := dir.normalized() * target_speed * speed_mult * (BOOST_MULT if boost_left > 0.0 else 1.0) * (1.0 if amount > 0.1 else 0.0)

	var accel := stats.acceleration * (3.0 if _dash_left > 0.0 else 1.0)
	var hv := Vector3(velocity.x, 0, velocity.z).move_toward(target_vel, accel * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	move_and_slide()

	var speed := hv.length()
	if _aim_time > 0.0:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(_aim_dir.x, _aim_dir.z), minf(25.0 * delta, 1.0))
	elif speed > 0.2:
		var target_yaw := atan2(hv.x, hv.z)  # los modelos Mixamo miran hacia +Z
		visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, TURN_SPEED * delta)
	_update_animation(speed, delta)

# --- Humo: fumar carga poder; bola y chorro lo gastan ---------------------------

func _update_smoke(delta: float, move_dir: Vector3) -> void:
	_ball_cd = maxf(_ball_cd - delta, 0.0)
	_aim_time = maxf(_aim_time - delta, 0.0)
	var can_act := GameState.playing()
	var wants_spray := can_act and Input.is_action_pressed(&"spray")
	var wants_ball := can_act and Input.is_action_pressed(&"shoot")
	if not wants_spray:
		_spray_empty = false

	spraying = wants_spray and power > 0.0 and not _spray_empty
	if spraying or wants_ball:
		_aim_dir = _aim_direction(move_dir)
	if spraying:
		power = maxf(power - stats.spray_drain * delta, 0.0)
		_spray_empty = power <= 0.0  # hay que soltar y volver a fumar
		_aim_time = 0.2
	elif wants_ball and _ball_cd <= 0.0 and power >= ball_cost():
		var hit := Music.judge()
		var on_beat := hit != Music.Hit.MISS
		power -= ball_cost(on_beat)
		_ball_cd = stats.ball_cooldown
		_aim_time = 0.35
		_fire_ball(on_beat)
		if on_beat:  # el tiro en el beat suma al combo; fuera de tempo no resta nada
			GameState.register_rhythm(hit, Music.nearest_beat(), Music.last_error)
			rhythm_hit.emit(hit, Music.last_error)

	smoking = can_act and _aim_time <= 0.0 and power < stats.max_power and Input.is_action_pressed(&"smoke")
	if smoking:
		power = minf(power + stats.power_gain * delta, stats.max_power)

	_puff_fx.emitting = smoking or _dash_left > 0.0
	var muzzle := chest_position()
	if _weapon_pose:
		_weapon_pose.mode = WeaponPose.Mode.SPRAY if spraying \
			else (WeaponPose.Mode.SMOKE if smoking else WeaponPose.Mode.CARRY)
		muzzle = _weapon_pose.ember_position()
		_puff_fx.global_position = muzzle
	_stream.update(spraying, muzzle, chest_position(), _aim_dir, delta)
	power_changed.emit(power, stats.max_power, smoking)

## Costo de una bola: la mitad si cae en el beat o si estás en FLOW.
func ball_cost(on_beat: bool = false) -> float:
	return stats.ball_cost * (ON_BEAT_BALL_COST if on_beat or GameState.flow else 1.0)

# --- Ritmo: el "pasito" va en la tecla de sprint -------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"sprint") and not event.is_echo() and GameState.playing():
		beat_step(Music.judge(), Music.last_error, Music.nearest_beat())

## Apretaste sprint: en el beat = pasito (arranque + combo + sprint gratis hasta el próximo beat).
## Fuera de tempo o dos veces en el mismo beat = sprint común; si venías con combo, se corta.
func beat_step(hit: int, error: float, beat_index: int) -> void:
	if hit != Music.Hit.MISS and beat_index == _last_step_beat:
		hit = Music.Hit.MISS  # no vale spamear
	if hit == Music.Hit.MISS:
		_rhythm_left = 0.0
		if GameState.combo > 0:  # sin combo no hay nada que perder: no molestamos al que sólo sprinta
			GameState.register_rhythm(hit, beat_index, error)
			rhythm_hit.emit(hit, error)
		return
	_last_step_beat = beat_index
	_last_step_hit = hit
	_dash_left = DASH_TIME
	_rhythm_left = Music.period * RHYTHM_GRACE
	_dash_dir = visual.global_transform.basis.z.normalized()
	stamina = minf(stamina + DASH_STAMINA, stats.max_stamina)
	if hop_on_beat > 0.0 and is_on_floor():
		velocity.y = hop_on_beat * (1.0 if hit == Music.Hit.PERFECT else 0.8)
	_puff_fx.restart()
	_puff_fx.emitting = true
	if ride == null:
		squash(DASH_SQUASH, 0.22)
	GameState.register_rhythm(hit, beat_index, error)
	rhythm_hit.emit(hit, error)
	_magnet(hit)

## Estira/aplasta el modelo y vuelve con rebote.
func squash(s: Vector3, secs: float = 0.2) -> void:
	if _squash_tw: _squash_tw.kill()
	visual.scale = s
	_squash_tw = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_squash_tw.tween_property(visual, "scale", Vector3.ONE, secs)

## ¿Hiciste un pasito en ese beat? Devuelve el Music.Hit (MISS si no). Lo pregunta el poli al tirarse.
func stepped_on(beat_index: int) -> int:
	return _last_step_hit if _last_step_beat == beat_index else Music.Hit.MISS

## Un poli se tiró y le zafaste.
func notify_dodge(cop: Cop) -> void:
	dodged.emit(cop)

## El pasito chupa los cogollos cercanos: vuelan hacia vos y cuentan con la nota de este pasito.
func _magnet(hit: int) -> void:
	var r: float = MAGNET_RADIUS.get(hit, 0.0)
	if r <= 0.0 or ride != null:
		return
	for c in get_tree().get_nodes_in_group("cogollos"):
		var cog := c as Cogollo
		if not cog.taken and cog.global_position.distance_to(global_position) < r:
			cog.attract(self, hit)

## ¿Está sprintando al ritmo (sprint gratis enganchado)?
func in_rhythm() -> bool:
	return _rhythm_left > 0.0

func is_dashing() -> bool:
	return _dash_left > 0.0

## Agarró un cogollo: si fue en el beat, suma combo y devuelve aguante. Devuelve el Music.Hit.
## forced_hit >= 0: lo trajo el imán de un pasito (ya contó en el combo; sólo devuelve aguante).
func on_pickup(forced_hit: int = -1) -> int:
	if forced_hit >= 0:
		stamina = minf(stamina + ON_BEAT_PICKUP_STAMINA, stats.max_stamina)
		return forced_hit
	var hit := Music.judge()
	if hit != Music.Hit.MISS:
		stamina = minf(stamina + ON_BEAT_PICKUP_STAMINA, stats.max_stamina)
		GameState.register_rhythm(hit, Music.nearest_beat(), Music.last_error)
		rhythm_hit.emit(hit, Music.last_error)
	return hit

func _fire_ball(on_beat: bool = false) -> void:
	var ball := SmokeBall.new()
	ball.direction = _aim_dir
	ball.on_beat = on_beat
	# pita y escupe: la bola sale de la boca
	ball.position = chest_position()
	if _weapon_pose:
		ball.position = _weapon_pose.mouth_position()
		_weapon_pose.spit()
	get_parent().add_child(ball)

## Mouse: hacia el cursor. Teclado/joystick: hacia donde te movés (o mirás), con ayuda si hay un poli cerca de esa línea.
func _aim_direction(move_dir: Vector3) -> Vector3:
	var with_mouse := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if with_mouse and camera:
		var m := get_viewport().get_mouse_position()
		var hit: Variant = Plane(Vector3.UP, chest_position().y).intersects_ray(
			camera.project_ray_origin(m), camera.project_ray_normal(m))
		if hit != null:
			var cursor: Vector3 = hit - chest_position()
			cursor.y = 0.0
			if cursor.length() > 0.3:
				return cursor.normalized()
	var facing := move_dir.normalized() if move_dir.length() > 0.1 else visual.global_transform.basis.z
	var best := facing
	var best_d := 15.0
	for c in get_tree().get_nodes_in_group("cops"):
		var to: Vector3 = (c as Node3D).global_position - global_position
		to.y = 0.0
		if to.length() > 0.1 and to.length() < best_d and facing.angle_to(to) < deg_to_rad(30.0):
			best_d = to.length()
			best = to.normalized()
	return Vector3(best.x, 0, best.z).normalized()

## Lógica pura del aguante (testeable). Devuelve {stamina, tired, sprinting}.
## drain_mult = 0 mientras sprintás al ritmo (no gasta).
static func step_stamina(value: float, is_tired: bool, wants_sprint: bool, delta: float, s: CharacterStats, regen_mult: float = 1.0, drain_mult: float = 1.0) -> Dictionary:
	var sprint := wants_sprint and not is_tired and value > 0.0
	if sprint:
		value = maxf(value - s.stamina_drain * drain_mult * delta, 0.0)
		if value <= 0.0:
			is_tired = true
			sprint = false
	else:
		value = minf(value + s.stamina_regen * regen_mult * delta * (0.6 if is_tired else 1.0), s.max_stamina)
		if is_tired and value >= s.max_stamina * s.recover_ratio:
			is_tired = false
	return {"stamina": value, "tired": is_tired, "sprinting": sprint}

func _update_animation(speed: float, delta: float) -> void:
	if _anim == null:
		return
	var name: StringName
	if speed < 0.25:
		name = &"idle"
	elif tired:
		name = &"tired"
	elif sprinting or _dash_left > 0.0:
		name = &"sprint"
	elif speed < stats.walk_speed * 1.25:
		name = &"walk"
	else:
		name = &"run"
		# corriendo perseguido: de vez en cuando mira para atrás
		if chased:
			_look_back_timer -= delta
			if _look_back_timer <= -2.2:
				_look_back_timer = randf_range(2.5, 5.0)
			if _look_back_timer < 0.0:
				name = &"look_back"
	_play(name, 0.2)
	if name == &"idle":
		_anim.speed_scale = 1.0
	else:
		# los clips de packs van con su velocidad real (pies sin patinar hasta PACK_ANIM_MAX_SCALE)
		var key := String(name)
		if _anim_nominal.has(key):
			_anim.speed_scale = clampf(speed / float(_anim_nominal[key]), 0.5, PACK_ANIM_MAX_SCALE)
		else:
			_anim.speed_scale = clampf(speed / ANIM_NOMINAL.get(key, 5.0), 0.5, 1.6)

func _play(name: StringName, blend: float) -> void:
	var full := StringName("char/" + name)
	if not _anim.has_animation(full):
		# no hay "idle" todavía: usamos el walk congelado
		if name == &"idle" and _anim.has_animation(&"char/walk"):
			if _current_anim != &"idle":
				_anim.play(&"char/walk", blend)
				_anim.seek(0.0, true)
				_anim.pause()
				_current_anim = &"idle"
		return
	if _current_anim == name and _anim.is_playing():
		return
	_current_anim = name
	if _weapon_pose:
		_weapon_pose.set_hold(_anim.get_animation(full))
	_anim.play(full, blend)
