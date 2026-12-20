## Tema 19 · El Tiempo Pasa (epílogo): ya en casa, sin polis ni apuro. Cada recuerdo es un tema del disco.
## Quedan ecos del viaje que se apagan uno por uno cuando pasás al lado. Al final, la cámara se va.
extends LevelTwist

const WARM := Color(1.0, 0.85, 0.6)
var echoes: Array[Node3D] = []
var faded := 0
var _total := 9
var _leaving := false

func prepare() -> void:
	director.collected.connect(_on_memory)
	_total = int(p("echoes", 9))
	var home := level.escape_candidates[0]
	LevelBuilder.make_garage(level, home.translated_local(Vector3(0, 0, -7.5)))
	player.global_position = home * Vector3(0, 0.1, 3.0)
	player.reset_physics_interpolation()
	cam.global_position = player.global_position
	cam.reset_physics_interpolation()

func on_start() -> void:
	for i in _total:
		var n := Node3D.new()
		n.position = random_street_point(player.global_position, 14.0)
		game.add_child(n)
		# siluetas de lo que fue: polis, columnas, cristales
		match i % 3:
			0: WorldSkin.make_box(n, &"wire", Vector3(1.4, 2.6, 1.0), Vector3(0, 1.3, 0))
			1: WorldSkin.make_box(n, &"wire", Vector3(2.4, 5.5, 2.4), Vector3(0, 2.7, 0))
			2: WorldSkin.make_box(n, &"wire", Vector3(2.0, 2.0, 2.0), Vector3(0, 2.2, 0), 0.7)
		echoes.append(n)

func _on_memory(count: int, _t: int, _c: Cogollo, _hit: int) -> void:
	var n := clampi(count, 1, LevelConfig.count() - 1)
	var lines: Array = p("memories", [])
	toast(String(LevelConfig.track_info(n).get("title", "")), WARM, 3.0)
	if n - 1 < lines.size():
		story.say([lines[n - 1]])
	skin.wave(player.global_position, WARM, 12.0, 0.6)

func _physics_process(_delta: float) -> void:
	if not GameState.playing():
		return
	for e: Node3D in echoes.duplicate():
		if e.global_position.distance_to(player.global_position) < 8.0:
			echoes.erase(e)
			faded += 1
			var tw := e.create_tween()
			tw.tween_property(e, "scale", Vector3(0.02, 1.6, 0.02), 1.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			tw.tween_callback(e.queue_free)
			Music.sfx(&"good", 0.6, -8.0)
			story.fire("echo")
	# el viaje que queda es lo que falta apagar
	skin.viaje_auto = false
	skin.viaje = lerpf(skin.viaje, config.viaje.x * float(echoes.size()) / maxf(_total, 1), 0.02)
	if GameState.overtime:
		return
	var left := Music.duration() - Music.song_time()
	var eight_bars := 32.0 * Music.period
	cam.pulse = minf(cam.pulse, clampf(left / (eight_bars * 3.0), 0.0, 1.0))
	skin.pulse = cam.pulse
	if not _leaving and left < eight_bars:
		_leaving = true
		cam.set_preset(&"lejana", {"distance": 40.0, "chase": 40.0}, eight_bars * 0.9)

func open_escape() -> bool:
	game.open_escape_at(level.escape_candidates[0], true)
	toast("Cuando quieras, a casa", WARM, 3.0)
	return true

func win_text() -> String:
	return "En casa. Fin del viaje."

func overtime_text() -> String:
	return "El tema terminó, pero el tiempo sigue pasando..."
