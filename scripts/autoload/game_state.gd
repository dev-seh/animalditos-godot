## Estado global de la partida: personaje y tema elegidos, nivel de bardo, combo de ritmo y fin de partida.
extends Node

signal heat_changed(level: int, meter: float)
signal player_caught(reason: String)
signal player_escaped
signal sighting(position: Vector3)
signal combo_changed(combo: int, hit: int)  ## hit = Music.Hit
signal flow_changed(on: bool)
signal gear_changed(gear: int, up: bool)  ## marcha del sprint al ritmo (0 = sprint común, MAX_GEAR = FLOW)
signal threat(beat: int)                  ## un poli se va a tirar encima en ese beat (para el anillo y el HUD)
signal device_changed(gamepad: bool)

const CHARACTERS := {
	&"seh": preload("res://resources/characters/seh.tres"),
	&"briz": preload("res://resources/characters/briz.tres"),
}
const MAX_HEAT := 3
const HEAT_GAIN := 0.55      ## por segundo mientras te ven
const HEAT_DECAY := 0.08     ## por segundo sin que te vean
const DECAY_DELAY := 4.0     ## segundos sin ser visto antes de que baje
const FLOW_COMBO := 8        ## pasitos seguidos en el beat para entrar en FLOW (= la última marcha)
const COMBO_IDLE_BEATS := 4  ## beats sin pasito y se corta el combo (y baja una marcha)
## MARCHAS: cada pasito en el beat suma a la racha; con estas rachas subís de marcha. La 4 es FLOW.
## Fuera de tempo NO te frena ni te tira: bajás UNA marcha (premia y no castiga).
const GEAR_STEPS := [0, 1, 3, 5, FLOW_COMBO]
const MAX_GEAR := 4
## Perderlos al ritmo: sin que te vean, el bardo baja antes y más rápido cuanto más alta la marcha.
const GEAR_DECAY := 1.0      ## × HEAT_DECAY extra por marcha (marcha 4 = 5 veces más rápido)
const GEAR_DELAY := 0.6      ## seg menos de espera por marcha antes de que empiece a bajar
const DODGE_HEAT := 0.35     ## zafarle a un manotazo en el beat baja el bardo

var selected: StringName = &"seh"
var heat_meter: float = 0.0  ## 0..MAX_HEAT; el nivel (estrellas) es ceil(meter)
var heat_level: int = 0
var game_over: bool = false
var started: bool = false    ## false durante la cuenta 4-3-2-1
var level_number: int = 1    ## 1..19 (tema de ERROR 404)
var heat_gain_scale: float = 1.0
var overtime: bool = false   ## se terminó el tema y no llegaste: bardo al máximo
var combo: int = 0
var best_combo: int = 0
var flow: bool = false
var gear: int = 0
var streak: int = 0          ## pasitos en el beat desde la última bajada de marcha
var threat_beat: int = -1    ## próximo beat en que algún poli se tira encima (-1 = ninguno)
var run_time: float = 0.0
var skip_intro: bool = false ## tests: sin cuenta regresiva
var invulnerable: bool = false ## tools/bench: los polis no te agarran
var menu_screen: StringName = &"title"  ## a qué pantalla vuelve el menú
var gamepad: bool = false    ## último dispositivo usado (para mostrar los controles correctos)
var recent_errors: Array[float] = []    ## seg de error de los últimos pasitos (para calibrar)
var vision_mult: float = 1.0 ## lo tocan los giros del nivel: noche, velón, zen... (× distancia de visión de los polis)
var song_vision: float = 1.0 ## en las partes calmas del tema los polis aflojan; en el estribillo miran más lejos
var _last_hit_beat: int = -100
var _seen_this_frame: bool = false
var _unseen_time: float = 0.0

func _ready() -> void:
	_register_inputs()

func _register_inputs() -> void:
	var keys := {
		&"move_up": [KEY_W, KEY_UP], &"move_down": [KEY_S, KEY_DOWN],
		&"move_left": [KEY_A, KEY_LEFT], &"move_right": [KEY_D, KEY_RIGHT],
		&"sprint": [KEY_SHIFT, KEY_SPACE], &"walk": [KEY_CTRL], &"retry": [KEY_R],
		&"smoke": [KEY_CTRL], &"shoot": [KEY_J], &"spray": [KEY_K],  # smoke = mismo botón que caminar
		&"pause": [KEY_ESCAPE, KEY_P],
	}
	var axes := {
		&"move_up": [JOY_AXIS_LEFT_Y, -1.0], &"move_down": [JOY_AXIS_LEFT_Y, 1.0],
		&"move_left": [JOY_AXIS_LEFT_X, -1.0], &"move_right": [JOY_AXIS_LEFT_X, 1.0],
	}
	var buttons := {&"sprint": JOY_BUTTON_A, &"walk": JOY_BUTTON_B, &"retry": JOY_BUTTON_Y, &"smoke": JOY_BUTTON_B,
		&"shoot": JOY_BUTTON_RIGHT_SHOULDER, &"spray": JOY_BUTTON_LEFT_SHOULDER,
		&"pause": JOY_BUTTON_START}
	var clicks := {&"shoot": MOUSE_BUTTON_LEFT, &"spray": MOUSE_BUTTON_RIGHT}
	for action in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.2)
		for k in keys[action]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)
		if axes.has(action):
			var m := InputEventJoypadMotion.new()
			m.axis = axes[action][0]
			m.axis_value = axes[action][1]
			InputMap.action_add_event(action, m)
		if buttons.has(action):
			var b := InputEventJoypadButton.new()
			b.button_index = buttons[action]
			InputMap.action_add_event(action, b)
		if clicks.has(action):
			var click := InputEventMouseButton.new()
			click.button_index = clicks[action]
			InputMap.action_add_event(action, click)

