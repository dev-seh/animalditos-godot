## Tema 3 · Galletita Tropicana: salen de a tres. Juntarlos seguidos sube el tono y arma la galletita:
## completar las tres te da un envión de 8 beats.
extends LevelTwist

var _last_beat := -1000
var chain := 0        ## eslabones seguidos (1 = el primero)
var cookies := 0

func prepare() -> void:
	director.collected.connect(_on_collected)

func _on_collected(_count: int, _total: int, _c: Cogollo, hit: int) -> void:
	var b := Music.nearest_beat()
	chain = chain + 1 if b - _last_beat <= int(p("chain_beats", 8)) else 1
	_last_beat = b
	Music.sfx(&"pickup", 1.0 + 0.19 * ((chain - 1) % 3))
	if hit != Music.Hit.MISS and chain > 1:
		GameState.register_rhythm(hit, b + 1, 0.0)  # cadena en el beat: combo doble
	if chain % 3 == 0:
		cookies += 1
		player.stamina = player.stats.max_stamina
		player.boost_left = Music.period * 8.0
		feel.hit(Feel.Tier.MEDIUM, UiTheme.ACCENT)
		skin.wave(player.global_position, UiTheme.ACCENT)
		toast("¡GALLETITA COMPLETA x%d!" % cookies, UiTheme.ACCENT, 1.8)
		story.fire("cookie")
	elif chain > 1:
		toast("CADENA x%d" % chain, UiTheme.GREEN, 1.0)
