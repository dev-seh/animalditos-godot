## Minimapa del barrio, abajo a la derecha: manzanas, plazas, vos, los polis, los cogollos y la parada.
## Gira con la cámara (`yaw`), así arriba en el mapa es siempre arriba en la pantalla.
## Los polis se ven siempre: patrullando apagados y persiguiendo en rojo y más grandes. La cámara
## de cerca muestra poco alrededor y el mapa compensa eso.
class_name Minimap
extends Control

const SIZE := 230.0
const PAD := 10.0

var level: LevelBuilder
var player: Node3D
var escape: Node3D
var yaw: float = 0.0   ## rad; lo copia el HUD del preset de cámara del tema
var _t: float = 0.0

func _ready() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_t += delta
	if is_visible_in_tree():
		queue_redraw()

## Mundo (XZ) -> punto del minimapa.
func _to_map(w: Vector3) -> Vector2:
	var he := level.half_extent()
	var k := (SIZE - PAD * 2.0) / (maxf(he.x, he.y) * 2.0)
	return Vector2(SIZE, SIZE) * 0.5 + Vector2(w.x, w.z).rotated(yaw) * k

func _scale() -> float:
	var he := level.half_extent()
	return (SIZE - PAD * 2.0) / (maxf(he.x, he.y) * 2.0)

func _draw() -> void:
	if level == null or player == null or GameState.game_over:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.04, 0.08, 0.72))
	var he := level.half_extent()
	# calles (fondo del mapa)
	if level.is_round():
		draw_circle(_to_map(Vector3.ZERO), level.radius * _scale(), Color(0.32, 0.31, 0.36))
	else:
		_quad(Transform3D.IDENTITY, he * 2.0, Color(0.32, 0.31, 0.36))
	# manzanas
	for f in level.footprints:
		_quad(f.xf, f.size, f.color)
	for key in level.closed:
		var n: Node3D = level.closed[key]
		if is_instance_valid(n):
			_quad(n.global_transform, Vector2(3, level.street_width) if key.z == 0 else Vector2(level.street_width, 3), Color(0.95, 0.45, 0.55))
	# cogollos
	for cog in get_tree().get_nodes_in_group("cogollos"):
		if cog is Cogollo and not cog.taken and cog.is_inside_tree():
			ObjectiveMarkers.draw_cogollo(self, _to_map(cog.global_position), 6.0, UiTheme.GREEN)
	# la parada (cuando ya está abierta)
	if is_instance_valid(escape) and escape.is_inside_tree():
		var e := _to_map(escape.global_position)
		var pulse := 1.0 + 0.2 * sin(_t * 6.0)
		draw_rect(Rect2(e - Vector2(6, 5) * pulse, Vector2(12, 10) * pulse), UiTheme.ACCENT)
	# patrulleros
	for car in get_tree().get_nodes_in_group("patrol_cars"):
		var p := _to_map((car as Node3D).global_position)
		draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), Color(0.35, 0.55, 1.0))
	# polis
	for cop in get_tree().get_nodes_in_group("cops"):
		var p := _to_map((cop as Node3D).global_position)
		var chasing: bool = cop is Cop and (cop as Cop).state == Cop.State.CHASE
		if chasing:
			draw_circle(p, 5.5, UiTheme.RED)
			draw_arc(p, 7.5 + 1.5 * sin(_t * 8.0), 0, TAU, 16, Color(UiTheme.RED, 0.6), 1.5)
		else:
			draw_circle(p, 4.0, Color(0.85, 0.55, 0.6, 0.85))
	# vos: flecha hacia donde mirás
	var me := _to_map(player.global_position)
	var fwd := Vector3.BACK
	if player is Player:
		fwd = (player as Player).visual.global_basis.z
	var ang := Vector2(fwd.x, fwd.z).angle() + yaw
	var pts := PackedVector2Array()
	for v in [Vector2(9, 0), Vector2(-6, -6), Vector2(-3, 0), Vector2(-6, 6)]:
		pts.append(me + v.rotated(ang))
	draw_colored_polygon(pts, Color.WHITE)
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0, 0, 0, 0.8), 1.5)
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.15), false, 2.0)

## Rectángulo del mundo (puede estar rotado) en el mapa.
func _quad(xf: Transform3D, size_m: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for c in [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]:
		pts.append(_to_map(xf * Vector3(c.x * size_m.x, 0, c.z * size_m.y)))
	draw_colored_polygon(pts, col)
