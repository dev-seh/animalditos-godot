## Orquesta una partida: un tema de ERROR 404 = un nivel.
## Cuenta 4-3-2-1 al tempo → juntar cogollos (salen según el tema) → se abre la parada → bondi.
## Si el tema termina antes de escapar: tiempo extra con toda la yuta encima.
## Cada tema suma su GIRO (data/levels.json → scripts/level/twists/<id>.gd), su mapa, su cámara, su piel
## (WorldSkin), su feel (Feel) y su historia contada mientras jugás (StoryDirector).
extends Node3D

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const MENU_SCENE := "res://scenes/main_menu.tscn"
const COMPAT_AMBIENT_MULT := 0.65
const COMPAT_SUN_MULT := 0.6

@onready var level: LevelBuilder = $Level
@onready var cam: FollowCamera = $FollowCamera
@onready var spawner: CopSpawner = $CopSpawner
@onready var hud: Hud = $Hud

var config: LevelConfig
var player: Player
var escape: EscapePoint
var director: CogolloDirector
var twist: LevelTwist
var feel: Feel
var skin: WorldSkin
var story: StoryDirector
var _was_chased := false
var _track_on := false
var _count_beat: int = -1   ## beat del tema en que arranca la cuenta

func _enter_tree() -> void:
	# antes del _ready del nivel: el barrio se arma con estos parámetros
	config = LevelConfig.for_level(GameState.level_number)
	var lvl := get_node("Level") as LevelBuilder
	lvl.blocks_x = config.blocks_x
	lvl.blocks_z = config.blocks_z
	lvl.map = config.map
	lvl.level_seed = config.level_seed
	lvl.plaza_count = config.plaza_count

func _ready() -> void:
	get_tree().paused = false
	GameState.reset_run()
	GameState.heat_gain_scale = config.heat_gain_scale
	Music.stop(0.4)
	Music.set_muffled(false)
	Music.set_flow(false, 0.0)
	GameState.flow_changed.connect(_on_flow)  # método propio: se desconecta solo al recargar la escena
	GameState.gear_changed.connect(_on_gear)
	spawner.cops_per_heat = config.cops_per_heat
	spawner.cars_per_heat = config.cars_per_heat
	hud.retry_pressed.connect(_retry)
	hud.next_pressed.connect(_next)
	hud.menu_pressed.connect(_menu)
	GameState.player_caught.connect(_on_caught)
	GameState.player_escaped.connect(_on_escaped)
	Music.beat.connect(_on_beat)
	Music.song_finished.connect(_on_song_finished)
	level.built.connect(_on_level_built, CONNECT_ONE_SHOT)

func _on_level_built() -> void:
	player = PLAYER_SCENE.instantiate()
	player.position = level.player_start
	player.camera = cam.camera
	add_child(player)
	cam.target = player
	cam.level = level
	cam.pulse = float(config.feel.get("pulse", 1.0))
	cam.set_preset(StringName(config.camera.get("preset", "clasica")), _camera_overrides())
	cam.global_position = player.global_position
	cam.reset_physics_interpolation()  # que no "vuele" desde el origen en el primer frame
	player.rhythm_hit.connect(func(hit, _e):
		if hit != Music.Hit.MISS:   # premia y no castiga: fallar no tiembla
			feel.hit(Feel.Tier.SMALL)
			cam.dash_kick(1.0 if hit == Music.Hit.PERFECT else 0.6))

	director = CogolloDirector.new()
	add_child(director)
	director.collected.connect(func(_n, _t, _c, hit):
		Music.sfx(&"pickup", 1.12 if hit != Music.Hit.MISS else 1.0)
		feel.hit(Feel.Tier.SMALL)
		player.squash(Vector3(1.14, 0.88, 1.14)))
	director.collected.connect(_on_item)
	player.dodged.connect(_on_dodge)
	Music.drop.connect(func(_b): if GameState.playing(): story.fire("drop"))
	director.all_collected.connect(_open_escape, CONNECT_DEFERRED)  # no crear Areas dentro de un callback de física
	apply_scene(config.scene)
	skin = WorldSkin.new()
	add_child(skin)
	skin.player = player
	skin.setup(config, level, ($WorldEnvironment as WorldEnvironment).environment)
	feel = Feel.new()
	add_child(feel)
	feel.cam = cam
	feel.skin = skin
	feel.player = player
	feel.trauma_scale = float(config.feel.get("trauma", 1.0))
	story = StoryDirector.new()
	add_child(story)
	story.setup(config, hud)
	_apply_quality()
	Progress.settings_changed.connect(_apply_quality)  # método propio: se desconecta solo al salir
	twist = LevelTwist.create(config.twist)
	add_child(twist)
	twist.setup(self, config, level, player, director, spawner, hud, cam)

	_prewarm()
	# esperar a que el mapa de navegación se sincronice antes de soltar a los polis
	for i in 3:
		await get_tree().physics_frame
	hud.bind(player, director, config)
	Music.play_track(config.track)
	_track_on = true
	if GameState.skip_intro:
		_start()
	else:
		hud.show_intro(config)
		story.say(config.intro_lines)   # se charla mientras arranca, no en una tarjeta que no llegás a leer
		cam.intro(LevelConfig.intro_seconds(Music.bpm) + maxf(Music.beat_offset, 0.0))

