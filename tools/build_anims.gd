## Genera res://assets/characters/<personaje>/anims.res a partir de los anim_*.fbx de Mixamo.
## Uso: godot --headless --path . -s tools/build_anims.gd
## Si un personaje no tiene una animación, la toma de otro (escalando la altura de la cadera).
extends SceneTree

const CHARACTERS := ["seh", "briz", "oink"]  # oink (poli) no tiene anim_*.fbx: las toma de Seh
const BASE_MODEL := "anim_Run.fbx"
# nombre de archivo (sin "anim_" ni ".fbx") -> nombre de la animación en la librería
# Ojo: "Run" y "Fast Run" van cruzados a propósito (se ven mejor así en el juego).
const NAME_MAP := {
	"Idle": "idle", "Walking": "walk", "Slow Run": "jog", "Run": "sprint", "Running": "run_alt",
	"Fast Run": "run", "Drunk Run Forward": "tired", "Run Look Back": "look_back",
	"Look Behind Run": "look_behind",
}
const HIPS := "mixamorig_Hips"
## Packs de Mixamo (FBX sin malla) que pisan a los anim_*.fbx de cada personaje.
## Lo que un pack no trae (tired, look_back...) sale de los anim_*.fbx como siempre.
## A sus clips se les borran las pistas sin hueso (dedos) y el root motion XZ, y se guarda en la
## animación el meta "hips_speed" (alturas de cadera por segundo) para calibrar el speed_scale en el juego.
## Seh y Briz: el churro como un espadón a dos manos (Great Sword Pack). Los brazos son los del clip y
## scripts/combat/weapon_pose.gd pone el churro según "hold" (meta hold_axis: dirección boca -> brasa en el
## espacio del hueso de la mano derecha, medida con los dedos de los clips originales).
## "sway": conserva el vaivén de la cadera (sin eso el run queda duro). "extra": clips de otras carpetas.
## "arms": clips a los que se les ponen los dos brazos de un clip de espada, en fase con las piernas.
const GREAT_SWORD := {"dir": "res://assets/characters/Great Sword Pack", "map": {
		"great sword idle": "idle", "great sword run (2)": "run",  # "run" a secas va para atrás
		"great sword walk": "sword_walk",  # muy lento para caminar (patina): sólo se usan sus brazos
	}, "extra": {"res://assets/characters/Rifle 8-Way Locomotion Pack/sprint forward.fbx": "sprint"},  # este pack no trae sprint
	"hold": Vector3(0.89, -0.15, -0.43),
	"arms": {"walk": "sword_walk", "sprint": "run", "tired": "run", "look_back": "run", "look_behind": "run"},
	"alias": {"jog": "run"}, "oneshot": [], "sway": true}
const PACKS := {
	# el poli chancho: Creature Pack (mutante)
	"oink": {"dir": "res://assets/characters/Creature Pack", "map": {
		"mutant idle": "idle", "mutant walking": "walk", "mutant run": "run", "mutant roaring": "roar",
		"mutant swiping": "catch", "mutant breathing idle": "stunned", "mutant dying": "down",
	}, "alias": {"jog": "walk"}, "oneshot": ["roar", "catch", "down"]},  # la búsqueda es el walk acelerado
	"seh": GREAT_SWORD,
	"briz": GREAT_SWORD,
}

