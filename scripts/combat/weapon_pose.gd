## Cómo se agarra el churro gigante, siempre a dos manos.
## El churro va siempre apoyado en la palma, a lo largo de los nudillos (los puños se arman en tools/build_character.gd).
##  CARRY: como la espada del pack: la dirección sale del clip (meta hold_axis, tools/build_anims.gd).
##  SMOKE: la punta a la boca.  SPRAY: apuntando adelante (el chorro sale de la brasa).
##  spit(): sacudida de cabeza y pecho al escupir una bola (sale de la boca), encima de cualquier modo.
class_name WeaponPose
extends SkeletonModifier3D

enum Mode { CARRY, SMOKE, SPRAY }

const BLEND_SPEED := 7.0
const PALM := Vector3(0.0, 0.45, 0.35)  ## eje del churro dentro del puño, en largos de antebrazo (ver _make_fist)
## Dónde agarra cada mano (x = derecha, y = izquierda), en fracción del largo desde la boca.
const GRIP_CARRY := Vector2(0.22, 0.09)
const GRIP_SMOKE := Vector2(0.12, 0.27)
const GRIP_SPRAY := Vector2(0.12, 0.3)
## Apuntando: muñeca derecha respecto del hombro (derecha, arriba, adelante; en anchos de hombros) y dirección del churro
const SPRAY_HAND := Vector3(-0.35, -0.9, 0.7)
const SPRAY_DIR := Vector3(0.05, 0.12, 1.0)
const SPIT_TIME := 0.32
const SPIT_ANGLES := {"mixamorig_Spine2": 0.18, "mixamorig_Neck": 0.2, "mixamorig_Head": 0.25}

var mode: Mode = Mode.CARRY
var weapon: MeshInstance3D
var mouth_offset: Vector3          ## desde el hueso Head, en pose de reposo
var ember_local: Vector3           ## punta encendida, en espacio de la malla del arma
var mouth_end_local: Vector3       ## punta que va a la boca

var _w_smoke := 0.0
var _w_spray := 0.0
var _spit_t := 0.0                 ## tiempo restante de la sacudida
var _scale := 1.0
var _hold_axis := Vector3.RIGHT    ## dirección boca -> brasa en espacio de la mano derecha del clip
var _r := {}                       ## huesos del brazo derecho: upper, fore, hand
var _l := {}
var _head: int
var _spit_bones: Array[int] = []

## Engancha el arma de `stats` a la mano y le agrega la pose. Lo usan el jugador y tools/anim_sheet.gd.
static func attach(skel: Skeleton3D, stats) -> WeaponPose:
	if stats.weapon_mesh == null:
		return null
	if skel == null or skel.find_bone(stats.weapon_bone) < 0:
		push_warning("No encuentro el hueso del arma: %s" % stats.weapon_bone)
		return null
	var att := BoneAttachment3D.new()
	att.name = "WeaponSlot"
	att.bone_name = stats.weapon_bone
	skel.add_child(att)
	var mi := MeshInstance3D.new()
	mi.name = "Weapon"
	mi.mesh = stats.weapon_mesh
	mi.scale = Vector3.ONE * stats.weapon_scale
	att.add_child(mi)
	var pose := WeaponPose.new()
	skel.add_child(pose)
	pose.setup(skel, mi, stats.mouth_offset)
	return pose

func setup(skel: Skeleton3D, weapon_node: MeshInstance3D, p_mouth_offset: Vector3) -> void:
	weapon = weapon_node
	mouth_offset = p_mouth_offset
	_scale = weapon.scale.x
	for side in ["Right", "Left"]:
		var d := {"upper": skel.find_bone("mixamorig_%sArm" % side),
			"fore": skel.find_bone("mixamorig_%sForeArm" % side), "hand": skel.find_bone("mixamorig_%sHand" % side)}
		if side == "Right": _r = d
		else: _l = d
	_head = skel.find_bone("mixamorig_Head")
	for b in SPIT_ANGLES:
		_spit_bones.append(skel.find_bone(b))
	influence = 1.0
	# los dos extremos del arma (el más lejano a la mano es la brasa), por el centro de cada punta
	var verts: PackedVector3Array = weapon.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in verts:
		if v.length() > ember_local.length():
			ember_local = v
	mouth_end_local = ember_local
	for v in verts:
		if v.distance_to(ember_local) > mouth_end_local.distance_to(ember_local):
			mouth_end_local = v
	var axis := ember_local - mouth_end_local
	var sums := [Vector3.ZERO, Vector3.ZERO]
	var counts := [0, 0]
	for v in verts:
		var t := (v - mouth_end_local).dot(axis) / axis.length_squared()
		if t > 0.1 and t < 0.9:
			continue  # los anillos del medio no cuentan
		var e := 0 if t < 0.5 else 1
		sums[e] += v
		counts[e] += 1
	mouth_end_local = sums[0] / counts[0]
	ember_local = sums[1] / counts[1]

