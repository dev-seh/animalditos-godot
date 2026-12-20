## Música del disco ERROR 404, reloj de ritmo y efectos de sonido.
## - Crea los buses Music / SFX (con low-pass en Music para pausa / "te agarraron").
## - song_time() compensa latencia de salida y la calibración del jugador: es lo que se ESCUCHA.
## - Emite beat(n) y bar(n) siguiendo el tema, y juzga si una acción cayó en el beat.
## - SFX sintetizados (no hay samples todavía): Music.sfx(&"pickup").
extends Node

signal beat(n: int)
signal bar(n: int)
signal song_finished

enum Hit { MISS, GOOD, PERFECT }

const PERFECT_WINDOW := 0.065
const GOOD_WINDOW := 0.13
const ASSIST_SCALE := 1.5
const BEATS_PER_BAR := 4

var track: Dictionary = {}       ## el tema que suena (ver LevelConfig.tracks())
var bpm: float = 95.0
var beat_offset: float = 0.0
var period: float = 60.0 / 95.0
var loop: bool = false
var last_error: float = 0.0      ## seg respecto del beat más cercano en el último judge() (+ = tarde)

var _a: AudioStreamPlayer
var _b: AudioStreamPlayer
var _cur: AudioStreamPlayer
var _last_beat: int = -1
var _lowpass: AudioEffectLowPassFilter
var _flow_eq: AudioEffectEQ6     ## FLOW "abre" el tema: graves y brillo un poco arriba
var _flow_amount: float = 0.0
var _flow_tw: Tween
var _sfx := {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_next := 0
var _fade_tw: Tween

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	_a = _make_player()
	_b = _make_player()
	_cur = _a
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_sfx_players.append(p)
	_build_sfx()
	Progress.apply_settings()  # ahora que existen los buses

func _make_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = &"Music"
	p.finished.connect(_on_finished.bind(p))
	add_child(p)
	return p

func _setup_buses() -> void:
	for bus_name in [&"Music", &"SFX"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, &"Master")
	var music := AudioServer.get_bus_index(&"Music")
	_lowpass = AudioEffectLowPassFilter.new()
	_lowpass.cutoff_hz = 900.0
	AudioServer.add_bus_effect(music, _lowpass)
	AudioServer.set_bus_effect_enabled(music, AudioServer.get_bus_effect_count(music) - 1, false)
	_flow_eq = AudioEffectEQ6.new()
	AudioServer.add_bus_effect(music, _flow_eq)
	# limitador de seguridad en Master (los masters ya vienen a -1 dBTP; los SFX suman encima)
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, lim)

# --- reproducción -------------------------------------------------------------------

## Arranca un tema para jugar (desde el principio, sin fundido).
func play_track(t: Dictionary, from_sec: float = 0.0, p_loop: bool = false) -> void:
	_set_track(t)
	loop = p_loop
	var stream := load(t.file) as AudioStream
	if _fade_tw: _fade_tw.kill()
	_other().stop()
	_cur.stream = stream
	_cur.volume_db = 0.0
	_cur.stream_paused = false
	_cur.play(from_sec)
	_last_beat = floori(beat_float()) if from_sec > 0.0 else -1

## Preview en menús: entra con fundido desde el medio del tema, en loop.
func preview(t: Dictionary, secs: float = 0.8) -> void:
	if not track.is_empty() and track.get("file") == t.get("file") and _cur.playing:
		return
	_set_track(t)
	loop = true
	var stream := load(t.file) as AudioStream
	var old := _cur
	_cur = _other()
	_cur.stream = stream
	_cur.volume_db = -40.0
	_cur.stream_paused = false
	_cur.play(float(t.get("duration", 120.0)) * 0.35)
	_last_beat = floori(beat_float())
	if _fade_tw: _fade_tw.kill()
	_fade_tw = create_tween().set_parallel(true)
	_fade_tw.tween_property(_cur, "volume_db", 0.0, secs)
	_fade_tw.tween_property(old, "volume_db", -40.0, secs)
	_fade_tw.chain().tween_callback(old.stop)

