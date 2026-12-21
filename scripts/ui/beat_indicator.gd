## Indicador de ritmo: marcas que llegan desde los costados y se juntan en el centro justo en el beat.
## El círculo del medio late y se pinta según el último pasito (perfecto / bien / pifie).
class_name BeatIndicator
extends Control

const LOOKAHEAD := 3      ## beats visibles a cada lado
var flash_color: Color = Color.WHITE
var _flash: float = 0.0

func _ready() -> void:
	custom_minimum_size = Vector2(420, 64)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func flash(c: Color) -> void:
	flash_color = c
	_flash = 1.0

func _process(delta: float) -> void:
	_flash = maxf(_flash - delta * 3.0, 0.0)
	queue_redraw()

func _draw() -> void:
	if not Music.is_playing():
		return
	var c := size * 0.5
	var spacing := size.x * 0.5 / (LOOKAHEAD + 0.3)
	var ph := Music.beat_phase()
	var base := UiTheme.GREEN if GameState.flow else UiTheme.TEXT
	# línea guía
	draw_line(Vector2(0, c.y), Vector2(size.x, c.y), Color(1, 1, 1, 0.12), 2.0)
	for k in LOOKAHEAD + 1:
		var d := (k + 1.0 - ph) * spacing
		if d > size.x * 0.5:
			continue
		var a := clampf(1.0 - d / (size.x * 0.5), 0.0, 1.0)
		var col := Color(base, a * 0.9)
		var h := 14.0 + 10.0 * a
		# el beat en que un poli se tira llega en rojo y más alto
		if GameState.threat_beat >= 0 and floori(Music.beat_float()) + k + 1 == GameState.threat_beat:
			col = Color(UiTheme.RED, maxf(a, 0.6))
			h *= 1.5
		for side in [-1.0, 1.0]:
			var x: float = c.x + side * d
			draw_rect(Rect2(x - 3, c.y - h * 0.5, 6, h), col)
	# centro: late con el beat
	var pulse := exp(-ph * 7.0)
	var r := 16.0 + 8.0 * pulse
	if GameState.threat_beat >= 0 and absf(Music.beat_float() - GameState.threat_beat) < 0.6:
		base = UiTheme.RED
	var ring := base.lerp(flash_color, _flash)
	draw_circle(c, r + 4.0, Color(0, 0, 0, 0.5))
	draw_arc(c, r, 0, TAU, 40, ring, 4.0, true)
	draw_circle(c, r * 0.55 * (0.6 + 0.4 * pulse), Color(ring, 0.5 + 0.5 * pulse))
