## Tema 13 · El que Adivina: los polis marcan en el piso adónde van y sólo cambian de destino
## al empezar cada compás. Se puede anticipar su recorrido.
extends LevelTwist

func on_bar(_n: int) -> void:
	for c in get_tree().get_nodes_in_group("cops"):
		var cop := c as Cop
		cop.telegraph = true
		cop.retarget()
