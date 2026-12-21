## Tests headless. Uso (como escena, para que el autoload GameState exista al compilar):
##   godot --headless --path . res://tests/test_runner.tscn
## Sale con código 1 si algo falla.
extends Node

var gs: Node  ## autoload GameState
var _failures := 0
var _passes := 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	gs = GameState
	Progress.persist = false   # no tocar el progreso real del jugador
	Progress.levels = {}
	gs.skip_intro = true
	_test_scripts_compile()
	_test_tracks_and_schedule()
	_test_rhythm_judge()
	_test_combo_flow()
	_test_progress()
	_test_stats_load()
	_test_stamina()
	_test_heat()
	_test_vision_cone()
	_test_cop_fsm()
	_test_beat_world()
	_test_level_data()
	_test_cameras()
	_test_story_data()
	await _test_feel()
	await _test_twist_units()
	await _test_game_smoke()
	await _test_every_level_boots()
	print("\n%d OK, %d FALLAS" % [_passes, _failures])
	get_tree().quit(1 if _failures > 0 else 0)

func check(cond: bool, what: String) -> void:
	if cond:
		_passes += 1
		print("  ok   ", what)
	else:
		_failures += 1
		printerr("  FALLA ", what)

# -----------------------------------------------------------------------------

func _test_scripts_compile() -> void:
	print("[scripts]")
	for p in ["res://scripts/game.gd", "res://scripts/player/player.gd", "res://scripts/cops/cop.gd",
			"res://scripts/cops/patrol_car.gd", "res://scripts/cops/cop_spawner.gd",
			"res://scripts/level/level_builder.gd", "res://scripts/level/escape_point.gd",
			"res://scripts/level/hide_zone.gd", "res://scripts/ui/hud.gd", "res://scripts/ui/main_menu.gd",
			"res://scripts/level/level_config.gd", "res://scripts/level/cogollo.gd", "res://scripts/level/cogollo_director.gd",
			"res://scripts/ui/ui_theme.gd", "res://scripts/ui/options_panel.gd", "res://scripts/ui/beat_indicator.gd",
			"res://scripts/ui/objective_markers.gd", "res://scripts/autoload/music.gd", "res://scripts/autoload/progress.gd",
			"res://scripts/level/world_skin.gd", "res://scripts/level/story_director.gd", "res://scripts/feel/feel.gd",
			"res://scripts/vehicles/lowrider_ride.gd", "res://scripts/vehicles/chase_car.gd", "res://scripts/combat/smoke_ball.gd", "res://scripts/combat/smoke_cloud.gd"]:
		var s: GDScript = load(p)
		check(s != null and s.can_instantiate(), "compila " + p.get_file())

func _test_tracks_and_schedule() -> void:
	print("[temas y calendario]")
	check(LevelConfig.count() == 19, "hay 19 temas en data/tracks.json (hay %d)" % LevelConfig.count())
	var all_ok := true
	var timing_ok := true
	for n in range(1, LevelConfig.count() + 1):
		var c := LevelConfig.for_level(n)
		var t := c.track
		if not ResourceLoader.exists(t.file):
			all_ok = false
			printerr("    falta ", t.file)
		var dur := float(t.duration)
		var st := c.spawn_times
		var sorted := true
		for i in range(1, st.size()):
			sorted = sorted and st[i] >= st[i - 1]
		# el último cogollo aparece al 80% del tema: no se puede terminar mucho antes de que termine
		if st.size() != c.cogollos or not sorted or absf(st[st.size() - 1] - dur * LevelConfig.OPEN_AT) > 0.01 \
				or st[0] < LevelConfig.intro_seconds(float(t.bpm)) or float(t.bpm) < 60.0 or float(t.bpm) > 180.0:
			timing_ok = false
			printerr("    calendario raro en tema ", n, " ", st)
	check(all_ok, "cada tema tiene su .ogg importado")
	check(timing_ok, "calendarios ordenados, el último cogollo sale al %d%% del tema" % roundi(LevelConfig.OPEN_AT * 100))
	var first := LevelConfig.for_level(1)
	var last := LevelConfig.for_level(13)  # 17 es jefe, 18 va en auto y 19 (epílogo) no tiene polis
	check(last.cops_per_heat[0] > first.cops_per_heat[0] and last.blocks >= first.blocks, "la dificultad sube con los temas")
	check(LevelConfig.cogollo_count(96.0) == 7 and LevelConfig.cogollo_count(296.0) == 20, "más cogollos en temas más largos")

func _test_rhythm_judge() -> void:
	print("[ritmo]")
	check(Music.judge_error(0.0) == Music.Hit.PERFECT, "en el beat = justo")
	check(Music.judge_error(0.1) == Music.Hit.GOOD, "100 ms = bien")
	check(Music.judge_error(-0.2) == Music.Hit.MISS, "200 ms antes = pifie")
	check(Music.judge_error(0.17, true) == Music.Hit.GOOD, "con ventana amplia 170 ms = bien")
	Music._set_track({"bpm": 120.0, "beat_offset": 0.25})
	check(Music.judge_at(0.25 + 0.5 * 7 + 0.02) == Music.Hit.PERFECT and absf(Music.last_error - 0.02) < 0.001, "juzga contra la grilla del tema (offset + bpm)")
	check(Music.judge_at(0.25 + 0.5 * 7 + 0.25) == Music.Hit.MISS, "entre dos beats = pifie")

