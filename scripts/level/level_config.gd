## Un nivel = un tema de ERROR 404. Lee data/tracks.json y deriva todo lo que el nivel necesita:
## tamaño del barrio, polis, cuántos cogollos hay que juntar y CUÁNDO aparece cada uno,
## para que la parada recién abra cerca del final del tema (el nivel dura lo que dura la canción).
class_name LevelConfig
extends RefCounted

const TRACKS_PATH := "res://data/tracks.json"
const LEVELS_PATH := "res://data/levels.json"   ## giro, escena, ajustes e historia de cada tema
const INTRO_BEATS := 4          ## cuenta 4-3-2-1 al tempo antes de largar
const OPEN_AT := 0.80           ## fracción del tema en la que aparece el último cogollo
const SECONDS_PER_COGOLLO := 14.0

var number: int = 1             ## 1..19
var track: Dictionary
var blocks_x: int = 4
var blocks_z: int = 4
var blocks: int:                ## lado más largo del mapa, en cuadras
	get: return maxi(blocks_x, blocks_z)
var level_seed: int = 7
var plaza_count: int = 3
var cops_per_heat: Array[int] = [5, 7, 9, 12]
var cars_per_heat: Array[int] = [0, 0, 1, 2]
var heat_gain_scale: float = 1.0
var cogollos: int = 10
var spawn_times: PackedFloat32Array   ## segundos del tema en que aparece cada cogollo
## --- de data/levels.json ---
var data: Dictionary = {}       ## el bloque crudo del tema
var twist: StringName = &"tutorial"
var scene: StringName = &"day"  ## day | dusk | night | psico
var no_cops: bool = false
var start_heat: float = 0.0
var cluster: int = 1            ## los cogollos salen de a `cluster`
var params: Dictionary = {}
## --- diseño por tema (docs/niveles.md §6) ---
var map: Dictionary = {}        ## type, x, z, street, closed, ... (LevelBuilder)
var camera: Dictionary = {}     ## preset + ajustes (FollowCamera)
var feel: Dictionary = {}       ## pulse, trauma
var skin: Dictionary = {}       ## paleta y dibujo del piso (WorldSkin)
var viaje := Vector2.ZERO       ## viaje al empezar y al terminar el tema (0..1)
var story: Array = []           ## momentos de la historia (StoryDirector)
var item: StringName = &"cogollo"   ## qué se junta: cogollo | paquete | alhaja | recuerdo
var rain: int = 0               ## los últimos N caen todos juntos (lluvia de cogollos)
var intro_lines: PackedStringArray
var outro_lines: PackedStringArray

static var _tracks: Array = []
static var _levels: Dictionary = {}   ## número -> bloque

static func level_data(n: int) -> Dictionary:
	if _levels.is_empty():
		var txt := FileAccess.get_file_as_string(LEVELS_PATH)
		var parsed: Variant = JSON.parse_string(txt) if txt != "" else null
		if parsed is Dictionary:
			for l in parsed.get("levels", []):
				_levels[int(l.get("number", 0))] = l
	return _levels.get(n, {})

## Objetivo para mostrar en la intro ({n} = cantidad de cogollos).
func goal_text() -> String:
	return String(data.get("goal", "Juntá {n} cogollos y tomate el bondi antes de que termine el tema")).replace("{n}", str(cogollos))

func param(key: String, default: Variant) -> Variant:
	return params.get(key, default)

static func tracks() -> Array:
	if _tracks.is_empty():
		var txt := FileAccess.get_file_as_string(TRACKS_PATH)
		var data: Variant = JSON.parse_string(txt) if txt != "" else null
		if data is Dictionary:
			_tracks = data.get("tracks", [])
		if _tracks.is_empty():
			push_warning("No hay data/tracks.json: correr tools/audio/import_songs.py")
	return _tracks

static func count() -> int:
	return tracks().size()

static func track_info(n: int) -> Dictionary:
	var t := tracks()
	return t[clampi(n - 1, 0, t.size() - 1)] if not t.is_empty() else {}

