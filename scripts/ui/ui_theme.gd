## Tema visual único del juego (se arma por código) + helpers de UI compartidos.
## Foco (gamepad/teclado) = borde amarillo grueso; hover (mouse) = sólo más claro: se distinguen.
class_name UiTheme
extends RefCounted

const BG := Color(0.09, 0.07, 0.13)
const PANEL := Color(0.13, 0.1, 0.19, 0.9)
const PANEL_LIGHT := Color(0.2, 0.16, 0.28, 0.95)
const ACCENT := Color(1.0, 0.84, 0.2)
const GREEN := Color(0.45, 1.0, 0.35)
const RED := Color(1.0, 0.36, 0.3)
const CYAN := Color(0.45, 0.88, 1.0)
const TEXT := Color(0.96, 0.94, 0.9)
const DIM := Color(0.68, 0.64, 0.74)
const MEDAL_NAMES := {"escape": "Escapaste", "in_time": "Antes del final del tema", "rhythm": "Combo x%d" % 16}

static var _theme: Theme

static func get_theme() -> Theme:
	if _theme == null:
		_theme = _make()
	return _theme

static func _box(color: Color, radius: int = 10, border: int = 0, border_color := Color.TRANSPARENT, pad: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = border_color
	sb.content_margin_left = pad + 4
	sb.content_margin_right = pad + 4
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.anti_aliasing = true
	return sb

static func _make() -> Theme:
	var t := Theme.new()
	t.default_font_size = 22
	# Label: contorno para que se lea arriba del mapa
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.9))
	t.set_constant("outline_size", "Label", 6)
	# Button
	t.set_stylebox("normal", "Button", _box(Color(0.22, 0.17, 0.32), 12, 2, Color(0.35, 0.28, 0.48)))
	t.set_stylebox("hover", "Button", _box(Color(0.3, 0.24, 0.43), 12, 2, Color(0.5, 0.42, 0.65)))
	t.set_stylebox("pressed", "Button", _box(ACCENT.darkened(0.35), 12, 2, ACCENT))
	t.set_stylebox("hover_pressed", "Button", _box(ACCENT.darkened(0.25), 12, 2, ACCENT))
	t.set_stylebox("focus", "Button", _box(Color.TRANSPARENT, 12, 4, ACCENT))
	t.set_stylebox("disabled", "Button", _box(Color(0.16, 0.14, 0.2), 12, 2, Color(0.24, 0.22, 0.28)))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", ACCENT.lightened(0.4))
	t.set_color("font_pressed_color", "Button", Color(0.1, 0.08, 0.12))
	t.set_color("font_hover_pressed_color", "Button", Color(0.1, 0.08, 0.12))
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.42, 0.5))
	t.set_color("font_outline_color", "Button", Color(0, 0, 0, 0.6))
	t.set_constant("outline_size", "Button", 3)
	# CheckButton / CheckBox comparten el estilo del botón
	for k in ["CheckButton", "CheckBox"]:
		t.set_stylebox("normal", k, _box(Color(0, 0, 0, 0), 10, 0, Color.TRANSPARENT, 8))
		t.set_stylebox("hover", k, _box(Color(1, 1, 1, 0.06), 10, 0, Color.TRANSPARENT, 8))
		t.set_stylebox("pressed", k, _box(Color(0, 0, 0, 0), 10, 0, Color.TRANSPARENT, 8))
		t.set_stylebox("hover_pressed", k, _box(Color(1, 1, 1, 0.06), 10, 0, Color.TRANSPARENT, 8))
		t.set_stylebox("focus", k, _box(Color.TRANSPARENT, 10, 3, ACCENT, 8))
		t.set_color("font_color", k, TEXT)
		t.set_color("font_focus_color", k, ACCENT.lightened(0.4))
		t.set_color("font_pressed_color", k, TEXT)
		t.set_color("font_hover_pressed_color", k, TEXT)
	# Paneles
	t.set_stylebox("panel", "PanelContainer", _box(PANEL, 16, 2, Color(1, 1, 1, 0.08), 18))
	t.set_stylebox("panel", "Panel", _box(PANEL, 16))
	# ProgressBar
	t.set_stylebox("background", "ProgressBar", _box(Color(0, 0, 0, 0.55), 6, 1, Color(1, 1, 1, 0.12), 0))
	t.set_stylebox("fill", "ProgressBar", _box(Color.WHITE, 6, 0, Color.TRANSPARENT, 0))
	t.set_color("font_color", "ProgressBar", TEXT)
	# Sliders
	var track := _box(Color(0, 0, 0, 0.5), 6, 0, Color.TRANSPARENT, 4)
	var fill := _box(ACCENT.darkened(0.15), 6, 0, Color.TRANSPARENT, 4)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(ACCENT, 6, 0, Color.TRANSPARENT, 4))
	t.set_icon("grabber", "HSlider", _circle(22, TEXT))
	t.set_icon("grabber_highlight", "HSlider", _circle(26, ACCENT))
	t.set_stylebox("focus", "HSlider", _box(Color.TRANSPARENT, 8, 3, ACCENT, 2))
	# Scroll
	t.set_stylebox("scroll", "VScrollBar", _box(Color(0, 0, 0, 0.3), 6, 0, Color.TRANSPARENT, 3))
	t.set_stylebox("grabber", "VScrollBar", _box(Color(1, 1, 1, 0.25), 6, 0, Color.TRANSPARENT, 3))
	t.set_stylebox("grabber_highlight", "VScrollBar", _box(ACCENT.darkened(0.2), 6, 0, Color.TRANSPARENT, 3))
	return t

