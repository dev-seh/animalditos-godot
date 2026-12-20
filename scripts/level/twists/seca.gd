## Tema 12 · La Cosa Verde Seca: los cogollos se secan si tardás; cuando uno se seca sale otro lejos.
extends LevelTwist

func prepare() -> void:
	director.dry_beats = int(p("dry_beats", 24))
	director.dried.connect(func(_c): toast("Se secó uno... salió otro", Color(0.85, 0.6, 0.3), 1.8))