func _test_combo_flow() -> void:
	print("[combo]")
	gs.reset_run()
	for i in gs.FLOW_COMBO - 1:
		gs.register_rhythm(Music.Hit.PERFECT, i)
	check(gs.combo == gs.FLOW_COMBO - 1 and not gs.flow, "combo sube sin FLOW todavía")
	gs.register_rhythm(Music.Hit.GOOD, gs.FLOW_COMBO)
	check(gs.flow, "con %d seguidos entra en FLOW" % gs.FLOW_COMBO)
	gs.on_beat(gs.FLOW_COMBO + 1)
	check(gs.flow, "un beat sin pasito no corta")
	gs.on_beat(gs.FLOW_COMBO + gs.COMBO_IDLE_BEATS + 1)
	check(gs.combo == 0 and not gs.flow, "un compás sin pasitos corta el combo")
	gs.register_rhythm(Music.Hit.PERFECT, 50)
	gs.register_rhythm(Music.Hit.MISS, 51)
	check(gs.combo == 0 and gs.best_combo == gs.FLOW_COMBO, "un pifie corta el combo, el mejor queda")
	gs.reset_run()
	print("[marchas]")
	gs.register_rhythm(Music.Hit.GOOD, 1)
	check(gs.gear == 1, "el primer pasito en el beat ya es marcha 1")
	gs.register_rhythm(Music.Hit.GOOD, 2)
	gs.register_rhythm(Music.Hit.GOOD, 3)
	check(gs.gear == 2, "con 3 seguidos, marcha 2")
	gs.register_rhythm(Music.Hit.GOOD, 4)
	gs.register_rhythm(Music.Hit.GOOD, 5)
	check(gs.gear == 3, "con 5 seguidos, marcha 3")
	gs.register_rhythm(Music.Hit.MISS, 6)
	check(gs.gear == 2 and gs.combo == 0, "fuera de tempo baja UNA marcha, no te deja en cero")
	gs.register_rhythm(Music.Hit.GOOD, 7)
	gs.register_rhythm(Music.Hit.GOOD, 8)
	check(gs.gear == 3, "y se recupera con dos pasitos (no arranca de cero)")
	gs.on_beat(8 + gs.COMBO_IDLE_BEATS + 1)
	check(gs.gear == 2, "un compás sin pasitos baja una marcha")
	gs.reset_run()
	var slow: float = gs.step_heat(2.0, false, 3.0, 1.0, 0)
	var fast: float = gs.step_heat(2.0, false, 3.0, 1.0, 4)
	check(is_equal_approx(slow, 2.0) and fast < 2.0 - gs.HEAT_DECAY * 4.0, "en marcha alta el bardo baja antes y más rápido (%.2f vs %.2f)" % [slow, fast])
	check(Cop.lunge_result(Music.Hit.PERFECT, 0.5, 1.7) == &"dodge", "manotazo con pasito en ese beat: le zafás aunque te tenga encima")
	check(Cop.lunge_result(Music.Hit.MISS, 1.0, 1.7) == &"caught", "manotazo sin pasito y cerca: te agarra")
	check(Cop.lunge_result(Music.Hit.MISS, 3.0, 1.7) == &"miss", "manotazo que no llega: zafaste corriendo (fuera de tempo también se puede)")

