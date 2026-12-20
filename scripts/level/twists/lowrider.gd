## Tema 18 · Lowrider: la vuelta a casa EN AUTO. El viaje se apaga según cuánto te falta para llegar
## (no según el tiempo). El camino está cortado por controles que se abren a medida que juntás.
## Sprint en el beat = hop: en el aire pasás por arriba de pinches y patrulleros cruzados.
extends LevelTwist

const TRAP_DIST := 4.6
const PARKED := preload("res://assets/vehicles/PoliceCar_01.fbx")
var ride: LowriderRide
var zones: Array[float] = []          ## z de cada control, de sur a norte
var zone := 0
var barriers: Array[Node3D] = []
var hazards: Array[Dictionary] = []   ## {node, pos, half, spikes, beat}
var chasers: Array[ChaseCar] = []
var garage: Transform3D
var trapped := 0.0
var _far := 0.0                       ## lo más cerca de casa que llegaste (el viaje no vuelve)
var _spawn_cd := 8.0                  ## arranque tranquilo: el primer patrullero tarda un poco

func prepare() -> void:
	ride = LowriderRide.new()
	ride.mount(player)
	ride.landed.connect(func(): cam.add_trauma(0.3))
	player.hop_on_beat = float(p("hop", 6.5))
	spawner.cap = 0
	director.picker = _pick
	garage = level.escape_candidates[0]
	LevelBuilder.make_garage(level, garage.translated_local(Vector3(0, 0, -7.5)))
	for r in p("gates", [7, 5, 3]):
		var z := level.street_line_z(int(r)) - level.street_width * 0.5
		zones.append(z)
		barriers.append(_barrier(z))
	_place_hazards()

func on_start() -> void:
	toast("A casa. %s en el beat = SALTO" % UiTheme.key(&"sprint"), UiTheme.ACCENT, 3.0)

## Control policial: pared de luz de lado a lado. Se abre con cogollos.
func _barrier(z: float) -> Node3D:
	var b := StaticBody3D.new()
	var he := level.half_extent()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(he.x * 2.0, 5.0, 1.0)
	cs.shape = box
	b.add_child(cs)
	for i in 4:
		WorldSkin.make_box(b, &"block:siren", Vector3(he.x * 2.0, 0.22, 0.22), Vector3(0, -1.9 + i * 0.9, 0))
	b.position = Vector3(0, 2.5, z)
	level.add_child(b)
	return b

## Cuántos cogollos abren el control i (el calendario del tema marca el ritmo del viaje).
func needed(i: int) -> int:
	return ceili(config.cogollos * float(i + 1) / (zones.size() + 1.0))

## (z norte, z sur) del tramo i.
func zone_span(i: int) -> Vector2:
	var he := level.half_extent().y
	return Vector2(zones[i] if i < zones.size() else -he, zones[i - 1] if i > 0 else he)

func _pick(_i: int) -> Vector3:
	var s := zone_span(zone)
	for k in 12:
		var ix := randi() % (level.blocks_x + 1)
		var at := Vector3(level.street_line_x(ix) + randf_range(-5, 5), LevelBuilder.STREET_Y, randf_range(s.x + 8.0, s.y - 8.0))
		if at.distance_to(player.global_position) > 25.0:
			return at
	return Vector3(0, LevelBuilder.STREET_Y, (s.x + s.y) * 0.5)

func _place_hazards() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = config.level_seed
	for iz in range(1, level.blocks_z - 1):
		for ix in level.blocks_x + 1:
			if rng.randf() > float(p("hazards", 0.45)):
				continue
			var spikes := rng.randf() < 0.6
			var half := Vector2(level.street_width * 0.32, 0.8) if spikes else Vector2(2.6, 1.4)
			# siempre queda lugar a un costado: saltar es lo lindo, no lo obligatorio
			var at := Vector3(level.street_line_x(ix) + rng.randf_range(-1.0, 1.0) * (level.street_width * 0.5 - half.x), LevelBuilder.STREET_Y, level.street_line_z(iz) + level.pitch() * 0.5)
			var n := Node3D.new()
			if spikes:
				for k in 7:
					WorldSkin.make_box(n, &"block:siren", Vector3(0.35, 0.5, 1.0), Vector3((k - 3) * half.x / 3.2, 0.25, 0), 0.6)
			else:
				var car: Node3D = PARKED.instantiate()
				car.scale = Vector3.ONE * 3.0
				car.rotation.y = PI * 0.5
				n.add_child(car)
			n.position = at
			level.add_child(n)
			hazards.append({"node": n, "pos": at, "half": half, "spikes": spikes, "beat": -100})

func on_beat(n: int) -> void:
	for h in hazards:   # laten: se leen de lejos
		(h.node as Node3D).scale = Vector3.ONE * (1.12 if n % 2 == 0 else 1.0)

