## Capturas de la UI para revisión (necesita ventana):
## godot --path . --resolution 1600x900 res://tools/ui_shot.tscn -- <carpeta_salida>
## No toca el progreso real (usa uno de mentira).
extends Node

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://"
	var tag := "%dx%d" % [get_viewport().size.x, get_viewport().size.y]
	Progress.persist = false
	Progress.levels = {"1": {"medals": ["escape", "in_time", "rhythm"], "best_time": 92.4, "best_combo": 22, "plays": 4},
		"2": {"medals": ["escape"], "best_time": 118.0, "best_combo": 9, "plays": 2}, "3": {"medals": [], "plays": 1}}
	var menu: Control = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	await _wait(40)
	await _shot(out + "/ui_%s_1_titulo.png" % tag)
	menu.call("_push", menu.get("_levels"))
	await _wait(50)
	await _shot(out + "/ui_%s_2_temas.png" % tag)
	menu.call("_push", menu.get("_options"))
	await _wait(30)
	await _shot(out + "/ui_%s_3_opciones.png" % tag)
	menu.queue_free()
	Music.stop()

	GameState.level_number = 3
	var game: Node = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await game.get_node("Level").built
	# en la cuenta regresiva
	while not GameState.started:
		await get_tree().process_frame
		if Music.is_playing() and Music.song_time() > float(Music.track.get("beat_offset", 0.0)) + Music.period * 1.3 and not has_meta("intro"):
			set_meta("intro", true)
			await _shot(out + "/ui_%s_4_cuenta.png" % tag)
	await _wait(60)
	var player: Player = get_tree().get_first_node_in_group("player")
	for i in 9:
		GameState.register_rhythm(Music.Hit.PERFECT, 100 + i)
	player.beat_step(Music.Hit.PERFECT, 0.0, 999)
	game.director.collected.emit(3, game.config.cogollos, null, Music.Hit.MISS)
	await _wait(10)
	await _shot(out + "/ui_%s_5_hud.png" % tag)
	game.hud.set_paused(true)
	await _wait(20)
	await _shot(out + "/ui_%s_6_pausa.png" % tag)
	game.hud.set_paused(false)
	await _wait(5)
	GameState.game_over = true
	game.hud.show_results(true, "", ["escape", "in_time"], true)
	await _wait(120)
	await _shot(out + "/ui_%s_7_resultados.png" % tag)
	get_tree().quit()

func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("captura: ", path)
