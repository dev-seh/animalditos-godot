## Mantiene la cantidad de polis y patrulleros según el nivel de bardo.
class_name CopSpawner
extends Node3D

@export var cop_scene: PackedScene = preload("res://scenes/cops/cop.tscn")
@export var car_scene: PackedScene = preload("res://scenes/cops/patrol_car.tscn")
@export var cops_per_heat: Array[int] = [5, 7, 9, 12]
@export var cars_per_heat: Array[int] = [0, 0, 1, 2]
@export var min_spawn_distance: float = 38.0
var cap: int = -1                 ## >= 0: tope de polis que pone el giro (el tutorial los suelta de a poco)
const SPAWN_STAGGER := 0.12  ## seg entre spawns cuando faltan varios

var level: LevelBuilder
var player: Player
var _check: float = 0.0

func start(p_level: LevelBuilder, p_player: Player) -> void:
	level = p_level
	player = p_player
	GameState.heat_changed.connect(func(_l, _m): _check = 0.0)
	_ensure()

func _physics_process(delta: float) -> void:
	if level == null:
		return
	var chased := false
	for c in get_tree().get_nodes_in_group("cops"):
		if (c as Cop).state == Cop.State.CHASE:
			chased = true
			break
	player.chased = chased
	_check -= delta
	if _check <= 0.0:
		_check = 2.0
		_ensure()

func _ensure() -> void:
	if GameState.game_over:
		return
	var lvl := GameState.heat_level
	var cops := get_tree().get_nodes_in_group("cops")
	# de a UN poli por tick: instanciar el modelo cuesta ~10-20 ms, de a varios se nota el tirón
	var cars := get_tree().get_nodes_in_group("patrol_cars").filter(func(c): return not c is ChaseCar)  # ésos los maneja Lowrider
	var want_cars := mini(cars_per_heat[lvl], level.car_loops.size())
	var spawned := false
	var want := cops_per_heat[lvl] if cap < 0 else mini(cap, cops_per_heat[lvl])
	if cops.size() < want:
		spawned = _spawn_cop()
	if spawned and (cops.size() + 1 < want or cars.size() < want_cars):
		_check = SPAWN_STAGGER
	elif cars.size() < want_cars:  # también de a uno, en un tick sin poli nuevo
		var i := cars.size()
		var car: PatrolCar = car_scene.instantiate()
		var loop: Curve3D = level.car_loops[i % level.car_loops.size()]
		car.setup(loop, _far_offset_on(loop))
		add_child(car)
	# si baja el bardo, los patrulleros se van (cuando están lejos)
	for i in range(want_cars, cars.size()):
		if cars[i].global_position.distance_to(player.global_position) > min_spawn_distance:
			cars[i].queue_free()

func _spawn_cop() -> bool:
	var candidates: Array[Vector3] = []
	for p in level.spawn_points:
		if p.distance_to(player.global_position) >= min_spawn_distance:
			candidates.append(p)
	if candidates.is_empty():
		return false
	var cop: Cop = cop_scene.instantiate()
	# el spawner está en el origen: posición local == global. Se setea antes de _ready (home).
	cop.position = candidates[randi() % candidates.size()] + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
	add_child(cop)
	return true

func _far_offset_on(curve: Curve3D) -> float:
	var length := curve.get_baked_length()
	var best := 0.0
	var best_d := -1.0
	for k in 12:
		var off := length * k / 12.0
		var d := curve.sample_baked(off).distance_to(player.global_position)
		if d > best_d:
			best_d = d
			best = off
	return best
