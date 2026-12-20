## Menú: Título → Elegir tema (los 19 de ERROR 404) / Opciones.
## Pantallas como pila simple: sólo una visible, Esc/B vuelve, siempre hay algo con foco (gamepad).
extends Control

const GAME_SCENE := "res://scenes/game.tscn"

var _title: Control
var _levels: Control
var _options: OptionsPanel
var _title_first: Button
var _stack: Array[Control] = []
var _list: VBoxContainer
var _track_buttons: Array[Button] = []
var _selected: int = 1
var _preview_timer: Timer
var _bg: ColorRect

# detalle del tema
var _d_number: Label
var _d_title: Label
var _d_info: Label
var _d_best: Label
var _d_medals: HBoxContainer
var _d_play: Button
var _char_buttons := {}
var _char_info: Label

func _ready() -> void:
	theme = UiTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg = ColorRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sm := ShaderMaterial.new()
	sm.shader = _bg_shader()
	_bg.material = sm
	add_child(_bg)
	_preview_timer = Timer.new()
	_preview_timer.one_shot = true
	_preview_timer.wait_time = 0.35
	_preview_timer.timeout.connect(func(): if not LevelConfig.track_info(_selected).is_empty(): Music.preview(LevelConfig.track_info(_selected)))
	add_child(_preview_timer)
	Music.beat.connect(_on_beat)

	_build_title()
	_build_levels()
	_options = OptionsPanel.new()
	_options.visible = false
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cc)
	cc.add_child(_options)
	_options.closed.connect(_pop)

	GameState.selected = StringName(Progress.settings.get("character", "seh"))
	if not GameState.CHARACTERS.has(GameState.selected):
		GameState.selected = &"seh"
	_selected = clampi(Progress.last_level, 1, maxi(LevelConfig.count(), 1))
	if not Progress.is_unlocked(_selected):
		_selected = Progress.highest_unlocked(LevelConfig.count())
	if LevelConfig.count() > 0:
		Music.preview(LevelConfig.track_info(_selected), 1.2)
	_push(_levels if GameState.menu_screen == &"levels" else _title)
	GameState.menu_screen = &"title"

# --- pila de pantallas -------------------------------------------------------------

func _push(screen: Control) -> void:
	for s in _stack:
		s.visible = false
	_stack.append(screen)
	_show(screen)

func _pop() -> void:
	if _stack.size() <= 1:
		return
	var top: Control = _stack.pop_back()
	top.visible = false
	Music.sfx(&"ui_back")
	_show(_stack.back())

func _show(screen: Control) -> void:
	if screen == _options:
		_options.open()
		return
	UiTheme.appear(screen, 0.25)
	if screen == _title:
		_title_first.grab_focus.call_deferred()
	elif screen == _levels:
		_refresh_levels()
		if _selected - 1 < _track_buttons.size():
			_track_buttons[_selected - 1].grab_focus.call_deferred()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and _stack.back() != _options:
		get_viewport().set_input_as_handled()
		_pop()

# --- título ----------------------------------------------------------------------

