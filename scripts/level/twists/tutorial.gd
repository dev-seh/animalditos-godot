## Tema 1 · Temporada de Caza: modo base, con consejos al ritmo en los primeros compases.
extends LevelTwist

const TIPS := [
	[1, "Apretá SPRINT justo en el beat: pasito + combo, sin cansarte"],
	[4, "Mirá a los polis: arrancan fuerte en cada beat. Cruzá cuando aflojan"],
	[8, "Fumá (Ctrl) para cargar humo. La bola en el beat sale más grande"],
	[12, "Agarrar un cogollo en el beat también suma combo"],
]

func on_bar(n: int) -> void:
	for t in TIPS:
		if n == t[0] + _first_bar():
			toast(t[1], UiTheme.ACCENT, 3.2)

var _start_bar := -1

func on_start() -> void:
	_start_bar = Music.nearest_beat() / Music.BEATS_PER_BAR

func _first_bar() -> int:
	return _start_bar
