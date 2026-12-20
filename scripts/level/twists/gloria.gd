## Tema 9 · Gloria: cierre del lado A. Arranca con bardo (start_heat) y más yuta; el final depende
## de lo que elegiste en el tema 4.
extends LevelTwist

func on_start() -> void:
	toast("¡Cierre del lado A! Toda la yuta en la calle", UiTheme.RED, 3.0)

func outro_lines() -> PackedStringArray:
	var choice := String(Progress.story.get("lado_a", ""))
	if choice != "" and config.data.has("outro_" + choice):
		return PackedStringArray(config.data["outro_" + choice])
	return config.outro_lines