func _init() -> void:
	var sources := {}  # anim_name -> Array[{char, anim, hips_y}]
	var base_hips := {}
	for c in CHARACTERS:
		var dir := "res://assets/characters/%s" % c
		# la altura de cadera de referencia es la del modelo jugable (tools/build_character.gd), si existe
		var model := "%s/%s_model.tscn" % [dir, c]
		base_hips[c] = _hips_rest_y(model if ResourceLoader.exists(model) else dir + "/" + BASE_MODEL)
		for f in DirAccess.get_files_at(dir):
			if not (f.begins_with("anim_") and f.get_extension().to_lower() == "fbx"):
				continue
			var key := f.trim_prefix("anim_").get_basename()
			if not NAME_MAP.has(key):
				print("  (ignorado) ", f)
				continue
			var path := dir + "/" + f
			var anim := _extract(path)
			if anim == null:
				push_error("Sin animación mixamo en " + path)
				continue
			var name: String = NAME_MAP[key]
			if not sources.has(name): sources[name] = []
			sources[name].append({"char": c, "anim": anim, "hips_y": _hips_rest_y(path)})
	# velocidad relativa (alturas de cadera por segundo) de cada clip, para calibrar ANIM_NOMINAL del poli
	for name in sources:
		for s in sources[name]:
			print("velocidad %s/%s: %.3f caderas/s" % [s.char, name, _root_speed(s.anim) / s.hips_y])
	var packs := {}  # char -> {anim_name -> {char, anim, hips_y}}
	for c in PACKS:
		var pk: Dictionary = PACKS[c]
		var got := {}
		var clips := {}  # ruta -> nombre de la animación
		for key in pk.map: clips["%s/%s.fbx" % [pk.dir, key]] = pk.map[key]
		clips.merge(pk.get("extra", {}))
		for path: String in clips:
			var anim := _extract(path)
			if anim == null:
				push_error("Sin animación mixamo en " + path)
				continue
			var hy := _hips_rest_y(path)
			var hs := _root_speed(anim) / hy
			print("velocidad pack %s/%s: %.3f caderas/s" % [c, clips[path], hs])
			got[clips[path]] = {"char": "pack", "anim": anim, "hips_y": hy, "hips_speed": hs}
		for n in pk.alias:
			if got.has(pk.alias[n]): got[n] = got[pk.alias[n]]
		packs[c] = got
	for c in CHARACTERS:
		var lib := AnimationLibrary.new()
		var names: Array = sources.keys()
		var pack: Dictionary = packs.get(c, {})
		for n in pack: if not names.has(n): names.append(n)
		var bones := _bone_names("res://assets/characters/%s/%s_model.tscn" % [c, c])
		for name in names:
			var pick = null
			if pack.has(name):
				pick = pack[name]
			else:
				for s in sources.get(name, []):
					if s.char == c: pick = s
				if pick == null: pick = sources[name][0]
			var a: Animation = pick.anim.duplicate(true)
			_scale_hips(a, base_hips[c] / pick.hips_y)
			if pick.char == "pack":
				var dropped := _strip(a, bones, PACKS[c].get("sway", false))
				if dropped: print("  %s/%s: %d pistas sin hueso borradas" % [c, name, dropped])
				a.set_meta(&"hips_speed", pick.hips_speed)
			var pc: Dictionary = PACKS.get(c, {})
			if pc.has("hold"):
				var arms: String = pc.arms.get(name, name)
				if arms != name and pack.has(arms):
					_copy_arms(a, pack[arms].anim, _leg_phase(a, pack[arms].anim))
				if pack.has(arms):
					a.set_meta(&"hold_axis", (pc.hold as Vector3).normalized())
			var oneshot: Array = PACKS[c].oneshot if PACKS.has(c) else []
			a.loop_mode = Animation.LOOP_NONE if oneshot.has(name) else Animation.LOOP_LINEAR
			lib.add_animation(name, a)
			print("%s: %s <- %s (hips x%.2f)" % [c, name, pick.char, base_hips[c] / pick.hips_y])
		if not lib.has_animation("idle") and lib.has_animation("walk"):
			lib.add_animation("idle", _make_idle(lib.get_animation("walk"), IDLE_ARMS_DOWN.get(c, 0.4)))
			print("%s: idle <- generada (pose media del walk + respiración)" % c)
		var out := "res://assets/characters/%s/anims.res" % c
		var err := ResourceSaver.save(lib, out)
		print("guardado ", out, " err=", err)
	quit()

func _extract(path: String) -> Animation:
	var n: Node = load(path).instantiate()
	var result: Animation = null
	for ap in n.find_children("*", "AnimationPlayer", true, false):
		if ap.has_animation("mixamo_com"):
			result = ap.get_animation("mixamo_com")
	n.free()
	return result

## Desplazamiento horizontal de la cadera por segundo en un ciclo (0 si el clip está en el lugar).
func _root_speed(a: Animation) -> float:
	for t in a.get_track_count():
		if a.track_get_type(t) == Animation.TYPE_POSITION_3D and str(a.track_get_path(t)).ends_with(HIPS):
			var p0: Vector3 = a.position_track_interpolate(t, 0.0)
			var p1: Vector3 = a.position_track_interpolate(t, a.length)
			return Vector2(p1.x - p0.x, p1.z - p0.z).length() / maxf(a.length, 0.001)
	return 0.0

