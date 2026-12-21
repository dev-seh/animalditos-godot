## Poli a pie: Patrulla -> Persecución -> Búsqueda, con cono de visión que no atraviesa paredes.
class_name Cop
extends CharacterBody3D

enum State { PATROL, CHASE, SEARCH, STUNNED }

signal hurt(cop: Cop)      ## jefe: perdió una vida (y le quedan)
signal defeated(cop: Cop)  ## jefe: se quedó sin vida y se durmió

const GRAVITY := 20.0
const SIGHT_MASK := 1 | 16  ## mundo + nubes de humo

@export var patrol_speed: float = 2.4
@export var chase_speed: float = 6.2
@export var search_speed: float = 4.2
@export var heat_speed_bonus: float = 0.35   ## m/s extra por estrella
@export var view_distance: float = 17.0
@export var fov_degrees: float = 100.0
@export var sense_distance: float = 2.5     ## te "siente" aunque no te vea
@export var catch_distance: float = 1.7     ## alcance del manotazo al terminar (sin música: 0.7 de esto por contacto)
@export var lose_time: float = 1.8           ## seg sin verte antes de pasar a búsqueda
@export var search_time: float = 7.0
@export var radio_radius: float = 30.0       ## distancia a la que escucha el aviso por radio
@export var patrol_radius: float = 25.0
## Poli chancho (Meshy, rig Mixamo con animaciones del Creature Pack): tools/blender/run.ps1 oink-meshy,
## anims: tools/build_anims.gd
@export var model_scene: PackedScene = preload("res://assets/characters/oink/oink_model.tscn")
@export var model_scale: float = 0.245   ## ~2.6 m: un poco más grande que Seh y Briz
const ANIMS: AnimationLibrary = preload("res://assets/characters/oink/anims.res")
## Velocidad (m/s) a la que avanza cada animación a speed_scale 1 (medida del root motion del mutante,
## con la cadera del chancho a 0.77 m). "jog" es el mismo walk, acelerado para la búsqueda.
const ANIM_NOMINAL := {"walk": 1.13, "jog": 1.7, "run": 2.03}
## Patas cortas: el poli tiene que acelerar mucho sus animaciones para ir a la velocidad del juego.
const ANIM_MAX_SCALE := 2.5
## Al verte, ruge quieto (como mucho 2 beats) antes de salir corriendo: un respiro que se lee.
const ROAR_BEATS := 2.0
## El poli avanza "a golpes" con el beat: arranca fuerte en cada beat y afloja antes del siguiente.
## El promedio da su velocidad nominal, así que leer el tempo sirve para saber cuándo cruzar.
const BEAT_SPEED_BASE := 0.8
const BEAT_SPEED_KICK := 1.0
const BEAT_SHARP := 5.0
## EL MANOTAZO VA EN EL BEAT. Persiguiéndote, si en un beat te tiene a LUNGE_RANGE, avisa ("!!", anillo
## rojo a tus pies) y en el beat SIGUIENTE se tira: recorre LUNGE_REACH en lo que dura la ventana "bien"
## del juez. Al cerrarse la ventana se resuelve: si hiciste un pasito en ese beat, le zafás (trastabilla);
## si no y quedaste a catch_distance, te agarra. Entre beats, tenerlo encima no te agarra: el beat es el reloj.
const LUNGE_RANGE := 5.0
const LUNGE_REACH := 3.0
const WINDUP_SLOW := 0.7      ## mientras avisa, se agazapa: va un poco más lento
const MISS_RECOVER_BEATS := 0.5   ## si el manotazo no llega, se queda un toque
const DODGE_BEATS := {Music.Hit.GOOD: 1.0, Music.Hit.PERFECT: 2.0}

var state: State = State.PATROL
var last_seen_pos: Vector3
var home: Vector3
var player: Player
var _unseen: float = 0.0
var _search_left: float = 0.0
var _stun_left: float = 0.0
var _repath: float = 0.0
var _model: Node3D
var _anim: AnimationPlayer
var _current_anim: StringName = &""
var _anim_speed: float = 0.0
var _oneshot_left: float = 0.0  ## mientras dure, _animate no cambia la animación
var _hold_left: float = 0.0     ## mientras dure, no se mueve (rugido)
var lunge_beat: int = -1        ## beat en que se tira (-1 = no está por tirarse)
var _lunging := false
var _lunge_dir := Vector3.ZERO
var _checked_beat: int = -1
## Jefe (Dr. Pepa, Cobani): boss_hp > 0. Sólo le hace daño el humo tirado en el beat;
## el humo común apenas lo frena un ratito.
var boss_hp: int = 0
var boss_name: String = ""
var asleep: bool = false
var shielded: bool = false   ## jefe recién golpeado: unos compases sin que le entre nada
const BOSS_OFFBEAT_STUN := 0.25
## "El que adivina": marca en el piso adónde va y sólo cambia de destino cuando el juego se lo pide (en el compás).
var telegraph: bool = false
var _marker: MeshInstance3D