static func _circle(d: int, color: Color) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var r := d * 0.5
	for x in d:
		for y in d:
			var dist := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			img.set_pixel(x, y, Color(color, clampf(r - dist, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

# --- helpers -------------------------------------------------------------------

static func label(text: String, size: int = 22, color := TEXT, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	# contorno proporcional: grueso en títulos, fino en textos chicos (si no, se empastan)
	l.add_theme_constant_override("outline_size", 3 if size <= 18 else (5 if size <= 30 else (8 if size < 40 else 12)))
	return l

static func button(text: String, size: int = 24, min_size := Vector2(240, 56)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_ALL
	juice(b)
	return b

## Sonido + "pop" al enfocar o apretar. Usa offset_transform (no pelea con los Containers).
static func juice(c: Control) -> void:
	c.focus_entered.connect(func():
		Music.sfx(&"ui_move")
		_pop(c, 1.06))
	c.mouse_entered.connect(func():
		if c.focus_mode != Control.FOCUS_NONE and not c.has_focus() and not (c is BaseButton and (c as BaseButton).disabled):
			c.grab_focus())  # el mouse mueve el foco: nunca quedan dos cosas "seleccionadas"
	if c is BaseButton:
		(c as BaseButton).pressed.connect(func():
			Music.sfx(&"ui_ok")
			_pop(c, 0.94))

static func _pop(c: Control, s: float) -> void:
	c.offset_transform_enabled = true
	c.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	c.offset_transform_scale = Vector2(s, s)
	var tw := c.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.set_ignore_time_scale(true)
	tw.tween_property(c, "offset_transform_scale", Vector2.ONE, 0.18)

static func fmt_time(secs: float) -> String:
	if secs < 0.0:
		return "--:--"
	var s := int(secs)
	return "%d:%02d" % [s / 60, s % 60]

## Muestra un overlay con fade + leve zoom.
static func appear(c: Control, secs: float = 0.2) -> void:
	c.visible = true
	c.modulate.a = 0.0
	c.offset_transform_enabled = true
	c.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	c.offset_transform_scale = Vector2(0.96, 0.96)
	var tw := c.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.set_ignore_time_scale(true)
	tw.tween_property(c, "modulate:a", 1.0, secs)
	tw.tween_property(c, "offset_transform_scale", Vector2.ONE, secs)

## Texto de un control según el dispositivo que se está usando.
static func key(action: StringName) -> String:
	var pad := {&"beat": "X", &"sprint": "A", &"smoke": "B", &"shoot": "RB", &"spray": "LB", &"pause": "Start", &"retry": "Y", &"move": "Stick"}
	var kb := {&"beat": "Espacio", &"sprint": "Shift", &"smoke": "Ctrl", &"shoot": "Click izq", &"spray": "Click der", &"pause": "Esc", &"retry": "R", &"move": "WASD"}
	return (pad if GameState.gamepad else kb).get(action, String(action))
