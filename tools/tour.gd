## Recorrida de capturas para revisar los temas (necesita ventana): jugando, con el bot corriendo, y la vista general.
## godot --path . --resolution 1280x720 res://tools/tour.tscn -- <carpeta> [temas: 1,2,7 | todos]
extends Node

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://"
	Progress.persist = false
	GameState.skip_intro = true
	var list: Array = range(1, LevelConfig.count() + 1)
	if args.size() > 1 and args[1] != "todos":
		list = Array(args[1].split(",")).map(func(x): return int(x))
	if args.size() > 2:
		args2 = {"run": int(args[2])}
	if args.size() > 3:
		args2["fin"] = true
	for n in list:
		await _tour(int(n), out)
	get_tree().quit()

var args2 := {}   ## run=frames corriendo

func _tour(n: int, out: String) -> void:
	GameState.level_number = n
	var game: Node = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	while game.twist == null or not GameState.started:
		await get_tree().process_frame
	for i in 50: await get_tree().physics_frame
	await _shot(out, n, "a_arranque")
	# avanzado el tema, para ver el viaje y la energía
	Music.play_track(game.config.track, Music.duration() * 0.55)
	for i in 10: await get_tree().physics_frame
	var go: Array = [&"move_up", &"sprint"]
	for a in go: Input.action_press(a)
	for i in int(args2.get("run", 70)): await get_tree().physics_frame
	await _shot(out, n, "b_corriendo")
	for a in go: Input.action_release(a)
	for i in 80: await get_tree().physics_frame
	await _shot(out, n, "c_mas_tarde")
	if args2.has("fin"):
		await _finish(game, n, out)
		return
	var cam: FollowCamera = game.cam
	cam.level = null
	cam.target = null
	cam.second = null
	cam.global_position = Vector3.ZERO
	cam.yaw_degrees = 0.0
	cam.distance = maxf(game.level.half_extent().x, game.level.half_extent().y) * 2.3
	cam.pitch_degrees = 50.0
	cam._apply_offset()
	cam.camera.far = 900.0
	game.get_node("Hud").visible = false
	for i in 4: await get_tree().process_frame
	await _shot(out, n, "d_mapa")
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

## Salta al final del tema: junta todo, cae el jefe, se abre la salida y se llega.
func _finish(game: Node, n: int, out: String) -> void:
	var p: Player = game.player
	var d: CogolloDirector = game.director
	for i in game.config.cogollos:
		if d.count >= game.config.cogollos: break
		var act := d.active()
		(act[0] if not act.is_empty() else d.spawn_one())._on_body_entered(p)
		if i == game.config.cogollos / 2:
			for k in 40: await get_tree().physics_frame
			await _shot(out, n, "e_mitad")
	if game.twist.name == "Twist_jefe":
		if game.twist.boss == null: game.twist._enter_boss()
		for i in game.twist.max_hp:
			game.twist.boss.shielded = false
			game.twist.boss.stun(1.0, true)
			for k in 12: await get_tree().physics_frame
		await _shot(out, n, "f_cae")
	var t0 := Time.get_ticks_msec()
	while game.escape == null and Time.get_ticks_msec() - t0 < 6000:
		await get_tree().physics_frame
	p.global_position = game.escape.global_transform * Vector3(0, 0.3, 16.0)
	for k in 100: await get_tree().physics_frame
	await _shot(out, n, "g_salida")
	p.global_position = game.escape.global_position + Vector3(0, 0.3, 0)
	t0 = Time.get_ticks_msec()
	while not GameState.game_over and Time.get_ticks_msec() - t0 < 6000:
		await get_tree().physics_frame
	for k in 200: await get_tree().physics_frame
	await _shot(out, n, "h_resultado")
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _shot(out: String, n: int, what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%02d_%s.png" % [out, n, what])
