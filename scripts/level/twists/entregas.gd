## Tema 5 · Postdata: los paquetes cuentan recién cuando los mandás desde el buzón, que salta de una esquina
## a la opuesta en cada envío. Mandar varios juntos es más arriesgado (pesan) pero baja el bardo.
extends LevelTwist

const COLOR := Color(0.55, 0.85, 1.0)

var mailbox: Area3D
var _label: Label3D
var _spot := 0

func prepare() -> void:
	director.requires_delivery = true
	director.carried_changed.connect(_on_carried)
	mailbox = Area3D.new()
	mailbox.name = "Buzon"
	mailbox.collision_layer = 0
	mailbox.collision_mask = 2
	mailbox.monitorable = false
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 2.2
	sh.height = 3.0
	cs.shape = sh
	cs.position.y = 1.5
	mailbox.add_child(cs)
	_build_visual()
	game.add_child(mailbox)
	mailbox.global_position = level.player_start + Vector3(0, -50, 0)  # escondido hasta el ¡YA!
	mailbox.body_entered.connect(_on_reach)

func on_start() -> void:
	mailbox.global_position = _next_spot()
	hud._markers.add_target(mailbox, COLOR, &"bus")

## Buzón de calle: pie, cuerpo rojo, techito y ranura. Más un haz de luz para verlo de lejos.
func _build_visual() -> void:
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.85, 0.15, 0.12)
	red.roughness = 0.5
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.1, 0.1)
	_box(Vector3(0.18, 0.9, 0.18), Vector3(0, 0.45, 0), dark)        # pie
	_box(Vector3(0.75, 0.95, 0.6), Vector3(0, 1.35, 0), red)         # cuerpo
	var roof := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.3
	cyl.bottom_radius = 0.3
	cyl.height = 0.75
	roof.mesh = cyl
	roof.material_override = red
	roof.rotation.z = PI * 0.5
	roof.position = Vector3(0, 1.85, 0)
	mailbox.add_child(roof)
	_box(Vector3(0.45, 0.06, 0.05), Vector3(0, 1.6, 0.31), dark)     # ranura
	var beam := MeshInstance3D.new()
	var b := CylinderMesh.new()
	b.top_radius = 0.5
	b.bottom_radius = 0.5
	b.height = 20.0
	beam.mesh = b
	beam.position.y = 10.0
	beam.material_override = flat(Color(COLOR, 0.25))
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mailbox.add_child(beam)
	_label = Label3D.new()
	_label.text = "BUZÓN"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 80
	_label.outline_size = 16
	_label.modulate = COLOR
	_label.position.y = 3.6
	mailbox.add_child(_label)

func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mailbox.add_child(mi)

func _on_carried(n: int) -> void:
	_label.text = "BUZÓN  ✉ %d" % n if n > 0 else "BUZÓN"
	if n > 0:
		toast("Llevás %d paquete%s" % [n, "" if n == 1 else "s"], COLOR, 1.2)
		hud.task = "Mandá %s desde el buzón" % ("el paquete" if n == 1 else "los %d paquetes" % n)
	else:
		hud.task = ""
	player.speed_mult = maxf(1.0 - 0.03 * maxi(n - 1, 0), 0.82)

func _on_reach(body: Node3D) -> void:
	if not (body is Player) or GameState.game_over or director.carried == 0:
		return
	var n := director.deliver()
	if n >= 3:
		GameState.heat_meter = maxf(GameState.heat_meter - 1.0, 0.0)
		toast("¡ENVÍO MÚLTIPLE x%d!  Baja el bardo" % n, UiTheme.GREEN)
		story.fire("big_delivery")
	else:
		toast("¡Enviado!", UiTheme.GREEN, 1.4)
	story.fire("delivered")
	Music.sfx(&"zap")
	feel.hit(Feel.Tier.MEDIUM, COLOR)
	skin.wave(mailbox.global_position, COLOR, 40.0)
	_launch(mailbox.global_position)
	mailbox.set_deferred("global_position", _next_spot())

## El buzón va y viene entre esquinas opuestas: 4 a 6 compases por viaje.
func _next_spot() -> Vector3:
	var at := director.snap_to_street(level.mailbox_spots[_spot % level.mailbox_spots.size()])
	_spot += 1
	return at

## El envío sale disparado al cielo como un rayo.
func _launch(from: Vector3) -> void:
	var ray := WorldSkin.make_box(game, &"block:neon", Vector3(0.5, 6.0, 0.5), from + Vector3(0, 3, 0))
	var tw := ray.create_tween()
	tw.tween_property(ray, "position:y", 90.0, 0.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(ray.queue_free)