@onready var agent: NavigationAgent3D = $NavigationAgent3D
@onready var visual: Node3D = $Visual
@onready var indicator: Label3D = $Indicator
@onready var cone: MeshInstance3D = $Visual/VisionCone

func _ready() -> void:
	add_to_group("cops")
	home = global_position
	if model_scene:
		_model = model_scene.instantiate()
		_model.scale = Vector3.ONE * model_scale
		visual.add_child(_model)
		_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if _anim:
			_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
			_anim.add_animation_library(&"cop", ANIMS)
			_play(&"idle")
	cone.mesh = _make_cone_mesh(view_distance, fov_degrees)
	GameState.sighting.connect(_on_radio_sighting)
	_pick_patrol_target()
	_update_indicator()

func _physics_process(delta: float) -> void:
	if player == null:
		player = get_tree().get_first_node_in_group("player") as Player
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	var seen := false
	if player and GameState.playing() and state != State.STUNNED:
		seen = can_see_player()
		if seen:
			GameState.report_seen(player.global_position)
	if asleep:
		velocity = Vector3(0, velocity.y, 0)
		move_and_slide()
		return
	update_state(seen, player.global_position if player else global_position, delta)

	if _hold_left > 0.0:
		_hold_left -= delta
	if not GameState.playing() or state == State.STUNNED or _hold_left > 0.0:
		velocity.x = 0.0
		velocity.z = 0.0
		if _hold_left > 0.0 and player:
			_face(player.global_position - global_position, delta)
	else:
		_move(delta)
		if Music.is_playing():
			_update_lunge()
		elif state == State.CHASE and player and global_position.distance_to(player.global_position) < catch_distance * 0.7:
			_play_once(&"catch", 10.0)
			GameState.catch_player("Te agarró la yuta")
	if lunge_beat >= 0 and (state != State.CHASE or _hold_left > 0.0 or not GameState.playing()):
		_cancel_lunge()
	move_and_slide()
	_animate(delta)
	_pulse_cone()
	if telegraph:
		_update_marker()

## Transiciones del FSM (separado del movimiento para poder testearlo).
func update_state(seen: bool, player_pos: Vector3, delta: float) -> void:
	if state == State.STUNNED:
		_stun_left -= delta
		if _stun_left <= 0.0:
			_enter(State.SEARCH)
		return
	if seen:
		last_seen_pos = player_pos
	match state:
		State.PATROL:
			if seen:
				_enter(State.CHASE)
		State.CHASE:
			if seen:
				_unseen = 0.0
			else:
				_unseen += delta
				if _unseen >= lose_time:
					_enter(State.SEARCH)
		State.SEARCH:
			if seen:
				_enter(State.CHASE)
			else:
				_search_left -= delta
				if _search_left <= 0.0:
					_enter(State.PATROL)

# --- Manotazo en el beat ---------------------------------------------------------

## Ventana del manotazo en beats (lo mismo que la ventana "bien" del juez, con la ayuda si está activa).
static func lunge_window_beats() -> float:
	var k := Music.ASSIST_SCALE if bool(Progress.settings.beat_assist) else 1.0
	return Music.GOOD_WINDOW * k / Music.period

func _update_lunge() -> void:
	if player == null or not GameState.playing():
		return
	var bf := Music.beat_float()
	var b := floori(bf)
	if lunge_beat < 0:
		if state != State.CHASE or _hold_left > 0.0 or b == _checked_beat:
			return
		_checked_beat = b
		if global_position.distance_to(player.global_position) < LUNGE_RANGE * maxf(visual.scale.x, 1.0):
			_windup(b + 1)
		return
	if bf < lunge_beat:
		return
	var win := lunge_window_beats()
	if not _lunging:
		_lunging = true
		var to := player.global_position - global_position
		to.y = 0.0
		_lunge_dir = to.normalized() if to.length() > 0.05 else forward()
		_play_once(&"catch", win * Music.period + 0.2)
	# se tira: LUNGE_REACH en la ventana, y frena si ya te tiene
	var to_p := player.global_position - global_position
	to_p.y = 0.0
	var spd := LUNGE_REACH * maxf(visual.scale.x, 1.0) / maxf(win * Music.period, 0.05)
	if to_p.length() > 0.7:
		velocity.x = _lunge_dir.x * spd
		velocity.z = _lunge_dir.z * spd
		_face(_lunge_dir, 1.0)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	if bf >= lunge_beat + win:
		_resolve_lunge()