func _rot_track(a: Animation, bone: String) -> int:
	for t in a.get_track_count():
		if a.track_get_type(t) == Animation.TYPE_ROTATION_3D and str(a.track_get_path(t)).ends_with(":mixamorig_" + bone):
			return t
	return -1

## Desfase (en ciclos) del donante con el que sus muslos coinciden mejor con los de `a`.
func _leg_phase(a: Animation, donor: Animation) -> float:
	var best := 0.0
	var best_err := INF
	for k in 40:
		var err := 0.0
		for bone in ["LeftUpLeg", "RightUpLeg"]:
			var ta := _rot_track(a, bone)
			var td := _rot_track(donor, bone)
			for i in 20:
				var u := i / 20.0
				err += a.rotation_track_interpolate(ta, u * a.length).angle_to(
					donor.rotation_track_interpolate(td, fposmod(u + k / 40.0, 1.0) * donor.length))
		if err < best_err:
			best_err = err
			best = k / 40.0
	return best

## Reemplaza los dos brazos de `a` por los de `donor`, estirados al mismo ciclo.
func _copy_arms(a: Animation, donor: Animation, phase: float) -> void:
	for side in ["Left", "Right"]:
		for part in ["Shoulder", "Arm", "ForeArm", "Hand"]:
			var td := _rot_track(donor, side + part)
			var ta := _rot_track(a, side + part)
			if td < 0 or ta < 0: continue
			var path := a.track_get_path(ta)
			a.remove_track(ta)
			var nt := a.add_track(Animation.TYPE_ROTATION_3D)
			a.track_set_path(nt, path)
			var steps := maxi(int(round(a.length * 30.0)), 1)
			for i in steps + 1:
				var u := float(i) / steps
				a.rotation_track_insert_key(nt, u * a.length,
					donor.rotation_track_interpolate(td, fposmod(u + phase, 1.0) * donor.length))

