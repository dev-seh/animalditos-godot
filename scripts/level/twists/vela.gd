## Tema 15 · El Velón: llevás un velón que se consume. Alumbra (y te delata): con mucha luz te ven
## de lejos, apagado casi no te ven pero tampoco ves nada. Cada cogollo lo reaviva.
extends LevelTwist

var light: OmniLight3D
var candle: float = 1.0   ## 1 = recién prendido, 0 = apagado

func prepare() -> void:
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.position = Vector3(0, 2.4, 0)
	light.shadow_enabled = false
	player.add_child(light)
	director.collected.connect(func(_n, _t, _c, _h):
		candle = minf(candle + float(p("refill", 0.45)), 1.0)
		toast("El velón se reaviva", Color(1.0, 0.75, 0.4), 1.4))
	_apply()

func _physics_process(delta: float) -> void:
	if not GameState.playing():
		return
	candle = maxf(candle - delta / float(p("burn_seconds", 40.0)), 0.0)
	_apply()
	GameState.vision_mult = vision_for(candle)

static func vision_for(c: float) -> float:
	return lerpf(0.45, 1.3, c)

func _apply() -> void:
	var flicker := 1.0 + 0.08 * sin(Time.get_ticks_msec() * 0.02) + 0.2 * Music.beat_pulse()
	light.light_energy = lerpf(0.2, 3.0, candle) * flicker
	light.omni_range = lerpf(3.0, 16.0, candle)
