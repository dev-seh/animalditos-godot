## Giro de un tema: la mecánica propia que se le suma al modo base (persecución + cogollos + bondi).
## Cada tema de data/levels.json nombra el suyo ("twist") y se carga desde
## scripts/level/twists/<id>.gd. Un giro sólo usa estos ganchos; no hay que tocar game.gd para sumar uno.
class_name LevelTwist
extends Node

const DIR := "res://scripts/level/twists/"

var game: Node3D
var config: LevelConfig
var level: LevelBuilder
var player: Player
var director: CogolloDirector
var spawner: CopSpawner
var hud: Hud
var cam: FollowCamera
var feel: Feel
var skin: WorldSkin
var story: StoryDirector

## Crea el giro por id. Si no existe el script, devuelve uno vacío (el tema se juega en modo base).
static func create(id: StringName) -> LevelTwist:
	var path := DIR + String(id) + ".gd"
	var t: LevelTwist
	var sc: GDScript = load(path) if ResourceLoader.exists(path) else null
	if sc and sc.can_instantiate():
		t = sc.new()
	else:
		push_warning("No carga el giro '%s'; el tema va en modo base" % id)
		t = LevelTwist.new()
	t.name = "Twist_" + String(id)
	return t

func setup(p_game: Node3D, p_config: LevelConfig, p_level: LevelBuilder, p_player: Player,
		p_director: CogolloDirector, p_spawner: CopSpawner, p_hud: Hud, p_cam: FollowCamera) -> void:
	game = p_game
	config = p_config
	level = p_level
	player = p_player
	director = p_director
	spawner = p_spawner
	hud = p_hud
	cam = p_cam
	feel = game.feel
	skin = game.skin
	story = game.story
	Music.beat.connect(_beat)
	Music.bar.connect(_bar)
	prepare()

func _beat(n: int) -> void:
	if GameState.playing():
		on_beat(n)

func _bar(n: int) -> void:
	if GameState.playing():
		on_bar(n)

# --- para sobreescribir ----------------------------------------------------------------

## Barrio y jugador listos, antes de la cuenta 4-3-2-1.
func prepare() -> void:
	pass

## En el "¡YA!".
func on_start() -> void:
	pass

func on_beat(_n: int) -> void:
	pass

func on_bar(_n: int) -> void:
	pass

## Se juntó todo. true = el giro abre sus propias paradas (si no, el juego abre la más lejana).
func open_escape() -> bool:
	return false

## Textos del final (pueden depender de decisiones de la historia).
func outro_lines() -> PackedStringArray:
	return config.outro_lines

## Al terminarse el tema: texto del aviso de tiempo extra.
func overtime_text() -> String:
	return "¡SE TERMINÓ EL TEMA! Te busca toda la yuta"

## ¿Cómo se gana? Texto de la pantalla final.
func win_text() -> String:
	return "Te subiste al bondi"

# --- ayudas --------------------------------------------------------------------------

func toast(text: String, color: Color = UiTheme.TEXT, secs: float = 2.4) -> void:
	if hud:
		hud.toast(text, color, secs)

func p(key: String, default: Variant) -> Variant:
	return config.param(key, default)

## Punto navegable al azar en la calle (no en techos), lejos de `away` si se pide.
func random_street_point(away: Vector3 = Vector3.INF, min_dist: float = 0.0) -> Vector3:
	var he := level.half_extent()
	var map := level.get_world_3d().navigation_map
	var best := level.player_start
	for attempt in 30:
		var q := Vector3(randf_range(-he.x + 4, he.x - 4), LevelBuilder.STREET_Y, randf_range(-he.y + 4, he.y - 4))
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			q = NavigationServer3D.map_get_closest_point(map, q)
			if q.y > LevelBuilder.SIDEWALK_Y + 0.6:
				continue
		if not level.contains(q, 2.0):
			continue
		best = q
		if away == Vector3.INF or q.distance_to(away) >= min_dist:
			return q
	return best

## Material sin luz, semitransparente (zonas, marcas).
static func flat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
