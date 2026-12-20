## Tema 13 · El que Adivina: un laberinto de código. Los polis son programas: marcan en el piso adónde van y
## sólo cambian de destino en el compás. Pasarles cerca sin que te vean = ADIVINASTE. A mitad del tema
## el laberinto abre sus atajos.
extends LevelTwist

const NEAR := 6.5
var guessed := 0
var _cooldown := {}     ## poli -> compases hasta poder contarlo de nuevo
var _opened := false

func on_bar(_n: int) -> void:
	for c in _cooldown.keys():
		_cooldown[c] -= 1
		if _cooldown[c] <= 0:
			_cooldown.erase(c)
	for c in get_tree().get_nodes_in_group("cops"):
		var cop := c as Cop
		cop.telegraph = true
		cop.retarget()
	if not _opened and Music.progress() > float(p("open_at", 0.5)):
		_opened = true
		_open_gates()

func _open_gates() -> void:
	var where := level.open_gates()
	if where.is_empty():
		return
	for w in where:
		skin.wave(w, UiTheme.ACCENT, 30.0)
	feel.hit(Feel.Tier.BIG, UiTheme.ACCENT)
	Music.sfx(&"open")
	toast("¡Se abrieron los atajos!", UiTheme.ACCENT, 2.6)
	story.fire("gates")

func _physics_process(_delta: float) -> void:
	if not GameState.playing() or player.velocity.length() < 3.0:
		return
	for c in get_tree().get_nodes_in_group("cops"):
		var cop := c as Cop
		if cop.state == Cop.State.PATROL and not _cooldown.has(cop.get_instance_id()) and cop.global_position.distance_to(player.global_position) < NEAR:
			_cooldown[cop.get_instance_id()] = 6
			guessed += 1
			player.stamina = player.stats.max_stamina
			GameState.register_rhythm(Music.Hit.GOOD, Music.nearest_beat(), 0.0)
			feel.hit(Feel.Tier.MEDIUM, UiTheme.CYAN)
			Music.sfx(&"dodge", 1.2)
			toast("¡ADIVINASTE! x%d" % guessed, UiTheme.CYAN, 1.4)
			story.fire("guessed")