func _input(event: InputEvent) -> void:
	var pad := event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5)
	var kbm := event is InputEventKey or event is InputEventMouseButton
	if (pad and not gamepad) or (kbm and gamepad):
		gamepad = pad
		device_changed.emit(gamepad)

func stats() -> CharacterStats:
	return CHARACTERS[selected]

## Se puede jugar (terminó la cuenta y no terminó la partida).
func playing() -> bool:
	return started and not game_over

func reset_run() -> void:
	heat_meter = 0.0
	heat_level = 0
	game_over = false
	started = false
	overtime = false
	combo = 0
	best_combo = 0
	flow = false
	gear = 0
	streak = 0
	threat_beat = -1
	run_time = 0.0
	vision_mult = 1.0
	song_vision = 1.0
	_unseen_time = 0.0
	_last_hit_beat = -100
	heat_changed.emit(heat_level, heat_meter)

## Registra un pasito / tiro juzgado contra el beat (hit = Music.Hit).
func register_rhythm(hit: int, beat_index: int, error: float = 0.0) -> void:
	if hit == 0:
		combo = 0
		_shift_down()
	else:
		combo += 1
		best_combo = maxi(best_combo, combo)
		_last_hit_beat = beat_index
		recent_errors.append(error)
		if recent_errors.size() > 16:
			recent_errors.remove_at(0)
		streak += 1
		_set_gear(gear_for(streak))
	combo_changed.emit(combo, hit)

## Lo llama el juego en cada beat: sin pasitos durante un compás se corta el combo y baja una marcha
## (y otra por cada compás más que pases sin pasitos).
func on_beat(beat_index: int) -> void:
	if (combo > 0 or gear > 0) and beat_index - _last_hit_beat > COMBO_IDLE_BEATS:
		_last_hit_beat = beat_index
		var had := combo > 0
		combo = 0
		_shift_down()
		if had:
			combo_changed.emit(0, -1)

static func gear_for(p_streak: int) -> int:
	var g := 0
	for i in GEAR_STEPS.size():
		if p_streak >= GEAR_STEPS[i]:
			g = i
	return g

func _shift_down() -> void:
	if gear > 0:
		_set_gear(gear - 1)
	streak = GEAR_STEPS[gear]

func _set_gear(g: int) -> void:
	g = clampi(g, 0, MAX_GEAR)
	if g != gear:
		var up := g > gear
		gear = g
		gear_changed.emit(gear, up)
	_set_flow(gear >= MAX_GEAR)

## Un poli avisa que se tira en ese beat (varios en el mismo beat cuentan como un aviso).
func mark_threat(beat_index: int) -> bool:
	if beat_index <= threat_beat:
		return false
	threat_beat = beat_index
	threat.emit(beat_index)
	return true

## Le zafaste a un manotazo: baja un poco el bardo.
func relieve_heat(amount: float = DODGE_HEAT) -> void:
	heat_meter = maxf(heat_meter - amount, 0.0)
	heat_level = level_for(heat_meter)
	heat_changed.emit(heat_level, heat_meter)

func _set_flow(on: bool) -> void:
	if on != flow:
		flow = on
		flow_changed.emit(flow)

## Error promedio de los últimos pasitos (seg, + = tarde). Sirve para sugerir la calibración.
func average_error() -> float:
	if recent_errors.size() < 6:
		return NAN
	var sorted := recent_errors.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]  # mediana: ignora los pifies

## Lo llama un poli (o patrullero) cada frame que ve al jugador.
func report_seen(pos: Vector3) -> void:
	if not _seen_this_frame:
		sighting.emit(pos)
	_seen_this_frame = true

func catch_player(reason: String = "Te agarraron") -> void:
	if game_over or invulnerable: return
	game_over = true
	player_caught.emit(reason)

func escape() -> void:
	if game_over: return
	game_over = true
	player_escaped.emit()

func _physics_process(delta: float) -> void:
	if game_over:
		_seen_this_frame = false
		return
	if started:
		run_time += delta
	var old_level := heat_level
	if overtime:
		heat_meter = float(MAX_HEAT)
	else:
		heat_meter = step_heat(heat_meter, _seen_this_frame, _unseen_time, delta * (heat_gain_scale if _seen_this_frame else 1.0), gear)
	_unseen_time = 0.0 if _seen_this_frame else _unseen_time + delta
	heat_level = level_for(heat_meter)
	if heat_level != old_level or _seen_this_frame:
		heat_changed.emit(heat_level, heat_meter)
	_seen_this_frame = false

static func step_heat(meter: float, seen: bool, unseen_time: float, delta: float, p_gear: int = 0) -> float:
	if seen:
		return minf(meter + HEAT_GAIN * delta, float(MAX_HEAT))
	if unseen_time > DECAY_DELAY - GEAR_DELAY * p_gear:
		return maxf(meter - HEAT_DECAY * (1.0 + GEAR_DECAY * p_gear) * delta, 0.0)
	return meter

static func level_for(meter: float) -> int:
	return clampi(ceili(meter - 0.001), 0, MAX_HEAT)