func _physics_process(delta: float) -> void:
	if not GameState.started:
		return
	var he := level.half_extent().y
	_far = maxf(_far, clampf((he - player.global_position.z) / (he * 2.0), 0.0, 1.0))
	skin.viaje_auto = false
	skin.viaje = lerpf(skin.viaje, lerpf(config.viaje.x, config.viaje.y, _far), 1.0 - exp(-1.5 * delta))
	if not GameState.playing():
		return
	_check_hazards()
	_update_chase(delta)
	if zone < zones.size():
		hud.task = "Control policial: %d/%d para pasar" % [director.count, needed(zone)]
		if director.count >= needed(zone):
			_open_zone()
	else:
		hud.task = "Juntá lo que falta: casa está cerca" if game.escape == null else ""

func _open_zone() -> void:
	var b := barriers[zone]
	zone += 1
	b.create_tween().tween_property(b, "position:y", -6.0, 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	Music.sfx(&"open")
	feel.hit(Feel.Tier.MEDIUM, UiTheme.ACCENT)
	skin.wave(b.global_position, UiTheme.ACCENT, 50.0)
	toast("¡PASO LIBRE!", UiTheme.ACCENT, 2.0)
	story.fire("zone_%d" % zone)

func _check_hazards() -> void:
	for h in hazards:
		var d: Vector3 = player.global_position - h.pos
		if absf(d.x) > h.half.x + 1.2 or absf(d.z) > h.half.y + 1.2 or Music.nearest_beat() - int(h.beat) < 6:
			continue
		h.beat = Music.nearest_beat()
		if ride.airborne():
			GameState.register_rhythm(Music.Hit.PERFECT, Music.nearest_beat(), 0.0)
			player.stamina = player.stats.max_stamina
			feel.hit(Feel.Tier.SMALL)
			Music.sfx(&"dodge")
			toast("¡SALTASTE!", UiTheme.GREEN, 1.0)
			story.fire("jump")
		else:
			ride.puncture(2.0 if h.spikes else 1.5)
			ride.speed *= 0.4
			feel.hit(Feel.Tier.MEDIUM, UiTheme.RED)
			Music.sfx(&"hit")
			toast("¡Pinchaste! Saltalos en el beat", UiTheme.RED, 1.4)

## Cuántos te siguen según el tramo: duro en lo digital, crucero al final.
func wanted_cars() -> int:
	if zone >= zones.size():
		return 1 if game.escape == null else 0
	return mini(2 + zone, 4) + (1 if GameState.heat_level >= 3 else 0)

func _update_chase(delta: float) -> void:
	_spawn_cd -= delta
	var want := wanted_cars()
	if chasers.size() < want and _spawn_cd <= 0.0:
		_spawn_cd = 3.5
		_spawn_car()
	var close := 0
	var near := false
	for i in range(chasers.size() - 1, -1, -1):
		var c := chasers[i]
		c.leaving = i >= want
		var d := c.global_position.distance_to(player.global_position)
		if d > c.leash or (c.leaving and d > 45.0):
			if c.leaving:
				chasers.remove_at(i)
				c.queue_free()
				continue
			c.global_position = _behind()
			c.reset_physics_interpolation()
		near = near or d < 25.0
		if d < TRAP_DIST and not c.is_blind() and not ride.airborne():
			close += 1
	player.chased = near
	# encerrado = contra autos y casi frenado durante un compás
	var stuck := close > 0 and Vector2(player.velocity.x, player.velocity.z).length() < 5.0
	var limit := Music.period * Music.BEATS_PER_BAR
	var before := trapped
	trapped = trapped + delta if stuck else maxf(trapped - delta * 2.0, 0.0)
	if trapped > limit * 0.35 and before <= limit * 0.35:
		toast("¡TE ENCIERRAN! Salí con un pasito", UiTheme.RED, 1.2)
	if trapped >= limit:
		GameState.catch_player("Te encerraron los patrulleros")

## Aparecen atrás, por tu calle o la de al lado; si no hay lugar atrás, por la de al lado (siempre más cerca que leash).
func _behind() -> Vector3:
	var z := minf(player.global_position.z + 50.0, level.half_extent().y - 6.0)
	var mine := clampi(roundi((player.global_position.x - level.street_line_x(0)) / level.pitch()), 0, level.blocks_x)
	var side := mine + (1 if randf() < 0.5 else -1)
	if side < 0 or side > level.blocks_x:
		side = 2 * mine - side
	if z - player.global_position.z < 30.0:
		z = player.global_position.z
	elif randf() < 0.5:
		side = mine
	return Vector3(level.street_line_x(side), LevelBuilder.STREET_Y, z)

func _spawn_car() -> void:
	var c := ChaseCar.new()
	c.position = _behind()
	game.add_child(c)
	chasers.append(c)
	story.fire("chasers")

func open_escape() -> bool:
	while zone < zones.size():
		_open_zone()
	game.open_escape_at(garage, true)
	toast("¡A CASA!", UiTheme.GREEN, 3.0)
	return true

func win_text() -> String:
	return "Freno de mano y al garaje"

func overtime_text() -> String:
	return "¡SE TERMINÓ EL TEMA! Metele que casa está ahí"
