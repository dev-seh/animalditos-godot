## Tema 6 · Antivirulana: zonas infectadas aparecen cada pocos compases y crecen con el beat.
## Adentro te frenan y te delatan (los polis te escuchan por radio). El humo no las limpia: hay que rodearlas.
extends LevelTwist

class Zone:
	var node: MeshInstance3D
	var radius: float = 0.5
	var age_bars: int = 0

var zones: Array[Zone] = []

func on_bar(n: int) -> void:
	for z in zones:
		z.age_bars += 1
	# las viejas se van achicando y desaparecen
	for z: Zone in zones.duplicate():
		if z.age_bars > 10:
			zones.erase(z)
			var tw: Tween = z.node.create_tween()
			tw.tween_property(z.node, "scale", Vector3(0.01, 1, 0.01), 0.6)
			tw.tween_callback(z.node.queue_free)
	if n % int(p("every_bars", 2)) == 0 and zones.size() < int(p("max_zones", 6)):
		_spawn()

func on_beat(_n: int) -> void:
	var max_r := float(p("max_radius", 7.0))
	for z in zones:
		if z.age_bars <= 10:
			z.radius = minf(z.radius + 0.35, max_r)
		var s := z.radius * (1.12)
		z.node.scale = Vector3(s, 1, s)
		var tw: Tween = z.node.create_tween()
		tw.tween_property(z.node, "scale", Vector3(z.radius, 1, z.radius), 0.25)

func _spawn() -> void:
	var z := Zone.new()
	z.node = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.25
	z.node.mesh = cyl
	z.node.material_override = flat(Color(0.7, 0.2, 1.0, 0.4))
	z.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(z.node)
	z.node.global_position = random_street_point(player.global_position, 12.0) + Vector3(0, 0.1, 0)
	z.node.scale = Vector3(z.radius, 1, z.radius)
	zones.append(z)

func inside(pos: Vector3) -> bool:
	for z in zones:
		var d := z.node.global_position - pos
		if Vector2(d.x, d.z).length() < z.radius:
			return true
	return false

func _physics_process(_delta: float) -> void:
	if not GameState.playing():
		return
	var infected := inside(player.global_position)
	player.speed_mult = float(p("slow", 0.6)) if infected else 1.0
	if infected:
		GameState.report_seen(player.global_position)  # te delata: sube el bardo y los cercanos vienen a buscar
