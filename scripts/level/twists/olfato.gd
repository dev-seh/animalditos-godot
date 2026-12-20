## Tema 8 · Alto Rancio: en cada compás los polis cercanos te huelen, salvo escondido o en humo.
## Un rastro verde te sigue para que se note cuándo estás "oliendo".
extends LevelTwist

var _stink: CPUParticles3D

func prepare() -> void:
	_stink = SmokeFx.make(16, 1.2, 0.5, 0.2, 0.5)
	_stink.color = Color(0.55, 0.85, 0.35, 0.6)
	player.add_child(_stink)
	_stink.position.y = 0.6

func on_bar(n: int) -> void:
	if n % int(p("every_bars", 1)) != 0:
		return
	if player.is_hidden():
		return
	var r := float(p("radius", 36.0))
	for c in get_tree().get_nodes_in_group("cops"):
		var cop := c as Cop
		if cop.state == Cop.State.PATROL and cop.global_position.distance_to(player.global_position) < r:
			cop.last_seen_pos = player.global_position + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
			cop._enter(Cop.State.SEARCH)

func _process(_delta: float) -> void:
	if _stink:
		_stink.emitting = GameState.playing() and not player.is_hidden()
