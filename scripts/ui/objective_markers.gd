## Marcadores de objetivo sobre el mundo 3D: arriba del objetivo si se ve, flecha en el borde si no.
## Muestra la distancia en metros. Se usa para los cogollos (verde) y la parada (amarillo).
class_name ObjectiveMarkers
extends Control

const EDGE := 56.0
## Margen de las flechas de borde: arriba y abajo dejan lugar a los paneles del HUD.
const INSET := {"left": 70.0, "right": 70.0, "top": 190.0, "bottom": 170.0}

var camera: Camera3D
var player: Node3D
var _targets: Array = []   ## [{node: Node3D, color: Color, icon: StringName}]
var _t: float = 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func add_target(n: Node3D, color: Color, icon: StringName) -> void:
	_targets.append({"node": n, "color": color, "icon": icon})

func _process(delta: float) -> void:
	_t += delta
	_targets = _targets.filter(func(t): return is_instance_valid(t.node) and t.node.is_inside_tree() and not (t.node is Cogollo and t.node.taken))
	queue_redraw()

func _draw() -> void:
	if camera == null or player == null or GameState.game_over:
		return
	var rect := Rect2(Vector2.ZERO, size)
	var center := size * 0.5
	var font := ThemeDB.fallback_font
	for t in _targets:
		var node: Node3D = t.node
		var world := node.global_position + Vector3(0, 3.2, 0)
		var behind := camera.is_position_behind(world)
		var p := camera.unproject_position(world)
		var dist := player.global_position.distance_to(node.global_position)
		var col: Color = t.color
		var txt := "%d m" % int(dist)
		var safe := Rect2(Vector2(INSET.left, INSET.top), size - Vector2(INSET.left + INSET.right, INSET.top + INSET.bottom))
		if not behind and rect.grow(-EDGE).has_point(p):
			if dist < 6.0:
				continue
			var bob := sin(_t * 5.0) * 4.0
			var tip := p + Vector2(0, bob)
			_draw_icon(tip + Vector2(0, -26), t.icon, col)
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-9, -10), tip + Vector2(9, -10), tip]), col)
			_text(font, tip + Vector2(0, 18), txt, col)
		else:
			var dir := (p - center)
			if behind:
				dir = -dir
			if dir.length() < 1.0:
				dir = Vector2.DOWN
			dir = dir.normalized()
			var c2 := safe.get_center()
			var half := safe.size * 0.5
			var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
			var at := c2 + dir * k
			var ang := dir.angle()
			var pulse := 1.0 + 0.12 * sin(_t * 6.0)
			var pts := PackedVector2Array()
			for v in [Vector2(30, 0), Vector2(6, -16), Vector2(6, 16)]:
				pts.append(at + (v * pulse).rotated(ang))
			draw_colored_polygon(pts, col)
			draw_circle(at, 22, Color(0, 0, 0, 0.55))
			_draw_icon(at, t.icon, col)
			_text(font, at - dir * 40 + Vector2(0, 6), txt, col)

func _text(font: Font, at: Vector2, s: String, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	draw_string_outline(font, at - Vector2(w * 0.5, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, Color(0, 0, 0, 0.85))
	draw_string(font, at - Vector2(w * 0.5, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)

func _draw_icon(at: Vector2, icon: StringName, col: Color) -> void:
	if icon == &"bus":
		draw_rect(Rect2(at - Vector2(13, 9), Vector2(26, 16)), col)
		draw_rect(Rect2(at - Vector2(10, 6), Vector2(8, 6)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(at - Vector2(-2, 6), Vector2(8, 6)), Color(0, 0, 0, 0.6))
		draw_circle(at + Vector2(-7, 8), 3, Color(0.1, 0.1, 0.1))
		draw_circle(at + Vector2(7, 8), 3, Color(0.1, 0.1, 0.1))
	else:
		draw_cogollo(self, at, 14.0, col)

## Dibujito de cogollo (también lo usa el HUD).
static func draw_cogollo(ci: CanvasItem, at: Vector2, r: float, col: Color) -> void:
	for i in 3:
		var w := r * (0.9 - i * 0.22)
		var y := at.y + r * 0.7 - i * r * 0.55
		ci.draw_colored_polygon(PackedVector2Array([Vector2(at.x - w, y), Vector2(at.x + w, y), Vector2(at.x, y - r * 0.95)]), col.darkened(0.1 * i))
	ci.draw_circle(at + Vector2(-r * 0.3, 0), r * 0.1, Color(1, 0.6, 0.25))
	ci.draw_circle(at + Vector2(r * 0.35, r * 0.25), r * 0.1, Color(1, 0.6, 0.25))