func _build_title() -> void:
	_title = CenterContainer.new()
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_title)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	_title.add_child(v)
	var logo := UiTheme.label("ANIMALDITOS", 96, UiTheme.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	logo.name = "Logo"
	v.add_child(logo)
	v.add_child(UiTheme.label("E R R O R   4 0 4", 30, UiTheme.GREEN, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UiTheme.label("Escapá de la yuta al ritmo del disco y tomate el bondi", 22, UiTheme.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 24
	v.add_child(spacer)
	var count := LevelConfig.count()
	var cont := Progress.highest_unlocked(count)
	_title_first = UiTheme.button("Jugar" if Progress.levels.is_empty() else "Seguir: tema %d" % cont, 30, Vector2(360, 66))
	_title_first.pressed.connect(func():
		_selected = cont
		_play())
	var buttons: Array[Button] = [_title_first]
	var pick := UiTheme.button("Elegir tema", 26, Vector2(360, 58))
	pick.pressed.connect(func(): _push(_levels))
	buttons.append(pick)
	var opts := UiTheme.button("Opciones", 26, Vector2(360, 58))
	opts.pressed.connect(func(): _push(_options))
	buttons.append(opts)
	var quit := UiTheme.button("Salir", 26, Vector2(360, 58))
	quit.pressed.connect(func(): get_tree().quit())
	buttons.append(quit)
	for b in buttons:
		var c := CenterContainer.new()
		c.add_child(b)
		v.add_child(c)
	v.add_child(UiTheme.label("Medallas: %d / %d" % [Progress.total_medals(), count * Progress.MEDALS.size()], 18, UiTheme.DIM, HORIZONTAL_ALIGNMENT_CENTER))

# --- elegir tema ------------------------------------------------------------------

func _build_levels() -> void:
	_levels = MarginContainer.new()
	_levels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		_levels.add_theme_constant_override("margin_" + side, 40)
	add_child(_levels)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 16)
	_levels.add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	var t := UiTheme.label("ERROR 404", 44, UiTheme.ACCENT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(t)
	header.add_child(UiTheme.label("%s volver" % ("B" if GameState.gamepad else "Esc"), 18, UiTheme.DIM))

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 28)
	root.add_child(body)

	# lista de temas
	var list_panel := PanelContainer.new()
	list_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_panel.size_flags_stretch_ratio = 1.1
	body.add_child(list_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	list_panel.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	for i in LevelConfig.count():
		var n := i + 1
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_ALL
		b.add_theme_font_size_override("font_size", 20)
		UiTheme.juice(b)
		b.focus_entered.connect(_select.bind(n))
		b.pressed.connect(func():
			if Progress.is_unlocked(n):
				_d_play.grab_focus()
			else:
				Music.sfx(&"miss"))
		_list.add_child(b)
		_track_buttons.append(b)

	# detalle
	var detail := PanelContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(detail)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	detail.add_child(dv)
	_d_number = UiTheme.label("", 20, UiTheme.DIM)
	dv.add_child(_d_number)
	_d_title = UiTheme.label("", 52, UiTheme.ACCENT)
	_d_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_d_title)
	_d_info = UiTheme.label("", 20, UiTheme.TEXT)
	_d_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_d_info)
	_d_best = UiTheme.label("", 20, UiTheme.DIM)
	dv.add_child(_d_best)
	_d_medals = HBoxContainer.new()
	_d_medals.add_theme_constant_override("separation", 18)
	dv.add_child(_d_medals)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dv.add_child(sp)

	dv.add_child(UiTheme.label("PERSONAJE", 16, UiTheme.DIM))
	var chars := HBoxContainer.new()
	chars.add_theme_constant_override("separation", 16)
	dv.add_child(chars)
	for id in GameState.CHARACTERS:
		var s: CharacterStats = GameState.CHARACTERS[id]
		var cb := UiTheme.button(s.display_name, 26, Vector2(170, 56))
		cb.toggle_mode = true
		cb.pressed.connect(_pick_character.bind(id))
		chars.add_child(cb)
		_char_buttons[id] = cb
	_char_info = UiTheme.label("", 18, UiTheme.DIM)
	_char_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_char_info)
	_d_play = UiTheme.button("¡A correr!", 32, Vector2(0, 72))
	_d_play.pressed.connect(_play)
	dv.add_child(_d_play)
	dv.add_child(UiTheme.label("La parada abre cuando juntás todos los cogollos, cerca del final del tema.\nSprint con %s: si lo apretás en cada beat, pasitos rápidos sin cansarte, combo y FLOW." % UiTheme.key(&"sprint"), 16, UiTheme.DIM))
	_levels.visible = false
	_pick_character(GameState.selected, false)

func _refresh_levels() -> void:
	for i in _track_buttons.size():
		var n := i + 1
		var t := LevelConfig.track_info(n)
		var b := _track_buttons[i]
		var unlocked := Progress.is_unlocked(n)
		var medals := Progress.medals_for(n)
		var dots := ""
		for m in Progress.MEDALS:
			dots += "●" if medals.has(m) else "○"
		if unlocked:
			b.text = "  %02d   %s" % [n, t.get("title", "?")]
		else:
			b.text = "  %02d   ? ? ?" % n
		b.tooltip_text = ""
		b.remove_theme_color_override("font_color")
		if not unlocked:
			b.add_theme_color_override("font_color", UiTheme.DIM.darkened(0.3))
		# medallas + duración a la derecha
		var right := b.get_node_or_null("Right") as Label
		if right == null:
			right = UiTheme.label("", 18, UiTheme.DIM, HORIZONTAL_ALIGNMENT_RIGHT)
			right.name = "Right"
			right.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
			right.offset_left = -170
			right.offset_right = -14
			right.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			right.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(right)
		right.text = "%s   %s" % [UiTheme.fmt_time(float(t.get("duration", 0))), dots] if unlocked else "BLOQUEADO"
	_select(_selected)

func _select(n: int) -> void:
	_selected = n
	var t := LevelConfig.track_info(n)
	var c := LevelConfig.for_level(n)
	var unlocked := Progress.is_unlocked(n)
	_d_number.text = "TEMA %d DE %d" % [n, LevelConfig.count()]
	_d_title.text = String(t.get("title", "")).to_upper() if unlocked else "? ? ?"
	var polis := c.cops_per_heat[0]
	_d_info.text = ("%s  ·  %d BPM\nJuntá %d cogollos  ·  Barrio %dx%d  ·  %d polis al arrancar%s" % [
		UiTheme.fmt_time(float(t.get("duration", 0))), roundi(float(t.get("bpm", 0))), c.cogollos,
		c.blocks, c.blocks, polis, "  ·  patrulleros" if c.cars_per_heat[3] > 0 else ""]) if unlocked \
		else "Escapá en el tema %d para desbloquearlo." % (n - 1)
	var d := Progress.level_data(n)
	_d_best.text = ("Récord: %s  ·  Mejor combo: x%d  ·  Jugado %d %s" % [
		UiTheme.fmt_time(float(d.get("best_time", -1.0))), int(d.get("best_combo", 0)), int(d.get("plays", 0)),
		"vez" if int(d.get("plays", 0)) == 1 else "veces"]) if not d.is_empty() else ("Sin jugar todavía" if unlocked else "")
	for ch in _d_medals.get_children():
		ch.queue_free()
	var medals := Progress.medals_for(n)
	for m in Progress.MEDALS:
		var has: bool = medals.has(m)
		var l := UiTheme.label(("● " if has else "○ ") + UiTheme.MEDAL_NAMES[m], 18, UiTheme.ACCENT if has else UiTheme.DIM)
		_d_medals.add_child(l)
	_d_play.disabled = not unlocked
	if unlocked:
		_preview_timer.start()

func _pick_character(id: StringName, save: bool = true) -> void:
	GameState.selected = id
	for k in _char_buttons:
		_char_buttons[k].button_pressed = (k == id)
	var s := GameState.stats()
	_char_info.text = "%s\nSprint %.1f m/s · Aguante %d" % [s.blurb, s.sprint_speed, int(s.max_stamina)]
	if save:
		Progress.set_setting("character", String(id))

func _play() -> void:
	if not Progress.is_unlocked(_selected):
		return
	GameState.level_number = _selected
	Progress.last_level = _selected
	Music.stop(0.3)
	get_tree().change_scene_to_file(GAME_SCENE)

# --- fondo que late con el tema ------------------------------------------------------

func _on_beat(n: int) -> void:
	if not bool(Progress.settings.beat_pulse):
		return
	(_bg.material as ShaderMaterial).set_shader_parameter("kick", 1.0 if n % 4 == 0 else 0.55)
	var logo := _title.find_child("Logo", true, false) as Control
	if logo and _title.visible:
		logo.offset_transform_enabled = true
		logo.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
		logo.offset_transform_scale = Vector2(1.04, 1.04) if n % 4 == 0 else Vector2(1.015, 1.015)
		var tw := logo.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(logo, "offset_transform_scale", Vector2.ONE, 0.25)

func _process(delta: float) -> void:
	var m := _bg.material as ShaderMaterial
	var k: float = m.get_shader_parameter("kick") if m.get_shader_parameter("kick") != null else 0.0
	m.set_shader_parameter("kick", maxf(k - delta * 3.0, 0.0))

static func _bg_shader() -> Shader:
	var s := Shader.new()
	s.code = """
shader_type canvas_item;
uniform float kick = 0.0;
void fragment() {
	vec2 uv = UV - vec2(0.5, 0.62);
	float r = length(uv * vec2(1.6, 1.0));
	vec3 top = vec3(0.10, 0.07, 0.16);
	vec3 bot = vec3(0.04, 0.03, 0.07);
	vec3 col = mix(top, bot, UV.y);
	float rings = smoothstep(0.5, 1.0, sin(r * 28.0 - TIME * 2.0)) * 0.05 * (1.0 - r);
	col += vec3(0.45, 1.0, 0.35) * rings * (0.6 + kick);
	col += vec3(1.0, 0.84, 0.2) * 0.07 * kick * smoothstep(0.7, 0.0, r);
	COLOR = vec4(col, 1.0);
}
"""
	return s
