## Bola de humo: vuela recto y, al pegar en algo o llegar al alcance máximo, deja una nube.
class_name SmokeBall
extends Node3D

const HIT_MASK := 1 | 8  ## mundo + vehículos

@export var speed: float = 17.0
@export var max_range: float = 15.0
@export var hit_radius: float = 1.1

var direction: Vector3 = Vector3.BACK
var on_beat: bool = false  ## tirada en el beat: nube más grande que ahoga más tiempo
const ON_BEAT_RADIUS := 1.35
const ON_BEAT_STUN := 1.5
var _travelled: float = 0.0

static var _mats: Array[StandardMaterial3D] = [null, null]

## Compartido (uno común y uno "en el beat"): así el primer tiro no recompila el shader.
static func ball_material(beat: bool) -> StandardMaterial3D:
	var i := 1 if beat else 0
	if _mats[i] == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.88, 0.93, 0.86)
		if beat:  # en el beat: brilla verde (se ve que pegó al tempo)
			mat.emission_enabled = true
			mat.emission = Color(0.45, 1.0, 0.35)
			mat.emission_energy_multiplier = 1.5
		mat.roughness = 1.0
		_mats[i] = mat
	return _mats[i]

func _ready() -> void:
	add_to_group("smoke_balls")
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.38
	sphere.height = 0.76
	mi.mesh = sphere
	mi.material_override = ball_material(on_beat)
	add_child(mi)
	add_child(SmokeFx.make(24, 0.6, 1.0, 0.25, 0.6))

func _physics_process(delta: float) -> void:
	var from := global_position
	var to := from + direction * speed * delta
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, HIT_MASK))
	if not hit.is_empty():
		_burst(hit.position)
		return
	global_position = to
	_travelled += speed * delta
	for c in get_tree().get_nodes_in_group("cops"):
		var d: Vector3 = (c as Node3D).global_position - to
		if Vector2(d.x, d.z).length() < hit_radius:
			_burst(to)
			return
	if _travelled >= max_range:
		_burst(to)

func _burst(pos: Vector3) -> void:
	var cloud := SmokeCloud.new()
	cloud.position = pos
	if on_beat:
		cloud.radius *= ON_BEAT_RADIUS
		cloud.stun_time *= ON_BEAT_STUN
		cloud.particles = roundi(cloud.particles * 1.5)
		cloud.on_beat = true
	get_parent().add_child(cloud)
	queue_free()
