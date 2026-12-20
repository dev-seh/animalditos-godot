## Un nivel = un tema de ERROR 404. Lee data/tracks.json y deriva todo lo que el nivel necesita:
## tamaño del barrio, polis, cuántos cogollos hay que juntar y CUÁNDO aparece cada uno,
## para que la parada recién abra cerca del final del tema (el nivel dura lo que dura la canción).
class_name LevelConfig
extends RefCounted

const TRACKS_PATH := "res://data/tracks.json"
const INTRO_BEATS := 4          ## cuenta 4-3-2-1 al tempo antes de largar
const OPEN_AT := 0.80           ## fracción del tema en la que aparece el último cogollo
const SECONDS_PER_COGOLLO := 14.0

var number: int = 1             ## 1..19
var track: Dictionary
var blocks: int = 4
var level_seed: int = 7
var plaza_count: int = 3
var cops_per_heat: Array[int] = [5, 7, 9, 12]
var cars_per_heat: Array[int] = [0, 0, 1, 2]
var heat_gain_scale: float = 1.0
var cogollos: int = 10
var spawn_times: PackedFloat32Array   ## segundos del tema en que aparece cada cogollo

static var _tracks: Array = []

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
	c.blocks = 3 if n <= 2 else (4 if k < 0.6 else 5)
	c.plaza_count = 2 if c.blocks == 3 else (3 if c.blocks == 4 else 5)
	var base := 2 + roundi(k * 6.0)                       # 2..8 polis al arrancar
	c.cops_per_heat = [base, base + 2, base + 4, base + 6]
	var cars := 1 if n >= 6 else 0
	c.cars_per_heat = [0, 0, cars, cars + (1 if n >= 12 else 0)]
	c.heat_gain_scale = lerpf(0.7, 1.25, k)
	var dur := float(c.track.get("duration", 150.0))
	var bpm := float(c.track.get("bpm", 95.0))
	c.cogollos = cogollo_count(dur)
	c.spawn_times = schedule(dur, c.cogollos, intro_seconds(bpm) + float(c.track.get("beat_offset", 0.0)))
	return c

static func intro_seconds(bpm: float) -> float:
	return INTRO_BEATS * 60.0 / maxf(bpm, 30.0)

static func cogollo_count(duration: float) -> int:
	return clampi(roundi(duration / SECONDS_PER_COGOLLO), 6, 20)

## Los dos primeros salen juntos al largar; el resto se reparte parejo hasta OPEN_AT del tema.
## Ir rápido no sirve de mucho: el último cogollo no existe antes de ese momento.
static func schedule(duration: float, n: int, intro: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var last := maxf(duration * OPEN_AT, intro + 1.0)
	var spacing := (last - intro) / maxf(n - 2, 1)
	for i in n:
		out.append(intro if i < 2 else intro + (i - 1) * spacing)
	out[n - 1] = last
	return out
