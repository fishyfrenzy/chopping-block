class_name CameraRig
extends Camera3D

@export var max_shake_offset: Vector3 = Vector3(0.022, 0.020, 0.014)
@export var max_shake_rot_deg: Vector3 = Vector3(2.4, 2.0, 2.8)
@export var trauma_decay: float = 2.8
@export var mouse_parallax_deg: float = 1.6
var shake_enabled: bool = true

var _base_pos: Vector3
var _base_rot: Vector3
var _base_fov: float

var _trauma: float = 0.0
var _time: float = 0.0
var _target_focus_rot: Vector3 = Vector3.ZERO
var _current_focus_rot: Vector3 = Vector3.ZERO
var _target_fov_offset: float = 0.0
var _current_fov_offset: float = 0.0

var _menu_mode: bool = false
var _menu_blend: float = 0.0
var _menu_pos: Vector3 = Vector3(-0.075, 0.55, 0.055)
var _menu_rot: Vector3 = Vector3(deg_to_rad(-82.0), 0.0, deg_to_rad(3.5))
var _menu_fov: float = 45.0


var _last_tick_usec: int = 0


func _ready() -> void:
	_last_tick_usec = Time.get_ticks_usec()
	_base_pos = position
	_base_rot = rotation
	_base_fov = fov


func set_menu_mode(enabled: bool, instant: bool = false) -> void:
	_menu_mode = enabled
	if instant:
		_menu_blend = 1.0 if enabled else 0.0
		_apply_camera_transform(0.0)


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
	var now_usec := Time.get_ticks_usec()
	var real_dt := clampf(float(now_usec - _last_tick_usec) * 0.000001, 0.001, 0.05) if _last_tick_usec > 0 else delta
	_last_tick_usec = now_usec
	var cam_dt := real_dt if Engine.time_scale < 0.99 else delta

	_time += cam_dt
	_trauma = maxf(_trauma - trauma_decay * cam_dt, 0.0)

	var target_blend := 1.0 if _menu_mode else 0.0
	_menu_blend = lerpf(_menu_blend, target_blend, clampf(cam_dt * 4.8, 0.0, 1.0))

	_current_focus_rot = _current_focus_rot.lerp(_target_focus_rot, clampf(cam_dt * 7.5, 0.0, 1.0))
	_current_fov_offset = lerpf(_current_fov_offset, _target_fov_offset, clampf(cam_dt * 7.5, 0.0, 1.0))
	_apply_camera_transform(cam_dt)


func _apply_camera_transform(_delta: float) -> void:
	# Subtle seated breathing sway
	var breath_y := sin(_time * 1.45) * 0.0035
	var breath_pitch := sin(_time * 1.45 + 0.6) * deg_to_rad(0.28)

	# Very subtle mouse-look parallax so the desk feels physical
	var vp_size := get_viewport().get_visible_rect().size if get_viewport() != null else Vector2.ZERO
	var parallax_x := 0.0
	var parallax_y := 0.0
	if vp_size.x > 1.0 and vp_size.y > 1.0:
		var mpos := get_viewport().get_mouse_position()
		var nx := clampf((mpos.x / vp_size.x) * 2.0 - 1.0, -1.0, 1.0)
		var ny := clampf((mpos.y / vp_size.y) * 2.0 - 1.0, -1.0, 1.0)
		var pscale := lerpf(1.0, 0.45, _menu_blend)
		parallax_y = -nx * deg_to_rad(mouse_parallax_deg * pscale)
		parallax_x = -ny * deg_to_rad(mouse_parallax_deg * 0.65 * pscale)

	# Crunchy squared-trauma shake using layered high-frequency waves
	var shake := (_trauma * _trauma) if shake_enabled else 0.0
	var sx := (sin(_time * 67.0) + cos(_time * 113.0)) * 0.5 * shake
	var sy := (cos(_time * 79.0) + sin(_time * 131.0)) * 0.5 * shake
	var sz := (sin(_time * 53.0) + cos(_time * 97.0)) * 0.5 * shake

	var game_pos := _base_pos + Vector3(
		sx * max_shake_offset.x,
		breath_y + sy * max_shake_offset.y,
		sz * max_shake_offset.z
	)
	var game_rot := _base_rot + _current_focus_rot + Vector3(
		breath_pitch + parallax_x + sy * deg_to_rad(max_shake_rot_deg.x),
		parallax_y + sx * deg_to_rad(max_shake_rot_deg.y),
		sz * deg_to_rad(max_shake_rot_deg.z)
	)
	var game_fov := _base_fov + _current_fov_offset

	var menu_pos := _menu_pos + Vector3(
		sin(_time * 0.55) * 0.004,
		breath_y * 0.8,
		cos(_time * 0.48) * 0.003
	)
	var menu_rot := _menu_rot + Vector3(parallax_x * 0.6, parallax_y * 0.6, sin(_time * 0.42) * deg_to_rad(0.7))

	var b := smoothstep(0.0, 1.0, _menu_blend)
	position = game_pos.lerp(menu_pos, b)
	rotation = game_rot.lerp(menu_rot, b)
	fov = lerpf(game_fov, _menu_fov, b)
