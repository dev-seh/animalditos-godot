## Tema 11 · Modo Zen-cillo: con pasitos en el beat casi no te ven, y el mundo se aclara: los colores se abren.
## Fuera del ritmo todo se vela un poco.
extends LevelTwist

var _was := false
var zen_time := 0.0

func _physics_process(delta: float) -> void:
	if not GameState.playing():
		return
	var zen := player.in_rhythm()
	GameState.vision_mult = float(p("rhythm_vision", 0.35)) if zen else 1.0
	zen_time = minf(zen_time + delta, 4.0) if zen else maxf(zen_time - delta * 2.0, 0.0)
	var k := zen_time / 4.0
	skin.glow_mult = lerpf(0.65, 1.35, k)
	skin.saturation = lerpf(0.75, 1.2, k)
	if zen and not _was and GameState.combo == 1:
		toast("Casi invisible", UiTheme.GREEN, 1.2)
	if k >= 1.0:
		story.fire("zen")
	_was = zen

func on_bar(_n: int) -> void:
	if zen_time > 3.0:
		skin.wave(player.global_position, Color(0.5, 1.0, 0.85), 14.0, 0.8)
