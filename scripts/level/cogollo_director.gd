## Hace aparecer los cogollos según el calendario del nivel (LevelConfig.spawn_times, en segundos
## del tema) en puntos navegables lejos del jugador. Cuando se juntan todos, avisa para abrir la parada.
class_name CogolloDirector
extends Node3D

signal spawned(c: Cogollo)
signal collected(count: int, total: int, c: Cogollo)
signal all_collected

@export var min_distance: float = 32.0   ## del jugador
@export var spread_distance: float = 22.0 ## entre cogollos activos

var config: LevelConfig
var level: LevelBuilder
var player: Player
var count: int = 0
var spawned_count: int = 0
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
	c.position = _pick_position()
	c.collected.connect(_on_collected)
	add_child(c)
	spawned_count += 1
	spawned.emit(c)
	return c

func _on_collected(c: Cogollo) -> void:
	count += 1
	collected.emit(count, config.cogollos, c)
	if count >= config.cogollos:
		all_collected.emit()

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
		var d_player := p.distance_to(player.global_position) if player else 50.0
		var d_other := 999.0
		for o in others:
			d_other = minf(d_other, p.distance_to(o.global_position))
		# lejos del jugador (pero no en la otra punta siempre) y separados entre sí
		var score := minf(d_player, min_distance * 2.0) - absf(d_player - min_distance * 1.6) * 0.3
		if d_player < min_distance: score -= 100.0
		if d_other < spread_distance: score -= 50.0
		if score > best_score:
			best_score = score
			best = p
	return best