func _camera_overrides() -> Dictionary:
	var o := config.camera.duplicate()
	o.erase("preset")
	return o

## El mundo sigue a la canción: en las partes calmas los polis miran más corto; la capa psico sube con el viaje.
func _process(_delta: float) -> void:
	if player == null or skin == null:
		return
	cam.psycho = skin.viaje * skin.viaje * float(config.camera.get("psycho", 1.0))
	GameState.song_vision = lerpf(0.75, 1.1, Music.energy())
	if player.chased != _was_chased and GameState.playing():
		_was_chased = player.chased
		story.fire("spotted" if _was_chased else "lost_them")

func _on_item(count: int, total: int, _c: Cogollo, _hit: int) -> void:
	if count == 1: story.fire("first_item")
	if count == ceili(total * 0.5): story.fire("half_items")
	if count == total - 2: story.fire("last_items")

func _on_dodge(_cop: Cop) -> void:
	GameState.relieve_heat()
	Music.sfx(&"dodge")
	feel.hit(Feel.Tier.MEDIUM, Color(0.5, 1.0, 0.6))
	hud.toast("¡ZAFASTE!", UiTheme.GREEN, 0.9)
	story.fire("dodge")

## Instancia una vez los modelos de poli y patrullero (con sus luces) durante la intro, en cámara,
## para que el motor compile sus shaders/pipelines ahora y no a mitad de la persecución.
func _prewarm() -> void:
	var warm := Node3D.new()
	warm.name = "Prewarm"
	add_child(warm)
	warm.global_position = cam.camera.global_position - cam.camera.global_basis.z * 6.0
	warm.scale = Vector3.ONE * 0.01  # en cámara pero invisible a simple vista
	for scene: PackedScene in [spawner.cop_scene, spawner.car_scene]:
		var tmp := scene.instantiate()  # sin entrar al árbol: no corre _ready ni se suma a "cops"
		var model: PackedScene = tmp.get(&"model_scene")
		tmp.free()
		if model:
			warm.add_child(model.instantiate())
	var l := OmniLight3D.new()
	l.omni_range = 9.0
	warm.add_child(l)
	var c := Cogollo.new()  # el primer cogollo costaba ~60 ms (compilar sus shaders)
	c.taken = true          # no cuenta como activo ni se puede agarrar
	warm.add_child(c)
	for beat in [false, true]:  # bola de humo común y en el beat
		var mi := MeshInstance3D.new()
		mi.mesh = SphereMesh.new()
		mi.material_override = SmokeBall.ball_material(beat)
		warm.add_child(mi)
	warm.add_child(SmokeFx.make(4, 0.5, 1.0, 0.2, 0.5))
	for id in WorldSkin.BLOCK_MATS + [&"wire", &"holo"]:   # láseres, rayos, aros, ecos
		WorldSkin.make_box(warm, id, Vector3.ONE, Vector3.ZERO)
	for i in 4:
		await RenderingServer.frame_post_draw
	warm.queue_free()