func _windup(beat_index: int) -> void:
	lunge_beat = beat_index
	_lunging = false
	if GameState.mark_threat(beat_index):
		Music.sfx(&"warn")
	_update_indicator()

## Fin de la ventana: le zafaste, te agarró, o no llegó.
func _resolve_lunge() -> void:
	var beat_index := lunge_beat
	_cancel_lunge()
	var hit: int = player.stepped_on(beat_index)
	match lunge_result(hit, global_position.distance_to(player.global_position), catch_distance):
		&"dodge":
			stumble(float(DODGE_BEATS.get(hit, 1.0)) * Music.period)
			player.notify_dodge(self)
		&"caught":
			GameState.catch_player("Te agarró la yuta")
		_:
			_hold_left = MISS_RECOVER_BEATS * Music.period

## Lógica pura (testeable): qué pasa al cerrarse la ventana del manotazo.
static func lunge_result(step_hit: int, distance: float, reach: float) -> StringName:
	if step_hit != Music.Hit.MISS:
		return &"dodge"
	if distance < reach:
		return &"caught"
	return &"miss"

func _cancel_lunge() -> void:
	lunge_beat = -1
	_lunging = false
	_update_indicator()

func is_winding_up() -> bool:
	return lunge_beat >= 0 and not _lunging

## Lo ahoga el humo: no ve, no se mueve y no puede agarrar. Al recuperarse, busca.
func stun(seconds: float, on_beat: bool = false) -> void:
	if asleep:
		return
	if boss_hp > 0:
		if shielded:
			return
		if not on_beat:
			seconds *= BOSS_OFFBEAT_STUN
		else:
			boss_hp -= 1
			if boss_hp <= 0:
				_fall_asleep()
				return
			hurt.emit(self)
		_update_indicator()
	if state == State.PATROL:
		last_seen_pos = global_position if is_inside_tree() else position
	_stun_left = seconds
	_enter(State.STUNNED)

## Lo esquivaste al ritmo: pasa de largo y queda pagando un ratito.
func stumble(secs: float) -> void:
	if asleep or state == State.STUNNED:
		return
	_hold_left = maxf(_hold_left, secs * (0.5 if boss_hp > 0 else 1.0))
	_play_once(&"stunned", _hold_left)

func _enter(s: State) -> void:
	var from := state
	state = s
	_unseen = 0.0
	_repath = 0.0
	match s:
		State.SEARCH:
			_search_left = search_time
			if is_inside_tree(): agent.target_position = last_seen_pos
		State.PATROL:
			_pick_patrol_target()
		State.CHASE:
			if from == State.PATROL:
				_roar()
		State.STUNNED:
			_hold_left = 0.0
			_oneshot_left = 0.0
	_update_indicator()

## Rugido al verte: quieto y mirándote, como mucho ROAR_BEATS beats (la animación se acelera para entrar).
func _roar() -> void:
	var hold := ROAR_BEATS * 60.0 / Music.bpm if Music.is_playing() and Music.bpm > 0.0 else 1.0
	_hold_left = hold
	if _play_once(&"roar", hold):
		_anim.speed_scale = maxf(1.0, _anim.current_animation_length / hold)

func _on_radio_sighting(pos: Vector3) -> void:
	if state == State.PATROL and global_position.distance_to(pos) < radio_radius:
		last_seen_pos = pos
		_enter(State.SEARCH)

# --- Percepción ---------------------------------------------------------------

func can_see_player() -> bool:
	var eye := global_position + Vector3(0, 1.8, 0)
	var target := player.chest_position()
	var dist := eye.distance_to(target)
	if dist < sense_distance and not player.is_hidden():
		return true
	var max_dist := view_distance * (0.35 if player.is_hidden() else 1.0) * GameState.vision_mult * GameState.song_vision
	if state != State.PATROL:
		max_dist *= 1.3  # alerta: ve más lejos
	if not in_vision_cone(eye, forward(), target, fov_degrees, max_dist):
		return false
	return clear_sight(get_world_3d(), eye, target)

## true si no hay paredes ni humo en el medio.
static func clear_sight(world: World3D, from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, SIGHT_MASK)
	q.collide_with_areas = true
	return world.direct_space_state.intersect_ray(q).is_empty()

func forward() -> Vector3:
	return visual.global_transform.basis.z.normalized()  # el modelo mira a +Z

