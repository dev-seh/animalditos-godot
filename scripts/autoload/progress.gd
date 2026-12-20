## Progreso y opciones del jugador, guardados como JSON (escritura atómica + .bak).
## Sólo datos planos: números de tema, tiempos, medallas y ajustes.
extends Node

signal settings_changed

const SAVE_VERSION := 1
const PATH := "user://progreso.json"
## Medallas por tema: escapar, escapar antes de que termine el tema, combo de ritmo.
const MEDALS := ["escape", "in_time", "rhythm"]
const RHYTHM_MEDAL_COMBO := 16

var settings := {
	"music_volume": 0.8,
	"sfx_volume": 0.8,
	"shake": 1.0,            ## 0..1
	"audio_offset_ms": 0.0,  ## + = el juego espera más (si sentís que el beat llega tarde)
	"beat_assist": false,    ## ventana de ritmo más grande
	"beat_pulse": true,      ## la cámara y el HUD laten con el beat
	"reduce_flash": false,   ## sin glitch ni destellos: tintes suaves
	"fullscreen": false,
	"character": "seh",
	"quality": "alto",       ## alto | medio | bajo (ver apply_settings)
	"vsync": true,
}
const QUALITIES := ["alto", "medio", "bajo"]
## "levels": { "1": {"best_time": 123.4, "best_combo": 20, "medals": ["escape", ...], "plays": 3} }
var levels := {}
var last_level: int = 1
## Decisiones de la historia (ej. "lado_a": "bien" | "mal", lo elige el tema 4).
var story := {}
## Para tests / desarrollo: no escribir a disco.
var persist: bool = true

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load()
	apply_settings()

# --- consultas ------------------------------------------------------------------

func level_data(n: int) -> Dictionary:
	return levels.get(str(n), {})

func is_unlocked(n: int) -> bool:
	return n <= 1 or level_data(n - 1).get("medals", []).has("escape")

func medals_for(n: int) -> Array:
	return level_data(n).get("medals", [])

func total_medals() -> int:
	var t := 0
	for k in levels:
		t += (levels[k].get("medals", []) as Array).size()
	return t

func highest_unlocked(count: int) -> int:
	var n := 1
	while n < count and is_unlocked(n + 1):
		n += 1
	return n

# --- registro de partidas -------------------------------------------------------

## Guarda un resultado. Devuelve las medallas NUEVAS (para festejarlas en la pantalla de fin).
func record_result(n: int, escaped: bool, time: float, in_time: bool, best_combo: int) -> Array:
	var d: Dictionary = level_data(n).duplicate(true)
	d["plays"] = int(d.get("plays", 0)) + 1
	var medals: Array = d.get("medals", []).duplicate()
	var earned := []
	if escaped:
		if not medals.has("escape"): earned.append("escape")
		if in_time and not medals.has("in_time"): earned.append("in_time")
		if not d.has("best_time") or time < float(d["best_time"]):
			d["best_time"] = snappedf(time, 0.01)
	if best_combo >= RHYTHM_MEDAL_COMBO and not medals.has("rhythm"):
		earned.append("rhythm")
	d["best_combo"] = maxi(int(d.get("best_combo", 0)), best_combo)
	medals.append_array(earned)
	d["medals"] = medals
	levels[str(n)] = d
	last_level = n
	save()
	return earned

func set_story(key: String, value: Variant) -> void:
	story[key] = value
	save()

func set_setting(key: String, value: Variant) -> void:
	settings[key] = value
	apply_settings()
	save()
	settings_changed.emit()

func apply_settings() -> void:
	var music := AudioServer.get_bus_index(&"Music")
	var sfx := AudioServer.get_bus_index(&"SFX")
	if music >= 0:
		_set_bus(music, float(settings.music_volume))
	if sfx >= 0:
		_set_bus(sfx, float(settings.sfx_volume))
	_apply_quality()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.vsync else DisplayServer.VSYNC_DISABLED)
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want and (settings.fullscreen or DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN):
			DisplayServer.window_set_mode(want)

## Calidad gráfica. Alto: MSAA 2x, sombras 4096. Medio: FXAA, sombras 2048.
## Bajo: sin MSAA, render 3D al 75% con FSR, sin sombra del sol ni luces de faroles (las apaga el juego).
func _apply_quality() -> void:
	var q := String(settings.quality)
	if q not in QUALITIES:
		q = "alto"
		settings.quality = q
	var root := get_tree().root
	root.msaa_3d = Viewport.MSAA_4X if q == "alto" else Viewport.MSAA_DISABLED
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == "medio" else Viewport.SCREEN_SPACE_AA_DISABLED
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if q == "bajo" else Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale = 0.75 if q == "bajo" else 1.0
	RenderingServer.directional_shadow_atlas_set_size(4096 if q == "alto" else 2048, true)

func low_quality() -> bool:
	return settings.quality == "bajo"

static func _set_bus(idx: int, slider01: float) -> void:
	var g := clampf(slider01, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, g <= 0.0)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(g * g, 0.0001)))  # curva cuadrática: el slider se siente parejo

# --- disco ------------------------------------------------------------------------

func capture() -> Dictionary:
	return {"version": SAVE_VERSION, "settings": settings, "levels": levels, "last_level": last_level, "story": story}

func apply(data: Dictionary) -> void:
	var s: Dictionary = data.get("settings", {})
	for k in s:
		if settings.has(k):
			settings[k] = s[k]
	levels = data.get("levels", {})
	for k in levels:
		var d: Dictionary = levels[k]
		d["plays"] = int(d.get("plays", 0))
		d["best_combo"] = int(d.get("best_combo", 0))
	last_level = int(data.get("last_level", 1))
	story = data.get("story", {})

func save() -> void:
	if persist:
		var err := save_atomic(PATH, capture())
		if err != OK:
			push_warning("No se pudo guardar el progreso (%s)" % error_string(err))

func _load() -> void:
	var data := load_save(PATH)
	if data.is_empty():
		return
	if int(data["version"]) > SAVE_VERSION:
		push_warning("El progreso es de una versión más nueva del juego; no se carga.")
		persist = false  # no pisarlo
		return
	apply(data)

static func save_atomic(path: String, data: Dictionary) -> Error:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	if not f.store_string(JSON.stringify(data, "\t")):
		return ERR_FILE_CANT_WRITE
	f.close()
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".bak"):
			DirAccess.remove_absolute(path + ".bak")
		DirAccess.rename_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(tmp, path)

static func load_save(path: String) -> Dictionary:
	for p in [path, path + ".bak"]:
		if FileAccess.file_exists(p):
			var json := JSON.new()
			if json.parse(FileAccess.get_file_as_string(p)) == OK and json.data is Dictionary and json.data.has("version"):
				var data: Dictionary = json.data
				data["version"] = int(data["version"])  # JSON devuelve float
				return data
	return {}
