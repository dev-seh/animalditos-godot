## Manejo del lowrider (tema 18). Arcade: apuntás hacia dónde querés ir y el auto dobla derrapando.
## Se engancha en Player.ride: los cogollos, el HUD y la parada siguen viendo al mismo jugador.
## - Sprint en el beat = hop (salta por arriba de pinches y patrulleros cruzados). Fuera de tempo = turbo.
## - Tirar humo = nube por el caño de escape; en el beat, más grande.
class_name LowriderRide
extends Node3D

signal landed

const CRUISE := 18.0
const TURBO := 23.0
const ACCEL := 16.0
const TURN := 2.9            ## rad/s
const GRIP := 4.2            ## cuánto tarda en alinearse la velocidad (menos = derrapa más)
const MODEL := preload("res://assets/vehicles/cabrio.fbx")
const MODEL_LENGTH := 5.4

var player: Player
var speed: float = 0.0
var slowed: float = 0.0      ## seg de rueda pinchada
var _car: Node3D
var _was_air := false
var _cloud_cd := 0.0
var _lean := 0.0
var _squash := 0.0

func mount(p: Player) -> void:
	player = p
	player.ride = self
	player.visual.add_child(self)
	_car = Node3D.new()
	add_child(_car)
	var m: Node3D = MODEL.instantiate()
	var a := LevelBuilder._local_aabb(m)
	var k := MODEL_LENGTH / maxf(a.size.z, a.size.x)
	m.scale *= k
	m.rotation.y = PI   # el modelo mira a -Z
	m.position = Vector3(a.get_center().x, -a.position.y, a.get_center().z) * k
	_car.add_child(m)
	_paint(m)
	# maneja asomado: sin techo
	player._model.position = Vector3(0.45, 0.1, -0.15)
	var cs := player.get_node("CollisionShape3D") as CollisionShape3D
	var sh := CylinderShape3D.new()
	sh.radius = 1.45
	sh.height = 1.8
	cs.shape = sh
	cs.position.y = 0.95
	for s in [-1, 1]:   # faros
		var l := SpotLight3D.new()
		l.position = Vector3(s * 0.8, 0.9, 2.5)
		l.rotation = Vector3(-0.12, PI, 0)
		l.spot_range = 26.0
		l.spot_angle = 28.0
		l.light_energy = 5.0
		l.light_color = Color(1.0, 0.95, 0.8)
		add_child(l)

## El modelo viene sin texturas: pintura de lowrider por pieza.
static func _paint(root: Node) -> void:
	var mats := {}
	for spec in [["body", Color(0.78, 0.08, 0.5), 0.55, 0.22], ["cream", Color(0.93, 0.86, 0.72), 0.0, 0.7], ["dark", Color(0.07, 0.07, 0.09), 0.1, 0.6],
			["chrome", Color(0.85, 0.87, 0.92), 0.7, 0.2], ["glass", Color(0.55, 0.8, 0.95, 0.3), 0.0, 0.1], ["front", Color(1.0, 0.95, 0.75), 0.0, 0.3], ["rear", Color(1.0, 0.1, 0.12), 0.0, 0.3]]:
		var m := StandardMaterial3D.new()
		m.albedo_color = spec[1]
		m.metallic = spec[2]
		m.roughness = spec[3]
		if spec[0] == "glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if spec[0] in ["front", "rear"]:
			m.emission_enabled = true
			m.emission = spec[1]
			m.emission_energy_multiplier = 1.6
		mats[spec[0]] = m
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var id := String(n.name)
		var key := "body"
		if id == "Top":
			n.visible = false
			continue
		if id.begins_with("Wheel") or id.begins_with("Wiper") or id in ["EngineBay", "Clutch", "Brake", "Gas", "Torus", "GearLever", "InstrCLuster"]:
			key = "dark"
		elif id.begins_with("Window") or id.begins_with("WIndow") or id == "Glass" or id == "MirrorGlass":
			key = "glass"
		elif id.begins_with("Light") and "Frame" not in id:
			key = "rear" if "Rear" in String(n.get_parent().name) else "front"
		elif id.begins_with("Bumper") or id.begins_with("Grille") or id.begins_with("Light") or id.begins_with("Handle") or id.begins_with("Mirror"):
			key = "chrome"
		elif id.begins_with("Seat") or id in ["Interior", "Dash"] or id.begins_with("Steering"):
			key = "cream"
		(n as MeshInstance3D).material_override = mats[key]

func airborne() -> bool:
	return player.global_position.y > LevelBuilder.STREET_Y + 0.55