static func in_vision_cone(eye: Vector3, fwd: Vector3, target: Vector3, fov_deg: float, max_dist: float) -> bool:
	var to := target - eye
	to.y = 0.0
	if to.length() > max_dist:
		return false
	if to.length() < 0.01:
		return true
	var f := Vector3(fwd.x, 0, fwd.z).normalized()
	return f.angle_to(to.normalized()) <= deg_to_rad(fov_deg) * 0.5

# --- Movimiento ---------------------------------------------------------------

func _move(delta: float) -> void:
	var speed := patrol_speed
	_repath -= delta
	match state:
		State.CHASE:
			speed = chase_speed + heat_speed_bonus * GameState.heat_level
			if _repath <= 0.0:
				agent.target_position = last_seen_pos
				_repath = 0.2
		State.SEARCH:
			speed = search_speed
			if agent.is_navigation_finished() and _repath <= 0.0:
				# llegó a donde te vio: revisa los alrededores
				agent.target_position = _random_nav_point(last_seen_pos, 9.0)
				_repath = 1.0
		State.PATROL:
			if agent.is_navigation_finished() and not telegraph:
				_pick_patrol_target()

	speed *= beat_speed_mult(Music.beat_phase()) if Music.is_playing() else 1.0
	if lunge_beat >= 0:
		speed *= WINDUP_SLOW
	var hv := Vector3.ZERO
	if not agent.is_navigation_finished():
		var next := agent.get_next_path_position()
		var to := next - global_position
		to.y = 0.0
		if to.length() > 0.05:
			hv = to.normalized() * speed
	velocity.x = hv.x
	velocity.z = hv.z
	if hv.length() > 0.1:
		_face(hv, delta)
	elif state == State.SEARCH:
		visual.rotation.y += 1.5 * delta  # mira alrededor

func _face(dir: Vector3, delta: float) -> void:
	if Vector2(dir.x, dir.z).length() > 0.01:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(dir.x, dir.z), 8.0 * delta)

## Multiplicador de velocidad según la fase del beat (0 = en el beat). Promedio ≈ 1 en un beat entero.
static func beat_speed_mult(phase: float) -> float:
	return BEAT_SPEED_BASE + BEAT_SPEED_KICK * Music.pulse(phase, BEAT_SHARP)

func _pick_patrol_target() -> void:
	if is_inside_tree():
		agent.target_position = _random_nav_point(home, patrol_radius)

## Convierte al poli en jefe (lo llama el giro "jefe").
func make_boss(p_name: String, hp: int, p_scale: float, speed_mult: float) -> void:
	boss_name = p_name
	boss_hp = hp
	visual.scale = Vector3.ONE * p_scale  # sólo lo visual: escalar el cuerpo físico rompe colisiones
	chase_speed *= speed_mult
	search_speed *= speed_mult
	catch_distance *= p_scale * 0.9
	view_distance *= 1.2
	add_to_group("bosses")
	indicator.position.y *= p_scale
	_update_indicator()

func _fall_asleep() -> void:
	asleep = true
	state = State.STUNNED
	remove_from_group("cops")  # ya no cuenta ni persigue
	indicator.text = "zzz"
	indicator.modulate = Color(0.7, 0.85, 1.0)
	cone.visible = false
	_hold_left = 0.0
	if not _play_once(&"down", INF):
		# sin animación: lo acuesta a mano
		var tw := create_tween()
		tw.tween_property(visual, "rotation:x", -PI * 0.5, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	defeated.emit(self)

## El giro le pide un destino nuevo (en el compás): así sus movimientos se pueden anticipar.
func retarget() -> void:
	if state == State.PATROL and agent.is_navigation_finished():
		_pick_patrol_target()

func _update_marker() -> void:
	if _marker == null:
		_marker = MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.6
		t.outer_radius = 0.95
		_marker.mesh = t
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1.0, 1.0, 0.6, 0.6)
		_marker.material_override = m
		_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_marker.top_level = true
		add_child(_marker)
	var vis := state == State.PATROL and not agent.is_navigation_finished()
	_marker.visible = vis
	if vis:
		_marker.global_position = agent.target_position + Vector3(0, 0.15, 0)
		var s := 1.0 + 0.3 * Music.beat_pulse()
		_marker.scale = Vector3(s, 1, s)

func _random_nav_point(center: Vector3, radius: float) -> Vector3:
	var p := center + Vector3(randf_range(-radius, radius), 0, randf_range(-radius, radius))
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return center  # el navmesh todavía no se sincronizó
	return NavigationServer3D.map_get_closest_point(map, p)

# --- Visual -------------------------------------------------------------------

