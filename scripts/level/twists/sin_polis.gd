## Tema 10 · Piú Avanti (interludio): no hay polis. El cielo cambia de color con el tema y todo late.
extends LevelTwist

var _sky: ProceduralSkyMaterial
var _hue := 0.0

func prepare() -> void:
	var we := game.get_node("WorldEnvironment") as WorldEnvironment
	_sky = we.environment.sky.sky_material as ProceduralSkyMaterial

func _process(delta: float) -> void:
	if _sky == null:
		return
	_hue = fposmod(_hue + delta * 0.03, 1.0)
	var k := Music.beat_pulse(4.0)
	_sky.sky_top_color = Color.from_hsv(_hue, 0.7, 0.5 + 0.3 * k)
	_sky.sky_horizon_color = Color.from_hsv(fposmod(_hue + 0.45, 1.0), 0.6, 0.8 + 0.2 * k)

func overtime_text() -> String:
	return "Se terminó el tema... pero el viaje sigue"
