## Opciones: volúmenes, temblor, calibración del ritmo, ayudas. Se usa en el menú y en la pausa.
class_name OptionsPanel
extends PanelContainer

signal closed

var _first: Control
var _offset_slider: HSlider
var _offset_value: Label
var _suggest: Button

func _ready() -> void:
	theme = UiTheme.get_theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	custom_minimum_size = Vector2(640, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	add_child(v)
	v.add_child(UiTheme.label("OPCIONES", 40, UiTheme.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))

	_first = _slider(v, "Música", "music_volume", 0.0, 1.0, 0.05, func(x): return "%d%%" % roundi(x * 100))
	_slider(v, "Efectos", "sfx_volume", 0.0, 1.0, 0.05, func(x): return "%d%%" % roundi(x * 100))
	_slider(v, "Temblor de cámara", "shake", 0.0, 1.0, 0.1, func(x): return "%d%%" % roundi(x * 100))
	_offset_slider = _slider(v, "Calibración del ritmo", "audio_offset_ms", -200.0, 200.0, 5.0, func(x): return "%+d ms" % roundi(x))
	var help := UiTheme.label("Si apretás en el beat y te marca TARDE, subilo. Si te marca TEMPRANO, bajalo.", 16, UiTheme.DIM)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(help)
	_suggest = UiTheme.button("", 18, Vector2(0, 40))
	_suggest.pressed.connect(_apply_suggestion)
	v.add_child(_suggest)
	_check(v, "Ventana de ritmo amplia (más fácil)", "beat_assist")
	_check(v, "La cámara y los cogollos laten con el beat", "beat_pulse")
	_check(v, "Reducir destellos (sin glitch de pantalla)", "reduce_flash")
	_check(v, "Pantalla completa", "fullscreen")
	_check(v, "VSync (sin cortes de imagen; apagalo si sentís retraso)", "vsync")
	_quality_row(v)

	var back := UiTheme.button("Volver", 24)
	back.pressed.connect(close)
	var c := CenterContainer.new()
	c.add_child(back)
	v.add_child(c)
	visibility_changed.connect(_refresh_suggestion)

func open() -> void:
	UiTheme.appear(self)
	_refresh_suggestion()
	_first.grab_focus.call_deferred()

func close() -> void:
	visible = false
	Music.sfx(&"ui_back")
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause")):
		get_viewport().set_input_as_handled()
		close()

func _slider(parent: Container, text: String, key: String, lo: float, hi: float, step: float, fmt: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var l := UiTheme.label(text, 22)
	l.custom_minimum_size.x = 250
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(Progress.settings[key])
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size.y = 32
	s.focus_mode = Control.FOCUS_ALL
	row.add_child(s)
	var val := UiTheme.label(fmt.call(s.value), 20, UiTheme.DIM)
	val.custom_minimum_size.x = 90
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	if key == "audio_offset_ms":
		_offset_value = val
	s.value_changed.connect(func(x):
		val.text = fmt.call(x)
		Progress.set_setting(key, x)
		if key == "sfx_volume": Music.sfx(&"good"))
	s.focus_entered.connect(func(): Music.sfx(&"ui_move"))
	parent.add_child(row)
	return s

func _check(parent: Container, text: String, key: String) -> void:
	var cb := CheckButton.new()
	cb.text = text
	cb.button_pressed = bool(Progress.settings[key])
	cb.focus_mode = Control.FOCUS_ALL
	cb.toggled.connect(func(on): Progress.set_setting(key, on))
	UiTheme.juice(cb)
	parent.add_child(cb)

## Calidad: un botón que rota Alto → Medio → Bajo (anda igual con mouse, teclado y joystick).
func _quality_row(parent: Container) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var l := UiTheme.label("Calidad gráfica", 22)
	l.custom_minimum_size.x = 250
	row.add_child(l)
	var b := UiTheme.button("", 20, Vector2(200, 40))
	var help := UiTheme.label("", 16, UiTheme.DIM)
	help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var texts := {"alto": "Sombras y bordes suaves", "medio": "Para PCs con gráficos integrados", "bajo": "Para notebooks viejas: menos luces y resolución"}
	var refresh := func():
		var q := String(Progress.settings.quality)
		b.text = q.to_upper()
		help.text = texts.get(q, "")
	refresh.call()
	b.pressed.connect(func():
		var i := Progress.QUALITIES.find(String(Progress.settings.quality))
		Progress.set_setting("quality", Progress.QUALITIES[(i + 1) % Progress.QUALITIES.size()])
		refresh.call())
	row.add_child(b)
	row.add_child(help)
	parent.add_child(row)

func _refresh_suggestion() -> void:
	if _suggest == null:
		return
	var err := GameState.average_error()
	if is_nan(err):
		_suggest.text = "Jugá un poco con pasitos (%s al beat) y te sugiero una calibración" % UiTheme.key(&"sprint")
		_suggest.disabled = true
	else:
		var ms := roundi(float(Progress.settings.audio_offset_ms) + err * 1000.0)
		_suggest.text = "Tus pasitos llegan %d ms %s → usar %+d ms" % [absi(roundi(err * 1000)), "tarde" if err > 0 else "temprano", ms]
		_suggest.disabled = absf(err) < 0.012
		_suggest.set_meta("ms", ms)

func _apply_suggestion() -> void:
	var ms: int = _suggest.get_meta("ms", 0)
	_offset_slider.value = clampf(ms, _offset_slider.min_value, _offset_slider.max_value)
	GameState.recent_errors.clear()
	_refresh_suggestion()
