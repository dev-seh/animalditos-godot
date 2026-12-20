## Datos ajustables de cada personaje jugable.
class_name CharacterStats
extends Resource

@export var id: StringName = &"seh"
@export var display_name: String = "Seh"
@export_multiline var blurb: String = ""
@export var model_scene: PackedScene
@export var anim_library: AnimationLibrary
@export var model_scale: float = 0.18

@export_group("Humo")
@export var max_power: float = 100.0
@export var power_gain: float = 45.0     ## poder por segundo fumando
@export var ball_cost: float = 25.0
@export var ball_cooldown: float = 0.45
@export var spray_drain: float = 35.0    ## poder por segundo tirando el chorro
@export var mouth_offset: Vector3 = Vector3(0, 0.15, 0.87)  ## boca respecto del hueso Head

@export_group("Arma")
@export var weapon_mesh: Mesh                       ## en espacio local de la mano (ver tools/build_character.gd)
@export var weapon_bone: StringName = &"mixamorig_RightHand"
@export var weapon_scale: float = 1.0               ## relativo al esqueleto de Seh

@export_group("Velocidades (m/s)")
@export var walk_speed: float = 2.5
@export var run_speed: float = 5.5
@export var sprint_speed: float = 8.5
@export var tired_speed: float = 3.2
@export var acceleration: float = 30.0

@export_group("Aguante")
@export var max_stamina: float = 100.0
@export var stamina_drain: float = 25.0   ## por segundo sprintando
@export var stamina_regen: float = 15.0   ## por segundo sin sprintar
@export var recover_ratio: float = 0.35   ## % de aguante para dejar de estar cansado
