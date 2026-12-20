## Tema 12 · La Cosa Verde Seca: un mundo sin color donde todo se seca si tardás. Cada cogollo que rescatás
## devuelve un poco de color, y al final... LLUEVE: los últimos caen todos juntos alrededor tuyo.
extends LevelTwist

const DULL := 0.12
var raining := false
var _rain_from: int

func prepare() -> void:
	director.dry_beats = int(p("dry_beats", 24))
	_rain_from = config.cogollos - config.rain
	director.picker = _pick
	director.dried.connect(_on_dried)
	director.collected.connect(func(n, _t, _c, _h): _recolor(n))
	_recolor(0)

func _on_dried(_c: Cogollo) -> void:
	toast("Se secó uno... salió otro", Color(0.85, 0.6, 0.3), 1.8)
	story.fire("dried")

func _recolor(n: int) -> void:
	if not raining:
		skin.saturation = lerpf(DULL, 0.55, float(n) / maxf(_rain_from, 1))

func _pick(i: int) -> Vector3:
	if i < _rain_from:
		return Vector3.INF
	if not raining:
		_start_rain()
	var k := i - _rain_from
	var a := k * TAU / maxf(config.rain, 1)
	return player.global_position + Vector3(sin(a), 0, cos(a)) * (9.0 + 4.0 * (k % 3))

func _start_rain() -> void:
	raining = true
	director.dry_beats = 0
	skin.saturation = 1.35
	skin.wave(player.global_position, Color(0.3, 1.0, 0.4), 55.0, 1.6)
	feel.hit(Feel.Tier.BIG, Color(0.3, 1.0, 0.4))
	toast("¡LLUEVE!", UiTheme.GREEN, 3.0)
	story.fire("rain")
	var drops := SmokeFx.make(160, 1.4, 0.18, 20.0, 0.0)
	drops.color = Color(0.5, 1.0, 0.55)
	drops.gravity = Vector3(0, -22, 0)
	drops.position.y = 14.0
	player.add_child(drops)
