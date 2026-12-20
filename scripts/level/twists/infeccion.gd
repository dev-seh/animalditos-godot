## Tema 6 · Antivirulana: el código corrupto nace en el centro del mandala y avanza hacia afuera con el compás.
## Adentro te frena y te delata. El pasito en el beat lo FRIEGA: cada uno achica la mancha hasta limpiarla.
extends LevelTwist

const COLOR := Color(0.75, 0.2, 1.0)
const SCRUB := 2.4         ## radio que limpia cada pasito en el beat

class Zone:
	var node: MeshInstance3D
	var radius: float = 0.5
	var age_bars: int = 0

var zones: Array[Zone] = []
var cleaned := 0
var _was_in := false
var _mesh: CylinderMesh

func prepare() -> void:
	_mesh = CylinderMesh.new()
	_mesh.top_radius = 1.0
	_mesh.bottom_radius = 1.0
	_mesh.height = 0.25
	player.rhythm_hit.connect(_on_rhythm)

func on_bar(n: int) -> void:
	for z: Zone in zones.duplicate():
		z.age_bars += 1
		if z.age_bars > 14:  # las viejas se apagan solas
			_remove(z)
	if n % int(p("every_bars", 2)) == 0 and zones.size() < int(p("max_zones", 7)):
		_spawn()

func on_beat(_n: int) -> void:
	var max_r := float(p("max_radius", 7.0))
	for z in zones:
		z.radius = minf(z.radius + 0.3, max_r)
		var s := z.radius * 1.12
		z.node.scale = Vector3(s, 1, s)
		z.node.create_tween().tween_property(z.node, "scale", Vector3(z.radius, 1, z.radius), 0.25)

## Al principio brotan pegadas al centro; a medida que avanza el tema empujan hacia el anillo de afuera.
func spawn_radius() -> float:
	return lerpf(level.radius * 0.3, level.radius * 0.85, Music.progress())

func _spawn() -> void:
	var a := randf() * TAU
	var at := director.snap_to_street(Vector3(sin(a), 0, cos(a)) * spawn_radius())
	if at.distance_to(player.global_position) < 9.0:   # nunca abajo tuyo
		a += PI
		at = director.snap_to_street(Vector3(sin(a), 0, cos(a)) * spawn_radius())
	var z := Zone.new()
	z.node = MeshInstance3D.new()
	z.node.mesh = _mesh
	z.node.material_override = flat(Color(COLOR, 0.45))
	z.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(z.node)
	z.node.global_position = at + Vector3(0, 0.1, 0)
	z.node.scale = Vector3(z.radius, 1, z.radius)
	zones.append(z)

func zone_at(pos: Vector3) -> Zone:
	for z in zones:
		var d := z.node.global_position - pos
		if Vector2(d.x, d.z).length() < z.radius:
			return z
	return null

func inside(pos: Vector3) -> bool:
	return zone_at(pos) != null

func _on_rhythm(hit: int, _e: float) -> void:
	var z := zone_at(player.global_position)
	if hit == Music.Hit.MISS or z == null:
		return
	z.radius -= SCRUB * (1.4 if hit == Music.Hit.PERFECT else 1.0)
	Music.sfx(&"zap", 1.3)
	if z.radius < 1.2:
		cleaned += 1
		_remove(z)
		feel.hit(Feel.Tier.MEDIUM, UiTheme.CYAN)
		skin.wave(player.global_position, UiTheme.CYAN, 22.0)
		player.stamina = player.stats.max_stamina
		toast("¡LIMPITO! x%d" % cleaned, UiTheme.CYAN, 1.4)
		story.fire("cleaned")

func _remove(z: Zone) -> void:
	zones.erase(z)
	var tw := z.node.create_tween()
	tw.tween_property(z.node, "scale", Vector3(0.01, 1, 0.01), 0.35)
	tw.tween_callback(z.node.queue_free)

func _physics_process(_delta: float) -> void:
	if not GameState.playing():
		return
	var infected := inside(player.global_position)
	# en el pasito no te frena: es la forma de salir (y de limpiar)
	player.speed_mult = float(p("slow", 0.6)) if infected and not player.is_dashing() else 1.0
	if infected:
		GameState.report_seen(player.global_position)
		if not _was_in:
			skin.glitch(1.4)
			story.fire("infected")
			toast("¡Fregalo con pasitos en el beat!", COLOR, 1.6)
	_was_in = infected
