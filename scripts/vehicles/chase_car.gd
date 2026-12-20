## Patrullero que PERSIGUE (tema 18): busca camino por las calles y te encierra. El humo lo ciega y queda atrás.
## No te agarra al primer toque: eso lo decide el giro (si quedás trabado un compás contra autos).
class_name ChaseCar
extends PatrolCar

const TURN := 2.4
const REPATH := 0.35

var top_speed: float = 16.5
var leash: float = 85.0        ## si queda más atrás que esto, vuelve a aparecer cerca (siempre hay persecución)
var leaving: bool = false      ## cerca de casa se van quedando
var _path := PackedVector3Array()
var _path_i := 0
var _repath := 0.0
var _slot := randf_range(-2.5, 2.5)   ## cada uno apunta a un costado distinto: encierran en vez de hacer fila

func _physics_process(delta: float) -> void:
	_siren_t += delta * 6.0
	var on := fmod(_siren_t, 2.0) < 1.0
	_red.visible = on
	_blue.visible = not on
	_blind_left = maxf(_blind_left - delta, 0.0)
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	var to := player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	if GameState.playing() and _blind_left <= 0.0 and dist < view_distance * 1.6:
		GameState.report_seen(player.global_position)
	var target := top_speed + 0.8 * GameState.heat_level + (4.0 if dist > 40.0 else 0.0)
	if _blind_left > 0.0 or not GameState.playing():
		target = 0.0
	elif leaving:
		target = 7.0
	_speed = move_toward(_speed, target, (10.0 if target > _speed else 22.0) * delta)
	var goal := _next_point(player, dist, delta)
	var dir := goal - global_position
	dir.y = 0.0
	if dir.length() > 0.2 and _speed > 0.5:
		var yaw := atan2(dir.x, dir.z)
		rotation.y = rotate_toward(rotation.y, yaw, TURN * delta * (1.0 + 4.0 / maxf(_speed, 4.0)))
	var fwd := Vector3(sin(rotation.y), 0, cos(rotation.y))
	var push := Vector3.ZERO
	for c in get_tree().get_nodes_in_group("patrol_cars"):   # no se apilan
		if c != self:
			var d: Vector3 = global_position - (c as Node3D).global_position
			d.y = 0.0
			if d.length() < 5.0 and d.length() > 0.01:
				push += d.normalized() * (5.0 - d.length())
	var slow := clampf(dir.normalized().dot(fwd), 0.3, 1.0) if dir.length() > 0.2 else 0.3
	# pegado a vos frena: empuja, no te pasa por arriba
	if dist < 3.4:
		slow *= 0.15
	global_position += (fwd * _speed * slow + push.limit_length(5.0)) * delta
	global_position.y = LevelBuilder.STREET_Y

func _next_point(player: Player, dist: float, delta: float) -> Vector3:
	var side := player.visual.global_basis.x.normalized() * _slot
	if dist < 14.0:
		return player.global_position + side
	_repath -= delta
	if _repath <= 0.0:
		_repath = REPATH + randf() * 0.1
		var map := get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			_path = NavigationServer3D.map_get_path(map, global_position, player.global_position + player.velocity * 0.6, true)
			_path_i = 1
	while _path_i < _path.size() - 1 and Vector2(_path[_path_i].x - global_position.x, _path[_path_i].z - global_position.z).length() < 5.0:
		_path_i += 1
	return _path[_path_i] if _path_i < _path.size() else player.global_position
