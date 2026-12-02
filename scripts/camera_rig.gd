class_name CameraRig
extends Camera3D

@export var max_shake_offset: Vector3 = Vector3(0.022, 0.020, 0.014)
@export var max_shake_rot_deg: Vector3 = Vector3(2.4, 2.0, 2.8)
@export var trauma_decay: float = 2.8
@export var mouse_parallax_deg: float = 1.6

var _base_pos: Vector3
var _base_rot: Vector3
var _base_fov: float

var _trauma: float = 0.0
var _time: float = 0.0
var _target_focus_rot: Vector3 = Vector3.ZERO
var _current_focus_rot: Vector3 = Vector3.ZERO
var _target_fov_offset: float = 0.0
var _current_fov_offset: float = 0.0


func _ready() -> void:
	_base_pos = position
	_base_rot = rotation
	_base_fov = fov


func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func set_focus_look(rot_deg: Vector3, fov_offset: float = 0.0) -> void:
	_target_focus_rot = Vector3(
		deg_to_rad(rot_deg.x),
		deg_to_rad(rot_deg.y),
		deg_to_rad(rot_deg.z)
	)
	_target_fov_offset = fov_offset


func reset_focus() -> void:
	set_focus_look(Vector3.ZERO, 0.0)


func set_base_fov(new_fov: float) -> void:
	_base_fov = new_fov


func set_base_z(new_z: float) -> void:
	_base_pos.z = new_z


func set_base_y(new_y: float) -> void:
	_base_pos.y = new_y


func _process(delta: float) -> void:
	_time += delta
	_trauma = maxf(_trauma - trauma_decay * delta, 0.0)

	_current_focus_rot = _current_focus_rot.lerp(_target_focus_rot, clampf(delta * 6.5, 0.0, 1.0))
	_current_fov_offset = lerpf(_current_fov_offset, _target_fov_offset, clampf(delta * 6.5, 0.0, 1.0))

	# Subtle seated breathing sway
	var breath_y := sin(_time * 1.45) * 0.0035
	var breath_pitch := sin(_time * 1.45 + 0.6) * deg_to_rad(0.28)

	# Very subtle mouse-look parallax so the desk feels physical
	var vp_size := get_viewport().get_visible_rect().size
	var parallax_x := 0.0
	var parallax_y := 0.0
	if vp_size.x > 1.0 and vp_size.y > 1.0:
		var mpos := get_viewport().get_mouse_position()
		var nx := clampf((mpos.x / vp_size.x) * 2.0 - 1.0, -1.0, 1.0)
		var ny := clampf((mpos.y / vp_size.y) * 2.0 - 1.0, -1.0, 1.0)
		parallax_y = -nx * deg_to_rad(mouse_parallax_deg)
		parallax_x = -ny * deg_to_rad(mouse_parallax_deg * 0.65)

	# Crunchy squared-trauma shake using layered high-frequency waves
	var shake := _trauma * _trauma
	var sx := (sin(_time * 67.0) + cos(_time * 113.0)) * 0.5 * shake
	var sy := (cos(_time * 79.0) + sin(_time * 131.0)) * 0.5 * shake
	var sz := (sin(_time * 53.0) + cos(_time * 97.0)) * 0.5 * shake

	position = _base_pos + Vector3(
		sx * max_shake_offset.x,
		breath_y + sy * max_shake_offset.y,
		sz * max_shake_offset.z
	)

	rotation = _base_rot + _current_focus_rot + Vector3(
		breath_pitch + parallax_x + sy * deg_to_rad(max_shake_rot_deg.x),
		parallax_y + sx * deg_to_rad(max_shake_rot_deg.y),
		sz * deg_to_rad(max_shake_rot_deg.z)
	)

	fov = _base_fov + _current_fov_offset
