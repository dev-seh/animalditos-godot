## Genera el churro (cono marcado) en res://assets/characters/weapon.res, en espacio de la mano derecha del
## esqueleto Mixamo original. Después hay que correr build_character.gd para seh y briz (copias por personaje).
## Uso: godot --headless --path . -s tools/build_weapon.gd   (todo junto: tools/blender/run.ps1 churro)
extends SceneTree

const OUT := "res://assets/characters/weapon.res"
## Centros de las dos puntas, medidos en el churro original (SehWithSword.fbx): el agarre depende de ellos.
const MOUTH := Vector3(-1.507315, -0.617583, 0.890018)
const EMBER := Vector3(4.164677, 2.128007, -0.109628)
const R_MOUTH := 0.10
const R_EMBER := 0.95
const PAPER := 0.10     # grosor del borde de papel alrededor de la brasa
const DOME := 0.4        # cuánto asoma la brasa
const SIDES := 20
const RINGS := 3        # tramos a lo largo (la textura se deforma menos); sin anillos cerca de las puntas

## Zonas de SehWithSword_1.png (256x256). El papel es un abanico: boca a la derecha, borde quemado a la izquierda.
const UV_TIP: Array[Vector2] = [Vector2(0.612, 0.575), Vector2(0.635, 0.65)]
const UV_ARC: Array[Vector2] = [Vector2(0.294, 0.700), Vector2(0.339, 0.801), Vector2(0.393, 0.872),
	Vector2(0.512, 0.959), Vector2(0.597, 0.989)]  # sólo el tramo con el borde quemado
const UV_EMBER := Vector2(0.80, 0.53)
const UV_EMBER_R := 0.11

var _st := SurfaceTool.new()
var _count := 0
var _axis: Vector3
var _side: Vector3
var _up: Vector3

func _init() -> void:
	_axis = (EMBER - MOUTH).normalized()
	_side = _axis.cross(Vector3.UP).normalized()
	_up = _side.cross(_axis)
	var length := MOUTH.distance_to(EMBER)
	var material := (load(OUT) as ArrayMesh).surface_get_material(0)
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var slope := (R_EMBER - R_MOUTH) / length
	var prev := -1
	for k in RINGS + 1:
		var f := float(k) / RINGS
		var ring := _ring(length * f, lerpf(R_MOUTH, R_EMBER, f), Vector2(1.0, -slope), _paper_uv.bind(f))
		if prev >= 0: _bridge(prev, ring)
		prev = ring
	# tapa de la boca, borde de papel y brasa apenas abombada
	_fan(_center(0.0, -1.0, _paper_uv(0.0, 0.0)), _ring(0.0, R_MOUTH, Vector2(0, -1), _paper_uv.bind(0.0)), true)
	var inner := R_EMBER - PAPER
	_bridge(_ring(length, R_EMBER, Vector2(0, 1), _paper_uv.bind(1.0)), _ring(length, inner, Vector2(0, 1), _paper_uv.bind(0.93)))
	var e0 := _ring(length, inner, Vector2(0.4, 1), _ember_uv.bind(1.0))
	var e1 := _ring(length + DOME * 0.7, inner * 0.55, Vector2(0.25, 1), _ember_uv.bind(0.55))
	_bridge(e0, e1)
	_fan(_center(length + DOME, 1.0, UV_EMBER), e1, false)

	_st.set_material(material)
	var mesh := _st.commit()
	var err := ResourceSaver.save(mesh, OUT)
	print("churro: %d vértices, largo %.3f, radios %.2f -> %.2f (err=%d)" % [_count, length, R_MOUTH, R_EMBER, err])
	quit(err)

## Anillo a la altura `t` del eje. `normal` = (hacia afuera, hacia la brasa).
func _ring(t: float, radius: float, normal: Vector2, uv: Callable) -> int:
	var first := _count
	for i in SIDES:
		var a := TAU * i / SIDES
		var out := _side * cos(a) + _up * sin(a)
		_vertex(MOUTH + _axis * t + out * radius, (out * normal.x + _axis * normal.y).normalized(), uv.call(a))
	return first

func _center(t: float, facing: float, uv: Vector2) -> int:
	_vertex(MOUTH + _axis * t, _axis * facing, uv)
	return _count - 1

func _vertex(p: Vector3, n: Vector3, uv: Vector2) -> void:
	_st.set_normal(n)
	_st.set_uv(uv)
	_st.add_vertex(p)
	_count += 1

## Godot toma como cara de frente la de orden horario.
func _bridge(a: int, b: int) -> void:
	for i in SIDES:
		var j := (i + 1) % SIDES
		for v in [a + i, a + j, b + i, a + j, b + j, b + i]: _st.add_index(v)

func _fan(center: int, ring: int, flip: bool) -> void:
	for i in SIDES:
		var j := (i + 1) % SIDES
		for v in ([center, ring + j, ring + i] if flip else [center, ring + i, ring + j]): _st.add_index(v)

## Media vuelta recorre el abanico y la otra media lo desanda: no hay costura.
func _paper_uv(angle: float, f: float) -> Vector2:
	var u := 1.0 - absf(angle / PI - 1.0)
	var x := u * (UV_ARC.size() - 1)
	var i := mini(int(x), UV_ARC.size() - 2)
	return UV_TIP[0].lerp(UV_TIP[1], u).lerp(UV_ARC[i].lerp(UV_ARC[i + 1], x - i), f)

func _ember_uv(angle: float, f: float) -> Vector2:
	return UV_EMBER + Vector2(cos(angle), sin(angle)) * UV_EMBER_R * f
