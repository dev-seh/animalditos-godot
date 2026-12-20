## Tema 4 · ¿Qué está bien qué está mal?: al final se abren dos paradas y elegís.
## "Bien" queda lejos pero tranqui; "mal" queda cerca pero se arma el bardo. Lo elegido cambia el final del lado A.
extends LevelTwist

var stops: Array[EscapePoint] = []

func open_escape() -> bool:
	var cands := level.escape_candidates.duplicate()
	cands.sort_custom(func(a, b): return a.origin.distance_to(player.global_position) < b.origin.distance_to(player.global_position))
	var near: Transform3D = cands[0]
	var far: Transform3D = cands[cands.size() - 1]
	_make_stop(far, "LO QUE ESTÁ BIEN", Color(0.45, 1.0, 0.5), "bien")
	_make_stop(near, "LO QUE ESTÁ MAL", Color(1.0, 0.35, 0.3), "mal")
	toast("Dos paradas: LO QUE ESTÁ BIEN (lejos) o LO QUE ESTÁ MAL (cerca, con bardo)", UiTheme.ACCENT, 4.0)
	Music.sfx(&"open")
	return true

func _make_stop(xf: Transform3D, text: String, col: Color, choice: String) -> void:
	var e := EscapePoint.new()
	e.label_text = text
	e.color = col
	e.setup(level)
	e.transform = xf
	game.add_child(e)
	e.boarded.connect(func(_s): Progress.set_story("lado_a", choice))
	e.body_entered.connect(func(b):
		if b is Player and choice == "mal" and not GameState.game_over:
			GameState.heat_meter = float(GameState.MAX_HEAT))  # el camino corto se paga
	hud.set_escape(e)
	stops.append(e)
	if game.escape == null:
		game.escape = e
