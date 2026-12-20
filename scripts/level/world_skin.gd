## La piel del mundo: un solo valor `viaje` (0 = barrio real, 1 = Cobani-verso) maneja piso, manzanas,
## cielo, paleta y glitch a la vez (docs/niveles.md §4). Escribe los uniforms compartidos una vez por frame.
## Los materiales son estáticos: viven todo el juego, así sus shaders no se recompilan al cambiar de tema.
class_name WorldSkin
extends Node

const DIR := "res://assets/shaders/"
const PATTERNS := {"grilla": 0, "circuito": 1, "mandala": 2, "pixeles": 3, "placa": 4, "agua": 5, "flechas": 6, "cristal": 7, "codigo": 8}
const WAVE_LIFE := 1.6
const BLOCK_MATS: Array[StringName] = [&"block:neon", &"block:chip", &"block:code", &"block:crystal", &"block:stall", &"block:siren"]

static var _mats := {}          ## nombre -> ShaderMaterial
static var _box: BoxMesh        ## caja unitaria: trip_block/trip_wire sacan el tamaño del transform

var viaje: float = 0.0
var viaje_from: float = 0.0
var viaje_to: float = 0.0
var viaje_auto: bool = true     ## sigue el avance del tema; Lowrider lo maneja por distancia a casa
var glow: float = 1.0
var glow_mult: float = 1.0      ## El Velón: casi sin luz propia
var saturation: float = 1.0     ## La Cosa Verde Seca: baja durante la seca
var siren: float = 0.0
var eye: float = 0.0
var pulse: float = 1.0          ## feel.pulse del tema
var col_a := Color(0.2, 0.9, 1.0)
var col_b := Color(1.0, 0.25, 0.8)
var hue_spin: float = 0.0       ## vueltas de paleta por compás
var player: Node3D

var _sky: ShaderMaterial
var _post: ColorRect
var _post_layer: CanvasLayer
var _glitch: float = 0.0
var _pixel: float = 0.0
var _tint := Color(0, 0, 0, 0)
var _sat_now: float = 1.0
var _waves: Array[Dictionary] = []
var _energy: float = 0.5

# --- materiales compartidos ------------------------------------------------------------

static func box() -> BoxMesh:
	if _box == null:
		_box = BoxMesh.new()
		_box.size = Vector3.ONE
	return _box

static func mat(id: StringName) -> ShaderMaterial:
	if _mats.has(id):
		return _mats[id]
	var m := ShaderMaterial.new()
	var parts := String(id).split(":")   # "block:chip" -> shader trip_block, variante chip
	m.shader = load(DIR + "trip_%s.gdshader" % parts[0])
	var variant := parts[1] if parts.size() > 1 else ""
	var modes := {"neon": 0, "chip": 1, "code": 2, "crystal": 3, "stall": 4, "siren": 5}
	if parts[0] == "block":
		m.set_shader_parameter("u_mode", modes.get(variant, 0))
	if parts[0] == "holo" and variant == "crowd":
		m.set_shader_parameter("u_jump", 0.9)
	_mats[id] = m
	return m

## Caja del mundo digital (sólo visual).
static func make_box(parent: Node3D, mat_id: StringName, size: Vector3, pos: Vector3, yaw: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = box()
	mi.material_override = mat(mat_id)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), pos)
	parent.add_child(mi)
	return mi

# --- armado -----------------------------------------------------------------------------

func setup(config: LevelConfig, level: LevelBuilder, env: Environment) -> void:
	viaje_from = config.viaje.x
	viaje_to = config.viaje.y
	viaje = viaje_from
	pulse = float(config.feel.get("pulse", 1.0))
	var skin: Dictionary = config.skin
	col_a = Color(String(skin.get("a", "#33e6ff")))
	col_b = Color(String(skin.get("b", "#ff40cc")))
	hue_spin = float(skin.get("hue_spin", 0.0))
	glow = float(skin.get("glow", 1.0))
	saturation = float(skin.get("saturation", 1.0))
	_sat_now = saturation
	siren = float(skin.get("siren", 0.0))
	eye = float(skin.get("eye", 0.0))
	var pattern: int = PATTERNS.get(String(skin.get("pattern", "grilla")), 0)
	for id in [&"floor", &"overlay"]:
		mat(id).set_shader_parameter("u_pattern", pattern)
		mat(id).set_shader_parameter("u_extent", level.half_extent())
		mat(id).set_shader_parameter("u_round", level.is_round())
	mat(&"floor").set_shader_parameter("u_base", Color(String(skin.get("base", "#0b0b18"))))
	for id in BLOCK_MATS:   # todos, aunque el mapa no los use: los giros crean cosas después
		mat(id).set_shader_parameter("u_body", Color(String(skin.get("body", "#15152b"))))
	_setup_sky(env)
	_setup_post()
	Music.drop.connect(_on_drop)
	_push()

## Cambia el cielo procedural por el del viaje, con los mismos colores que eligió la escena del tema.
func _setup_sky(env: Environment) -> void:
	var old := env.sky.sky_material as ProceduralSkyMaterial
	_sky = mat(&"sky")
	_sky.set_shader_parameter("u_top", old.sky_top_color)
	_sky.set_shader_parameter("u_horizon", old.sky_horizon_color)
	_sky.set_shader_parameter("u_ground", old.ground_bottom_color)
	var sky := Sky.new()
	sky.sky_material = _sky
	# se anima cada frame: que no rehaga un cubemap grande (el ambiente ya es un color fijo)
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	if env.ambient_light_source != Environment.AMBIENT_SOURCE_COLOR:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = (old.sky_top_color + old.sky_horizon_color + old.ground_horizon_color) / 3.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.sky = sky