func _bone_names(model: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not ResourceLoader.exists(model): return out
	var n: Node = load(model).instantiate()
	for s in n.find_children("*", "Skeleton3D", true, false):
		for i in s.get_bone_count(): out.append(s.get_bone_name(i))
	n.free()
	return out

## Borra pistas de huesos que el modelo no tiene (dedos) y deja la cadera en el lugar (sin root motion en XZ).
## Con `sway` sólo resta el avance parejo: queda el vaivén natural alrededor del origen.
func _strip(a: Animation, bones: PackedStringArray, sway: bool) -> int:
	var dropped := 0
	for t in range(a.get_track_count() - 1, -1, -1):
		var bone := str(a.track_get_path(t)).get_slice(":", 1)
		if bones.size() and not bones.has(bone):
			a.remove_track(t); dropped += 1
	for t in a.get_track_count():
		if a.track_get_type(t) == Animation.TYPE_POSITION_3D and str(a.track_get_path(t)).ends_with(HIPS):
			var first: Vector3 = a.track_get_key_value(t, 0)
			var drift := (a.position_track_interpolate(t, a.length) - first) / maxf(a.length, 0.001) if sway else Vector3.ZERO
			for i in a.track_get_key_count(t):
				var v: Vector3 = a.track_get_key_value(t, i)
				var p := v - drift * a.track_get_key_time(t, i) if sway else first
				a.track_set_key_value(t, i, Vector3(p.x, v.y, p.z))
	return dropped

func _hips_rest_y(path: String) -> float:
	var n: Node = load(path).instantiate()
	var y := 1.0
	for s in n.find_children("*", "Skeleton3D", true, false):
		var i: int = s.find_bone(HIPS)
		if i >= 0: y = s.get_bone_global_rest(i).origin.y
	n.free()
	return y

func _scale_hips(a: Animation, k: float) -> void:
	if is_equal_approx(k, 1.0): return
	for t in a.get_track_count():
		if a.track_get_type(t) == Animation.TYPE_POSITION_3D and str(a.track_get_path(t)).ends_with(HIPS):
			for i in a.track_get_key_count(t):
				a.track_set_key_value(t, i, a.track_get_key_value(t, i) * k)


## Idle sintética: la pose media de todo el ciclo de walk (brazos abajo, piernas derechas) con
## respiración en el torso, un leve vaivén de brazos y la cabeza mirando de a ratos a los costados.
const IDLE_LEN := 4.0
const IDLE_FPS := 15.0
const IDLE_WAVES := {
	# hueso: [eje local, amplitud (rad), ciclos en IDLE_LEN, fase]
	"Spine": [Vector3.RIGHT, 0.012, 2.0, 0.0],
	"Spine1": [Vector3.RIGHT, 0.02, 2.0, 0.3],
	"Spine2": [Vector3.RIGHT, 0.025, 2.0, 0.5],
	"Neck": [Vector3.RIGHT, -0.02, 2.0, 0.6],
	"LeftShoulder": [Vector3.FORWARD, 0.02, 2.0, 0.5],
	"RightShoulder": [Vector3.FORWARD, -0.02, 2.0, 0.5],
	"LeftArm": [Vector3.RIGHT, 0.04, 1.0, 0.0],
	"RightArm": [Vector3.RIGHT, 0.03, 1.0, 1.4],
	"LeftForeArm": [Vector3.RIGHT, 0.04, 1.0, 0.7],
	"Head": [Vector3.UP, 0.18, 1.0, 0.0],
}

# la media del walk deja los brazos medio abiertos: se bajan un poco más
# cuánto se bajan los brazos (rad, eje X local del brazo) según el ancho de la remera de cada uno
const IDLE_ARMS_DOWN := {"seh": 0.28, "briz": 0.55, "oink": 0.35}

func _make_idle(walk: Animation, arms_down: float) -> Animation:
	var a := Animation.new()
	a.length = IDLE_LEN
	a.loop_mode = Animation.LOOP_LINEAR
	var samples := 32
	for t in walk.get_track_count():
		var path := walk.track_get_path(t)
		var bone := str(path).get_slice(":", 1).trim_prefix("mixamorig_")
		match walk.track_get_type(t):
			Animation.TYPE_ROTATION_3D:
				# promedio de cuaterniones (con el signo alineado al primero)
				var first := walk.rotation_track_interpolate(t, 0.0)
				var acc := Vector4.ZERO
				for i in samples:
					var q := walk.rotation_track_interpolate(t, walk.length * i / samples)
					if q.dot(first) < 0.0: q = -q
					acc += Vector4(q.x, q.y, q.z, q.w)
				acc = acc.normalized()
				var base := Quaternion(acc.x, acc.y, acc.z, acc.w)
				if bone == "LeftArm" or bone == "RightArm":
					base = base * Quaternion(Vector3.RIGHT, arms_down)
				var nt := a.add_track(Animation.TYPE_ROTATION_3D)
				a.track_set_path(nt, path)
				var wave = IDLE_WAVES.get(bone)
				if wave == null:
					a.rotation_track_insert_key(nt, 0.0, base)
					continue
				var head_look: bool = bone == "Head"
				for k in int(IDLE_LEN * IDLE_FPS) + 1:
					var time := k / IDLE_FPS
					var ph: float = TAU * float(wave[2]) * time / IDLE_LEN + float(wave[3])
					# la cabeza mira a un lado, vuelve y mira al otro (con pausas): sin^3 la deja quieta en el medio
					var s: float = pow(sin(ph), 3.0) if head_look else sin(ph)
					a.rotation_track_insert_key(nt, time, base * Quaternion(wave[0] as Vector3, float(wave[1]) * s))
			Animation.TYPE_POSITION_3D:
				var acc := Vector3.ZERO
				for i in samples:
					acc += walk.position_track_interpolate(t, walk.length * i / samples)
				acc /= samples
				var first := walk.position_track_interpolate(t, 0.0)
				var base := Vector3(first.x, acc.y, first.z)
				var nt := a.add_track(Animation.TYPE_POSITION_3D)
				a.track_set_path(nt, path)
				# la cadera baja apenas al exhalar
				for k in int(IDLE_LEN * IDLE_FPS) + 1:
					var time := k / IDLE_FPS
					a.position_track_insert_key(nt, time, base - Vector3(0, absf(acc.y) * 0.006 * (1.0 + sin(TAU * 2.0 * time / IDLE_LEN)), 0))
	return a
