## Tema 2 · N.D.S.: de noche te ven poco, salvo cerca de un farol cuando pega el beat.
## El humo apaga los faroles: te armás tu propio camino de sombra.
extends LevelTwist

const DOUSE_RADIUS := 6.5
var _dark: float
var _radius: float
var _boost: float
var _lit := false

func prepare() -> void:
	_dark = float(p("dark_vision", 0.55))
	_radius = float(p("lamp_radius", 9.0))
	_boost = float(p("lamp_boost", 1.1))

func on_beat(_n: int) -> void:
	for c in get_tree().get_nodes_in_group("smoke_clouds"):
		var at: Vector3 = (c as SmokeCloud).global_position
		for i in level.lamp_positions.size():
			var lp := level.lamp_positions[i]
			if level.lamp_on(i) and Vector2(lp.x - at.x, lp.z - at.z).length() < DOUSE_RADIUS:
				level.douse_lamp(i, Music.period * Music.BEATS_PER_BAR * float(p("douse_bars", 12)))
				Music.sfx(&"zap", 0.7)
				feel.hit(Feel.Tier.SMALL)
				toast("¡Farol apagado!", Color(0.6, 0.7, 1.0), 1.2)
				story.fire("lamp_out")

func _physics_process(_delta: float) -> void:
	if not GameState.playing():
		return
	GameState.vision_mult = vision_at(player.global_position, Music.beat_pulse(5.0))
	var lit := GameState.vision_mult > 1.0
	if lit and not _lit:
		skin.tint(Color(1.0, 0.85, 0.5), 0.12)  # tinte, no destello
		story.fire("lit")
	_lit = lit

## Visión de los polis en ese punto: oscuro lejos de los faroles; bajo un farol, en el beat, te ven de lejos.
func vision_at(pos: Vector3, pulse: float) -> float:
	var near := 0.0
	for i in level.lamp_positions.size():
		if not level.lamp_on(i):
			continue
		var lp := level.lamp_positions[i]
		var d := Vector2(lp.x - pos.x, lp.z - pos.z).length()
		near = maxf(near, 1.0 - d / _radius)
	return _dark + near * _boost * (0.4 + 0.6 * pulse)