func _setup_post() -> void:
	_post_layer = CanvasLayer.new()
	_post_layer.layer = 0   # abajo del HUD
	add_child(_post_layer)
	_post = ColorRect.new()
	_post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "trip_post.gdshader")
	_post.material = m
	_post.visible = false
	_post_layer.add_child(_post)

# --- efectos ----------------------------------------------------------------------------

## Onda en el piso (radar, olfato, entregas, drops).
func wave(origin: Vector3, color: Color, speed: float = 30.0, strength: float = 1.0) -> void:
	if _waves.size() >= 3:
		_waves.pop_front()
	_waves.append({"p": Vector2(origin.x, origin.z), "t": 0.0, "c": color, "v": speed, "s": strength})

## Corte de glitch (impactos medios y grandes). Crece con el viaje: en el barrio casi no se nota.
func glitch(amount: float) -> void:
	if not bool(Progress.settings.reduce_flash):
		_glitch = maxf(_glitch, amount * lerpf(0.15, 1.0, viaje))

func tint(color: Color, amount: float) -> void:
	_tint = Color(color, amount * (0.4 if bool(Progress.settings.reduce_flash) else 1.0))

## El mundo se rompe en píxeles (Gloria, colapso de Cobani) y vuelve solo.
func shatter(secs: float = 1.6) -> void:
	_pixel = 1.0
	create_tween().set_ignore_time_scale(true).tween_property(self, "_pixel", 0.0, secs).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

func set_viaje(v: float, secs: float = 0.0) -> void:
	viaje_auto = false
	if secs <= 0.0:
		viaje = v
	else:
		create_tween().tween_property(self, "viaje", v, secs)

func _on_drop(_bar: int) -> void:
	if not GameState.playing():
		return
	if player:
		wave(player.global_position, col_b, 45.0, 1.2 * clampf(viaje + 0.3, 0.0, 1.0))
	glitch(0.6)

# --- por frame --------------------------------------------------------------------------

func _process(delta: float) -> void:
	var dt := delta / maxf(Engine.time_scale, 0.0001)
	if viaje_auto:
		viaje = lerpf(viaje_from, viaje_to, Music.progress())
	_energy = lerpf(_energy, Music.energy(), 1.0 - exp(-2.5 * dt))
	_glitch = maxf(_glitch - dt * 6.0, 0.0)
	_tint.a = maxf(_tint.a - dt * 2.0, 0.0)
	_sat_now = lerpf(_sat_now, saturation, 1.0 - exp(-3.0 * dt))
	for w in _waves:
		w.t += dt
	_waves = _waves.filter(func(w): return w.t < WAVE_LIFE)
	_push()
	var on := _glitch > 0.01 or _pixel > 0.01 or _tint.a > 0.005 or absf(_sat_now - 1.0) > 0.02
	_post.visible = on   # leer la pantalla cuesta: sólo cuando se usa
	if on:
		var m := _post.material as ShaderMaterial
		m.set_shader_parameter("glitch", _glitch)
		m.set_shader_parameter("pixel", _pixel)
		m.set_shader_parameter("saturation", _sat_now)
		m.set_shader_parameter("tint", _tint)

func _push() -> void:
	var beat := Music.beat_pulse(5.0) * pulse * (1.0 if bool(Progress.settings.beat_pulse) else 0.0)
	var a := col_a
	var b := col_b
	if hue_spin != 0.0 and Music.is_playing():
		var off := Music.beat_float() / Music.BEATS_PER_BAR * hue_spin
		a.h = fposmod(a.h + off, 1.0)
		b.h = fposmod(b.h + off, 1.0)
	var at := player.global_position if is_instance_valid(player) and player.is_inside_tree() else Vector3.ZERO
	for id in _mats:
		var m: ShaderMaterial = _mats[id]
		m.set_shader_parameter("u_beat", beat)
		m.set_shader_parameter("u_energy", _energy)
		m.set_shader_parameter("u_viaje", viaje)
		m.set_shader_parameter("u_glow", glow * glow_mult)
		m.set_shader_parameter("u_a", a)
		m.set_shader_parameter("u_b", b)
		m.set_shader_parameter("u_player", at)
		m.set_shader_parameter("u_line", a)
	if _sky:
		_sky.set_shader_parameter("u_siren", siren)
		_sky.set_shader_parameter("u_eye", eye)
		_sky.set_shader_parameter("u_gaze", Vector2(clampf(at.x / 50.0, -1, 1), clampf(-at.z / 80.0 - 0.3, -1, 1)))
	var ws := PackedVector4Array()
	var cs := PackedColorArray()
	for i in 3:
		if i < _waves.size():
			var w := _waves[i]
			ws.append(Vector4(w.p.x, w.p.y, w.t * w.v, w.s * (1.0 - w.t / WAVE_LIFE)))
			cs.append(w.c)
		else:
			ws.append(Vector4.ZERO)
			cs.append(Color.BLACK)
	for id in [&"floor", &"overlay"]:
		mat(id).set_shader_parameter("u_wave", ws)
		mat(id).set_shader_parameter("u_wave_col", cs)
