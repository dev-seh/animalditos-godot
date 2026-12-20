## Benchmark repetible del peor caso: un tema, bardo máximo (tiempo extra), todos los polis y
## patrulleros, el jugador corriendo en círculos. Mide tiempo de frame (prom, p95, p99) y los
## monitores de render. Correr sin VSync para ver el margen real:
##   godot --path . res://tools/bench.tscn -- <salida.json> [tema=16] [segundos=20] [modo=-] [calidad=alto] [presupuesto_ms]
## VSync se apaga solo. modo (separado por comas, "-" = nada): smoke tira bolas y chorro; para aislar
## costos: nocops, nocars, notwist, nodir, nolamps, nohud. Con presupuesto_ms sale con código 1 si
## el p95 lo supera (sirve para CI). "spikes" lista cada frame > 25 ms con lo que había en escena.
## Con --headless mide sólo CPU (scripts + física), sin GPU.
extends Node

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://bench.json"
	var level := int(args[1]) if args.size() > 1 else 16
	var seconds := float(args[2]) if args.size() > 2 else 20.0
	OS.low_processor_usage_mode_sleep_usec = 0
	Progress.persist = false  # no tocar las opciones guardadas del jugador
	Progress.settings.vsync = false
	Progress.settings.quality = args[4] if args.size() > 4 else "alto"
	Progress.apply_settings()
	GameState.level_number = level
	GameState.skip_intro = true
	GameState.invulnerable = true
	var t_load := Time.get_ticks_usec()
	var game: Node = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await game.get_node("Level").built
	while not GameState.started:
		await get_tree().process_frame
	var load_ms := (Time.get_ticks_usec() - t_load) / 1000.0
	GameState.overtime = true  # bardo máximo todo el tiempo
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	# calentar: que aparezcan los polis y se compilen los shaders
	for i in 180:
		_steer(i)
		await get_tree().process_frame
	var mode := args[3] if args.size() > 3 else ""
	if "nocops" in mode:
		for c in get_tree().get_nodes_in_group("cops"): c.set_physics_process(false)
		game.get_node("CopSpawner").set_physics_process(false)
	if "nocars" in mode:
		game.get_node("CopSpawner").set_physics_process(false)
		for c in get_tree().get_nodes_in_group("patrol_cars"): c.queue_free()
	if "notwist" in mode and game.twist: game.twist.process_mode = Node.PROCESS_MODE_DISABLED
	if "nodir" in mode and game.director: game.director.process_mode = Node.PROCESS_MODE_DISABLED
	if "nolamps" in mode: game.level.set_process(false)
	if "nohud" in mode: game.hud.process_mode = Node.PROCESS_MODE_DISABLED
	var ms := PackedFloat64Array()
	var cpu := 0.0
	var gpu := 0.0
	var draws := 0.0
	var objects := 0.0
	var prims := 0.0
	var n := 0
	var spikes: PackedStringArray = []
	var last := Time.get_ticks_usec()
	var t_start := last
	var t_end := last + int(seconds * 1e6)
	var player: Player = get_tree().get_first_node_in_group("player")
	while Time.get_ticks_usec() < t_end:
		_steer(n)
		if "smoke" in mode:  # tirar bolas y chorro cada tanto (siempre con humo cargado)
			player.power = player.stats.max_power
			if n % 120 == 60: Input.action_press(&"shoot")
			elif n % 120 == 64: Input.action_release(&"shoot")
			if n % 240 == 150: Input.action_press(&"spray")
			elif n % 240 == 200: Input.action_release(&"spray")
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000.0
		ms.append(dt)
		last = now
		if dt > 25.0 and spikes.size() < 30:
			spikes.append("t=%.2fs tema=%.2fs %.0fms nodos=%d polis=%d autos=%d cogollos=%d" % [(now - t_start) / 1e6, Music.song_time(), dt, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), get_tree().get_nodes_in_group("cops").size(), get_tree().get_nodes_in_group("patrol_cars").size(), get_tree().get_nodes_in_group("cogollos").size()])
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		objects += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		n += 1
	var sorted := ms.duplicate()
	sorted.sort()
	var avg := 0.0
	for v in ms:
		avg += v / ms.size()
	var result := {
		"level": level,
		"renderer": RenderingServer.get_current_rendering_method(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"headless": DisplayServer.get_name() == "headless",
		"resolution": str(get_viewport().get_visible_rect().size),
		"frames": n,
		"load_ms": snappedf(load_ms, 0.1),
		"avg_ms": snappedf(avg, 0.01),
		"p50_ms": snappedf(sorted[int(n * 0.5)], 0.01),
		"p90_ms": snappedf(sorted[int(n * 0.9)], 0.01),
		"p95_ms": snappedf(sorted[int(n * 0.95)], 0.01),
		"p99_ms": snappedf(sorted[int(n * 0.99)], 0.01),
		"max_ms": snappedf(sorted[-1], 0.01),
		"fps_avg": snappedf(1000.0 / avg, 0.1),
		"render_cpu_ms": snappedf(cpu / n, 0.01),
		"render_gpu_ms": snappedf(gpu / n, 0.01),
		"draw_calls": roundi(draws / n),
		"objects": roundi(objects / n),
		"primitives": roundi(prims / n),
		"physics_ms_max": snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"cops": get_tree().get_nodes_in_group("cops").size(),
		"cars": get_tree().get_nodes_in_group("patrol_cars").size(),
		"spikes": spikes,
		"vram_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"static_mem_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
	}
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(result, "  "))
	f.close()
	print("BENCH ", JSON.stringify(result))
	var budget := float(args[5]) if args.size() > 5 else 0.0
	get_tree().quit(1 if budget > 0.0 and result.p95_ms > budget else 0)

## Corre en un cuadrado grande para que los polis persigan y la cámara recorra el barrio.
func _steer(frame: int) -> void:
	var dirs := [&"move_up", &"move_right", &"move_down", &"move_left"]
	var cur: StringName = dirs[(frame / 150) % 4]
	for d in dirs:
		if d == cur:
			Input.action_press(d)
		else:
			Input.action_release(d)
	if frame % 30 == 0:
		Input.action_press(&"sprint")
	elif frame % 30 == 20:
		Input.action_release(&"sprint")
