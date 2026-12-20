## Temas 7 y 17 · Dr. Pepa / Inspector Cobani. La pelea ES el nivel: la parada se abre cuando cae.
## - Sólo le hace daño el humo tirado EN EL BEAT. Cada cosa que juntás te llena el humo: es tu munición.
## - Después de cada golpe se hace glitch, se va a la otra punta y queda protegido unos compases.
## - Cada `radar_bars` compases tira una onda: si te toca sin estar escondido, sabe dónde estás.
extends LevelTwist

const RADAR_SPEED := 26.0
const RED := Color(1.0, 0.12, 0.15)
const BLUE := Color(0.15, 0.3, 1.0)

var boss: Cop
var max_hp: int = 3
var radar := {}          ## onda en curso: {p: Vector3, r: float, hit: bool}
var shield_bars := 0
var cobani := false
var _entered := false
var _start_bar := 0
var _down := false

func prepare() -> void:
	cobani = level.map_type() == &"cobani"
	max_hp = int(p("hp", 3))
	director.collected.connect(_on_ammo)

func _on_ammo(_n: int, _t: int, _c: Cogollo, _h: int) -> void:
	player.power = player.stats.max_power
	toast("Humo lleno: tirale en el beat", UiTheme.GREEN, 1.3)

func on_start() -> void:
	_start_bar = Music.nearest_beat() / Music.BEATS_PER_BAR
	hud.task = "Juntá humo: se acerca %s" % p("name", "EL JEFE")

func on_bar(n: int) -> void:
	if not _entered:
		if n - _start_bar >= int(p("enter_bars", 4)):
			_enter_boss()
		return
	if boss == null or boss.asleep:
		return
	if shield_bars > 0:
		shield_bars -= 1
		if shield_bars == 0:
			_set_shield(false)
	if n % int(p("radar_bars", 2)) == 0:
		_pulse_radar()

func _enter_boss() -> void:
	_entered = true
	boss = spawner.cop_scene.instantiate()
	boss.position = _far_spot()
	game.add_child(boss)
	boss.make_boss(String(p("name", "JEFE")), max_hp, float(p("scale", 1.6)), float(p("speed", 1.1)))
	boss.defeated.connect(_on_defeated)
	boss.hurt.connect(_on_hurt)
	cam.second = boss
	cam.reveal(boss.position, 1.0)
	feel.hit(Feel.Tier.BIG, RED)
	Music.sfx(&"hit")
	hud.set_boss(boss.boss_name, max_hp, max_hp)
	hud.task = "Humo EN EL BEAT"
	toast("¡%s!" % boss.boss_name, UiTheme.RED, 2.4)
	story.fire("boss_enter")

func _far_spot() -> Vector3:
	var best := level.spawn_points[0]
	for q in level.spawn_points:
		if q.distance_to(player.global_position) > best.distance_to(player.global_position):
			best = q
	return best

func _pulse_radar() -> void:
	var col := RED if randi() % 2 == 0 else BLUE
	radar = {"p": boss.global_position, "r": 0.0, "hit": false}
	skin.wave(boss.global_position, col, RADAR_SPEED, 1.3)
	if cobani:
		skin.tint(col, 0.16)

func _physics_process(delta: float) -> void:
	if radar.is_empty() or not GameState.playing() or boss == null or boss.asleep:
		return
	radar.r += RADAR_SPEED * delta
	var d := player.global_position.distance_to(radar.p)
	if not radar.hit and radar.r >= d:
		radar.hit = true
		# saltarla con un pasito en el beat, o estar escondido, la evita
		if player.is_dashing() or player.is_hidden():
			toast("¡Radar esquivado!", UiTheme.GREEN, 1.0)
		elif boss.state == Cop.State.PATROL or boss.state == Cop.State.SEARCH:
			boss.last_seen_pos = player.global_position
			boss._enter(Cop.State.SEARCH)
	if radar.r > level.radius * 2.2:
		radar = {}

func _set_shield(on: bool) -> void:
	if is_instance_valid(boss):
		boss.shielded = on
		boss._update_indicator()

## Golpe: el universo lo siente. Se va a la otra punta y vuelve más enojado.
func _on_hurt(_c: Cop) -> void:
	var hits := max_hp - boss.boss_hp
	hud.set_boss(boss.boss_name, boss.boss_hp, max_hp)
	feel.hit(Feel.Tier.BIG, RED if hits % 2 == 0 else BLUE)
	Music.sfx(&"hit", 1.0 - 0.05 * hits)
	skin.wave(boss.global_position, UiTheme.ACCENT, 50.0, 1.5)
	toast("¡GOLPE %d/%d!" % [hits, max_hp], UiTheme.ACCENT, 1.4)
	story.fire("boss_hit_%d" % hits)
	shield_bars = int(p("shield_bars", 5))
	_set_shield(true)
	boss.chase_speed += 0.25
	skin.siren = minf(skin.siren + 0.15, 1.0)
	get_tree().create_timer(0.7, false).timeout.connect(_warp)

func _warp() -> void:
	if is_instance_valid(boss) and not boss.asleep:
		boss.global_position = _far_spot()
		boss.reset_physics_interpolation()
		skin.glitch(1.0)

func open_escape() -> bool:
	if _down:
		return false
	toast("Tenés todo el humo del mundo. ¡Falta %s!" % p("name", "EL JEFE"), UiTheme.ACCENT, 3.0)
	return true

func _on_defeated(c: Cop) -> void:
	_down = true
	cam.second = null
	hud.set_boss("", 0, max_hp)
	hud.task = ""
	GameState.heat_meter = 0.0
	spawner.cap = 0
	for k in get_tree().get_nodes_in_group("cops"):
		(k as Cop).stun(8.0)
	if cobani:
		_collapse()
		return
	toast("¡%s QUEDÓ DORMIDO!" % c.boss_name, UiTheme.GREEN, 3.0)
	Music.sfx(&"medal")
	feel.hit(Feel.Tier.BIG, UiTheme.GREEN)
	skin.shatter(1.2)
	story.fire("boss_down")
	game.open_far_escape()

## Clímax del disco: el universo de Cobani se rompe en píxeles, un compás de silencio, y aparece la salida.
func _collapse() -> void:
	Music.sfx(&"collapse")
	feel.hit(Feel.Tier.BIG, Color.WHITE)
	skin.shatter(2.4)
	skin.set_viaje(0.6, 4.0)
	create_tween().tween_property(skin, "eye", 0.0, 1.2)
	create_tween().tween_property(skin, "siren", 0.0, 1.2)
	var root := level.get_node_or_null("Navigation/Round")
	if root:   # las columnas-sirena se hunden (sólo lo que se ve)
		for m in root.find_children("*", "MeshInstance3D", true, false):
			m.create_tween().tween_property(m, "position:y", -14.0, randf_range(0.8, 2.6)).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	Music.duck(Music.period * Music.BEATS_PER_BAR)
	story.fire("boss_down")
	await get_tree().create_timer(Music.period * Music.BEATS_PER_BAR, false).timeout
	if GameState.playing():
		toast("Se cayó el universo. ¡RAJEMOS!", UiTheme.ACCENT, 3.0)
		game.open_far_escape()
