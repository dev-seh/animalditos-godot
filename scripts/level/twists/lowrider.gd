## Tema 18 · Lowrider: cada pasito en el beat te hace rebotar como un lowrider. Más patrulleros (cars).
extends LevelTwist

func prepare() -> void:
	player.hop_on_beat = float(p("hop", 6.5))
