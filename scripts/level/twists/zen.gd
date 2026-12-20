## Tema 11 · Modo Zen-cillo: moviéndote con pasitos en el beat casi no te ven.
extends LevelTwist

var _was := false

func _physics_process(_delta: float) -> void:
	if not GameState.playing():
		return
	var zen := player.in_rhythm()
	GameState.vision_mult = float(p("rhythm_vision", 0.35)) if zen else 1.0
	if zen and not _was and GameState.combo == 1:
		toast("Pasito en el beat: casi invisible", UiTheme.GREEN, 1.6)
	_was = zen