func stop(secs: float = 0.0) -> void:
	if _fade_tw: _fade_tw.kill()
	if secs <= 0.0:
		_a.stop(); _b.stop()
		return
	_fade_tw = create_tween()
	_fade_tw.tween_property(_cur, "volume_db", -40.0, secs)
	_fade_tw.tween_callback(_cur.stop)

func set_paused(paused: bool) -> void:
	_cur.stream_paused = paused
	set_muffled(paused)

func set_muffled(on: bool) -> void:
	var music := AudioServer.get_bus_index(&"Music")
	for i in AudioServer.get_bus_effect_count(music):
		if AudioServer.get_bus_effect(music, i) == _lowpass:
			AudioServer.set_bus_effect_enabled(music, i, on)

## FLOW suma a la mezcla (graves + brillo): premio, nunca castigo; sin FLOW el tema suena normal.
func set_flow(on: bool, secs: float = 0.6) -> void:
	if _flow_tw: _flow_tw.kill()
	_flow_tw = create_tween()
	_flow_tw.tween_method(_apply_flow, _flow_amount, 1.0 if on else 0.0, secs)

func _apply_flow(k: float) -> void:
	_flow_amount = k
	if _flow_eq == null:
		return
	_flow_eq.set_band_gain_db(0, 3.5 * k)   # 32 Hz
	_flow_eq.set_band_gain_db(1, 2.5 * k)   # 100 Hz
	_flow_eq.set_band_gain_db(5, 3.0 * k)   # 10 kHz

func is_playing() -> bool:
	return _cur.playing

func _other() -> AudioStreamPlayer:
	return _b if _cur == _a else _a

func _set_track(t: Dictionary) -> void:
	track = t
	bpm = maxf(float(t.get("bpm", 95.0)), 30.0)
	beat_offset = float(t.get("beat_offset", 0.0))
	period = 60.0 / bpm

func _on_finished(p: AudioStreamPlayer) -> void:
	if p != _cur:
		return
	song_finished.emit()
	if loop:
		_cur.play(0.0)
		_last_beat = -1

# --- reloj de ritmo -----------------------------------------------------------------

## Segundos del tema que el jugador está escuchando ahora.
func song_time() -> float:
	if not _cur.playing and not _cur.stream_paused:
		return -1.0
	var t := _cur.get_playback_position()
	if not _cur.stream_paused:
		t += AudioServer.get_time_since_last_mix()
	return t - AudioServer.get_output_latency() - float(Progress.settings.audio_offset_ms) / 1000.0

func duration() -> float:
	return float(track.get("duration", 0.0))

func beat_float() -> float:
	return (song_time() - beat_offset) / period

## 0 justo en el beat, 1 justo antes del siguiente.
func beat_phase() -> float:
	return fposmod(beat_float(), 1.0)

## Golpe del beat: 1 justo en el beat y decae rápido (0 si no suena nada). Lo usa el mundo para "latir".
func beat_pulse(sharp: float = 6.0) -> float:
	if not is_playing():
		return 0.0
	return pulse(beat_phase(), sharp)

static func pulse(phase: float, sharp: float = 6.0) -> float:
	return exp(-fposmod(phase, 1.0) * sharp)

func time_to_next_beat() -> float:
	return (1.0 - beat_phase()) * period

## Juzga una acción hecha AHORA. Guarda el error en last_error.
func judge() -> Hit:
	return judge_at(song_time())

func judge_at(t: float) -> Hit:
	if t < 0.0:
		last_error = 1.0
		return Hit.MISS
	var b := (t - beat_offset) / period
	last_error = (b - roundf(b)) * period
	return judge_error(last_error, bool(Progress.settings.beat_assist))

static func judge_error(err: float, assist: bool = false) -> Hit:
	var k := ASSIST_SCALE if assist else 1.0
	var e := absf(err)
	if e <= PERFECT_WINDOW * k:
		return Hit.PERFECT
	if e <= GOOD_WINDOW * k:
		return Hit.GOOD
	return Hit.MISS

