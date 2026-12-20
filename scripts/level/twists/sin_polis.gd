## Tema 10 · Piú Avanti (el portal): no hay polis. Caés flotando entre dos mundos: cada pasito te hace volar,
## y en cada compás aparecen aros adelante tuyo. Encadenarlos da envión y sube el color.
extends LevelTwist

const RINGS := 4
const SCALE := [0, 2, 4, 7, 9, 12, 14, 16]   ## pentatónica: los aros siempre suenan bien con el tema

class Ring:
	var node: MeshInstance3D
	var beat: int

var rings: Array[Ring] = []
var streak := 0
var best := 0
var _mesh: TorusMesh

func prepare() -> void:
	player.gravity_mult = float(p("gravity", 0.4))
	player.hop_on_beat = float(p("hop", 5.5))
	player.regen_mult = 2.0
	_mesh = TorusMesh.new()
	_mesh.inner_radius = 2.0
	_mesh.outer_radius = 2.3

func on_bar(n: int) -> void:
	var now := n * Music.BEATS_PER_BAR
	for r: Ring in rings.duplicate():
		if now - r.beat >= Music.BEATS_PER_BAR:
			rings.erase(r)
			r.node.queue_free()
			streak = 0
	var dir := _direction()
	var gap := player.stats.sprint_speed * Music.period
	for i in RINGS:
		var at := player.global_position + dir * gap * (i + 1.2)
		if not level.contains(at, 3.0):
			break
		_make(Vector3(at.x, LevelBuilder.STREET_Y + 1.6 + 0.9 * sin(i * 1.2), at.z), dir, now + i + 1)

## Hacia donde vas, corrido de a poco hacia el cogollo más cercano: los aros son el camino.
func _direction() -> Vector3:
	var dir := Vector3(player.velocity.x, 0, player.velocity.z)
	if dir.length() < 1.0:
		dir = player.visual.global_basis.z
	dir.y = 0.0
	var a := atan2(dir.x, dir.z)
	var near: Cogollo = null
	for c in director.active():
		if near == null or c.global_position.distance_to(player.global_position) < near.global_position.distance_to(player.global_position):
			near = c
	if near:
		var to := near.global_position - player.global_position
		a = lerp_angle(a, atan2(to.x, to.z), 0.65)
	return Vector3(sin(a), 0, cos(a))

func _make(at: Vector3, dir: Vector3, beat: int) -> void:
	var r := Ring.new()
	r.beat = beat
	r.node = MeshInstance3D.new()
	r.node.mesh = _mesh
	r.node.material_override = WorldSkin.mat(&"holo")
	r.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.node.transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)) * Basis(Vector3.RIGHT, PI * 0.5), at)
	game.add_child(r.node)
	rings.append(r)

func _physics_process(_delta: float) -> void:
	if not GameState.playing():
		return
	for r: Ring in rings.duplicate():
		var d := r.node.global_position - player.global_position
		if Vector2(d.x, d.z).length() < 2.2:
			rings.erase(r)
			r.node.queue_free()
			_passed()

func _passed() -> void:
	streak += 1
	best = maxi(best, streak)
	player.boost_left = maxf(player.boost_left, Music.period * 2.0)
	GameState.register_rhythm(Music.Hit.GOOD, Music.nearest_beat(), 0.0)
	Music.sfx(&"pickup", pow(1.0595, SCALE[streak % SCALE.size()]), -4.0)
	skin.wave(player.global_position, Color.from_hsv(fposmod(streak * 0.11, 1.0), 0.8, 1.0), 28.0)
	if streak % 4 == 0:
		toast("AROS x%d" % streak, Color.from_hsv(fposmod(streak * 0.07, 1.0), 0.5, 1.0), 1.0)
		story.fire("rings")

func overtime_text() -> String:
	return "Se terminó el tema... pero el viaje sigue"

func win_text() -> String:
	return "Cruzaron del todo. Mejor cadena de aros: x%d" % best
