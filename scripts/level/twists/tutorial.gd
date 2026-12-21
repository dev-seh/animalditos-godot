## Tema 1 · Temporada de Caza: aprendés jugando. Cada paso espera a que lo HAGAS (no es un cartel con tiempo),
## y la yuta sale de a poco: nadie los primeros 8 compases, después uno, y al final los demás.
extends LevelTwist

const FREE_BARS := 8
const SOLO_BARS := 26
var step := 0
var _steps_done := 0
var _start_bar := 0
var _cop_lesson := false   ## salió el primer poli: se enseña el manotazo en el beat hasta que le zafes
var _dodged := false

func prepare() -> void:
	spawner.cap = 0
	player.rhythm_hit.connect(_on_rhythm)
	player.dodged.connect(func(_c):
		if _cop_lesson and not _dodged:
			_dodged = true
			Music.sfx(&"medal")
			_show())
	GameState.threat.connect(func(_b):
		if spawner.cap != 0 and not _cop_lesson:
			_cop_lesson = true
			_show())

func on_start() -> void:
	_start_bar = Music.nearest_beat() / Music.BEATS_PER_BAR
	_show()

func on_bar(n: int) -> void:
	var k := n - _start_bar
	if k == FREE_BARS:
		spawner.cap = 1
		story.fire("first_cop")
	elif k == SOLO_BARS:
		spawner.cap = -1
		story.fire("more_cops")

func _on_rhythm(hit: int, _e: float) -> void:
	if step == 0 and hit != Music.Hit.MISS:
		_steps_done += 1
		if _steps_done >= 4:
			_next()
		else:
			_show()

func _process(_delta: float) -> void:
	if not GameState.playing():
		return
	if step == 1 and GameState.gear >= 3:
		_next()
	elif step == 2 and player.power >= player.stats.ball_cost * 2.0:
		_next()
	elif step == 3 and not get_tree().get_nodes_in_group("smoke_balls").is_empty():
		_next()

func _next() -> void:
	step += 1
	Music.sfx(&"medal")
	feel.hit(Feel.Tier.MEDIUM, UiTheme.GREEN)
	_show()

func _show() -> void:
	if _cop_lesson and not _dodged:
		hud.task = "¡Anillo rojo! El poli se tira EN EL BEAT: tocá %s justo y le zafás" % UiTheme.key(&"sprint")
		return
	match step:
		0: hud.task = "Tocá %s justo en el beat  (%d/4)" % [UiTheme.key(&"sprint"), _steps_done]
		1: hud.task = "Encadená pasitos en el beat: llegá a MARCHA 3"
		2: hud.task = "Mantené %s para fumar: carga humo" % UiTheme.key(&"smoke")
		3: hud.task = "Tirá una bola de humo con %s" % UiTheme.key(&"shoot")
		_: hud.task = ""
