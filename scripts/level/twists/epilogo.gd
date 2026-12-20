## Tema 19 · El Tiempo Pasa (epílogo): sin polis ni apuro. Cada cogollo es un recuerdo de un tema del disco.
extends LevelTwist

func prepare() -> void:
	director.collected.connect(_on_memory)

func _on_memory(count: int, _total: int, _c: Cogollo, _hit: int) -> void:
	var n := clampi(count, 1, LevelConfig.count() - 1)
	var t := LevelConfig.track_info(n)
	toast("Recuerdo: %s" % String(t.get("title", "")), Color(1.0, 0.85, 0.6), 2.4)

func overtime_text() -> String:
	return "El tema terminó, pero el tiempo sigue pasando..."
