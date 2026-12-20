## Tema 4 · ¿Qué está bien qué está mal?: el barrio partido en dos. A la izquierda lo analógico; a la derecha
## lo digital, donde corrés más rápido pero te ven más. Al final se abren dos paradas, una de cada lado.
## Lo elegido cambia el final del lado A (tema 9).
extends LevelTwist

const GOOD := Color(0.45, 1.0, 0.5)
const BAD := Color(1.0, 0.35, 0.3)
var stops: Array[EscapePoint] = []
var _digital := false

func _physics_process(_delta: float) -> void:
	if not GameState.playing():
		return
	var d := player.global_position.x > 0.0
	if d != _digital:
		_digital = d
		skin.glitch(1.0)
		skin.tint(BAD if d else GOOD, 0.15)
		story.fire("side_digital" if d else "side_analog")
	player.speed_mult = float(p("digital_speed", 1.12)) if d else 1.0
	GameState.vision_mult = float(p("digital_vision", 1.25)) if d else 0.9

func open_escape() -> bool:
	var cands := level.escape_candidates.duplicate()
	cands.sort_custom(func(a, b): return a.origin.x < b.origin.x)
	_make_stop(cands[0], "LO QUE ESTÁ BIEN", GOOD, "bien")
	_make_stop(cands[cands.size() - 1], "LO QUE ESTÁ MAL", BAD, "mal")
	toast("Dos paradas. Elegí.", UiTheme.ACCENT, 4.0)
	hud.task = "LO QUE ESTÁ BIEN o LO QUE ESTÁ MAL"
	feel.hit(Feel.Tier.MEDIUM)
	Music.sfx(&"open")
	story.fire("open")
	# la cámara se abre dos compases para que se lean las dos
	cam.set_preset(&"lejana", {}, 0.8)
	get_tree().create_timer(Music.period * 8.0, false).timeout.connect(_back_to_normal)
	return true

func _back_to_normal() -> void:
	cam.set_preset(&"clasica", {}, 1.0)

func _make_stop(xf: Transform3D, text: String, col: Color, choice: String) -> void:
	var e := EscapePoint.new()
	e.label_text = text
	e.color = col
	e.setup(level)
	e.transform = xf
	game.add_child(e)
	e.boarded.connect(func(_s):
		Progress.set_story("lado_a", choice)
		feel.hit(Feel.Tier.BIG, col))
	e.body_entered.connect(func(b):
		if b is Player and choice == "mal" and not GameState.game_over:
			GameState.heat_meter = float(GameState.MAX_HEAT))  # el camino corto se paga
	hud.set_escape(e)
	stops.append(e)
	if game.escape == null:
		game.escape = e
