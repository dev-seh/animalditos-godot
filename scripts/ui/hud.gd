## HUD de la partida (todo por anchors/containers, escala con la ventana):
## arriba-izq personaje (aguante/humo), arriba-centro tema + cogollos, arriba-der bardo,
## abajo-centro ritmo (indicador, combo, feedback), centro cuenta regresiva / avisos,
## marcadores de objetivo en el mundo, pausa, opciones y pantalla de resultados.
class_name Hud
extends CanvasLayer

signal retry_pressed
signal next_pressed
signal menu_pressed(screen: StringName)

var player: Player
var director: CogolloDirector
var config: LevelConfig
var escape: EscapePoint

var _root: Control
var _stamina: ProgressBar
var _smoke: ProgressBar
var _smoke_label: Label
var _hidden: Label
var _stars: Label
var _heat_label: Label
var _song_label: Label
var _song_bar: ProgressBar
var _song_time: Label
var _cog_count: Label
var _cog_sub: Label
var _cog_icon: Control
var _beat: BeatIndicator
var _combo: Label
var _hit_label: Label
var _hint: Label
var _escape_bar: ProgressBar
var _escape_label: Label
var _center_big: Label
var _intro_card: PanelContainer
const TOAST_TOP := 186.0
var _toasts: VBoxContainer
var _markers: ObjectiveMarkers
var _minimap: Minimap
var _vignette: ColorRect
var _loading: Label
var _pause: Control
var _pause_first: Button
var _options: OptionsPanel
var _results: Control
var _results_box: VBoxContainer
var _hit_tw: Tween
var _combo_tw: Tween
var _count_tw: Tween
var _cog_tw: Tween
var _danger: float = 0.0
var _play_layer: Control
var task: String = ""            ## objetivo del momento que pone el giro (pisa "Juntá los cogollos")
var win_text: String = "Te subiste al bondi"
var _line_box: PanelContainer    ## diálogo de la historia
var _line_who: Label
var _line_text: Label
var _line_tw: Tween
var _boss_box: VBoxContainer
var _boss_name: Label
var _boss_bar: ProgressBar

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.theme = UiTheme.get_theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_vignette = ColorRect.new()
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = _vignette_shader()
	_vignette.material = sm
	_root.add_child(_vignette)

	_markers = ObjectiveMarkers.new()
	_root.add_child(_markers)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	_root.add_child(margin)
	var layer := Control.new()  # dentro del margen: cada bloque se ancla a su esquina
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(layer)
	_play_layer = layer

	_build_character_panel(layer)
	_build_song_panel(layer)
	_build_heat_panel(layer)
	_build_rhythm_panel(layer)
	_build_center(layer)
	_build_line(layer)
	_build_hint(layer)
	_minimap = Minimap.new()
	_minimap.visible = false
	layer.add_child(_minimap)  # su _ready le da el tamaño: el preset va después
	_minimap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_minimap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_minimap.grow_vertical = Control.GROW_DIRECTION_BEGIN

	_loading = UiTheme.label("Armando el barrio...", 36, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_loading.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_loading.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_loading.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(_loading)

	_build_pause()
	_build_results()
	_options = OptionsPanel.new()
	_options.visible = false
	_center_in(_options)
	_options.closed.connect(func(): _pause_first.grab_focus())

	GameState.heat_changed.connect(_on_heat)
	GameState.combo_changed.connect(_on_combo)
	GameState.flow_changed.connect(_on_flow)
	GameState.gear_changed.connect(func(_g, up): _show_gear(up))
	GameState.device_changed.connect(func(_g): _update_hint())
	_on_heat(0, 0.0)
	_on_combo(0, -1)

var outro: PackedStringArray  ## cierre del capítulo (lo pone el juego antes de show_results)

## Lo llama el juego cuando el barrio está listo.
func bind(p: Player, d: CogolloDirector, c: LevelConfig) -> void:
	player = p
	director = d
	config = c
	_loading.visible = false
	_markers.camera = p.camera
	_markers.player = p
	_minimap.player = p
	_minimap.level = get_tree().get_first_node_in_group(&"level") as LevelBuilder
	_minimap.visible = _minimap.level != null
	_minimap.yaw = deg_to_rad(float(FollowCamera.PRESETS.get(StringName(c.camera.get("preset", "clasica")), {}).get("yaw", 0.0)))
	player.stamina_changed.connect(_on_stamina)
	player.power_changed.connect(_on_power)
	player.rhythm_hit.connect(_on_rhythm_hit)
	director.spawned.connect(func(cog): _markers.add_target(cog, cog.item_color(), &"cogollo"))
	director.collected.connect(_on_cogollo)
	var t := c.track
	_song_label.text = "%02d · %s" % [c.number, String(t.get("title", "?")).to_upper()]
	_cog_count.text = "0 / %d" % c.cogollos
	if c.item != &"cogollo":
		_cog_count.add_theme_color_override("font_color", Cogollo.ITEM_COLORS[c.item])
	_on_power(0.0, player.stats.max_power, false)
	_update_hint()

func set_escape(e: EscapePoint) -> void:
	escape = e
	escape.progress_changed.connect(_on_escape_progress)
	_markers.add_target(e, UiTheme.ACCENT, &"bus")
	_minimap.escape = e

# --- construcción -----------------------------------------------------------------

func _build_character_panel(layer: Control) -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	layer.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)
	v.add_child(UiTheme.label(GameState.stats().display_name.to_upper(), 28, UiTheme.ACCENT))
	v.add_child(UiTheme.label("AGUANTE", 14, UiTheme.DIM))
	_stamina = _bar(Vector2(280, 16), UiTheme.CYAN)
	v.add_child(_stamina)
	_smoke_label = UiTheme.label("HUMO", 14, UiTheme.DIM)
	v.add_child(_smoke_label)
	_smoke = _bar(Vector2(280, 12), UiTheme.GREEN)
	v.add_child(_smoke)
	_hidden = UiTheme.label("ESCONDIDO", 18, UiTheme.GREEN)
	_hidden.visible = false
	v.add_child(_hidden)

