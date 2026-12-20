## Zona donde el jugador queda escondido (arbustos, patios). Los polis lo ven a mucha menos distancia.
class_name HideZone
extends Area3D

@export var radius: float = 2.5

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2  # jugador
	monitorable = false
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = 3.0
	cs.shape = sh
	cs.position.y = 1.5
	add_child(cs)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _on_body_entered(b: Node3D) -> void:
	if b is Player:
		b.hide_zones += 1

func _on_body_exited(b: Node3D) -> void:
	if b is Player:
		b.hide_zones = maxi(b.hide_zones - 1, 0)
