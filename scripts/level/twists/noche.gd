## Tema 2 · N.D.S.: de noche te ven poco, salvo cerca de un farol cuando pega el beat.
extends LevelTwist

var _dark: float
var _radius: float
var _boost: float

func prepare() -> void:
	_dark = float(p("dark_vision", 0.55))
	_radius = float(p("lamp_radius", 9.0))
	_boost = float(p("lamp_boost", 1.1))

func _physics_process(_delta: float) -> void:
	if not GameState.playing():
		return
	GameState.vision_mult = vision_at(player.global_position, Music.beat_pulse(5.0))

## Visión de los polis en ese punto: oscuro lejos de los faroles; bajo un farol, en el beat, te ven de lejos.
func vision_at(pos: Vector3, pulse: float) -> float:
	var near := 0.0
	for lp in level.lamp_positions:
		var d := Vector2(lp.x - pos.x, lp.z - pos.z).length()
		near = maxf(near, 1.0 - d / _radius)
	return _dark + near * _boost * (0.4 + 0.6 * pulse)
