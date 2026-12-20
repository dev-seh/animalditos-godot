## Saca capturas del juego para revisión visual (necesita ventana, no headless).
## godot --path . res://tools/shot.tscn -- <carpeta_salida> [seh|briz] [tema 1..19]
extends Node

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://"
	if args.size() > 1: GameState.selected = StringName(args[1])
	if args.size() > 2: GameState.level_number = int(args[2])
	var game: Node = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await game.get_node("Level").built
	while not GameState.started:  # esperar la cuenta 4-3-2-1: antes no hay polis
		await get_tree().process_frame
	for i in 60: await get_tree().process_frame
	var cam: FollowCamera = game.get_node("FollowCamera")
	var player: Player = get_tree().get_first_node_in_group("player")
	await _shot(out + "/1_juego.png")
	# primer plano del personaje
	cam.distance = 5.0; cam.pitch_degrees = 20.0; cam._apply_offset()
	Input.action_press(&"move_down")
	for i in 40: await get_tree().physics_frame
	Input.action_release(&"move_down")
	for i in 30: await get_tree().physics_frame
	await _shot(out + "/2_personaje_idle.png")
	Input.action_press(&"move_left")
	for i in 25: await get_tree().physics_frame
	await _shot(out + "/3_personaje_corre.png")
	Input.action_release(&"move_left")
	# bola de humo contra un poli (esperar a que frene, si no mira hacia donde venía)
	while player.velocity.length() > 0.1: await get_tree().physics_frame
	if get_tree().get_nodes_in_group("cops").is_empty():  # tema sin polis (interludio, epílogo)
		get_tree().quit()
		return
	var victim: Cop = get_tree().get_nodes_in_group("cops")[0]
	victim.set_physics_process(false)
	victim.global_position = player.global_position + Vector3(6, 0, 0)
	player.visual.rotation.y = PI * 0.5
	cam.distance = 4.5; cam.pitch_degrees = 15.0; cam._apply_offset()
	Input.action_press(&"smoke")
	Input.action_press(&"move_right")
	for i in 60: await get_tree().physics_frame
	await _shot(out + "/8_fumando.png")
	Input.action_release(&"move_right")
	for i in 90: await get_tree().physics_frame
	Input.action_release(&"smoke")
	victim.global_position = player.global_position + Vector3(5, 0, 0)
	cam.distance = 10.0; cam.pitch_degrees = 35.0; cam._apply_offset()
	Input.action_press(&"spray")
	for i in 50: await get_tree().physics_frame
	await _shot(out + "/9_chorro.png")
	Input.action_release(&"spray")
	var trail := get_tree().get_nodes_in_group("smoke_trail")
	if trail.size() > 0:
		player.global_position = trail[trail.size() - 1].global_position + Vector3(0, 0.6, 0)
		for i in 30: await get_tree().physics_frame
		await _shot(out + "/9b_escondido.png")
	for i in 60: await get_tree().physics_frame
	Input.action_press(&"shoot")
	for i in 12: await get_tree().physics_frame
	await _shot(out + "/10_bola.png")
	Input.action_release(&"shoot")
	victim.set_physics_process(true)
	# primer plano de un poli
	var cop: Cop = get_tree().get_nodes_in_group("cops")[0]
	cam.target = cop
	cam.global_position = cop.global_position
	cam.distance = 6.0; cam.pitch_degrees = 25.0; cam._apply_offset()
	for i in 40: await get_tree().physics_frame
	await _shot(out + "/4_poli.png")
	# vista general del barrio
	cam.target = null
	cam.global_position = Vector3.ZERO
	cam.distance = 230.0; cam.pitch_degrees = 70.0; cam._apply_offset()
	cam.camera.far = 600.0
	for i in 5: await get_tree().process_frame
	await _shot(out + "/5_barrio.png")
	# patrullero (forzando 3 estrellas)
	GameState.heat_meter = 3.0
	for i in 150: await get_tree().physics_frame
	var cars := get_tree().get_nodes_in_group("patrol_cars")
	if cars.size() > 0:
		cam.target = cars[0]
		cam.global_position = cars[0].global_position
		cam.distance = 12.0; cam.pitch_degrees = 30.0; cam._apply_offset()
		for i in 20: await get_tree().physics_frame
		print("car yaw=", rad_to_deg(cars[0].rotation.y), " fwd=", cars[0].global_transform.basis.z)
		await _shot(out + "/6_patrullero.png")
	# menú
	game.queue_free()
	var menu: Control = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	for i in 5: await get_tree().process_frame
	await _shot(out + "/7_menu.png")
	get_tree().quit()

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("captura: ", path)