## Agarre de la animación que se está por reproducir.
func set_hold(anim: Animation) -> void:
	if anim and anim.has_meta(&"hold_axis"):
		_hold_axis = anim.get_meta(&"hold_axis")

func spit() -> void:
	_spit_t = SPIT_TIME

func ember_position() -> Vector3:
	return weapon.global_transform * ember_local

func mouth_end_position() -> Vector3:
	return weapon.global_transform * mouth_end_local

## La boca del personaje (de ahí salen las bolas).
func mouth_position() -> Vector3:
	var s := get_skeleton()
	return s.global_transform * (s.get_bone_global_pose(_head) * mouth_offset)

func _physics_process(delta: float) -> void:
	_w_smoke = move_toward(_w_smoke, 1.0 if mode == Mode.SMOKE else 0.0, BLEND_SPEED * delta)
	_w_spray = move_toward(_w_spray, 1.0 if mode == Mode.SPRAY else 0.0, BLEND_SPEED * delta)
	_spit_t = maxf(_spit_t - delta, 0.0)

func _axis_local() -> Vector3:
	return (ember_local - mouth_end_local).normalized()

func _process_modification_with_delta(_delta: float) -> void:
	var s := get_skeleton()
	if s == null:
		return
	if _spit_t > 0.0:
		_apply_spit(s)
	var hand := s.get_bone_global_pose(_r.hand)
	var left := s.get_bone_global_pose(_l.hand)
	var palm := PALM * s.get_bone_global_pose(_r.fore).origin.distance_to(hand.origin)
	var length := mouth_end_local.distance_to(ember_local) * _scale
	var w := clampf(_w_smoke + _w_spray, 0.0, 1.0)  # 0 = espada, 1 = fumando / tirando el chorro
	var mix := _w_spray / maxf(_w_smoke + _w_spray, 0.001)
	var grip := GRIP_CARRY.lerp(GRIP_SMOKE.lerp(GRIP_SPRAY, mix), w)

	# el churro en el puño derecho: siempre sobre los nudillos (+X), más o menos corrido
	var in_hand := Basis(Quaternion(_axis_local(), Vector3.RIGHT)).scaled(Vector3.ONE * _scale)
	weapon.transform = Transform3D(in_hand, palm - Vector3.RIGHT * length * grip.x - in_hand * mouth_end_local)

	# CARRY: el puño del clip, girado lo justo para que el churro apunte como la espada
	var c_basis := _aim_basis(hand.basis, Vector3.RIGHT, (hand.basis * _hold_axis).normalized())
	var q := c_basis.get_rotation_quaternion()
	var target := hand.origin
	if w > 0.0:
		# marco de los hombros: derecha (-X en reposo), arriba, adelante (+Z)
		var shoulder_r := s.get_bone_global_pose(_r.upper).origin
		var right := shoulder_r - s.get_bone_global_pose(_l.upper).origin
		var unit := right.length()
		right = Vector3(right.x, 0.0, right.z).normalized()
		var fwd := Vector3.UP.cross(right).normalized()
		# SMOKE: la boca del arma a la boca
		var m_dir := Vector3(-0.35, -0.2, 1.0).normalized()
		var m_basis := _aim_basis(hand.basis, Vector3.RIGHT, m_dir)
		var m_target := s.get_bone_global_pose(_head) * mouth_offset + m_dir * length * grip.x - m_basis * palm
		# SPRAY: a la altura de la cadera, apuntando adelante
		var p_basis := _aim_basis(hand.basis, Vector3.RIGHT, SPRAY_DIR.normalized())
		var p_target := shoulder_r + (right * SPRAY_HAND.x + Vector3.UP * SPRAY_HAND.y + fwd * SPRAY_HAND.z) * unit
		q = q.slerp(m_basis.get_rotation_quaternion().slerp(p_basis.get_rotation_quaternion(), mix), w)
		target = target.lerp(m_target.lerp(p_target, mix), w)
	_two_bone_ik(s, _r, target, Basis(q), Vector3(-0.6, -1.0, -0.2), w)

	# el puño izquierdo, cerrado sobre el churro (en la izquierda los nudillos van para -X)
	var held := s.get_bone_global_pose(_r.hand) * weapon.transform
	var dir := (held.basis * _axis_local()).normalized()
	var l_basis := _aim_basis(left.basis, Vector3.LEFT, dir)
	var point := held * mouth_end_local.lerp(ember_local, grip.y)
	_two_bone_ik(s, _l, point - l_basis * palm, l_basis, Vector3(0.6, -1.0, -0.2), 0.0)

