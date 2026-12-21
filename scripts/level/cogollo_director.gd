## Hace aparecer los cogollos según el calendario del nivel (LevelConfig.spawn_times, en segundos
## del tema) en puntos navegables lejos del jugador. Cuando se juntan todos, avisa para abrir la parada.
class_name CogolloDirector
extends Node3D

signal spawned(c: Cogollo)
signal collected(count: int, total: int, c: Cogollo, hit: int)  ## hit = Music.Hit (en el beat = combo)
signal all_collected
signal carried_changed(carried: int)  ## modo entregas: cuántos llevás encima sin entregar
signal dried(c: Cogollo)              ## modo seca: uno se marchitó (sale otro)

@export var min_distance: float = 32.0   ## del jugador
@export var spread_distance: float = 22.0 ## entre cogollos activos

var config: LevelConfig
var level: LevelBuilder
var player: Player
var count: int = 0
var spawned_count: int = 0
## Ajustes de los giros:
var requires_delivery: bool = false  ## entregas: cuentan recién al entregarlos (deliver())
var carried: int = 0
var dry_beats: int = 0               ## seca: > 0 = beats que duran antes de secarse
## Un giro puede elegir dónde sale cada uno: func(index) -> Vector3 (Vector3.INF = al azar, como siempre).
var picker: Callable
var _group_center: Vector3
var _rng := RandomNumberGenerator.new()

func start(p_config: LevelConfig, p_level: LevelBuilder, p_player: Player) -> void:
	config = p_config
	level = p_level
	player = p_player
	_rng.seed = config.level_seed

func total() -> int:
	return config.cogollos if config else 0

func active() -> Array[Cogollo]:
	var out: Array[Cogollo] = []
	for c in get_tree().get_nodes_in_group("cogollos"):
		if not (c as Cogollo).taken:
			out.append(c)
	return out

## Segundos hasta el próximo cogollo (-1 si ya salieron todos).
func next_spawn_in(song_t: float) -> float:
	if config == null or spawned_count >= config.cogollos:
		return -1.0
	return maxf(config.spawn_times[spawned_count] - song_t, 0.0)

func _physics_process(_delta: float) -> void:
	if config == null or GameState.game_over:
		return
	var t := Music.song_time()
	while spawned_count < config.cogollos and t >= config.spawn_times[spawned_count]:
		spawn_one()

func spawn_one() -> Cogollo:
	var c := Cogollo.new()
	c.kind = config.item if config else &"cogollo"
	var cl := config.cluster if config else 1
	var chosen: Vector3 = picker.call(spawned_count) if picker.is_valid() else Vector3.INF
	if chosen != Vector3.INF:
		c.position = snap_to_street(chosen)
	elif cl > 1 and spawned_count % cl != 0:
		c.position = _pick_near(_group_center)
	else:
		c.position = _pick_position()
		_group_center = c.position
	c.dry_beats = dry_beats
	c.collected.connect(_on_collected)
	c.dried.connect(_on_dried)
	add_child(c)
	spawned_count += 1
	spawned.emit(c)
	return c

func _on_collected(c: Cogollo) -> void:
	var hit: int = player.on_pickup(c.magnet_hit) if player else Music.Hit.MISS
	if requires_delivery:
		carried += 1
		carried_changed.emit(carried)
		return
	count += 1
	collected.emit(count, config.cogollos, c, hit)
	if count >= config.cogollos:
		all_collected.emit()

## Entregas: lo que llevás encima pasa a contar. Devuelve cuántos se entregaron.
func deliver() -> int:
	var n := carried
	carried = 0
	carried_changed.emit(0)
	for i in n:
		count += 1
		collected.emit(count, config.cogollos, null, Music.Hit.MISS)
	if n > 0 and count >= config.cogollos:
		all_collected.emit()
	return n

## Se secó sin que lo agarres: vuelve a la cola y sale otro (lejos) enseguida.
func _on_dried(c: Cogollo) -> void:
	spawned_count = maxi(spawned_count - 1, 0)
	dried.emit(c)

## El punto caminable más cercano (si cae en un techo, corre el punto alrededor hasta encontrar calle).
func snap_to_street(p: Vector3) -> Vector3:
	var map := level.get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return p
	for k in 24:
		var a := k * 2.4
		var q := p + Vector3(cos(a), 0, sin(a)) * (k * 0.9)
		if not level.contains(q, 2.0):
			continue
		q = NavigationServer3D.map_get_closest_point(map, q)
		if q.y <= LevelBuilder.SIDEWALK_Y + 0.6 and level.reachable(q):
			return q
	# último recurso: la esquina más cercana, que siempre es calle
	var best := level.player_start
	for s in level.spawn_points:
		if s.distance_to(p) < best.distance_to(p):
			best = s
	return best

func _pick_near(center: Vector3) -> Vector3:
	var map := level.get_world_3d().navigation_map
	for attempt in 20:
		var a := _rng.randf() * TAU
		var p := center + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(6.0, 10.0)
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			p = NavigationServer3D.map_get_closest_point(map, p)
			if p.y > LevelBuilder.SIDEWALK_Y + 0.6 or p.distance_to(center) < 4.0 or not level.reachable(p):
				continue
		return p
	return center

func _pick_position() -> Vector3:
	var he := level.half_extent()
	var map := level.get_world_3d().navigation_map
	var others := active()
	var best := level.player_start
	var best_score := -INF
	for attempt in 40:
		var p := Vector3(_rng.randf_range(-he.x + 3, he.x - 3), LevelBuilder.STREET_Y, _rng.randf_range(-he.y + 3, he.y - 3))
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			p = NavigationServer3D.map_get_closest_point(map, p)
			if p.y > LevelBuilder.SIDEWALK_Y + 0.6:
				continue  # techo de una casa u otra isla del navmesh
		if not level.contains(p, 1.0):
			continue
		var d_player := p.distance_to(player.global_position) if player else 50.0
		var d_other := 999.0
		for o in others:
			d_other = minf(d_other, p.distance_to(o.global_position))
		# lejos del jugador (pero no en la otra punta siempre) y separados entre sí
		var score := minf(d_player, min_distance * 2.0) - absf(d_player - min_distance * 1.6) * 0.3
		if d_player < min_distance: score -= 100.0
		if d_other < spread_distance: score -= 50.0
		if score > best_score and level.reachable(p):
			best_score = score
			best = p
	return best
