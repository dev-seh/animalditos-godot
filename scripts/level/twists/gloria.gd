## Tema 9 · Gloria: cierre del lado A. Una recta: corrés con el público al costado mientras atrás
## el barrio se desarma. El borde roto avanza con el tema; si te alcanza, te delata y te empuja a seguir.
extends LevelTwist

var front: float = INF       ## z del borde roto (todo lo que está más al sur ya se cayó)
var _sunk := {}
var _was_behind := false

func prepare() -> void:
	director.picker = _pick
	front = level.half_extent().y + 20.0

func on_start() -> void:
	toast("¡Toda la yuta en la calle! Dale para adelante", UiTheme.RED, 3.0)

## z del recorrido: 0 = arranque, 1 = la parada.
func z_at(k: float) -> float:
	return lerpf(level.half_extent().y, -level.half_extent().y, k)

## Los cogollos te llevan hacia adelante: cada uno sale más cerca de la salida.
func _pick(i: int) -> Vector3:
	var k := clampf((i + 1.6) / (config.cogollos + 1.0), 0.06, 0.95)
	var lane := level.street_line_x(randi() % (level.blocks_x + 1))
	return Vector3(lane + randf_range(-4, 4), LevelBuilder.STREET_Y, z_at(k) + randf_range(-10, 10))

func on_bar(_n: int) -> void:
	# va una cuadra y media atrás de lo que "toca" a esta altura del tema
	front = z_at(Music.progress() * 0.92) + level.pitch() * 1.5
	for b in level.nav.get_children():
		if b.name.begins_with("Block") and not _sunk.has(b) and (b as Node3D).position.z - level.pitch() * 0.5 > front:
			_sunk[b] = true
			_sink(b)
	for m in director.active():
		if m.global_position.z > front + 5.0:   # no dejar cogollos en lo que ya se cayó
			m.global_position = director.snap_to_street(Vector3(m.global_position.x, 0, front - 30.0))

func _sink(b: Node3D) -> void:
	skin.wave(b.global_position, Color(1.0, 0.4, 0.6), 35.0)
	Music.sfx(&"collapse", 2.2, -12.0)
	story.fire("sinking")
	var tw := b.create_tween().set_parallel(true).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	for c in b.find_children("*", "GeometryInstance3D", true, false):
		tw.tween_property(c, "position:y", -18.0, randf_range(0.9, 1.8))

func _physics_process(_delta: float) -> void:
	if not GameState.playing():
		return
	var behind := player.global_position.z > front
	if behind:
		GameState.report_seen(player.global_position)
		if not _was_behind:
			skin.glitch(1.5)
			toast("¡Se cae todo atrás tuyo! ¡Corré!", UiTheme.RED, 1.8)
			player.boost_left = maxf(player.boost_left, 3.0)  # un empujón, no un castigo
	_was_behind = behind
	skin.saturation = 0.35 if behind else 1.0

func outro_lines() -> PackedStringArray:
	var choice := String(Progress.story.get("lado_a", ""))
	if choice != "" and config.data.has("outro_" + choice):
		return PackedStringArray(config.data["outro_" + choice])
	return config.outro_lines

func win_text() -> String:
	return "El piso se rompió: caen al lado B"
