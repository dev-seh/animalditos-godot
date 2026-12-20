## Temas 7 y 17 · Dr. Pepa / Inspector Cobani: un jefe que sólo cae con humo tirado EN EL BEAT.
## Cada pocos compases "te radariza": sabe dónde estás y va a buscarte.
extends LevelTwist

var boss: Cop

func on_start() -> void:
	boss = spawner.cop_scene.instantiate()
	var spots := level.spawn_points.filter(func(q): return q.distance_to(player.global_position) > 35.0)
	boss.position = spots[randi() % spots.size()] if not spots.is_empty() else level.player_start + Vector3(40, 0, 0)
	game.add_child(boss)
	boss.make_boss(String(p("name", "JEFE")), int(p("hp", 3)), float(p("scale", 1.6)), float(p("speed", 1.1)))
	boss.defeated.connect(_on_defeated)
	toast("¡Llegó %s! Sólo lo frena el humo tirado EN EL BEAT" % boss.boss_name, UiTheme.RED, 3.5)

func on_bar(n: int) -> void:
	if boss == null or boss.asleep or n % int(p("radar_bars", 2)) != 0:
		return
	if boss.state == Cop.State.PATROL:
		boss.last_seen_pos = player.global_position
		boss._enter(Cop.State.SEARCH)
		toast("%s te olfateó" % boss.boss_name, Color(1.0, 0.45, 0.8), 1.6)

func _on_defeated(c: Cop) -> void:
	toast("¡%s QUEDÓ DORMIDO!" % c.boss_name, UiTheme.GREEN, 3.0)
	Music.sfx(&"medal")
	cam.add_trauma(0.5)
	GameState.heat_meter = 0.0
