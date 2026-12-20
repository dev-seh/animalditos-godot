## Tema 14 · Alhajas: cada alhaja que cargás te hace más lento y hace que el bardo suba más rápido.
extends LevelTwist

var _base_heat: float

func prepare() -> void:
	_base_heat = config.heat_gain_scale
	director.collected.connect(func(count, _t, _c, _h):
		player.speed_mult = maxf(1.0 - float(p("slow_each", 0.025)) * count, float(p("min_speed", 0.7)))
		GameState.heat_gain_scale = _base_heat * (1.0 + float(p("heat_each", 0.05)) * count))