## Elige la animación según lo que hace. Con música, entra un número entero de ciclos (dos pasos)
## cada dos beats, en fase con el tema: los polis marchan al tempo sin que les patinen los pies.
func _animate(delta: float) -> void:
	if _anim == null:
		return
	if _oneshot_left > 0.0:
		_oneshot_left -= delta
		return
	if state == State.STUNNED:
		_play(&"stunned")
		_anim.speed_scale = 1.0
		return
	# la velocidad va a golpes con el beat: se suaviza para que no cambie el ritmo de los pasos
	_anim_speed = lerpf(_anim_speed, Vector2(velocity.x, velocity.z).length(), 1.0 - exp(-4.0 * delta))
	var speed := _anim_speed
	var name: StringName = &"idle"
	if speed > 0.3:
		match state:
			State.CHASE: name = &"run"
			State.SEARCH: name = &"jog"
			_: name = &"walk"
	_play(name)
	if name == &"idle":
		_anim.speed_scale = 1.0
		return
	var natural := clampf(speed / ANIM_NOMINAL.get(String(name), 5.0), 0.5, ANIM_MAX_SCALE)
	var length := _anim.current_animation_length
	if not (Music.is_playing() and Music.bpm > 0.0 and length > 0.0):
		_anim.speed_scale = natural
		return
	var two_beats := 120.0 / Music.bpm
	var cycles := maxf(1.0, roundf(natural * two_beats / length))
	_anim.speed_scale = cycles * length / two_beats
	# corrige la fase sólo si se fue (sin saltar en cada frame)
	var want := fposmod(Music.beat_float() * 0.5 * cycles, 1.0) * length
	var diff := fposmod(want - _anim.current_animation_position + length * 0.5, length) - length * 0.5
	if absf(diff) > length * 0.12:
		_anim.seek(want, false)

## Animación de una vez (roar, catch, down): bloquea _animate durante min(duración, cap) segundos.
func _play_once(name: StringName, cap: float) -> bool:
	if _anim == null or not _anim.has_animation(StringName("cop/" + name)):
		return false
	_current_anim = name
	_anim.play(StringName("cop/" + name), 0.15)
	_anim.speed_scale = 1.0
	_oneshot_left = minf(_anim.current_animation_length, cap)
	return true

func _play(name: StringName) -> void:
	if _current_anim == name and _anim.is_playing():
		return
	var full := StringName("cop/" + name)
	if not _anim.has_animation(full):
		return
	_current_anim = name
	_anim.play(full, 0.2)

var _cone_alpha: float = 0.12

## El cono de visión destella en cada beat: se lee el tempo mirando a los polis.
func _pulse_cone() -> void:
	if not cone.visible or not bool(Progress.settings.beat_pulse):
		return
	var mat := cone.material_override as StandardMaterial3D
	var k := 2.5 if lunge_beat >= 0 else 1.2
	mat.albedo_color.a = _cone_alpha * (1.0 + k * Music.beat_pulse(7.0))

func _update_indicator() -> void:
	if not is_inside_tree():
		return
	var mat := cone.material_override as StandardMaterial3D
	cone.visible = state != State.STUNNED
	if boss_hp > 0:
		indicator.text = "%s  %s%s" % [boss_name, "♥".repeat(boss_hp), "  [GLITCH]" if shielded else ""]
		indicator.modulate = Color(1.0, 0.45, 0.8)
	match state:
		State.PATROL:
			if boss_hp <= 0: indicator.text = ""
			mat.albedo_color = Color(1.0, 1.0, 0.6, 0.12)
			_cone_alpha = 0.12
		State.CHASE:
			if boss_hp <= 0:
				indicator.text = "!!" if lunge_beat >= 0 else "!"
				indicator.modulate = Color(1.0, 0.2, 0.2)
			mat.albedo_color = Color(1.0, 0.2, 0.2, 0.18)
			_cone_alpha = 0.18
		State.SEARCH:
			if boss_hp <= 0:
				indicator.text = "?"
				indicator.modulate = Color(1.0, 0.85, 0.2)
			mat.albedo_color = Color(1.0, 0.7, 0.2, 0.15)
			_cone_alpha = 0.15
		State.STUNNED:
			if boss_hp <= 0:
				indicator.text = "cof cof"
				indicator.modulate = Color(0.75, 1.0, 0.7)

static func _make_cone_mesh(dist: float, fov_deg: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 16
	var half := deg_to_rad(fov_deg) * 0.5
	for i in steps:
		var a0 := -half + (2.0 * half) * i / steps
		var a1 := -half + (2.0 * half) * (i + 1) / steps
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(sin(a1), 0, cos(a1)) * dist)
		st.add_vertex(Vector3(sin(a0), 0, cos(a0)) * dist)
	return st.commit()
