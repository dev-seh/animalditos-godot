## Nube de humo: tapa la visión y esconde al jugador que esté adentro.
## Las de la bola además ahogan (una vez) a cada poli que tocan y frenan patrulleros.
class_name SmokeCloud
extends Area3D

const LAYER := 16  ## capa física 5 "smoke"; la miran los raycasts de visión

@export var radius: float = 2.8
@export var duration: float = 4.0
@export var stun_time: float = 3.0
@export var stuns: bool = true      ## false = solo humo para esconderse (rastro del chorro)
@export var particles: int = 48
var on_beat: bool = false           ## la tiró una bola en el beat (a los jefes sólo les hace daño así)

var _age: float = 0.0
var _affected := {}

func _ready() -> void:
	add_to_group("smoke_clouds")
	collision_layer = LAYER
	collision_mask = 0
	monitoring = false
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = radius
	cs.shape = sh
	add_child(cs)
	var fx := SmokeFx.make(particles, 1.4, radius, radius * 0.65, 0.5)
	fx.explosiveness = 0.2
	add_child(fx)
	# deja de emitir un poco antes para que se disipe en vez de cortarse
	get_tree().create_timer(duration - 0.6, false).timeout.connect(fx.set_emitting.bind(false))

func _physics_process(delta: float) -> void:
	_age += delta
	if _age < duration and stuns:
		for c in get_tree().get_nodes_in_group("cops"):
			if _touches(c, 0.4):
				(c as Cop).stun(stun_time, on_beat)
		for c in get_tree().get_nodes_in_group("patrol_cars"):
			if _touches(c, 1.5):
				(c as PatrolCar).blind(stun_time)
	elif _age >= duration:
		collision_layer = 0
		if _age > duration + 1.0:
			queue_free()

## ¿El punto está dentro de la nube mientras sigue activa?
func contains(p: Vector3) -> bool:
	if _age >= duration:
		return false
	var d := p - global_position
	return Vector2(d.x, d.z).length() < radius * 0.85

func _touches(n: Node3D, extra: float) -> bool:
	var id := n.get_instance_id()
	if _affected.has(id):
		return false
	var d := n.global_position - global_position
	if Vector2(d.x, d.z).length() > radius + extra:
		return false
	_affected[id] = true
	return true
