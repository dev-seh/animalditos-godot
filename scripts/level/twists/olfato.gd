## Tema 8 · Alto Rancio: dejás una estela que se ve en el piso, y los polis la siguen como sabuesos.
## Se corta escondiéndote o metiéndote en humo; una nube sobre la estela borra ese pedazo.
extends LevelTwist

const STEP := 2.6            ## metros entre marcas
const COLOR := Color(0.6, 1.0, 0.3)

class Mark:
	var pos: Vector3
	var age: float = 0.0
	var node: MeshInstance3D

var trail: Array[Mark] = []  ## de la más vieja a la más nueva
var _life: float

func prepare() -> void:
	_life = float(p("life", 14.0))

func drop_mark(pos: Vector3) -> void:
	var m := Mark.new()
	m.pos = pos
	m.node = WorldSkin.make_box(game, &"block:neon", Vector3(0.45, 0.06, 0.45), pos + Vector3(0, 0.08, 0))
	trail.append(m)

func on_bar(n: int) -> void:
	if not player.is_hidden():
		skin.wave(player.global_position, COLOR, 24.0, 0.8)
	if n % int(p("every_bars", 1)) != 0:
		return
	for c in get_tree().get_nodes_in_group("cops"):
		var cop := c as Cop
		if cop.state == Cop.State.CHASE or cop.state == Cop.State.STUNNED:
			continue
		var i := sniff(cop.global_position)
		if i < 0:
			continue
		# avanza por la estela hacia lo más fresco: se ve venir y da tiempo a cortarla
		cop.last_seen_pos = trail[mini(i + 5, trail.size() - 1)].pos
		cop._enter(Cop.State.SEARCH)
		story.fire("sniffed")

## Índice de la marca más fresca que un poli huele desde ahí (-1 = nada).
func sniff(from: Vector3) -> int:
	var r := float(p("radius", 12.0))
	for i in range(trail.size() - 1, -1, -1):
		if trail[i].pos.distance_to(from) < r:
			return i
	return -1

func _physics_process(delta: float) -> void:
	if not GameState.playing():
		return
	if not player.is_hidden() and (trail.is_empty() or trail[-1].pos.distance_to(player.global_position) > STEP):
		drop_mark(Vector3(player.global_position.x, LevelBuilder.STREET_Y, player.global_position.z))
	var clouds := get_tree().get_nodes_in_group("smoke_clouds")
	for m: Mark in trail.duplicate():
		m.age += delta
		var gone := m.age > _life
		for c in clouds:
			if (c as SmokeCloud).contains(m.pos):
				gone = true
				break
		if gone:
			trail.erase(m)
			m.node.queue_free()
		else:
			m.node.scale = Vector3(0.45, 0.06, 0.45) * lerpf(1.0, 0.3, m.age / _life)