func _on_beat(n: int) -> void:
	GameState.on_beat(n)
	if GameState.started or not _track_on:   # beats del tema anterior, que se está apagando
		return
	# cuenta 4-3-2-1 con los primeros beats del tema, y "¡YA!" en el siguiente
	if _count_beat < 0:
		_count_beat = n
	var k := n - _count_beat
	if k < LevelConfig.INTRO_BEATS:
		hud.countdown(LevelConfig.INTRO_BEATS - k)
		Music.sfx(&"tick")
	else:
		hud.countdown(0)
		Music.sfx(&"go")
		_start()

func _start() -> void:
	GameState.started = true
	if config.start_heat > 0.0:
		GameState.heat_meter = config.start_heat
	spawner.start(level, player)
	director.start(config, level, player)
	twist.on_start()
	story.fire("start")

func _open_escape() -> void:
	if twist.open_escape():
		return
	open_far_escape()

func open_far_escape() -> void:
	if escape:
		return
	# la parada más lejana del jugador: el último tramo es una corrida
	var best: Transform3D = level.escape_candidates[0]
	var best_d := -1.0
	for xf in level.escape_candidates:
		var d: float = xf.origin.distance_to(player.global_position)
		if d > best_d:
			best_d = d
			best = xf
	open_escape_at(best)
	hud.toast("¡TENÉS TODO! Corré a la PARADA", UiTheme.ACCENT, 3.0)

func open_escape_at(xf: Transform3D, home: bool = false) -> EscapePoint:
	escape = EscapePoint.new()
	escape.setup(level)
	escape.transform = xf
	if home:
		escape.is_home = true
		escape.label_text = "CASA"
		escape.wait_time = 0.6
		escape.area_size = Vector3(12, 4, 12)
	add_child(escape)
	hud.set_escape(escape)
	Music.sfx(&"open")
	feel.hit(Feel.Tier.BIG, UiTheme.ACCENT)
	skin.wave(xf.origin, UiTheme.ACCENT, 60.0, 1.4)
	cam.reveal(xf.origin, 0.9)
	story.fire("open")
	return escape

## Subir de marcha se siente: tono que sube, kick de cámara; bajar es silencioso (no castiga).
func _on_gear(g: int, up: bool) -> void:
	if not up or cam == null:
		return
	Music.sfx(&"gear", 0.8 + 0.2 * g, -4.0)
	cam.dash_kick(0.5 + 0.25 * g)

func _on_flow(on: bool) -> void:
	if on and story:
		story.fire("flow")
	Music.set_flow(on)

func _on_song_finished() -> void:
	if GameState.game_over or not GameState.started:
		return
	GameState.overtime = true
	story.fire("overtime")
	Music.loop = true
	Music.play_track(config.track, 0.0, true)
	hud.toast(twist.overtime_text(), UiTheme.RED, 3.0)
	feel.hit(Feel.Tier.MEDIUM, UiTheme.RED)

func _on_caught(reason: String) -> void:
	Music.set_muffled(true)
	Music.set_flow(false)
	Music.sfx(&"caught")
	feel.hit(Feel.Tier.BIG, UiTheme.RED)
	var new_medals := Progress.record_result(config.number, false, GameState.run_time, false, GameState.best_combo)
	await get_tree().create_timer(0.9).timeout
	hud.show_results(false, reason, new_medals, _has_next())

func _on_escaped() -> void:
	if escape == null or not escape.is_home:
		Music.sfx(&"bus")
	var new_medals := Progress.record_result(config.number, true, GameState.run_time, not GameState.overtime, GameState.best_combo)
	await get_tree().create_timer(2.4).timeout  # que se vea llegar el bondi
	hud.outro = twist.outro_lines()
	hud.win_text = twist.win_text()
	hud.show_results(true, "", new_medals, _has_next())

