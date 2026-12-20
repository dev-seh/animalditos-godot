## Hoja de poses para revisar animaciones en el motor (con el modelo y el shader del juego).
## godot --path . res://tools/anim_sheet.tscn -- <salida.png> <seh|briz> <anim>@<seg> [<anim>@<seg> ...] [--side]
extends Node3D

func _ready() -> void:
	var a: Array = Array(OS.get_cmdline_user_args())
	var side := a.has("--side")
	a = a.filter(func(s): return s != "--side")
	var stats: Resource = load("res://resources/characters/%s.tres" % a[1])
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.3, 0.32, 0.36)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.75)
	add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, 25, 0); add_child(sun)
	var poses := a.slice(2)
	var gap := 1.3
	for k in poses.size():
		var parts: PackedStringArray = String(poses[k]).split("@")
		var n: Node3D = stats.model_scene.instantiate()
		n.scale = Vector3.ONE * stats.model_scale
		n.position.x = k * gap
		if side: n.rotation_degrees.y = 90
		add_child(n)
		var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
		ap.add_animation_library(&"char", stats.anim_library)
		ap.play(StringName("char/" + parts[0]))
		ap.seek(float(parts[1]), true)
		ap.pause()
		var l := Label3D.new(); l.text = String(poses[k]); l.pixel_size = 0.003; l.font_size = 32
		l.position = Vector3(k * gap, -0.12, 0.6); add_child(l)
	var w := (poses.size() - 1) * gap
	var cam := Camera3D.new(); add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(2.2, (w + gap) * 0.6)
	cam.position = Vector3(w * 0.5, 0.9, 6.0)
	cam.look_at(Vector3(w * 0.5, 0.9, 0)); cam.current = true
	for i in 10: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[0])
	get_tree().quit()
