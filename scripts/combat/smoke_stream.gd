## Lanzallamas de humo: chorro corto que ahoga a los polis dentro de un cono mientras está activo.
class_name SmokeStream
extends Node3D

@export var reach: float = 7.0
@export var half_angle: float = 20.0
@export var stun_time: float = 1.5   ## se renueva mientras el chorro le siga pegando

@export var trail_interval: float = 0.22  ## cada cuánto deja una nube en el piso
@export var trail_duration: float = 7.0
@export var trail_radius: float = 2.2
@export var max_trail: int = 14

var active: bool = false
var _trail_t: float = 0.0
var _trail_k: int = 0
var _fx: CPUParticles3D

func _ready() -> void:
	_fx = SmokeFx.make(90, 0.75, 1.9, 0.08, 10.0)
	_fx.direction = Vector3.BACK  # +Z local = hacia adelante
	_fx.spread = 13.0
	_fx.initial_velocity_min = 8.0
	_fx.initial_velocity_max = 11.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.15))
	grow.add_point(Vector2(1.0, 1.0))
	_fx.scale_amount_curve = grow
	_fx.emitting = false
	add_child(_fx)

## `muzzle` es la brasa; `origin` (el pecho) se usa para el alcance, así el chorro no atraviesa paredes.
func update(p_active: bool, muzzle: Vector3, origin: Vector3, dir: Vector3, delta: float = 0.0) -> void:
	active = p_active
	_fx.emitting = active
	if not active:
		_trail_t = 0.0
		return
	_trail_t -= delta
	if _trail_t <= 0.0:
		_trail_t = trail_interval
		_drop_trail(origin, dir)
	global_position = muzzle
	global_rotation = Vector3(0, atan2(dir.x, dir.z), 0)
	for c in get_tree().get_nodes_in_group("cops"):
		if _hits(origin, dir, c):
			(c as Cop).stun(stun_time)
	for c in get_tree().get_nodes_in_group("patrol_cars"):
		if _hits(origin, dir, c):
			(c as PatrolCar).blind(stun_time)

## Deja una nube a lo largo del chorro (alternando distancias), sin atravesar paredes.
func _drop_trail(origin: Vector3, dir: Vector3) -> void:
	var dist: float = [2.5, 5.0, 6.8][_trail_k % 3]
	_trail_k += 1
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * dist, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var p: Vector3 = (hit.position - dir * 0.8) if not hit.is_empty() else origin + dir * dist
	p.y = origin.y - 0.6
	var trail := get_tree().get_nodes_in_group("smoke_trail")
	if trail.size() >= max_trail:
		trail[0].queue_free()  # la más vieja
	var cloud := SmokeCloud.new()
	cloud.stuns = false
	cloud.radius = trail_radius
	cloud.duration = trail_duration
	cloud.particles = 22
	cloud.add_to_group("smoke_trail")
	cloud.position = p
	get_tree().current_scene.add_child(cloud)

func _hits(origin: Vector3, dir: Vector3, n: Node3D) -> bool:
	var target := n.global_position + Vector3(0, 1.2, 0)
	var flat := Vector2(target.x - origin.x, target.z - origin.z).length()
	if flat > 1.0 and not Cop.in_vision_cone(origin, dir, target, half_angle * 2.0, reach):
		return false
	var q := PhysicsRayQueryParameters3D.create(origin, target, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()