static func for_level(n: int) -> LevelConfig:
	var c := LevelConfig.new()
	c.number = n
	c.track = track_info(n)
	var total := maxi(count(), 1)
	var k := clampf(float(n - 1) / maxf(total - 1, 1), 0.0, 1.0)  # 0 = primer tema, 1 = último
	c.level_seed = 1000 + n * 37
	c.blocks_x = 3 if n <= 2 else (4 if k < 0.6 else 5)
	c.blocks_z = c.blocks_x
	c.plaza_count = 2 if c.blocks == 3 else (3 if c.blocks == 4 else 5)
	var base := 2 + roundi(k * 6.0)                       # 2..8 polis al arrancar
	c.cops_per_heat = [base, base + 2, base + 4, base + 6]
	var cars := 1 if n >= 6 else 0
	c.cars_per_heat = [0, 0, cars, cars + (1 if n >= 12 else 0)]
	c.heat_gain_scale = lerpf(0.7, 1.25, k)
	var dur := float(c.track.get("duration", 150.0))
	var bpm := float(c.track.get("bpm", 95.0))
	c.cogollos = cogollo_count(dur)
	c._apply_level_data(level_data(n))
	c.spawn_times = schedule(dur, c.cogollos, intro_seconds(bpm) + float(c.track.get("beat_offset", 0.0)), c.cluster, c.rain)
	return c

## Pisa lo calculado con lo que diga data/levels.json para este tema.
func _apply_level_data(d: Dictionary) -> void:
	data = d
	twist = StringName(d.get("twist", "tutorial"))
	scene = StringName(d.get("scene", "day"))
	no_cops = bool(d.get("no_cops", false))
	start_heat = float(d.get("start_heat", 0.0))
	cluster = maxi(int(d.get("cluster", 1)), 1)
	params = d.get("params", {})
	intro_lines = PackedStringArray(d.get("intro", []))
	outro_lines = PackedStringArray(d.get("outro", []))
	map = d.get("map", {})
	camera = d.get("camera", {})
	feel = d.get("feel", {})
	skin = d.get("skin", {})
	story = d.get("story", [])
	item = StringName(d.get("item", "cogollo"))
	rain = int(d.get("rain", 0))
	var v: Array = d.get("viaje", [0.0, 0.0])
	viaje = Vector2(v[0], v[1])
	blocks_x = int(map.get("x", blocks_x))
	blocks_z = int(map.get("z", blocks_z))
	plaza_count = int(map.get("plazas", plaza_count))
	if d.has("cops"):  # cuántos polis por estrella, a mano
		for i in cops_per_heat.size():
			cops_per_heat[i] = int(d.cops[i])
	if d.has("cogollos"):
		cogollos = int(d.cogollos)
	if d.has("cops_scale"):
		var sc := float(d.cops_scale)
		for i in cops_per_heat.size():
			cops_per_heat[i] = maxi(roundi(cops_per_heat[i] * sc), 1)
	if d.has("cars_per_heat"):
		for i in cars_per_heat.size():
			cars_per_heat[i] = int(d.cars_per_heat[i])
	if d.has("cars"):
		var extra := int(d.cars)
		for i in cars_per_heat.size():
			cars_per_heat[i] += extra
	if no_cops:
		cops_per_heat = [0, 0, 0, 0]
		cars_per_heat = [0, 0, 0, 0]

const ITEMS := {
	&"cogollo": ["cogollo", "cogollos", "Juntá los cogollos"],
	&"paquete": ["paquete", "paquetes", "Juntá los paquetes"],
	&"alhaja": ["alhaja", "alhajas", "Juntá las alhajas"],
	&"recuerdo": ["recuerdo", "recuerdos", "Juntá los recuerdos"],
}

func item_text(i: int) -> String:
	return ITEMS.get(item, ITEMS[&"cogollo"])[i]

static func intro_seconds(bpm: float) -> float:
	return INTRO_BEATS * 60.0 / maxf(bpm, 30.0)

static func cogollo_count(duration: float) -> int:
	return clampi(roundi(duration / SECONDS_PER_COGOLLO), 6, 20)

## Los dos primeros salen juntos al largar; el resto se reparte parejo hasta OPEN_AT del tema.
## Ir rápido no sirve de mucho: el último cogollo no existe antes de ese momento.
## rain > 0: los últimos N salen todos juntos al final (después de la seca, llueve).
## cluster > 1: salen de a grupos (cada grupo toma el horario de su último integrante).
static func schedule(duration: float, n: int, intro: float, cluster: int = 1, rain: int = 0) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var last := maxf(duration * OPEN_AT, intro + 1.0)
	var steps := maxf(n - 2 - maxi(rain - 1, 0), 1)
	var spacing := (last - intro) / steps
	for i in n:
		out.append(intro if i < 2 else minf(intro + (i - 1) * spacing, last))
	out[n - 1] = last
	if cluster > 1:
		for i in n:
			out[i] = out[mini((i / cluster) * cluster + cluster - 1, n - 1)]
	return out