func puncture(beats: float = 2.0) -> void:
	slowed = beats * Music.period

func drive(delta: float, dir: Vector3, amount: float) -> void:
	var p := player
	slowed = maxf(slowed - delta, 0.0)
	p._dash_left = maxf(p._dash_left - delta, 0.0)
	p._rhythm_left = maxf(p._rhythm_left - delta, 0.0)
	_smoke(delta)
	var wants_turbo := (Input.is_action_pressed(&"sprint") or p.in_rhythm()) and amount > 0.1 and GameState.playing()
	var st := Player.step_stamina(p.stamina, p.tired, wants_turbo, delta, p.stats, p.regen_mult, 0.0 if p.in_rhythm() else 0.7)
	p.stamina = st.stamina
	p.tired = st.tired
	p.sprinting = st.sprinting
	p.stamina_changed.emit(p.stamina, p.stats.max_stamina, p.tired)

	var yaw := p.visual.rotation.y
	var top := (TURBO if p.sprinting else CRUISE) * p.speed_mult * (0.45 if slowed > 0.0 else 1.0)
	var want_speed := 0.0
	var turn := 0.0
	if amount > 0.1:
		var diff := wrapf(atan2(dir.x, dir.z) - yaw, -PI, PI)
		# dobla más cerrado cuanto más despacio va; a fondo, derrapa
		turn = clampf(diff, -TURN * delta, TURN * delta) * lerpf(1.7, 1.0, clampf(speed / CRUISE, 0.0, 1.0))
		yaw += turn
		want_speed = top * amount * lerpf(1.0, 0.45, clampf(absf(diff) / PI, 0.0, 1.0))
	p.visual.rotation.y = yaw
	speed = move_toward(speed, want_speed, (ACCEL if want_speed > speed else ACCEL * 1.4) * delta)
	if p._dash_left > 0.0:
		speed = maxf(speed, TURBO * 1.1)
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var hv := Vector3(p.velocity.x, 0, p.velocity.z)
	hv = hv.lerp(fwd * speed, 1.0 - exp(-GRIP * delta))
	p.velocity.x = hv.x
	p.velocity.z = hv.z
	p.move_and_slide()
	if p.is_on_wall():
		speed = minf(speed, Vector2(p.velocity.x, p.velocity.z).length() + 3.0)
	# suspensión: se estira en el aire, se aplasta al caer e inclina en las curvas
	var air := not p.is_on_floor()
	if _was_air and not air:
		_squash = 1.0
		landed.emit()
	_was_air = air
	_squash = maxf(_squash - delta * 4.0, 0.0)
	_lean = lerpf(_lean, clampf(-turn / maxf(delta, 0.001) * 0.07 * speed / CRUISE, -0.22, 0.22), 1.0 - exp(-8.0 * delta))
	var bounce := 0.09 * Music.beat_pulse(4.0)
	_car.rotation = Vector3(clampf(-p.velocity.y * 0.03, -0.25, 0.25), 0, _lean)
	_car.scale = Vector3(1.0 + 0.06 * _squash, 1.0 - 0.22 * _squash + bounce, 1.0)
	p._play(&"idle", 0.2)



func _smoke(delta: float) -> void:
	var p := player
	_cloud_cd = maxf(_cloud_cd - delta, 0.0)
	p.power = minf(p.power + 14.0 * delta, p.stats.max_power)   # el motor también fuma
	if GameState.playing() and Input.is_action_pressed(&"smoke"):
		p.power = minf(p.power + p.stats.power_gain * delta, p.stats.max_power)
	p.power_changed.emit(p.power, p.stats.max_power, false)
	if not GameState.playing() or _cloud_cd > 0.0 or not (Input.is_action_pressed(&"shoot") or Input.is_action_pressed(&"spray")):
		return
	var hit := Music.judge()
	var on_beat := hit != Music.Hit.MISS
	if p.power < p.ball_cost(on_beat):
		return
	p.power -= p.ball_cost(on_beat)
	_cloud_cd = 0.45
	var c := SmokeCloud.new()
	c.radius = 4.6 if on_beat else 3.2
	c.duration = 5.0
	c.stun_time = 3.5 if on_beat else 2.0
	c.on_beat = on_beat
	var back := -p.visual.global_basis.z.normalized()
	c.position = p.global_position + back * 4.0 + Vector3(0, 1.0, 0)
	p.get_parent().add_child(c)
	if on_beat:
		GameState.register_rhythm(hit, Music.nearest_beat(), Music.last_error)
		p.rhythm_hit.emit(hit, Music.last_error)
