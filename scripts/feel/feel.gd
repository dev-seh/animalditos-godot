## Feel: un solo lugar para los impactos (docs/niveles.md §3). Todo pasa por hit(tier).
## chico = cogollo, pasito · medio = perfecto con premio, humo que aturde, entrega · grande = jefe, te agarran, se abre la parada.
class_name Feel
extends Node

enum Tier { SMALL, MEDIUM, BIG }

const TRAUMA := [0.14, 0.4, 0.85]
const STOP := [0.0, 0.05, 0.12]      ## seg reales; nunca más de 0.15 (si no, la imagen se desfasa del beat)
const GLITCH := [0.0, 0.5, 1.0]
const FREEZE_SCALE := 0.05

var cam: FollowCamera
var skin: WorldSkin
var player: Player
var trauma_scale: float = 1.0
var _stop_id := 0

func hit(tier: int, color := Color(0, 0, 0, 0)) -> void:
	if cam:
		cam.add_trauma(TRAUMA[tier] * trauma_scale)
		if tier == Tier.BIG:
			cam.punch(1.0)
	if skin and tier > Tier.SMALL:
		skin.glitch(GLITCH[tier])
		if color.a > 0.0:
			skin.tint(color, 0.18 if tier == Tier.MEDIUM else 0.35)
	if STOP[tier] > 0.0:
		_hit_stop(STOP[tier])

## Frena la imagen un instante. Se mide en tiempo real y sólo lo devuelve la última llamada.
func _hit_stop(secs: float) -> void:
	if float(Progress.settings.shake) <= 0.0:   # "reducir movimiento"
		return
	_stop_id += 1
	var id := _stop_id
	Engine.time_scale = FREEZE_SCALE
	await get_tree().create_timer(secs, true, false, true).timeout
	if id == _stop_id:
		Engine.time_scale = 1.0

func _exit_tree() -> void:
	Engine.time_scale = 1.0
