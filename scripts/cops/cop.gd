## Poli a pie: Patrulla -> Persecución -> Búsqueda, con cono de visión que no atraviesa paredes.
class_name Cop
extends CharacterBody3D

enum State { PATROL, CHASE, SEARCH, STUNNED }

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
@export var catch_distance: float = 1.15
@export var lose_time: float = 1.8           ## seg sin verte antes de pasar a búsqueda
@export var search_time: float = 7.0
@export var radio_radius: float = 30.0       ## distancia a la que escucha el aviso por radio
@export var patrol_radius: float = 25.0
@export var model_scene: PackedScene = preload("res://assets/cops/cop.fbx")
@export var model_scale: float = 1.25
## El poli avanza "a golpes" con el beat: arranca fuerte en cada beat y afloja antes del siguiente.
## El promedio da su velocidad nominal, así que leer el tempo sirve para saber cuándo cruzar.
const BEAT_SPEED_BASE := 0.8
const BEAT_SPEED_KICK := 1.0
const BEAT_SHARP := 5.0

var state: State = State.PATROL
var last_seen_pos: Vector3
var home: Vector3
var player: Player
var _unseen: float = 0.0
var _search_left: float = 0.0
var _stun_left: float = 0.0
var _repath: float = 0.0
var _anim_t: float = 0.0
var _model: Node3D
var _skel: Skeleton3D
var _bones := {}
## Jefe (Dr. Pepa, Cobani): boss_hp > 0. Sólo le hace daño el humo tirado en el beat;
## el humo común apenas lo frena un ratito.
var boss_hp: int = 0
var boss_name: String = ""
var asleep: bool = false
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
		_skel = _model.find_child("Skeleton3D", true, false) as Skeleton3D
		if _skel:
			_attach_props()
			for b in ["leftArm1_LoResUpperArm", "rightArm1_LoResUpperArm", "leftLeg1_LoResUpperLeg", "rightLeg1_LoResUpperLeg"]:
				var idx := _skel.find_bone(b)
				if idx < 0:
					continue
				# las poses de reposo no cambian: se calculan una vez y no en cada frame
				var parent := _skel.get_bone_parent(idx)
				var parent_rest := _skel.get_bone_global_rest(parent) if parent >= 0 else Transform3D.IDENTITY
				_bones[b] = [idx, parent_rest.affine_inverse(), _skel.get_bone_global_rest(idx)]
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

	if not GameState.playing() or state == State.STUNNED:
		velocity.x = 0.0
		velocity.z = 0.0
	else:
		_move(delta)
		if state == State.CHASE and player and global_position.distance_to(player.global_position) < catch_distance:
			GameState.catch_player("Te agarró la yuta")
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

## Lo ahoga el humo: no ve, no se mueve y no puede agarrar. Al recuperarse, busca.
func stun(seconds: float, on_beat: bool = false) -> void:
	if asleep:
		return
	if boss_hp > 0:
		if not on_beat:
			seconds *= BOSS_OFFBEAT_STUN
		else:
			boss_hp -= 1
			if boss_hp <= 0:
				_fall_asleep()
				return
		_update_indicator()
	if state == State.PATROL:
		last_seen_pos = global_position if is_inside_tree() else position
	_stun_left = seconds
	_enter(State.STUNNED)

func _enter(s: State) -> void:
	state = s
	_unseen = 0.0
	_repath = 0.0
	match s:
		State.SEARCH:
			_search_left = search_time
			if is_inside_tree(): agent.target_position = last_seen_pos
		State.PATROL:
			_pick_patrol_target()
	_update_indicator()

func _on_radio_sighting(pos: Vector3) -> void:
	if state == State.PATROL and global_position.distance_to(pos) < radio_radius:
		last_seen_pos = pos
		_enter(State.SEARCH)

# --- Percepción ---------------------------------------------------------------

