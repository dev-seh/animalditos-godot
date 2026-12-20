## Tema 3 · Galletita Tropicana: los cogollos salen de a tres; juntarlos seguidos arma cadena.
extends LevelTwist

var _last_beat := -1000
var _chain := 0

func prepare() -> void:
	director.collected.connect(_on_collected)

func _on_collected(_count: int, _total: int, _c: Cogollo, hit: int) -> void:
	var b := Music.nearest_beat()
	if b - _last_beat <= int(p("chain_beats", 6)):
		_chain += 1
		player.stamina = player.stats.max_stamina
		toast("¡CADENA x%d!" % (_chain + 1), UiTheme.GREEN)
		if hit != Music.Hit.MISS:
			GameState.register_rhythm(hit, b + 1, 0.0)  # cadena en el beat: combo doble
	else:
		_chain = 0
	_last_beat = b