func _build_song_panel(layer: Control) -> void:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.custom_minimum_size.x = 520
	v.alignment = BoxContainer.ALIGNMENT_BEGIN
	v.add_theme_constant_override("separation", 4)
	layer.add_child(v)
	var row := HBoxContainer.new()
	v.add_child(row)
	_song_label = UiTheme.label("", 20, UiTheme.TEXT)
	_song_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_song_label.clip_text = true
	row.add_child(_song_label)
	_song_time = UiTheme.label("", 20, UiTheme.DIM)
	row.add_child(_song_time)
	_song_bar = _bar(Vector2(520, 8), UiTheme.ACCENT)
	_song_bar.max_value = 1.0
	v.add_child(_song_bar)
	var mark := ColorRect.new()  # dónde aparece el último cogollo (abre la parada)
	mark.color = UiTheme.GREEN
	mark.custom_minimum_size = Vector2(3, 14)
	mark.anchor_left = LevelConfig.OPEN_AT
	mark.anchor_right = LevelConfig.OPEN_AT
	mark.offset_top = -3
	mark.offset_bottom = 11
	mark.offset_right = 3
	_song_bar.add_child(mark)

	var cog := HBoxContainer.new()
	cog.alignment = BoxContainer.ALIGNMENT_CENTER
	cog.add_theme_constant_override("separation", 10)
	v.add_child(cog)
	_cog_icon = Control.new()
	_cog_icon.custom_minimum_size = Vector2(40, 44)
	_cog_icon.draw.connect(func(): ObjectiveMarkers.draw_cogollo(_cog_icon, _cog_icon.size * 0.5, 18.0, UiTheme.GREEN))
	cog.add_child(_cog_icon)
	_cog_count = UiTheme.label("", 40, UiTheme.GREEN)
	cog.add_child(_cog_count)
	_cog_sub = UiTheme.label("", 22, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_cog_sub.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sub_bg := StyleBoxFlat.new()   # se tiene que leer arriba de cualquier piso (de día era blanco sobre blanco)
	sub_bg.bg_color = Color(0.05, 0.04, 0.1, 0.62)
	sub_bg.set_corner_radius_all(8)
	sub_bg.content_margin_left = 14
	sub_bg.content_margin_right = 14
	sub_bg.content_margin_top = 3
	sub_bg.content_margin_bottom = 3
	_cog_sub.add_theme_stylebox_override("normal", sub_bg)
	v.add_child(_cog_sub)

func _build_heat_panel(layer: Control) -> void:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	v.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	v.alignment = BoxContainer.ALIGNMENT_BEGIN
	layer.add_child(v)
	_stars = UiTheme.label("", 44, UiTheme.ACCENT, HORIZONTAL_ALIGNMENT_RIGHT)
	v.add_child(_stars)
	_heat_label = UiTheme.label("BARDO", 16, UiTheme.DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	v.add_child(_heat_label)

func _build_rhythm_panel(layer: Control) -> void:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.alignment = BoxContainer.ALIGNMENT_END
	v.add_theme_constant_override("separation", 2)
	layer.add_child(v)
	_escape_label = UiTheme.label("Esperando el bondi... ¡no te muevas de la parada!", 20, UiTheme.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	_escape_label.visible = false
	v.add_child(_escape_label)
	_escape_bar = _bar(Vector2(420, 22), UiTheme.ACCENT)
	_escape_bar.max_value = 1.0
	_escape_bar.visible = false
	_escape_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(_escape_bar)
	_hit_label = UiTheme.label("", 30, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_hit_label.modulate.a = 0.0
	v.add_child(_hit_label)
	_combo = UiTheme.label("", 26, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_combo)
	_beat = BeatIndicator.new()
	_beat.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(_beat)

func _build_center(layer: Control) -> void:
	_center_big = UiTheme.label("", 120, UiTheme.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	_center_big.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_big.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_center_big.grow_vertical = Control.GROW_DIRECTION_BOTH
	_center_big.add_theme_constant_override("outline_size", 20)
	layer.add_child(_center_big)

	_intro_card = PanelContainer.new()
	_intro_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_intro_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_intro_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_intro_card.offset_top = -330
	_intro_card.offset_bottom = -150
	_intro_card.visible = false
	layer.add_child(_intro_card)

	_toasts = VBoxContainer.new()
	# arriba, debajo del contador: el centro queda libre para jugar y abajo habla la historia
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toasts.offset_top = TOAST_TOP
	_toasts.offset_bottom = TOAST_TOP
	_toasts.alignment = BoxContainer.ALIGNMENT_BEGIN
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_toasts)

## Diálogo: franja abajo, arriba del ritmo. Seh celeste, Briz naranja.
func _build_line(layer: Control) -> void:
	_line_box = PanelContainer.new()
	var strip := CenterContainer.new()   # centra solo aunque cambie el largo de la frase
	strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	strip.offset_top = -220
	strip.offset_bottom = -140
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(strip)
	_line_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line_box.modulate.a = 0.0
	strip.add_child(_line_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_line_box.add_child(row)
	_line_who = UiTheme.label("", 24, UiTheme.ACCENT)
	row.add_child(_line_who)
	_line_text = UiTheme.label("", 24, UiTheme.TEXT)
	row.add_child(_line_text)
	# vida del jefe, arriba
	_boss_box = VBoxContainer.new()
	_boss_box.visible = false
	_boss_name = UiTheme.label("", 22, Color(1.0, 0.45, 0.8), HORIZONTAL_ALIGNMENT_CENTER)
	_boss_box.add_child(_boss_name)
	_boss_bar = _bar(Vector2(420, 16), Color(1.0, 0.35, 0.7))
	_boss_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_boss_box.add_child(_boss_bar)
	_cog_sub.get_parent().add_child(_boss_box)

func show_line(who: String, text: String) -> void:
	_line_who.text = who.to_upper()
	_line_who.visible = who != ""
	_line_who.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0) if who == "Seh" else Color(1.0, 0.68, 0.45))
	_line_text.text = text
	if _line_tw: _line_tw.kill()
	_line_tw = create_tween()
	_line_tw.tween_property(_line_box, "modulate:a", 1.0, 0.12)

func hide_line() -> void:
	if _line_tw: _line_tw.kill()
	_line_tw = create_tween()
	_line_tw.tween_property(_line_box, "modulate:a", 0.0, 0.25)

func set_boss(boss_name: String, hp: int, max_hp: int) -> void:
	_boss_box.visible = hp > 0
	_toasts.offset_top = 262 if hp > 0 else TOAST_TOP
	_boss_name.text = boss_name
	_boss_bar.max_value = max_hp
	create_tween().tween_property(_boss_bar, "value", float(hp), 0.3)

func _build_hint(layer: Control) -> void:
	_hint = UiTheme.label("", 16, UiTheme.DIM)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(_hint)

func _update_hint() -> void:
	var lines := [
		"%s  AL BEAT: pasito, subís de MARCHA y no te cansás" % UiTheme.key(&"sprint"),
		"anillo rojo = el poli se tira en ese beat: pasito justo y le ZAFÁS",
		"%s  fumar (carga humo)" % UiTheme.key(&"smoke"),
		"%s  bola   ·   %s  chorro   ·   %s  pausa" % [UiTheme.key(&"shoot"), UiTheme.key(&"spray"), UiTheme.key(&"pause")],
	]
	_hint.text = "\n".join(lines)

func _bar(min_size: Vector2, color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = min_size
	b.show_percentage = false
	b.self_modulate = color
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

func _center_in(c: Control) -> void:
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(cc)
	cc.add_child(c)

# --- loop ------------------------------------------------------------------------

func _process(delta: float) -> void:
	if player == null:
		return
	_hidden.visible = player.is_hidden()
	var dur := Music.duration()
	var t := Music.song_time()
	if dur > 0.0 and t >= 0.0:
		_song_bar.value = clampf(t / dur, 0.0, 1.0)
		_song_time.text = "-" + UiTheme.fmt_time(dur - t) if not GameState.overtime else "TIEMPO EXTRA"
	if director and GameState.playing():
		if escape:
			_cog_sub.text = task if task != "" else "¡Andá a %s!" % ("CASA" if escape.is_home else "la PARADA")
		elif task != "":
			_cog_sub.text = task
		elif director.active().is_empty():
			var next := director.next_spawn_in(t)
			_cog_sub.text = "%s %s en %d s" % ["Próxima" if config.item == &"alhaja" else "Próximo", config.item_text(0), ceili(next)] if next >= 0.0 else ""
		else:
			_cog_sub.text = config.item_text(2)
	# viñeta roja cuando te persiguen / bardo alto
	var want := 0.0
	if player.chased: want = 0.5
	want = maxf(want, GameState.heat_level / float(GameState.MAX_HEAT) * 0.6)
	if GameState.overtime: want = 0.9
	_danger = move_toward(_danger, want, delta * 1.5)
	(_vignette.material as ShaderMaterial).set_shader_parameter("amount", _danger)
	(_vignette.material as ShaderMaterial).set_shader_parameter("flow", 1.0 if GameState.flow else 0.0)
	if GameState.run_time > 25.0 and config and config.number > 2:
		_hint.modulate.a = move_toward(_hint.modulate.a, 0.0, delta)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause") and player != null and not GameState.game_over:
		if _options.visible:
			return  # lo cierra el propio panel
		get_viewport().set_input_as_handled()
		set_paused(not get_tree().paused)
	elif GameState.game_over and _results.visible and event.is_action_pressed(&"retry"):
		get_viewport().set_input_as_handled()
		retry_pressed.emit()

func _notification(what: int) -> void:
	# si la ventana pierde el foco, pausar (no te agarran mientras contestás un mensaje)
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and player != null and GameState.started and not GameState.game_over and not get_tree().paused:
		set_paused(true)

# --- eventos de juego -----------------------------------------------------------------

func _on_stamina(v: float, m: float, tired: bool) -> void:
	_stamina.max_value = m
	_stamina.value = v
	_stamina.self_modulate = UiTheme.RED if tired else UiTheme.CYAN

func _on_power(value: float, max_value: float, smoking: bool) -> void:
	_smoke.max_value = max_value
	_smoke.value = value
	var cost := player.ball_cost() if player else GameState.stats().ball_cost
	if smoking:
		_smoke_label.text = "HUMO · fumando..."
	elif value < cost:
		_smoke_label.text = "HUMO · mantené %s para fumar" % UiTheme.key(&"smoke")
	else:
		_smoke_label.text = "HUMO · bolas x%d" % int(value / cost)
	_smoke.self_modulate = Color(1.0, 0.7, 0.35) if smoking else UiTheme.GREEN

func _on_heat(level: int, _meter: float) -> void:
	var s := ""
	for i in GameState.MAX_HEAT:
		s += "★" if i < level else "☆"
	_stars.text = s
	_heat_label.text = "¡TODA LA YUTA!" if GameState.overtime else ("BARDO" if level > 0 else "TRANQUI")
	_heat_label.add_theme_color_override("font_color", UiTheme.RED if level >= GameState.MAX_HEAT else UiTheme.DIM)

func _on_cogollo(count: int, total: int, _c: Cogollo, _hit: int) -> void:
	_cog_count.text = "%d / %d" % [count, total]
	if _cog_tw: _cog_tw.kill()
	_cog_count.offset_transform_enabled = true
	_cog_count.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	_cog_count.offset_transform_scale = Vector2(1.5, 1.5)
	_cog_tw = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_cog_tw.tween_property(_cog_count, "offset_transform_scale", Vector2.ONE, 0.3)
	var left := total - count
	if left > 0 and left <= 3:
		toast("¡Faltan %d!" % left, UiTheme.GREEN)

func _on_rhythm_hit(hit: int, error: float) -> void:
	var txt: String
	var col: Color
	match hit:
		Music.Hit.PERFECT:
			txt = "¡JUSTO!"
			col = UiTheme.ACCENT
			Music.sfx(&"perfect")
		Music.Hit.GOOD:
			txt = "BIEN" + (" (tarde)" if error > 0.0 else " (temprano)")
			col = UiTheme.CYAN
			Music.sfx(&"good")
		_:
			txt = "¡FUERA DE TEMPO!"
			col = UiTheme.RED
			Music.sfx(&"miss")
	_beat.flash(col)
	_hit_label.text = txt
	_hit_label.add_theme_color_override("font_color", col)
	if _hit_tw: _hit_tw.kill()
	_hit_label.modulate.a = 1.0
	_hit_label.offset_transform_enabled = true
	_hit_label.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	_hit_label.offset_transform_scale = Vector2(1.3, 1.3)
	_hit_tw = create_tween()
	_hit_tw.tween_property(_hit_label, "offset_transform_scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_hit_tw.tween_interval(0.35)
	_hit_tw.tween_property(_hit_label, "modulate:a", 0.0, 0.3)

func _on_combo(combo: int, hit: int) -> void:
	if combo == 0 and hit == -1 and GameState.gear > 0:
		toast("Seguí el beat con %s o bajás de marcha" % UiTheme.key(&"sprint"), UiTheme.DIM, 1.2)
	_show_gear(false)

## Marcha (●●○○) y combo: el ritmo se ve en lo que te da, no en un número suelto.
func _show_gear(pop: bool) -> void:
	var g := GameState.gear
	if g <= 0 and GameState.combo < 2:
		_combo.text = ""
		return
	var dots := "●".repeat(g) + "○".repeat(GameState.MAX_GEAR - g)
	var head := "FLOW" if GameState.flow else "MARCHA %d" % g
	_combo.text = "%s  %s" % [head, dots] + ("   x%d" % GameState.combo if GameState.combo >= 2 else "")
	_combo.add_theme_color_override("font_color", UiTheme.GREEN if GameState.flow else (UiTheme.ACCENT if g >= 3 else UiTheme.TEXT))
	if _combo_tw: _combo_tw.kill()
	_combo.offset_transform_enabled = true
	_combo.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	_combo.offset_transform_scale = Vector2(1.35, 1.35) if pop else Vector2(1.12, 1.12)
	_combo_tw = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_combo_tw.tween_property(_combo, "offset_transform_scale", Vector2.ONE, 0.18)

func _on_flow(on: bool) -> void:
	if on:
		Music.sfx(&"flow")
		toast("¡EN FLOW!  marcha a fondo, los perdés enseguida y el tema suena más grande", UiTheme.GREEN)

func _on_escape_progress(v: float) -> void:
	_escape_bar.visible = v >= 0.0
	_escape_label.visible = v >= 0.0
	_escape_bar.value = maxf(v, 0.0)

# --- avisos y cuenta regresiva -----------------------------------------------------------

func show_intro(c: LevelConfig) -> void:
	for ch in _intro_card.get_children():
		ch.queue_free()
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_intro_card.add_child(v)
	v.add_child(UiTheme.label("ERROR 404  ·  CAPÍTULO %d DE %d" % [c.number, LevelConfig.count()], 18, UiTheme.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UiTheme.label(String(c.track.get("title", "")).to_upper(), 48, UiTheme.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UiTheme.label(c.goal_text(), 20, UiTheme.GREEN, HORIZONTAL_ALIGNMENT_CENTER))
	UiTheme.appear(_intro_card, 0.3)

## Línea de diálogo "Seh: ..." con el nombre resaltado.
func _story_label(line: String, font_size: int) -> Label:
	var l := UiTheme.label(line, font_size, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 640
	if line.begins_with("Seh:"):
		l.add_theme_color_override("font_color", Color(0.75, 0.9, 1.0))
	elif line.begins_with("Briz:"):
		l.add_theme_color_override("font_color", Color(1.0, 0.82, 0.7))
	return l

func countdown(n: int) -> void:
	_center_big.text = str(n) if n > 0 else "¡YA!"
	_center_big.add_theme_color_override("font_color", UiTheme.ACCENT if n > 0 else UiTheme.GREEN)
	if _count_tw: _count_tw.kill()
	_center_big.modulate.a = 1.0
	_center_big.offset_transform_enabled = true
	_center_big.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	_center_big.offset_transform_scale = Vector2(1.6, 1.6)
	_count_tw = create_tween()
	_count_tw.tween_property(_center_big, "offset_transform_scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if n <= 0:
		_count_tw.tween_property(_center_big, "modulate:a", 0.0, 0.5)
		var tw := create_tween()
		tw.tween_property(_intro_card, "modulate:a", 0.0, 0.5)
		tw.tween_callback(func(): _intro_card.visible = false)

func toast(text: String, color := UiTheme.TEXT, secs: float = 2.4) -> void:
	var l := UiTheme.label(text, 30, color, HORIZONTAL_ALIGNMENT_CENTER)
	l.modulate.a = 0.0
	_toasts.add_child(l)
	while _toasts.get_child_count() > 3:
		_toasts.get_child(0).free()
	var tw := l.create_tween()
	tw.tween_property(l, "modulate:a", 1.0, 0.15)
	tw.tween_interval(secs)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)

# --- pausa ----------------------------------------------------------------------------

func _build_pause() -> void:
	_pause = Control.new()
	_pause.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause.visible = false
	_root.add_child(_pause)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.08, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause.add_child(cc)
	var panel := PanelContainer.new()
	cc.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	v.add_child(UiTheme.label("PAUSA", 48, UiTheme.ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	_pause_first = UiTheme.button("Seguir")
	_pause_first.pressed.connect(func(): set_paused(false))
	v.add_child(_pause_first)
	var retry := UiTheme.button("Reintentar el tema")
	retry.pressed.connect(func(): retry_pressed.emit())
	v.add_child(retry)
	var opts := UiTheme.button("Opciones")
	opts.pressed.connect(func():
		_options.open())
	v.add_child(opts)
	var levels := UiTheme.button("Elegir otro tema")
	levels.pressed.connect(func(): menu_pressed.emit(&"levels"))
	v.add_child(levels)
	var menu := UiTheme.button("Menú principal")
	menu.pressed.connect(func(): menu_pressed.emit(&"title"))
	v.add_child(menu)

func set_paused(on: bool) -> void:
	get_tree().paused = on
	Music.set_paused(on)
	if on:
		UiTheme.appear(_pause)
		_pause_first.grab_focus.call_deferred()
	else:
		_pause.visible = false
		_options.visible = false

# --- resultados -------------------------------------------------------------------------

func _build_results() -> void:
	_results = Control.new()
	_results.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_results.visible = false
	_root.add_child(_results)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.08, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_results.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_results.add_child(cc)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 0)
	cc.add_child(panel)
	_results_box = VBoxContainer.new()
	_results_box.add_theme_constant_override("separation", 10)
	panel.add_child(_results_box)

## escaped / caught. new_medals = las que se ganaron en esta partida.
func show_results(escaped: bool, reason: String, new_medals: Array, has_next: bool) -> void:
	for ch in _results_box.get_children():
		ch.queue_free()
	_escape_bar.visible = false
	_escape_label.visible = false
	var tw_hide := create_tween()
	tw_hide.tween_property(_play_layer, "modulate:a", 0.0, 0.3)
	var box := _results_box
	var title := "¡ESCAPASTE!" if escaped else "¡TE AGARRARON!"
	box.add_child(UiTheme.label(title, 56, UiTheme.GREEN if escaped else UiTheme.RED, HORIZONTAL_ALIGNMENT_CENTER))
	var sub := (win_text + (" en tiempo extra" if GameState.overtime else "")) if escaped else reason
	box.add_child(UiTheme.label(sub, 22, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(UiTheme.label("%02d · %s" % [config.number, String(config.track.get("title", ""))], 18, UiTheme.DIM, HORIZONTAL_ALIGNMENT_CENTER))
	if escaped:
		for line in outro:
			box.add_child(_story_label(line, 18))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(grid)
	var data := Progress.level_data(config.number)
	var rows := [
		["Tiempo", UiTheme.fmt_time(GameState.run_time)],
		[config.item_text(1).capitalize(), "%d / %d" % [director.count if director else 0, config.cogollos]],
		["Mejor combo", "x%d" % GameState.best_combo],
		["Récord", UiTheme.fmt_time(float(data.get("best_time", -1.0)))],
	]
	for r in rows:
		grid.add_child(UiTheme.label(r[0], 22, UiTheme.DIM))
		grid.add_child(UiTheme.label(r[1], 22, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_RIGHT))

	var medals := HBoxContainer.new()
	medals.alignment = BoxContainer.ALIGNMENT_CENTER
	medals.add_theme_constant_override("separation", 14)
	box.add_child(medals)
	var owned := Progress.medals_for(config.number)
	var delay := 0.3
	for m in Progress.MEDALS:
		var has: bool = owned.has(m)
		var is_new: bool = new_medals.has(m)
		var mv := VBoxContainer.new()
		mv.custom_minimum_size.x = 170
		var dot := UiTheme.label("●" if has else "○", 40, UiTheme.ACCENT if has else UiTheme.DIM, HORIZONTAL_ALIGNMENT_CENTER)
		mv.add_child(dot)
		var name_l := UiTheme.label(UiTheme.MEDAL_NAMES[m], 15, UiTheme.TEXT if has else UiTheme.DIM, HORIZONTAL_ALIGNMENT_CENTER)
		name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mv.add_child(name_l)
		if is_new:
			mv.add_child(UiTheme.label("¡NUEVA!", 15, UiTheme.GREEN, HORIZONTAL_ALIGNMENT_CENTER))
			dot.offset_transform_enabled = true
			dot.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
			dot.offset_transform_scale = Vector2(0.01, 0.01)
			var tw := dot.create_tween()
			tw.tween_interval(delay)
			tw.tween_callback(func(): Music.sfx(&"medal"))
			tw.tween_property(dot, "offset_transform_scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			delay += 0.35
		medals.add_child(mv)

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	box.add_child(buttons)
	var first: Button
	if escaped and has_next:
		var nb := UiTheme.button("Siguiente tema  ▶", 26, Vector2(320, 60))
		nb.pressed.connect(func(): next_pressed.emit())
		buttons.add_child(nb)
		first = nb
	var rb := UiTheme.button("Reintentar (%s)" % UiTheme.key(&"retry"), 22, Vector2(320, 52))
	rb.pressed.connect(func(): retry_pressed.emit())
	buttons.add_child(rb)
	if first == null: first = rb
	var lb := UiTheme.button("Elegir otro tema", 22, Vector2(320, 52))
	lb.pressed.connect(func(): menu_pressed.emit(&"levels"))
	buttons.add_child(lb)
	for b in buttons.get_children():
		(b as Control).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UiTheme.appear(_results, 0.35)
	first.grab_focus.call_deferred()

# ----------------------------------------------------------------------------------------

static func _vignette_shader() -> Shader:
	var s := Shader.new()
	s.code = """
shader_type canvas_item;
uniform float amount = 0.0;
uniform float flow = 0.0;
void fragment() {
	vec2 d = UV - 0.5;
	float v = smoothstep(0.35, 0.75, length(d * vec2(1.0, 0.8)));
	float pulse = 0.85 + 0.15 * sin(TIME * 6.0);
	vec3 col = mix(vec3(0.9, 0.1, 0.1), vec3(0.3, 1.0, 0.3), flow * (1.0 - amount));
	COLOR = vec4(col, v * max(amount * pulse, flow * 0.25));
}
"""
	return s
