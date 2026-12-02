class_name LampSway
extends Node3D

@export var ambient_sway_deg: float = 1.6
@export var sway_speed: float = 0.85

var _time: float = 0.0
var _vel_x: float = 0.0
var _vel_z: float = 0.0
var _ang_x: float = 0.0
var _ang_z: float = 0.0


func _ready() -> void:
	PSXMaterialHelper.apply_psx_materials(self, "overhead_lamp", Color.WHITE, 0.45)


func add_impulse(strength: float) -> void:
	_vel_z += randf_range(-1.0, 1.0) * strength * 0.35
	_vel_x += randf_range(-1.0, 1.0) * strength * 0.28


func _process(delta: float) -> void:
	_time += delta
	# Spring pendulum physics for impact jolts
	var stiffness := 11.0
	var damping := 2.2
	_vel_x += (-stiffness * _ang_x - damping * _vel_x) * delta
	_vel_z += (-stiffness * _ang_z - damping * _vel_z) * delta
	_ang_x += _vel_x * delta
	_ang_z += _vel_z * delta

	var base_z := sin(_time * sway_speed) * deg_to_rad(ambient_sway_deg)
	var base_x := cos(_time * sway_speed * 0.72) * deg_to_rad(ambient_sway_deg * 0.55)
	rotation = Vector3(base_x + _ang_x, 0.0, base_z + _ang_z)
