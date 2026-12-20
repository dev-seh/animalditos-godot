## Parada de colectivo de escape: quedate cerca `wait_time` segundos sin que te agarren y llega el bondi.
class_name EscapePoint
extends Area3D

signal progress_changed(value: float)  ## 0..1, -1 = afuera
signal boarded(stop: EscapePoint)      ## llegó el bondi a ESTA parada (antes de terminar la partida)

var label_text: String = "PARADA"
var is_home: bool = false     ## Lowrider / El Tiempo Pasa: se llega a casa, no hay bondi
var area_size := Vector3(7, 3, 6)
var color: Color = Color(1.0, 0.85, 0.2)

@export var wait_time: float = 3.0
@export var cop_block_distance: float = 6.0  ## con un poli persiguiendo a esta distancia, no sube el contador

var progress: float = 0.0
var _inside: Player
var _level: LevelBuilder

func setup(level: LevelBuilder) -> void:
	_level = level

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitorable = false
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = area_size
	cs.shape = box
	cs.position = Vector3(0, 1.5, 0.5)
	add_child(cs)
	_add_beacon()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _on_body_entered(b: Node3D) -> void:
	if b is Player:
		_inside = b

func _on_body_exited(b: Node3D) -> void:
	if b == _inside:
		_inside = null
		progress = 0.0
		progress_changed.emit(-1.0)

func _add_beacon() -> void:
	var m := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.9
	cyl.bottom_radius = 0.9
	cyl.height = 60.0
	m.mesh = cyl
	m.position = Vector3(0, 30, -1)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color, 0.28)
	m.material_override = mat
	add_child(m)
	var label := Label3D.new()
	label.text = label_text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 96
	label.outline_size = 18
	label.modulate = color.lightened(0.1)
	label.position = Vector3(0, 5, 0)
	add_child(label)

func _physics_process(delta: float) -> void:
	if _inside == null or GameState.game_over:
		return
	if _cop_chasing_near():
		progress = maxf(progress - delta * 0.5, 0.0)
	else:
		progress += delta / wait_time
	progress_changed.emit(progress)
	if progress >= 1.0:
		_bus_arrives()

func _cop_chasing_near() -> bool:
	for c in get_tree().get_nodes_in_group("cops"):
		var cop := c as Cop
		if cop and cop.state == Cop.State.CHASE and cop.global_position.distance_to(global_position) < cop_block_distance:
			return true
	return false

func _bus_arrives() -> void:
	boarded.emit(self)
	GameState.escape()
	if _level == null or is_home:
		return
	# el bondi entra desde un costado y frena en la parada
	var bus := _level.spawn_prop(get_parent(), "Bus", Vector3.ZERO, 0.0, 1.0, 0.0)
	if bus == null:
		return
	var right := global_transform.basis.x
	var stop_pos := global_position + global_transform.basis.z * 3.5
	bus.global_position = stop_pos - right * 50.0
	bus.look_at(stop_pos + right, Vector3.UP)
	bus.rotate_object_local(Vector3.UP, PI * 0.5)  # el modelo está a lo largo de X
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(bus, "global_position", stop_pos, 2.2)
	if _inside:
		var p := _inside
		tw.tween_callback(func(): p.visible = false)
