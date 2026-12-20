## Tema 16 · 1MG: un bucle. Corrés en anillo y cada vuelta el sistema te suma algo: más sirenas en el horizonte
## y más compuertas de láser. Las compuertas laten: abiertas en los beats 1 y 2, cerradas en 3 y 4.
extends LevelTwist

const OPEN_BEATS := 2

class Gate:
	var node: Node3D
	var pos: Vector3
	var half: Vector2
	var hit_beat: int = -100

var gates: Array[Gate] = []
var lap := 0
var _turn := 0.0             ## ángulo acumulado alrededor del centro
var _last_angle := 0.0
var _slow := 0

func prepare() -> void:
	player.regen_mult = float(p("regen", 1.6))
	director.picker = _pick
	_last_angle = _angle()
	for i in 2:
		_add_gate()

## El anillo es alargado: se normaliza para que una vuelta sea pareja.
func _angle() -> float:
	var he := level.half_extent()
	return atan2(player.global_position.x / he.x, player.global_position.z / he.y)

## Punto del recorrido (línea media de la calle) a `k` vueltas del origen.
func loop_point(k: float) -> Vector3:
	var hx := level.blocks_x * level.pitch() * 0.5
	var hz := level.blocks_z * level.pitch() * 0.5
	var y := LevelBuilder.STREET_Y
	var d := fposmod(k, 1.0) * 4.0 * (hx + hz)
	if d < 2.0 * hz:
		return Vector3(hx, y, -hz + d)
	d -= 2.0 * hz
	if d < 2.0 * hx:
		return Vector3(hx - d, y, hz)
	d -= 2.0 * hx
	if d < 2.0 * hz:
		return Vector3(-hx, y, hz - d)
	return Vector3(-hx + d - 2.0 * hz, y, -hz)

func loop_pos(at: Vector3) -> float:
	var best := 0.0
	var best_d := INF
	for i in 96:
		var d := loop_point(i / 96.0).distance_squared_to(at)
		if d < best_d:
			best_d = d
			best = i / 96.0
	return best

## Siempre adelante tuyo: te arman las vueltas. (loop_point avanza con el ángulo decreciendo.)
func _pick(i: int) -> Vector3:
	var dir := 1.0 if _turn >= 0.0 else -1.0
	var ahead := 0.1 + 0.11 * (i % 2)
	return loop_point(loop_pos(player.global_position) - dir * ahead) + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))

func _add_gate() -> void:
	var at := loop_point(0.13 + gates.size() * 0.381966)   # reparto áureo: nunca pegadas
	var side := absf(at.x) > level.blocks_x * level.pitch() * 0.5 - 1.0   # calle larga (norte-sur)
	var w := level.street_width
	var g := Gate.new()
	g.pos = at
	g.half = Vector2(w * 0.5, 0.9) if side else Vector2(0.9, w * 0.5)
	g.node = Node3D.new()
	g.node.position = at
	for h in 3:
		WorldSkin.make_box(g.node, &"block:siren", Vector3(w if side else 0.16, 0.16, 0.16 if side else w), Vector3(0, 0.5 + h * 0.8, 0))
	game.add_child(g.node)
	gates.append(g)

static func gate_open(beat: float) -> bool:
	return fposmod(beat, Music.BEATS_PER_BAR) < OPEN_BEATS

func on_beat(_n: int) -> void:
	_slow = maxi(_slow - 1, 0)

func _physics_process(_delta: float) -> void:
	var open := gate_open(Music.beat_float())
	for g in gates:
		g.node.visible = not open
	if not GameState.playing():
		return
	player.speed_mult = 0.55 if _slow > 0 else 1.0
	for g in gates:
		var d := player.global_position - g.pos
		if absf(d.x) < g.half.x and absf(d.z) < g.half.y and Music.nearest_beat() - g.hit_beat > 4:
			g.hit_beat = Music.nearest_beat()
			_cross(open)
	var a := _angle()
	_turn += wrapf(a - _last_angle, -PI, PI)
	_last_angle = a
	if int(absf(_turn) / TAU) > lap:
		lap += 1
		_on_lap()

func _cross(open: bool) -> void:
	if open:
		GameState.register_rhythm(Music.Hit.GOOD, Music.nearest_beat(), 0.0)
		player.boost_left = maxf(player.boost_left, Music.period * 2.0)
		toast("¡Pasaste!", UiTheme.GREEN, 0.9)
		return
	_slow = 2
	GameState.report_seen(player.global_position)
	feel.hit(Feel.Tier.MEDIUM, UiTheme.RED)
	Music.sfx(&"zap", 0.6)
	story.fire("laser")

func _on_lap() -> void:
	for i in 2:
		_add_gate()
	skin.siren = minf(0.25 + 0.3 * lap, 1.0)
	player.stamina = player.stats.max_stamina
	feel.hit(Feel.Tier.MEDIUM, UiTheme.ACCENT)
	Music.sfx(&"medal")
	toast("VUELTA %d" % (lap + 1), UiTheme.ACCENT, 2.0)
	story.fire("lap_%d" % lap)
