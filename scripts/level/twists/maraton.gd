## Tema 16 · 1MG: barrio gigante (blocks en levels.json); el aguante se recupera mucho más rápido.
extends LevelTwist

func prepare() -> void:
	player.regen_mult = float(p("regen", 1.6))
