## IK del brazo derecho, encima de la animación: lleva el arma a la boca (SMOKE) o la apunta (AIM).
class_name WeaponPose
extends SkeletonModifier3D

enum Mode { NONE, SMOKE, AIM }

const BLEND_SPEED := 7.0
const SMOKE_SLIDE := 1.15  ## cuánto se corre el arma en la mano para que la punta llegue a la boca

var mode: Mode = Mode.NONE
var weapon: MeshInstance3D
var mouth_offset: Vector3          ## desde el hueso Head, en pose de reposo
var ember_local: Vector3           ## punta encendida, en espacio de la malla del arma
var mouth_end_local: Vector3       ## punta que va a la boca

var _pose: Mode = Mode.SMOKE       ## última pose activa (para salir con blend)
var _slide: float = 0.0
var _upper: int
var _fore: int
var _hand: int
var _head: int

func setup(skel: Skeleton3D, weapon_node: MeshInstance3D, p_mouth_offset: Vector3) -> void:
	weapon = weapon_node
	mouth_offset = p_mouth_offset
	_upper = skel.find_bone("mixamorig_RightArm")
	_fore = skel.find_bone("mixamorig_RightForeArm")
	_hand = skel.find_bone("mixamorig_RightHand")
	_head = skel.find_bone("mixamorig_Head")
	influence = 0.0
	# los dos extremos del arma: el más lejano a la mano es la brasa
	var verts: PackedVector3Array = weapon.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in verts:
		if v.length() > ember_local.length():
			ember_local = v
	mouth_end_local = ember_local
	for v in verts:
		if v.distance_to(ember_local) > mouth_end_local.distance_to(ember_local):
			mouth_end_local = v

func ember_position() -> Vector3:
	return weapon.global_transform * ember_local

func mouth_end_position() -> Vector3:
	return weapon.global_transform * mouth_end_local

func _physics_process(delta: float) -> void:
	if mode != Mode.NONE:
		_pose = mode
	influence = move_toward(influence, 0.0 if mode == Mode.NONE else 1.0, BLEND_SPEED * delta)
	_slide = move_toward(_slide, SMOKE_SLIDE if mode == Mode.SMOKE else 0.0, SMOKE_SLIDE * BLEND_SPEED * delta)
	weapon.position = (ember_local - mouth_end_local).normalized() * _slide

func _process_modification_with_delta(_delta: float) -> void:
	var s := get_skeleton()
	if s == null or influence <= 0.0:
		return
	var upper := s.get_bone_global_pose(_upper)
	var fore := s.get_bone_global_pose(_fore)
	var hand := s.get_bone_global_pose(_hand)
	var head := s.get_bone_global_pose(_head)
	var axis_local := (ember_local - mouth_end_local).normalized()

	# dirección del arma (boca -> brasa); el personaje mira a +Z y su derecha es -X
	var dir := Vector3(-0.1, 0.05, 1.0).normalized()
	if _pose == Mode.SMOKE:
		dir = Vector3(-0.35, -0.2, 1.0).normalized()
	var hand_basis := Basis(Quaternion((hand.basis * axis_local).normalized(), dir)) * hand.basis
	var target := upper.origin + Vector3(0.35, -0.5, 1.8)
	if _pose == Mode.SMOKE:
		var mouth := head * mouth_offset
		target = mouth - hand_basis * (mouth_end_local * weapon.scale.x + weapon.position)

	# IK analítico de dos huesos, con el codo hacia abajo y afuera
	var a := upper.origin.distance_to(fore.origin)
	var b := fore.origin.distance_to(hand.origin)
	var to := target - upper.origin
	var d := clampf(to.length(), absf(a - b) + 0.01, a + b - 0.01)
	var n := to.normalized()
	target = upper.origin + n * d
	var pole := Vector3(-0.6, -1.0, 0.0)
	pole = (pole - n * pole.dot(n)).normalized()
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var elbow := upper.origin + n * along + pole * sqrt(maxf(a * a - along * along, 0.0))

	var q1 := Basis(Quaternion((fore.origin - upper.origin).normalized(), (elbow - upper.origin).normalized()))
	var fore_dir := (q1 * (hand.origin - fore.origin)).normalized()
	var q2 := Basis(Quaternion(fore_dir, (target - elbow).normalized()))
	s.set_bone_global_pose(_upper, Transform3D(q1 * upper.basis, upper.origin))
	s.set_bone_global_pose(_fore, Transform3D(q2 * q1 * fore.basis, elbow))
	s.set_bone_global_pose(_hand, Transform3D(hand_basis, target))