## Base de la mano girada para que el eje del arma (boca -> brasa) apunte a `dir`.
func _aim_basis(hand_basis: Basis, axis_local: Vector3, dir: Vector3) -> Basis:
	return Basis(Quaternion((hand_basis * axis_local).normalized(), dir)) * hand_basis

## Escupitajo: la cabeza y el pecho van para adelante de golpe y vuelven.
func _apply_spit(s: Skeleton3D) -> void:
	var k := 1.0 - _spit_t / SPIT_TIME
	var e := sin(minf(k * 4.0, 1.0) * PI * 0.5) * (1.0 - k) * 1.3  # sube rápido, baja despacio
	var shoulder_r := s.get_bone_global_pose(_r.upper).origin
	var shoulder_l := s.get_bone_global_pose(_l.upper).origin
	var left := (shoulder_l - shoulder_r).normalized()  # girar sobre este eje inclina hacia adelante
	var i := 0
	for b in SPIT_ANGLES:
		var bone: int = _spit_bones[i]
		i += 1
		if bone < 0:
			continue
		var g := s.get_bone_global_pose(bone)
		s.set_bone_global_pose(bone, Transform3D(Basis(left, float(SPIT_ANGLES[b]) * e) * g.basis, g.origin))

## IK analítico de dos huesos. El codo queda del lado que tiene en el clip y va pasando a `pole` según `pole_weight`.
func _two_bone_ik(s: Skeleton3D, arm: Dictionary, target: Vector3, hand_basis: Basis, pole: Vector3, pole_weight: float) -> void:
	var upper := s.get_bone_global_pose(arm.upper)
	var fore := s.get_bone_global_pose(arm.fore)
	var hand := s.get_bone_global_pose(arm.hand)
	var a := upper.origin.distance_to(fore.origin)
	var b := fore.origin.distance_to(hand.origin)
	var to := target - upper.origin
	var d := clampf(to.length(), absf(a - b) + 0.01, a + b - 0.01)
	var n := to.normalized()
	target = upper.origin + n * d
	var bend := fore.origin - (upper.origin + hand.origin) * 0.5
	bend -= n * bend.dot(n)
	pole = (pole - n * pole.dot(n)).normalized()
	if bend.length() > a * 0.05:
		pole = bend.normalized().slerp(pole, pole_weight)
	var along := (a * a - b * b + d * d) / (2.0 * d)
	var elbow := upper.origin + n * along + pole * sqrt(maxf(a * a - along * along, 0.0))

	var q1 := Basis(Quaternion((fore.origin - upper.origin).normalized(), (elbow - upper.origin).normalized()))
	var fore_dir := (q1 * (hand.origin - fore.origin)).normalized()
	var q2 := Basis(Quaternion(fore_dir, (target - elbow).normalized()))
	s.set_bone_global_pose(arm.upper, Transform3D(q1 * upper.basis, upper.origin))
	s.set_bone_global_pose(arm.fore, Transform3D(q2 * q1 * fore.basis, elbow))
	s.set_bone_global_pose(arm.hand, Transform3D(hand_basis, target))