## Número del beat más cercano (para "una acción por beat").
func nearest_beat() -> int:
	return roundi(beat_float())

func _process(_delta: float) -> void:
	if not _cur.playing or _cur.stream_paused:
		return
	var b := floori(beat_float())
	if b > _last_beat:
		_last_beat = b
		if b >= 0:
			beat.emit(b)
			if b % BEATS_PER_BAR == 0:
				bar.emit(b / BEATS_PER_BAR)

# --- SFX ----------------------------------------------------------------------------

func sfx(id: StringName, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	var s: AudioStream = _sfx.get(id)
	if s == null:
		return
	var p := _sfx_players[_sfx_next]
	_sfx_next = (_sfx_next + 1) % _sfx_players.size()
	p.stream = s
	p.pitch_scale = pitch
	p.volume_db = volume_db
	p.play()

const SR := 22050

func _build_sfx() -> void:
	_sfx[&"tick"] = _tone([[880.0, 0.05]], 0.5, 40.0)
	_sfx[&"go"] = _tone([[1320.0, 0.18]], 0.55, 12.0)
	_sfx[&"pickup"] = _tone([[784.0, 0.06], [1175.0, 0.06], [1568.0, 0.14]], 0.45, 14.0)
	_sfx[&"perfect"] = _tone([[1046.0, 0.07]], 0.35, 30.0, 0.15)
	_sfx[&"good"] = _tone([[784.0, 0.06]], 0.3, 35.0, 0.1)
	_sfx[&"miss"] = _tone([[110.0, 0.12]], 0.6, 20.0, 0.5)
	_sfx[&"open"] = _tone([[523.0, 0.09], [659.0, 0.09], [784.0, 0.09], [1046.0, 0.3]], 0.45, 6.0)
	_sfx[&"caught"] = _sweep(600.0, 90.0, 0.7, 0.5)
	_sfx[&"ui_move"] = _tone([[1400.0, 0.025]], 0.18, 60.0)
	_sfx[&"ui_ok"] = _tone([[900.0, 0.04], [1350.0, 0.07]], 0.3, 25.0)
	_sfx[&"ui_back"] = _tone([[700.0, 0.04], [470.0, 0.07]], 0.3, 25.0)
	_sfx[&"medal"] = _tone([[1046.0, 0.08], [1318.0, 0.08], [1568.0, 0.08], [2093.0, 0.35]], 0.4, 5.0)
	_sfx[&"flow"] = _sweep(400.0, 1600.0, 0.35, 0.35)
	_sfx[&"bus"] = _tone([[392.0, 0.25], [330.0, 0.45]], 0.5, 3.0, 0.05)

## Secuencia de notas [freq, seg] con envolvente exponencial; noise = mezcla de ruido (golpe).
func _tone(notes: Array, amp: float, decay: float, noise: float = 0.0) -> AudioStreamWAV:
	var data := PackedByteArray()
	for n in notes:
		var f: float = n[0]
		var count := int(float(n[1]) * SR)
		var phase := 0.0
		for i in count:
			var t := float(i) / SR
			var env := exp(-decay * t) * minf(1.0, t * 400.0)
			phase += TAU * f / SR
			var v := (sin(phase) * 0.8 + sin(phase * 2.0) * 0.2) * (1.0 - noise) + (randf() * 2.0 - 1.0) * noise
			data.append_array(_s16(v * env * amp))
	return _wav(data)

func _sweep(f0: float, f1: float, secs: float, amp: float) -> AudioStreamWAV:
	var data := PackedByteArray()
	var count := int(secs * SR)
	var phase := 0.0
	for i in count:
		var k := float(i) / count
		phase += TAU * lerpf(f0, f1, k) / SR
		var v := 2.0 * (phase / TAU - floorf(phase / TAU + 0.5))  # diente de sierra
		data.append_array(_s16(v * amp * (1.0 - k) * minf(1.0, k * 200.0)))
	return _wav(data)

static func _s16(v: float) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(2)
	b.encode_s16(0, int(clampf(v, -1.0, 1.0) * 32767.0))
	return b

static func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = data
	return w