## Ambiente del tema: day | dusk | night | psico | red (adentro de la red). Copia el Environment para no tocar el de la escena.
func apply_scene(id: StringName) -> void:
	var we := $WorldEnvironment as WorldEnvironment
	var env := we.environment.duplicate(true) as Environment
	we.environment = env
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	var sun := $Sun as DirectionalLight3D
	match id:
		&"dusk":
			sun.light_color = Color(1.0, 0.68, 0.45)
			sun.light_energy = 0.8
			sky.sky_top_color = Color(0.3, 0.25, 0.5)
			sky.sky_horizon_color = Color(1.0, 0.55, 0.35)
			env.ambient_light_energy = 0.45
			env.fog_light_color = Color(0.9, 0.55, 0.45)
			level.lamp_energy_mult = 1.4
		&"night":
			sun.light_color = Color(0.55, 0.65, 1.0)
			sun.light_energy = 0.3
			sky.sky_top_color = Color(0.02, 0.03, 0.09)
			sky.sky_horizon_color = Color(0.08, 0.08, 0.18)
			sky.ground_horizon_color = Color(0.06, 0.06, 0.12)
			# el cielo de noche casi no da luz: ambiente azulado propio para que se lea el barrio
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.32, 0.38, 0.62)
			env.ambient_light_energy = 0.75
			env.fog_light_color = Color(0.08, 0.08, 0.16)
			level.lamp_energy_mult = 2.6
		&"red":  # adentro de la red: fondo oscuro, pero con luz pareja para que se lean los personajes
			sun.light_color = Color(0.85, 0.85, 1.0)
			sun.light_energy = 0.75
			sky.sky_top_color = Color(0.03, 0.02, 0.09)
			sky.sky_horizon_color = Color(0.12, 0.06, 0.24)
			sky.ground_horizon_color = Color(0.08, 0.05, 0.16)
			sky.ground_bottom_color = Color(0.02, 0.02, 0.05)
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.55, 0.5, 0.8)
			env.ambient_light_energy = 0.7
			env.fog_light_color = Color(0.08, 0.05, 0.16)
			level.lamp_energy_mult = 1.6
		&"psico":
			sun.light_color = Color(1.0, 0.75, 1.0)
			sky.sky_top_color = Color(0.45, 0.15, 0.7)
			sky.sky_horizon_color = Color(0.2, 0.9, 0.7)
			env.adjustment_enabled = true
			env.adjustment_saturation = 1.6
			level.lamp_energy_mult = 1.6
	# Compatibility (el renderer de la web) ilumina más con el cielo y el sol, y su glow vela la imagen:
	# de día todo se lava. Valores ajustados comparando capturas con Mobile (2026-12-20).
	# De noche se ve igual que en PC, así que la noche no se toca.
	if RenderingServer.get_current_rendering_method() == "gl_compatibility" and id not in [&"night", &"red"]:
		if env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY:
			# el ambiente que saca del cielo tira a azul: se reemplaza por el promedio del cielo (arriba, horizonte y piso), más neutro
			var sky_mat := env.sky.sky_material as ProceduralSkyMaterial
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = (sky_mat.sky_top_color + sky_mat.sky_horizon_color + sky_mat.ground_horizon_color) / 3.0
		env.ambient_light_energy *= COMPAT_AMBIENT_MULT
		sun.light_energy *= COMPAT_SUN_MULT
		env.glow_enabled = false  # el glow de Compatibility deja un velo blanco sobre toda la pantalla

## Lo que depende de la escena en la calidad gráfica (el resto lo aplica Progress en el viewport).
func _apply_quality() -> void:
	var low := Progress.low_quality()
	($Sun as DirectionalLight3D).shadow_enabled = not low
	level.set_lamp_lights(not low)

func _has_next() -> bool:
	return config.number < LevelConfig.count() and Progress.is_unlocked(config.number + 1)

func _retry() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func _next() -> void:
	GameState.level_number = config.number + 1
	_retry()

func _menu(screen: StringName) -> void:
	get_tree().paused = false
	Music.set_muffled(false)
	Music.set_flow(false, 0.0)
	GameState.menu_screen = screen
	get_tree().change_scene_to_file(MENU_SCENE)
