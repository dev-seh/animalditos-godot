## Cuenta la historia MIENTRAS jugás: diálogos cortos de Seh y Briz atados al avance del tema o a lo que pasa.
## data/levels.json → "story": lista de momentos
##   {"at": 0.4, "say": ["Seh: ..."]}        al 40% del tema
##   {"on": "spotted", "say": [...]}         la primera vez que pasa ese evento
## Eventos comunes: start, first_item, half_items, last_items, spotted, lost_them, flow, dodge, drop, open, overtime.
## Los giros agregan los suyos con fire() (boss_hit_1, lap_2, gates...). Cada momento suena una sola vez.
class_name StoryDirector
extends Node

signal line_started(speaker: String, text: String)

const SECS_PER_CHAR := 0.048
const MIN_SECS := 1.9
const GAP := 0.25
const VOICE := {"Seh": 1.25, "Briz": 0.85}
const MAX_QUEUE := 4

var hud: Hud
var moments: Array = []
var queue: Array[String] = []
var _done := {}
var _left := 0.0
var _blips := 0
var _blip_t := 0.0
var _pitch := 1.0

func setup(config: LevelConfig, p_hud: Hud) -> void:
	moments = config.story
	hud = p_hud

## Dispara un evento de la historia (una sola vez por partida).
func fire(event: String) -> bool:
	var hit := false
	for i in moments.size():
		if not _done.has(i) and String(moments[i].get("on", "")) == event:
			_done[i] = true
			hit = true
			if event == "open" or event.begins_with("boss_") or event == "rain":
				queue.clear()   # lo importante no hace cola atrás de un chiste viejo
			say(moments[i].get("say", []))
	return hit

func say(lines: Array) -> void:
	for l in lines:
		if queue.size() < MAX_QUEUE:   # si se juntan muchas cosas, no hacer fila de un minuto
			queue.append(String(l))

## Las líneas de un momento "at" que ya pasó de largo no se pierden: salen en cuanto hay lugar.
func advance(progress: float) -> void:
	for i in moments.size():
		if not _done.has(i) and moments[i].has("at") and progress >= float(moments[i].at):
			_done[i] = true
			say(moments[i].get("say", []))

static func line_seconds(text: String) -> float:
	return maxf(text.length() * SECS_PER_CHAR, MIN_SECS)

func _process(delta: float) -> void:
	if GameState.game_over:
		if not queue.is_empty() or _left > 0.0:
			queue.clear()
			_left = 0.0
			if hud: hud.hide_line()
		return
	if GameState.playing() and Music.is_playing() and not GameState.overtime:
		advance(Music.progress())
	_talk(delta)
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0 and queue.is_empty() and hud:
			hud.hide_line()
		return
	if queue.is_empty():
		return
	var line: String = queue.pop_front()
	var cut := line.find(":")
	var who := line.substr(0, cut) if cut > 0 and cut < 8 else ""
	var text := line.substr(cut + 1).strip_edges() if who != "" else line
	_left = line_seconds(text) + GAP
	_pitch = VOICE.get(who, 1.0)
	_blips = clampi(text.length() / 5, 2, 9)
	_blip_t = 0.0
	if hud: hud.show_line(who, text)
	line_started.emit(who, text)

## Voces de mentirita: un blip por sílaba.
func _talk(delta: float) -> void:
	if _blips <= 0:
		return
	_blip_t -= delta
	if _blip_t <= 0.0:
		_blip_t = randf_range(0.07, 0.11)
		_blips -= 1
		Music.sfx(&"voice", _pitch * randf_range(0.9, 1.12), -7.0)
