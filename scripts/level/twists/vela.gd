## Tema 15 · El Velón: la única luz de verdad en el vacío digital. Alumbra (y te delata): con mucha llama te ven
## de lejos, casi apagada no te ven pero tampoco ves. Los velones de repuesto son los descansos.
extends LevelTwist

const FLAME := Color(1.0, 0.7, 0.35)
var light: OmniLight3D
var candle: float = 1.0   ## 1 = recién prendido, 0 = apagado
var spares: Array[Node3D] = []
var _cold := {}           ## repuesto usado -> compases que le faltan

func prepare() -> void:
	light = OmniLight3D.new()
	light.light_color = FLAME
	light.position = Vector3(0, 2.4, 0)
	light.shadow_enabled = false
	player.add_child(light)
	skin.glow_mult = float(p("glow", 0.3))
	director.collected.connect(func(_n, _t, _c, _h): refill(float(p("refill", 0.3))))
	_apply()

## Los repuestos necesitan el navmesh: se ponen en el ¡YA!.
func on_start() -> void:
	var n := int(p("spares", 5))
	var he := level.half_extent() * 0.62
	for i in n:
		var a := i * TAU / n
		spares.append(_make_spare(director.snap_to_street(Vector3(sin(a) * he.x, 0, cos(a) * he.y))))

func _make_spare(at: Vector3) -> Node3D:
	var n := Node3D.new()
	var wax := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.42
	cyl.height = 1.3
	wax.mesh = cyl
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.95, 0.88, 0.72)
	m.emission_enabled = true
	m.emission = FLAME
	m.emission_energy_multiplier = 0.4
	wax.material_override = m
	wax.position.y = 0.65
	n.add_child(wax)
	var fire := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.18
	s.height = 0.6
	fire.mesh = s
	fire.material_override = flat(Color(1.0, 0.8, 0.4, 0.95))
	fire.position.y = 1.6
	n.add_child(fire)
	var l := OmniLight3D.new()
	l.light_color = FLAME
	l.light_energy = 1.6
	l.omni_range = 8.0
	l.position.y = 2.0
	n.add_child(l)
	n.position = at
	game.add_child(n)
	return n

func refill(amount: float) -> void:
	candle = minf(candle + amount, 1.0)

func on_bar(_n: int) -> void:
	for s in _cold.keys():
		_cold[s] -= 1
		if _cold[s] <= 0:
			_cold.erase(s)
			s.visible = true

func _physics_process(delta: float) -> void:
	if not GameState.playing():
		return
	candle = maxf(candle - delta / float(p("burn_seconds", 40.0)), 0.0)
	if candle < 0.15:
		story.fire("dim")
	for s in spares:
		if not _cold.has(s) and s.global_position.distance_to(player.global_position) < 1.9:
			_cold[s] = int(p("spare_bars", 16))
			s.visible = false
			refill(1.0)
			GameState.heat_meter = maxf(GameState.heat_meter - 0.5, 0.0)
			feel.hit(Feel.Tier.MEDIUM, FLAME)
			Music.sfx(&"flow", 0.8)
			skin.wave(player.global_position, FLAME, 20.0)
			toast("Velón nuevo", FLAME, 1.4)
			story.fire("spare")
	_apply()
	GameState.vision_mult = vision_for(candle)

static func vision_for(c: float) -> float:
	return lerpf(0.45, 1.3, c)

func _apply() -> void:
	var flicker := 1.0 + 0.08 * sin(Time.get_ticks_msec() * 0.02) + 0.2 * Music.beat_pulse()
	light.light_energy = lerpf(0.5, 3.2, candle) * flicker
	light.omni_range = lerpf(5.0, 17.0, candle)
