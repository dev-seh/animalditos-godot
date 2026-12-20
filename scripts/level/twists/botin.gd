## Tema 14 · Alhajas: cada una te hace más lento y más buscado, y cada tercera hace sonar una alarma que llama
## a los que estén cerca. La cámara se te pega a medida que cargás.
extends LevelTwist

const ALARM_RADIUS := 70.0
var _base_heat: float

func prepare() -> void:
	_base_heat = config.heat_gain_scale
	director.collected.connect(_on_gem)

func _on_gem(count: int, total: int, _c: Cogollo, _h: int) -> void:
	player.speed_mult = maxf(1.0 - float(p("slow_each", 0.025)) * count, float(p("min_speed", 0.7)))
	GameState.heat_gain_scale = _base_heat * (1.0 + float(p("heat_each", 0.05)) * count)
	player.squash(Vector3(1.1 + 0.02 * count, 0.9 - 0.02 * count, 1.1 + 0.02 * count), 0.3)
	var k := float(count) / maxf(total, 1)
	cam.set_preset(&"baja", {"distance": lerpf(8.5, 7.0, k), "chase": lerpf(11.0, 9.0, k)}, 0.8)
	if count % int(p("alarm_every", 3)) == 0:
		_alarm()

func _alarm() -> void:
	toast("¡ALARMA!", UiTheme.RED, 1.8)
	Music.sfx(&"caught", 1.8, -6.0)
	feel.hit(Feel.Tier.MEDIUM, UiTheme.RED)
	skin.wave(player.global_position, UiTheme.RED, 45.0, 1.4)
	story.fire("alarm")
	for c in get_tree().get_nodes_in_group("cops"):
		var cop := c as Cop
		if cop.state == Cop.State.PATROL and cop.global_position.distance_to(player.global_position) < ALARM_RADIUS:
			cop.last_seen_pos = player.global_position
			cop._enter(Cop.State.SEARCH)