func can_see_player() -> bool:
	var eye := global_position + Vector3(0, 1.6, 0)
	var target := player.chest_position()
	var dist := eye.distance_to(target)
	if dist < sense_distance and not player.is_hidden():
		return true
	var max_dist := view_distance * (0.35 if player.is_hidden() else 1.0) * GameState.vision_mult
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
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(hv.x, hv.z), 8.0 * delta)
	elif state == State.SEARCH:
		visual.rotation.y += 1.5 * delta  # mira alrededor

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

func _animate(delta: float) -> void:
	if _model == null:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	if Music.is_playing():
		_anim_t = Music.beat_float() * PI  # un paso por beat: los polis marchan al tempo del tema
	else:
		_anim_t += delta * (4.0 + speed * 1.6)
	var k := clampf(speed / 3.0, 0.0, 1.0)
	# caminar "a lo pingüino" procedural hasta tener animaciones reales del poli
	_model.rotation.z = sin(_anim_t) * 0.12 * k
	_model.position.y = absf(sin(_anim_t)) * 0.12 * k
	_model.rotation.x = 0.15 * k * (1.0 if state == State.CHASE else 0.4)
	if _skel:
		# el modelo viene en T-pose y sin animaciones: bajamos los brazos y balanceamos brazos/piernas
		var swing := sin(_anim_t) * 0.6 * k
		_pose_bone("leftArm1_LoResUpperArm", Basis(Vector3.RIGHT, -swing) * Basis(Vector3.BACK, -1.2))
		_pose_bone("rightArm1_LoResUpperArm", Basis(Vector3.RIGHT, swing) * Basis(Vector3.BACK, 1.2))
		_pose_bone("leftLeg1_LoResUpperLeg", Basis(Vector3.RIGHT, swing))
		_pose_bone("rightLeg1_LoResUpperLeg", Basis(Vector3.RIGHT, -swing))

## El modelo trae un fusil y una dona sueltos en la T-pose: el fusil se saca y la dona va a la mano.
func _attach_props() -> void:
	var rifle := _model.find_child("rifle", true, false)
	if rifle:
		rifle.queue_free()
	var donut := _model.find_child("doughnut", true, false) as Node3D
	if donut:
		var att := BoneAttachment3D.new()
		att.bone_name = "leftArm1_LoResHand"
		_skel.add_child(att)
		var rest := _skel.get_bone_global_rest(_skel.find_bone("leftArm1_LoResHand"))
		var local := rest.affine_inverse() * donut.transform
		donut.get_parent().remove_child(donut)
		att.add_child(donut)
		donut.transform = local

## Rota un hueso alrededor de su origen, en espacio del esqueleto, partiendo de la pose de reposo.
func _pose_bone(bone: String, rot: Basis) -> void:
	var b: Array = _bones.get(bone, [])
	if b.is_empty():
		return
	var rest: Transform3D = b[2]
	var wanted := Transform3D(rot * rest.basis, rest.origin)
	_skel.set_bone_pose_rotation(b[0], ((b[1] as Transform3D) * wanted).basis.get_rotation_quaternion())

var _cone_alpha: float = 0.12

## El cono de visión destella en cada beat: se lee el tempo mirando a los polis.
func _pulse_cone() -> void:
	if not cone.visible or not bool(Progress.settings.beat_pulse):
		return
	var mat := cone.material_override as StandardMaterial3D
	mat.albedo_color.a = _cone_alpha * (1.0 + 1.2 * Music.beat_pulse(7.0))

func _update_indicator() -> void:
	if not is_inside_tree():
		return
	var mat := cone.material_override as StandardMaterial3D
	cone.visible = state != State.STUNNED
	if boss_hp > 0:
		indicator.text = "%s  %s" % [boss_name, "♥".repeat(boss_hp)]
		indicator.modulate = Color(1.0, 0.45, 0.8)
	match state:
		State.PATROL:
			if boss_hp <= 0: indicator.text = ""
			mat.albedo_color = Color(1.0, 1.0, 0.6, 0.12)
			_cone_alpha = 0.12
		State.CHASE:
			if boss_hp <= 0:
				indicator.text = "!"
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
