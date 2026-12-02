class_name CleaverRig
extends Node3D

@onready var model_root: Node3D = $Model

var _rest_pos: Vector3
var _rest_rot: Vector3
var _target_pos: Vector3
var _target_rot: Vector3
var _hovering: bool = false
var _chopping: bool = false
var _time: float = 0.0
var _materials: Array[ShaderMaterial] = []


func _ready() -> void:
	_rest_pos = global_position
	_rest_rot = global_rotation
	_target_pos = _rest_pos
	_target_rot = _rest_rot
	_materials = PSXMaterialHelper.apply_psx_materials(model_root, "cleaver", Color.WHITE, 0.45)


func return_to_rest() -> void:
	_hovering = false
	_chopping = false
	_target_pos = _rest_pos
	_target_rot = _rest_rot


func hover_over_target(world_point: Vector3, from_enemy_side: bool = false) -> void:
	_hovering = true
	_chopping = false
	# Angle the cleaver ~34 deg diagonally so the broad bloodied steel blade reads dramatically!
	var yaw := (PI - deg_to_rad(34.0)) if from_enemy_side else deg_to_rad(34.0)
	var blade_offset := Vector3(sin(yaw), 0.0, cos(yaw)) * 0.145
	_target_pos = world_point + Vector3(0.0, 0.165, 0.0) + blade_offset
	_target_rot = Vector3(deg_to_rad(-8.0), yaw, deg_to_rad(4.0 if from_enemy_side else -4.0))


func play_chop_windup_and_slam(world_point: Vector3, from_enemy_side: bool = false) -> void:
	_chopping = true
	_hovering = false

	var yaw := (PI - deg_to_rad(34.0)) if from_enemy_side else deg_to_rad(34.0)
	var blade_offset := Vector3(sin(yaw), 0.0, cos(yaw)) * 0.145
	var base_target := world_point + Vector3(0.0, 0.072, 0.0) + blade_offset

	# 1. Tense wind-up lift
	var lift_pos := base_target + Vector3(0.0, 0.16, 0.0) + blade_offset * 0.12
	var lift_rot := Vector3(deg_to_rad(28.0), yaw, 0.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "global_position", lift_pos, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "global_rotation", lift_rot, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw.finished

	# 2. VIOLENT DOWNWARD CLEAVER SLAM into the Chopping Block!
	var slam_pos := base_target + Vector3(0.0, 0.004, 0.0)
	var slam_rot := Vector3(deg_to_rad(-7.0), yaw, 0.0)
	var tw2 := create_tween()
	tw2.set_parallel(true)
	tw2.tween_property(self, "global_position", slam_pos, 0.065).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw2.tween_property(self, "global_rotation", slam_rot, 0.065).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	await tw2.finished

	PSXMaterialHelper.set_flash(_materials, Color(1.0, 0.35, 0.25), 0.55)
	_target_pos = slam_pos
	_target_rot = slam_rot


func lift_after_chop() -> void:
	PSXMaterialHelper.set_flash(_materials, Color.WHITE, 0.0)
	_chopping = false
	_hovering = false
	_target_pos = _rest_pos
	_target_rot = _rest_rot


func _process(delta: float) -> void:
	_time += delta
	if _chopping:
		return

	var pos := _target_pos
	var rot := _target_rot
	if _hovering:
		# Menacing suspended tremor right over the targeted finger
		pos.y += sin(_time * 7.5) * 0.006
		rot.z += sin(_time * 14.0) * deg_to_rad(1.4)

	var t := clampf(delta * 14.0, 0.0, 1.0)
	global_position = global_position.lerp(pos, t)
	global_rotation = Vector3(
		lerp_angle(global_rotation.x, rot.x, t),
		lerp_angle(global_rotation.y, rot.y, t),
		lerp_angle(global_rotation.z, rot.z, t)
	)
