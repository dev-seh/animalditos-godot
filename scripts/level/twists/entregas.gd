## Tema 5 · Postdata: las cartas cuentan recién cuando las dejás en el buzón.
## El buzón (armado con formas simples, sin modelo) aparece en otra esquina después de cada entrega.
extends LevelTwist

const COLOR := Color(0.55, 0.85, 1.0)

var mailbox: Area3D
var _label: Label3D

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
	mailbox.global_position = random_street_point(player.global_position, 25.0)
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
		toast("Llevás %d carta%s: dejala%s en el buzón" % [n, "" if n == 1 else "s", "" if n == 1 else "s"], COLOR)

func _on_reach(body: Node3D) -> void:
	if not (body is Player) or GameState.game_over or director.carried == 0:
		return
	var n := director.deliver()
	toast("¡%d carta%s entregada%s!" % [n, "" if n == 1 else "s", "" if n == 1 else "s"], UiTheme.GREEN)
	Music.sfx(&"pickup", 0.8)
	# el próximo buzón está en otro lado
	mailbox.set_deferred("global_position", random_street_point(player.global_position, 30.0))
