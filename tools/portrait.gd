## godot --path . res://tools/portrait.tscn -- <salida.png> <modelo> <escala> [<modelo> <escala> ...]
extends Node3D
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.3, 0.32, 0.36)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.75)
	add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-30, 20, 0); add_child(sun)
	var i := 1; var x := 0.0
	while i + 1 < a.size():
		var n: Node3D = load(a[i]).instantiate()
		for c in n.find_children("*", "Camera3D", true, false): c.queue_free()
		for c in n.find_children("*", "Light3D", true, false): c.queue_free()
		n.scale = Vector3.ONE * float(a[i + 1])
		n.position.x = x
		add_child(n)
		var l := Label3D.new(); l.text = a[i].get_file(); l.pixel_size = 0.004; l.font_size = 36
		l.position = Vector3(x, -0.15, 0.5); add_child(l)
		x += 1.6; i += 2
	var cam := Camera3D.new(); add_child(cam)
	cam.position = Vector3((x - 1.6) * 0.5, 1.0, 3.2 + x * 0.25)
	cam.look_at(Vector3((x - 1.6) * 0.5, 0.85, 0)); cam.current = true
	for k in 10: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[0])
	get_tree().quit()
