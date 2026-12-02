class_name CleaverRig
extends Node3D

@onready var model_root: Node3D = $Model
@onready var grip_socket: Marker3D = $GripSocket

# Tunable live via Dev Menu! Baked from user Dev Menu report
@export var player_chop_yaw_deg: float = 72.0
@export var enemy_chop_yaw_deg: float = -102.0
@export var hover_height: float = 0.145

var _rest_pos: Vector3
var _rest_rot: Vector3
var _target_pos: Vector3
var _target_rot: Vector3
var _last_world_point: Vector3 = Vector3.ZERO
var _last_from_enemy: bool = false
var _hovering: bool = false
var _chopping: bool = false
var _time: float = 0.0
var _materials: Array[ShaderMaterial] = []


func _ready() -> void:
	_rest_pos = global_position
	_rest_rot = global_rotation
	_target_pos = _rest_pos
	_target_rot = _rest_rot
	_materials = PSXMaterialHelper.apply_psx_materials(model_root, "cleaver", Color.WHITE, 0.0)


func return_to_rest() -> void:
	_hovering = false
	_chopping = false
	_target_pos = _rest_pos
	_target_rot = _rest_rot


func refresh_hover_if_active() -> void:
	if _hovering:
		hover_over_target(_last_world_point, _last_from_enemy)


func hover_over_target(world_point: Vector3, from_enemy_side: bool = false) -> void:
	_hovering = true
	_chopping = false
	_last_world_point = world_point
	_last_from_enemy = from_enemy_side

	# Hold blade PERPENDICULAR across the finger knuckle so cutting edge slices crosswise!
	var yaw := deg_to_rad(enemy_chop_yaw_deg if from_enemy_side else player_chop_yaw_deg)
	# Blade center sits at -0.145m along local -Z, so offset handle opposite to blade direction
	var blade_offset := Vector3(sin(yaw), 0.0, cos(yaw)) * 0.145
	_target_pos = world_point + Vector3(0.0, hover_height, 0.0) + blade_offset
	_target_rot = Vector3(deg_to_rad(-4.0), yaw, 0.0)


func play_chop_windup_and_slam(world_point: Vector3, from_enemy_side: bool = false) -> void:
	_chopping = true
	_hovering = false
	_last_world_point = world_point
	_last_from_enemy = from_enemy_side

	var yaw := deg_to_rad(enemy_chop_yaw_deg if from_enemy_side else player_chop_yaw_deg)
	var blade_offset := Vector3(sin(yaw), 0.0, cos(yaw)) * 0.145
	var base_target := world_point + Vector3(0.0, 0.068, 0.0) + blade_offset

	# 1. Tense wind-up lift (hand & cleaver rise together!)
	var lift_pos := base_target + Vector3(0.0, 0.155, 0.0) + blade_offset * 0.10
	var lift_rot := Vector3(deg_to_rad(24.0), yaw, 0.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "global_position", lift_pos, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "global_rotation", lift_rot, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw.finished

	# 2. VIOLENT DOWNWARD CLEAVER SLAM straight across the knuckle into the Chopping Block!
	var slam_pos := base_target + Vector3(0.0, 0.002, 0.0)
	var slam_rot := Vector3(deg_to_rad(-6.0), yaw, 0.0)
	var tw2 := create_tween()
	tw2.set_parallel(true)
	tw2.tween_property(self, "global_position", slam_pos, 0.065).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw2.tween_property(self, "global_rotation", slam_rot, 0.065).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	await tw2.finished

	PSXMaterialHelper.set_flash(_materials, Color(1.0, 0.35, 0.25), 0.55)
	_target_pos = slam_pos
	_target_rot = slam_rot


func play_menu_chop_slam(world_point: Vector3) -> void:
	_chopping = true
	_hovering = false
	_last_world_point = world_point
	_last_from_enemy = false

	var yaw := deg_to_rad(player_chop_yaw_deg)
	var blade_offset := Vector3(sin(yaw), 0.0, cos(yaw)) * 0.145
	var base_target := world_point + Vector3(0.0, 0.068, 0.0) + blade_offset

	# Swoop in cleanly from upper-right below the top-down lens, angled slightly so the steel blade shines
	var start_pos := base_target + Vector3(0.16, 0.21, -0.02)
	var start_rot := Vector3(deg_to_rad(26.0), yaw, deg_to_rad(-14.0))
	global_position = start_pos
	global_rotation = start_rot

	# 1. Quick poised hover directly above the chosen menu finger
	var poised_pos := base_target + Vector3(0.01, 0.145, 0.0)
	var poised_rot := Vector3(deg_to_rad(18.0), yaw, deg_to_rad(-12.0))
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "global_position", poised_pos, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "global_rotation", poised_rot, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw.finished

	# 2. Brutal downward chop slam straight across the finger!
	var slam_pos := base_target + Vector3(0.0, 0.002, 0.0)
	var slam_rot := Vector3(deg_to_rad(-6.0), yaw, deg_to_rad(-10.0))
	var tw2 := create_tween()
	tw2.set_parallel(true)
	tw2.tween_property(self, "global_position", slam_pos, 0.065).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tw2.tween_property(self, "global_rotation", slam_rot, 0.065).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	await tw2.finished

	PSXMaterialHelper.set_flash(_materials, Color(1.0, 0.32, 0.22), 0.62)
	_target_pos = slam_pos
	_target_rot = slam_rot


func lift_after_chop() -> void:
	PSXMaterialHelper.set_flash(_materials, Color.WHITE, 0.0)
	_chopping = false
	_hovering = false
	_target_pos = _rest_pos
	_target_rot = _rest_rot


func snap_to_rest() -> void:
	lift_after_chop()
	global_position = _rest_pos
	global_rotation = _rest_rot


func _process(delta: float) -> void:
	_time += delta
	if _chopping:
		return

	var pos := _target_pos
	var rot := _target_rot
	if _hovering:
		pos.y += sin(_time * 7.5) * 0.0055
		rot.x += sin(_time * 12.0) * deg_to_rad(1.2)

	var t := clampf(delta * 14.0, 0.0, 1.0)
	global_position = global_position.lerp(pos, t)
	global_rotation = Vector3(
		lerp_angle(global_rotation.x, rot.x, t),
		lerp_angle(global_rotation.y, rot.y, t),
		lerp_angle(global_rotation.z, rot.z, t)
	)