func _test_progress() -> void:
	print("[progreso]")
	check(Progress.is_unlocked(1) and not Progress.is_unlocked(2), "arranca sólo el tema 1")
	var m: Array = Progress.record_result(1, false, 50.0, false, 3)
	check(m.is_empty() and not Progress.is_unlocked(2), "perder no desbloquea")
	m = Progress.record_result(1, true, 120.0, true, 20)
	check(m.has("escape") and m.has("in_time") and m.has("rhythm") and Progress.is_unlocked(2), "escapar a tiempo con combo da 3 medallas y desbloquea")
	m = Progress.record_result(1, true, 100.0, false, 2)
	check(m.is_empty() and float(Progress.level_data(1).best_time) == 100.0, "no repite medallas y guarda el récord")
	var path := "user://test_progreso.json"
	var data := Progress.capture()
	check(Progress.save_atomic(path, data) == OK and Progress.save_atomic(path, data) == OK, "guarda atómico")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{\"version\": 1, \"lev")  # archivo cortado
	f.close()
	var loaded := Progress.load_save(path)
	check(loaded.get("version") is int and loaded.levels.has("1"), "si el archivo se corta, carga el .bak")
	for p in [path, path + ".bak", path + ".tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	Progress.levels = {}

func _test_stats_load() -> void:
	print("[stats]")
	for id in [&"seh", &"briz"]:
		var s: CharacterStats = gs.CHARACTERS[id]
		check(s != null and s.model_scene != null and s.anim_library != null, "%s tiene modelo y animaciones" % id)
		for a in ["walk", "run", "sprint", "tired", "look_back"]:
			check(s.anim_library.has_animation(a), "%s tiene anim '%s'" % [id, a])
	var seh_model: Node = (gs.CHARACTERS[&"seh"] as CharacterStats).model_scene.instantiate()
	var body := seh_model.find_child("Body", true, false) as MeshInstance3D
	check(body != null and body.skin != null and body.get_parent() is Skeleton3D, "Seh (SehWithSword) está rigueado al esqueleto Mixamo")
	seh_model.free()
	var seh: CharacterStats = gs.CHARACTERS[&"seh"]
	var briz: CharacterStats = gs.CHARACTERS[&"briz"]
	check(seh.sprint_speed > briz.sprint_speed, "Seh sprinta más rápido que Briz")
	check(briz.max_stamina > seh.max_stamina, "Briz tiene más aguante que Seh")

func _test_stamina() -> void:
	print("[aguante]")
	var s: CharacterStats = gs.CHARACTERS[&"seh"]
	var st: Dictionary = {"stamina": s.max_stamina, "tired": false, "sprinting": false}
	var t := 0.0
	while not st.tired and t < 30.0:
		st = Player.step_stamina(st.stamina, st.tired, true, 0.1, s)
		t += 0.1
	check(st.tired, "sprintar vacía el aguante y cansa (%.1fs)" % t)
	check(absf(t - s.max_stamina / s.stamina_drain) < 0.3, "tiempo de sprint ≈ max/drain")
	var free: Dictionary = Player.step_stamina(50.0, false, true, 1.0, s, 1.0, 0.0)
	check(free.sprinting and free.stamina == 50.0, "sprint al ritmo (drain 0) no gasta aguante")
	var r: Dictionary = Player.step_stamina(st.stamina, st.tired, true, 0.1, s)
	check(not r.sprinting, "cansado no puede sprintar")
	t = 0.0
	while st.tired and t < 30.0:
		st = Player.step_stamina(st.stamina, st.tired, false, 0.1, s)
		t += 0.1
	check(not st.tired and st.stamina >= s.max_stamina * s.recover_ratio, "se recupera descansando (%.1fs)" % t)

func _test_heat() -> void:
	print("[bardo]")
	var m := 0.0
	m = gs.step_heat(m, true, 0.0, 0.1)
	check(gs.level_for(m) == 1, "un vistazo ya da 1 estrella")
	for i in 100:
		m = gs.step_heat(m, true, 0.0, 0.1)
	check(gs.level_for(m) == gs.MAX_HEAT, "visto mucho tiempo llega al máximo")
	var m2: float = gs.step_heat(m, false, 1.0, 1.0)
	check(m2 == m, "no baja enseguida al perderte de vista")
	m2 = gs.step_heat(m, false, gs.DECAY_DELAY + 1.0, 1.0)
	check(m2 < m, "baja después del delay")

func _test_vision_cone() -> void:
	print("[visión]")
	var eye := Vector3.ZERO
	var fwd := Vector3(0, 0, 1)
	check(Cop.in_vision_cone(eye, fwd, Vector3(0, 0, 10), 100, 17), "ve de frente")
	check(not Cop.in_vision_cone(eye, fwd, Vector3(0, 0, -10), 100, 17), "no ve atrás")
	check(not Cop.in_vision_cone(eye, fwd, Vector3(0, 0, 20), 100, 17), "no ve más allá de la distancia")
	check(not Cop.in_vision_cone(eye, fwd, Vector3(10, 0, 1), 100, 17), "no ve fuera del FOV")

func _test_cop_fsm() -> void:
	print("[FSM poli]")
	var cop: Cop = load("res://scenes/cops/cop.tscn").instantiate()
	check(cop.state == Cop.State.PATROL, "arranca patrullando")
	cop.update_state(true, Vector3(5, 0, 5), 0.016)
	check(cop.state == Cop.State.CHASE, "Patrulla -> Persecución al verte")
	check(cop.last_seen_pos == Vector3(5, 0, 5), "recuerda dónde te vio")
	cop.update_state(false, Vector3.ZERO, cop.lose_time * 0.5)
	check(cop.state == Cop.State.CHASE, "sigue persiguiendo un ratito sin verte")
	cop.update_state(false, Vector3.ZERO, cop.lose_time)
	check(cop.state == Cop.State.SEARCH, "Persecución -> Búsqueda al perderte")
	cop.update_state(true, Vector3(1, 0, 1), 0.016)
	check(cop.state == Cop.State.CHASE, "Búsqueda -> Persecución si te vuelve a ver")
	cop.update_state(false, Vector3.ZERO, cop.lose_time + 0.1)
	cop.update_state(false, Vector3.ZERO, cop.search_time + 0.1)
	check(cop.state == Cop.State.PATROL, "Búsqueda -> Patrulla al rendirse")
	cop.free()

func _test_beat_world() -> void:
	print("[el mundo late]")
	check(is_equal_approx(Music.pulse(0.0), 1.0) and Music.pulse(0.9) < 0.01 and Music.pulse(1.0) == 1.0, "el pulso pega en el beat y se apaga antes del siguiente")
	var sum := 0.0
	for i in 1000:
		sum += Cop.beat_speed_mult(i / 1000.0)
	check(absf(sum / 1000.0 - 1.0) < 0.03, "los polis avanzan a golpes pero en promedio van a su velocidad (%.3f)" % (sum / 1000.0))
	check(Cop.beat_speed_mult(0.0) > 1.5 and Cop.beat_speed_mult(0.8) < 0.85, "arrancan fuerte en el beat y aflojan antes del siguiente")
	var holder := Node3D.new()
	add_child(holder)
	var radii := []
	for on_beat in [false, true]:
		var ball := SmokeBall.new()
		ball.on_beat = on_beat
		holder.add_child(ball)
		ball._burst(Vector3.ZERO)
		var cloud: SmokeCloud = holder.get_child(holder.get_child_count() - 1)
		radii.append([cloud.radius, cloud.stun_time])
	check(radii[1][0] > radii[0][0] and radii[1][1] > radii[0][1], "la bola en el beat deja una nube más grande que ahoga más (%s)" % [radii])
	holder.queue_free()

func _test_level_data() -> void:
	print("[capítulos y giros]")
	var ok_data := true
	var ok_twist := true
	for n in range(1, LevelConfig.count() + 1):
		var c := LevelConfig.for_level(n)
		if c.data.is_empty() or c.intro_lines.is_empty() or c.outro_lines.is_empty() or c.goal_text().contains("{n}"):
			ok_data = false
			printerr("    tema %d sin datos de capítulo" % n)
		var path := LevelTwist.DIR + String(c.twist) + ".gd"
		var sc: GDScript = load(path) if ResourceLoader.exists(path) else null
		if sc == null or not sc.can_instantiate():
			ok_twist = false
			printerr("    tema %d: no carga el giro %s" % [n, c.twist])
	check(ok_data, "los 19 temas tienen objetivo, intro y cierre en data/levels.json")
	check(ok_twist, "y cada uno tiene su giro (scripts/level/twists/) que compila")
	var piu := LevelConfig.for_level(10)
	check(piu.no_cops and piu.cops_per_heat.max() == 0 and piu.cars_per_heat.max() == 0, "Piú Avanti no tiene polis")
	check(LevelConfig.for_level(16).blocks == 6, "1MG es un barrio gigante")
	var sc12 := LevelConfig.for_level(12)
	check(sc12.rain > 1 and sc12.spawn_times[-1] - sc12.spawn_times[-sc12.rain] < 3.0, "en la seca los últimos llueven todos juntos")
	check(LevelConfig.for_level(5).item == &"paquete" and LevelConfig.for_level(14).item == &"alhaja", "cada tema junta lo suyo")
	check(LevelConfig.for_level(18).viaje.y == 0.0 and LevelConfig.for_level(19).viaje.y == 0.0 and LevelConfig.for_level(17).viaje.x == 1.0, "el viaje toca techo en Cobani y se apaga volviendo a casa")
	var maps := {}
	for n in range(1, LevelConfig.count() + 1):
		maps[str(LevelConfig.for_level(n).map.get("type")) + str(LevelConfig.for_level(n).skin.get("a"))] = true
	check(maps.size() == 19, "ningún tema repite la combinación de mapa y paleta")
	var g := LevelConfig.for_level(3)
	var st := g.spawn_times
	check(g.cluster == 3 and st[0] == st[1] and st[1] == st[2] and st[3] > st[2], "en Galletita Tropicana los cogollos salen de a tres")
	check(LevelConfig.for_level(9).start_heat > 0.0 and LevelConfig.for_level(9).cops_per_heat[0] > LevelConfig.for_level(8).cops_per_heat[0], "Gloria arranca con bardo y más yuta")

## Cualquier encuadre tiene que dejar ver a un poli antes de que él te vea a vos (docs/niveles.md §2).
func _test_cameras() -> void:
	print("[cámaras]")
	var bad := []
	for n in range(1, LevelConfig.count() + 1):
		var o: Dictionary = LevelConfig.for_level(n).camera.duplicate()
		var p: Dictionary = FollowCamera.PRESETS[StringName(String(o.get("preset", "clasica")))].duplicate()
		p.merge(o, true)
		var seen := FollowCamera.view_ahead(p)
		if absf(float(p.yaw)) > 45.0:   # de costado: vale el ancho más lo que adelanta corriendo
			seen = FollowCamera.view_side(p) + float(p.ahead) * 8.0
		if seen < FollowCamera.MIN_AHEAD:
			bad.append([n, snappedf(seen, 0.1)])
	check(bad.is_empty(), "las 19 cámaras muestran al menos %d m adelante %s" % [int(FollowCamera.MIN_AHEAD), bad])

## La historia se cuenta jugando: cada momento tiene que poder dispararse de verdad.
func _test_story_data() -> void:
	print("[historia]")
	var fired := {}
	var re := RegEx.create_from_string("fire\\(([^\\n]*)")
	var names := RegEx.create_from_string("\"([a-z0-9_%]+)\"")
	var files := ["res://scripts/game.gd"]
	for f in DirAccess.get_files_at(LevelTwist.DIR):
		if f.ends_with(".gd"):
			files.append(LevelTwist.DIR + f)
	for f in files:
		var src := FileAccess.get_file_as_string(f)
		for m in re.search_all(src):
			for q in names.search_all(m.get_string(1)):
				for i in range(1, 6):
					fired[q.get_string(1).replace("%d", str(i))] = f
	var bad := []
	var thin := []
	for n in range(1, LevelConfig.count() + 1):
		var c := LevelConfig.for_level(n)
		if c.story.size() < 3:
			thin.append(n)
		for m in c.story:
			if m.has("at"):
				if float(m.at) < 0.0 or float(m.at) > 1.0: bad.append([n, m.at])
			elif not fired.has(String(m.get("on", ""))):
				bad.append([n, m.get("on")])
			for l in m.say:
				if not (String(l).begins_with("Seh: ") or String(l).begins_with("Briz: ")):
					bad.append([n, l])
	check(thin.is_empty(), "los 19 temas cuentan algo mientras jugás %s" % [thin])
	check(bad.is_empty(), "y todos los momentos existen y tienen quién los diga %s" % [bad])
	# cada momento suena una sola vez
	var s := StoryDirector.new()
	s.moments = [{"on": "x", "say": ["Seh: a"]}, {"at": 0.5, "say": ["Briz: b"]}]
	check(s.fire("x") and not s.fire("x") and s.queue.size() == 1, "un evento se cuenta una sola vez")
	s.advance(0.4)
	var before := s.queue.size()
	s.advance(0.6)
	s.advance(0.7)
	check(before == 1 and s.queue.size() == 2, "y los momentos del tema salen a su altura")
	s.free()
	var map_ok := true
	var sm: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/song_map.json"))
	map_ok = map_ok and sm is Dictionary and (sm.songs as Array).size() == 19
	for x in sm.songs:
		map_ok = map_ok and (x.bars as Array).size() > 20 and x.bars.min() >= 0.0 and x.bars.max() <= 1.0 and x.drops.all(func(d): return d < x.bars.size())
	check(map_ok, "los 19 temas tienen su mapa de energía y drops")

func _test_feel() -> void:
	print("[feel]")
	var f := Feel.new()
	add_child(f)
	f.hit(Feel.Tier.SMALL)
	check(Engine.time_scale == 1.0, "un impacto chico no frena nada")
	f.hit(Feel.Tier.MEDIUM)
	f.hit(Feel.Tier.BIG)
	check(Engine.time_scale < 1.0, "uno grande congela un instante")
	var t0 := Time.get_ticks_msec()
	while Engine.time_scale < 1.0 and Time.get_ticks_msec() - t0 < 2000:
		await get_tree().process_frame
	check(Engine.time_scale == 1.0 and Time.get_ticks_msec() - t0 < 400, "y vuelve solo (%d ms)" % (Time.get_ticks_msec() - t0))
	f.queue_free()

func _test_twist_units() -> void:
	print("[giros: piezas]")
	# jefe: el humo común casi no lo frena; en el beat le saca vida hasta dormirlo
	var boss: Cop = load("res://scenes/cops/cop.tscn").instantiate()
	add_child(boss)
	boss.set_physics_process(false)
	boss.make_boss("TEST", 2, 1.5, 1.1)
	boss.stun(3.0, false)
	check(boss.boss_hp == 2 and boss._stun_left < 1.0, "al jefe el humo fuera de tempo no le hace daño y lo frena poco")
	boss.stun(3.0, true)
	check(boss.boss_hp == 1 and not boss.asleep, "el humo en el beat le saca una vida")
	var flags := {"down": false}
	boss.defeated.connect(func(_c): flags.down = true)
	boss.stun(3.0, true)
	check(boss.asleep and flags.down and not boss.is_in_group("cops"), "sin vidas se duerme y deja de contar como poli")
	boss.queue_free()
	# velón: con mucha luz te ven de más lejos
	var vela: GDScript = load(LevelTwist.DIR + "vela.gd")
	check(vela.vision_for(1.0) > 1.0 and vela.vision_for(0.0) < 0.6, "el velón prendido te delata, apagado te esconde")
	# entregas: las cartas cuentan recién al entregarlas
	var d := CogolloDirector.new()
	d.config = LevelConfig.for_level(5)
	d.requires_delivery = true
	add_child(d)
	d.carried = 3
	var got := d.deliver()
	check(got == 3 and d.count == 3 and d.carried == 0, "las cartas cuentan recién cuando se entregan")
	d.queue_free()
	# cogollo que se seca
	var cog := Cogollo.new()
	cog.dry_beats = 2
	add_child(cog)
	var dried := {"v": false}
	cog.dried.connect(func(_c): dried.v = true)
	cog._on_beat(0)
	check(not dried.v and cog.freshness() < 1.0, "el cogollo se va secando con los beats")
	cog._on_beat(1)
	check(dried.v and cog.taken, "y se seca del todo")
	await get_tree().process_frame

## Cada uno de los 19 temas arranca con su giro, se puede recorrer entero y se puede GANAR.
func _test_every_level_boots() -> void:
	print("[los 19 capítulos arrancan]")
	var bad := []
	var lost := []
	for n in range(1, LevelConfig.count() + 1):
		gs.level_number = n
		var game: Node = load("res://scenes/game.tscn").instantiate()
		get_tree().root.add_child(game)
		var t0 := Time.get_ticks_msec()
		while (game.twist == null or not gs.started) and Time.get_ticks_msec() - t0 < 60000:
			await get_tree().process_frame
		for i in 20:
			await get_tree().physics_frame
		var want := String(game.config.twist)
		if game.twist == null or game.twist.name != "Twist_" + want or not gs.started or gs.game_over:
			bad.append(n)
		elif game.config.no_cops and get_tree().get_nodes_in_group("cops").size() > 0:
			bad.append(n)
		else:
			var why := await _play_through(game)
			if why != "":
				lost.append([n, why])
		game.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	check(bad.is_empty(), "todos los temas arrancan con su giro (fallan: %s)" % [bad])
	check(lost.is_empty(), "y los 19 se pueden recorrer y terminar (fallan: %s)" % [lost])

func _reaches(level: LevelBuilder, from: Vector3, to: Vector3, slack: float = 3.5) -> bool:
	var path := NavigationServer3D.map_get_path(level.get_world_3d().navigation_map, from, to, true)
	if path.is_empty():
		return false
	var d := path[-1] - to
	return Vector2(d.x, d.z).length() < slack

## Juega el tema salteando la corrida: todo alcanzable, se junta todo, cae el jefe, se abre la salida y se sube.
func _play_through(game: Node) -> String:
	var level: LevelBuilder = game.level
	var player: Player = game.player
	var director: CogolloDirector = game.director
	var twist: LevelTwist = game.twist
	game.spawner.cap = 0
	for c in get_tree().get_nodes_in_group("cops"):
		c.queue_free()
	var from := player.global_position
	for xf in level.escape_candidates:
		if not _reaches(level, from, xf * Vector3(0, 0, 3.0)):
			return "parada inalcanzable en %s" % xf.origin
	for q in level.spawn_points:
		if not _reaches(level, from, q):
			return "esquina inalcanzable en %s" % q
	var total: int = game.config.cogollos
	for i in total:
		var act := director.active()
		var c: Cogollo = act[0] if not act.is_empty() else director.spawn_one()
		if not level.contains(c.global_position, 0.0):
			return "cogollo %d afuera del mapa %s" % [i, c.global_position]
		if not _reaches(level, from, c.global_position):
			return "cogollo %d inalcanzable %s" % [i, c.global_position]
		c._on_body_entered(player)
		await get_tree().physics_frame
		await get_tree().physics_frame
		if director.requires_delivery:
			director.deliver()
	for i in 4:
		await get_tree().physics_frame
	if director.count < total:
		return "juntó %d/%d" % [director.count, total]
	if twist.name == "Twist_jefe":
		if game.escape != null:
			return "la parada se abrió con el jefe parado"
		if twist.boss == null:
			twist._enter_boss()
		for i in twist.max_hp:
			twist.boss.shielded = false
			twist.boss.stun(1.0, true)
		var t1 := Time.get_ticks_msec()
		while game.escape == null and Time.get_ticks_msec() - t1 < 6000:
			await get_tree().physics_frame
	if game.escape == null:
		return "no se abrió la salida"
	var won := {"v": false}
	gs.player_escaped.connect(func(): won.v = true, CONNECT_ONE_SHOT)
	game.escape.wait_time = 0.1
	player.global_position = game.escape.global_position + Vector3(0, 0.3, 0)
	var t0 := Time.get_ticks_msec()
	while not won.v and not gs.game_over and Time.get_ticks_msec() - t0 < 4000:
		await get_tree().physics_frame
	return "" if won.v else "no pudo subir (%s)" % gs.game_over

func _test_game_smoke() -> void:
	print("[partida]")
	gs.selected = &"briz"
	gs.level_number = 1
	var game: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	var level: LevelBuilder = game.get_node("Level")
	var t0 := Time.get_ticks_msec()
	var flags := {"built": false, "caught": false}  # las lambdas capturan locales por valor
	level.built.connect(func(): flags.built = true)
	while not flags.built and Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
	check(flags.built, "el barrio se arma y hornea el navmesh (%d ms)" % (Time.get_ticks_msec() - t0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var player: Player = get_tree().get_first_node_in_group("player")
	check(player != null, "aparece el jugador")
	check(player.stats.id == &"briz", "con el personaje elegido")
	check(player.find_child("Weapon", true, false) != null, "Briz lleva el arma en la mano")
	check(level.escape_candidates.size() == 4, "hay 4 paradas candidatas")
	check(get_tree().get_nodes_in_group("cops").is_empty() and game.spawner.cap == 0, "el tema 1 arranca sin polis: primero aprendés el ritmo")
	game.spawner.cap = -1
	game.spawner._check = 0.0
	var want_cops: int = game.config.cops_per_heat[0]
	for i in 120:  # salen de a uno (cada 0.12 s) para no trabar el frame
		if get_tree().get_nodes_in_group("cops").size() >= want_cops:
			break
		await get_tree().physics_frame
	var n_cops := get_tree().get_nodes_in_group("cops").size()
	check(n_cops == want_cops, "arrancan %d polis en el tema 1 (hay %d)" % [want_cops, n_cops])
	check(gs.started and Music.is_playing(), "arranca el tema y la partida")
	var nav_map := level.get_world_3d().navigation_map
	for i in 10:
		await get_tree().physics_frame  # el mapa de navegación se sincroniza en el frame de física
	var a := NavigationServer3D.map_get_closest_point(nav_map, level.player_start)
	var b := NavigationServer3D.map_get_closest_point(nav_map, level.escape_candidates[0].origin)
	var path := NavigationServer3D.map_get_path(nav_map, a, b, true)
	check(path.size() > 1 and path[path.size() - 1].distance_to(b) < 1.0, "hay camino navegable del inicio a una parada (%d puntos, fin %s vs %s)" % [path.size(), path[path.size() - 1] if path.size() else Vector3.INF, b])

	# el jugador se mueve con input
	Input.action_press(&"move_right")
	var start := player.global_position
	for i in 30:
		await get_tree().physics_frame
	Input.action_release(&"move_right")
	check(player.global_position.x > start.x + 1.0, "el jugador se mueve hacia la derecha (%s -> %s)" % [start, player.global_position])
	check(player.is_on_floor(), "y está apoyado en el piso")

	# pasito al ritmo: en el beat arranca rápido, fuera de tempo trastabilla
	Input.action_press(&"move_right")
	for i in 20:
		await get_tree().physics_frame
	player.beat_step(Music.Hit.PERFECT, 0.0, 1000)
	for i in 6:
		await get_tree().physics_frame
	var dash_v := Vector2(player.velocity.x, player.velocity.z).length()
	check(dash_v > player.stats.sprint_speed * 1.1, "pasito en el beat = arranque rápido (%.1f m/s)" % dash_v)
	check(player.in_rhythm(), "pasito en el beat engancha el sprint gratis")
	var st0 := player.stamina
	for i in 12:
		await get_tree().physics_frame
	check(player.sprinting and player.stamina >= st0, "sprint al ritmo: sprinta sin soltar aguante aunque no tengas la tecla (%.1f -> %.1f)" % [st0, player.stamina])
	player.beat_step(Music.Hit.PERFECT, 0.0, 1000)
	check(gs.combo == 0 and not player.in_rhythm(), "dos pasitos en el mismo beat no valen: corta combo y sprint gratis")
	for i in 12:
		await get_tree().physics_frame
	var off_v := Vector2(player.velocity.x, player.velocity.z).length()
	check(off_v > player.stats.walk_speed, "fuera de tempo NO te frena: sólo perdés el combo (%.1f m/s)" % off_v)
	Input.action_release(&"move_right")
	for i in 30:
		await get_tree().physics_frame

	# cogollos: salen lejos del jugador, se juntan pasando por encima y al final abre la parada
	var director: CogolloDirector = game.director
	var cog: Cogollo = director.spawn_one() if director.active().is_empty() else director.active()[0]
	check(cog.global_position.distance_to(player.global_position) >= director.min_distance - 0.1 and cog.global_position.y < 1.0,
		"el cogollo sale lejos y en el piso (%.0f m)" % cog.global_position.distance_to(player.global_position))
	var home := player.global_position
	while director.count < game.config.cogollos:
		var targets := director.active()
		if targets.is_empty():
			targets = [director.spawn_one()]
		player.global_position = targets[0].global_position + Vector3(0, 0.3, 0)
		for i in 4:
			await get_tree().physics_frame
		if director.count == 0:
			break
	check(director.count == game.config.cogollos, "se juntan los %d cogollos" % game.config.cogollos)
	check(game.escape != null, "con todos los cogollos se abre la parada")
	player.global_position = home
	for i in 4:
		await get_tree().physics_frame

	# humo: fumar carga poder, la bola y el chorro lo gastan
	var target: Cop = get_tree().get_nodes_in_group("cops")[0]
	target.set_physics_process(false)
	target.global_position = player.global_position + Vector3(8, 0, 0)
	player.visual.rotation.y = PI * 0.5  # mira a +X
	await _hold(&"shoot", 5)
	check(get_tree().get_nodes_in_group("smoke_balls").is_empty(), "sin poder no dispara")
	Input.action_press(&"smoke")
	Input.action_press(&"move_right")
	Input.action_press(&"sprint")
	for i in 60:
		await get_tree().physics_frame
	var walk_v := Vector2(player.velocity.x, player.velocity.z).length()
	check(player.smoking and absf(walk_v - player.stats.walk_speed) < 0.1, "fuma caminando, sin sprintar (%.1f m/s)" % walk_v)
	await get_tree().process_frame
	var pose: WeaponPose = player.find_children("*", "WeaponPose", true, false)[0]
	var skel: Skeleton3D = pose.get_skeleton()
	var mouth := skel.global_transform * (skel.get_bone_global_pose(skel.find_bone("mixamorig_Head")) * player.stats.mouth_offset)
	var gap := pose.mouth_end_position().distance_to(mouth)
	check(gap < 0.15, "el arma llega a la boca (a %.2f m)" % gap)
	Input.action_release(&"move_right")
	Input.action_release(&"sprint")
	for i in 100:
		await get_tree().physics_frame
	Input.action_release(&"smoke")
	check(player.power == player.stats.max_power, "fumando se llena el poder")
	target.global_position = player.global_position + Vector3(8, 0, 0)
	await _hold(&"shoot", 2)
	check(get_tree().get_nodes_in_group("smoke_balls").size() == 1, "click izquierdo tira una bola")
	if not get_tree().get_nodes_in_group("smoke_balls").is_empty():  # viaja horizontal: queda a la altura de la boca
		var ball_y: float = (get_tree().get_nodes_in_group("smoke_balls")[0] as Node3D).global_position.y
		check(absf(ball_y - pose.mouth_position().y) < 0.2, "la bola sale de la boca (%.2f m de diferencia)" % absf(ball_y - pose.mouth_position().y))
	var spent := player.stats.max_power - player.power  # en el beat cuesta la mitad (depende de cuándo cayó el click)
	check(is_equal_approx(spent, player.stats.ball_cost) or is_equal_approx(spent, player.stats.ball_cost * Player.ON_BEAT_BALL_COST), "y gasta poder (%.1f)" % spent)
	for i in 60:
		await get_tree().physics_frame
		if target.state == Cop.State.STUNNED:
			break
	check(target.state == Cop.State.STUNNED, "la bola ahoga al poli")
	for i in 3:
		await get_tree().physics_frame
	var far := player.chest_position() + Vector3(14, 0, 0)
	check(not Cop.clear_sight(player.get_world_3d(), far, player.chest_position()), "la nube tapa la visión")
	target.set_physics_process(true)
	for i in 20:
		await get_tree().physics_frame
	check(not gs.game_over and target.state == Cop.State.STUNNED, "ahogado no persigue")
	for i in 400:  # la nube en el beat ahoga 1.5× más
		await get_tree().physics_frame
		if target.state != Cop.State.STUNNED:
			break
	check(target.state != Cop.State.STUNNED, "después se recupera")
	# chorro
	target.set_physics_process(false)
	target.global_position = player.global_position + Vector3(-4, 0, 0)
	player.visual.rotation.y = PI * 0.5
	await _hold(&"spray", 5)
	check(target.state != Cop.State.STUNNED, "el chorro no pega atrás")
	target.global_position = player.global_position + Vector3(4, 0, 0)
	var car: PatrolCar = load("res://scenes/cops/patrol_car.tscn").instantiate()
	car.setup(level.car_loops[0], 0.0)
	game.add_child(car)
	car.set_physics_process(false)
	car.global_position = player.global_position + Vector3(5, 0, 0.5)
	await _hold(&"spray", 5)
	check(target.state == Cop.State.STUNNED, "el chorro ahoga al poli de adelante")
	check(car._blind_left > 0.0, "y deja ciego al patrullero")
	car.queue_free()
	await _hold(&"spray", 40)
	var trail := get_tree().get_nodes_in_group("smoke_trail")
	check(trail.size() >= 3, "el chorro deja rastro de humo (%d nubes)" % trail.size())
	var cloud: SmokeCloud = trail[0]
	var before := player.global_position
	player.global_position = Vector3(cloud.global_position.x, before.y, cloud.global_position.z)  # parado en el piso, bajo la nube
	await get_tree().physics_frame
	check(player.is_hidden(), "adentro del rastro quedás escondido")
	var watcher := player.chest_position() + Vector3(0, 0, -10)
	check(not Cop.clear_sight(player.get_world_3d(), watcher, player.chest_position()), "y los polis no te ven a través")
	Input.action_press(&"sprint")
	Input.action_press(&"move_down")
	for i in 20:  # deja de apuntar el chorro y recién ahí puede sprintar
		await get_tree().physics_frame
	player.global_position = Vector3(cloud.global_position.x, before.y, cloud.global_position.z)  # parado en el piso, bajo la nube
	await get_tree().physics_frame
	check(not player.is_hidden(), "sprintando adentro del humo no estás escondido")
	player._rhythm_left = 1.0
	check(player.is_hidden(), "pero sprintando al ritmo (pasitos en el beat) sí")
	player._rhythm_left = 0.0
	Input.action_release(&"sprint")
	Input.action_release(&"move_down")
	player.global_position = before
	await get_tree().physics_frame
	check(not player.is_hidden(), "afuera del humo no estás escondido")
	await _hold(&"spray", 200)
	check(player.power <= 0.0 and not player.spraying, "el chorro se corta sin poder")
	target.set_physics_process(true)

	# esquive: el poli pregunta si hiciste un pasito en el beat de su manotazo
	player.beat_step(Music.Hit.GOOD, 0.0, 2000)
	player._dash_left = 0.0   # que el pasito no lo lleve al rastro de humo de recién
	player._rhythm_left = 0.0
	player.velocity = Vector3.ZERO
	player.global_position = before
	check(player.stepped_on(2000) == Music.Hit.GOOD and player.stepped_on(2001) == Music.Hit.MISS, "el poli sabe si hiciste el pasito en el beat de su manotazo")
	var dodges := {"n": 0}
	player.dodged.connect(func(_c): dodges.n += 1, CONNECT_ONE_SHOT)
	player.notify_dodge(target)
	check(dodges.n == 1, "zafarle avisa (¡ZAFASTE!)")

	# un poli al lado, de frente, lo ve, lo persigue y lo agarra
	var cop: Cop = get_tree().get_nodes_in_group("cops")[0]
	cop.global_position = player.global_position + Vector3(0, 0, -4)
	cop.visual.rotation.y = 0.0  # mira a +Z, hacia el jugador
	gs.player_caught.connect(func(_r): flags.caught = true, CONNECT_ONE_SHOT)
	for i in 180:
		await get_tree().physics_frame
		if flags.caught:
			break
	var caught: bool = flags.caught
	check(cop.state == Cop.State.CHASE or caught, "el poli lo ve y lo persigue")
	check(gs.heat_level >= 1, "sube el bardo")
	check(caught, "y lo termina agarrando")
	game.queue_free()
	await get_tree().process_frame

func _hold(action: StringName, frames: int) -> void:
	Input.action_press(action)
	for i in frames:
		await get_tree().physics_frame
	Input.action_release(action)
	await get_tree().physics_frame
