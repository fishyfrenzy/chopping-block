class_name HandController
extends Node3D

enum Pose {
	IDLE,
	PUMP_FIST,
	ROCK,
	PAPER,
	SCISSORS,
	INSPECT,
	REST_LEFT,
	ON_BLOCK,
	GRAB_PIN,
	HOLD_CLEAVER,
}

const FINGER_ORDER: Array[String] = ["Thumb", "Index", "Middle", "Ring", "Pinky"]
const SEVER_ORDER: Array[String] = ["Pinky", "Ring", "Thumb", "Middle", "Index"]

@export var is_enemy: bool = false
@export var is_left_hand: bool = false
@export var hand_tint: Color = Color(1.0, 0.96, 0.92, 1.0)
@export var pose_snap_speed: float = 16.0

@onready var model_root: Node3D = $Model

var _home_pos: Vector3
var _home_rot: Vector3
var _base_scale: Vector3 = Vector3.ONE
var _target_world_pos: Vector3
var _target_world_rot: Vector3
var _attached_socket: Node3D = null

var _finger_nodes: Dictionary = {}
var _distal_nodes: Dictionary = {}
var _stump_nodes: Dictionary = {}
var _finger_rest_rot: Dictionary = {}
var _finger_pop_scale: Dictionary = {}
var _finger_materials: Dictionary = {}
var _attached: Dictionary = {}
var _severed_stack: Array[String] = []

var _all_materials: Array[ShaderMaterial] = []
var _current_pose: Pose = Pose.IDLE

var _highlighted_finger: String = ""
var _highlight_color: Color = Color(1.0, 0.85, 0.35)

var _time: float = 0.0
var _target_model_pos: Vector3 = Vector3.ZERO
var _target_model_rot: Vector3 = Vector3.ZERO
var _impulse_pos: Vector3 = Vector3.ZERO
var _impulse_rot: Vector3 = Vector3.ZERO
var _flash_amount: float = 0.0
var _flash_color: Color = Color.WHITE


func _ready() -> void:
	_home_pos = global_position
	_home_rot = global_rotation
	_base_scale = scale
	_target_world_pos = _home_pos
	_target_world_rot = _home_rot

	var tex_key := "hand_enemy" if is_enemy else "hand_modular"
	var fallback_key := "hand_modular" if is_enemy else ""
	var has_custom_enemy_tex := is_enemy and PSXMaterialHelper.try_load_user_texture("hand_enemy") != null
	var tint := Color.WHITE if has_custom_enemy_tex else (Color(0.68, 0.66, 0.72, 1.0) if is_enemy else hand_tint)
	_all_materials = PSXMaterialHelper.apply_psx_materials(
		model_root,
		tex_key,
		tint,
		0.45,
		fallback_key
	)

	for fname in FINGER_ORDER:
		var fnode := model_root.find_child("Finger_" + fname, true, false) as Node3D
		var dnode := model_root.find_child("Distal_" + fname, true, false) as Node3D
		var snode := model_root.find_child("Stump_" + fname, true, false) as Node3D
		_finger_nodes[fname] = fnode
		_distal_nodes[fname] = dnode
		_stump_nodes[fname] = snode
		_attached[fname] = true
		_finger_pop_scale[fname] = 1.0
		_finger_materials[fname] = _collect_shader_materials(fnode)
		if fnode != null:
			_finger_rest_rot[fname] = fnode.rotation
		else:
			_finger_rest_rot[fname] = Vector3.ZERO
		if snode != null:
			snode.visible = false

	set_pose(Pose.REST_LEFT if is_left_hand else Pose.IDLE)


func _collect_shader_materials(node: Node) -> Array[ShaderMaterial]:
	var mats: Array[ShaderMaterial] = []
	if node == null:
		return mats
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var sm := mi.get_surface_override_material(s) as ShaderMaterial
				if sm != null:
					mats.append(sm)
	for ch in node.get_children():
		mats.append_array(_collect_shader_materials(ch))
	return mats


func move_to_world_transform(pos: Vector3, rot: Vector3) -> void:
	_attached_socket = null
	_target_world_pos = pos
	_target_world_rot = rot


func attach_to_socket(socket: Node3D) -> void:
	_attached_socket = socket
	set_pose(Pose.HOLD_CLEAVER)


func detach_from_socket() -> void:
	_attached_socket = null


func return_to_home() -> void:
	_attached_socket = null
	_target_world_pos = _home_pos
	_target_world_rot = _home_rot


func set_pose(pose: Pose) -> void:
	_current_pose = pose
	var side_sign := -1.0 if is_left_hand else 1.0
	match pose:
		Pose.IDLE:
			_target_model_pos = Vector3(0.0, 0.032, 0.0)
			_target_model_rot = Vector3(deg_to_rad(5.0), 0.0, deg_to_rad(-4.0 * side_sign))
		Pose.REST_LEFT:
			_target_model_pos = Vector3(0.0, 0.018, 0.0)
			_target_model_rot = Vector3(deg_to_rad(2.0), deg_to_rad(-10.0 * side_sign), deg_to_rad(4.0 * side_sign))
		Pose.ON_BLOCK:
			_target_model_pos = Vector3(0.0, 0.014, 0.0)
			_target_model_rot = Vector3(0.0, 0.0, 0.0)
		Pose.GRAB_PIN:
			_target_model_pos = Vector3(0.0, 0.028, 0.0)
			_target_model_rot = Vector3(deg_to_rad(-12.0), deg_to_rad(14.0 * side_sign), deg_to_rad(-16.0 * side_sign))
		Pose.HOLD_CLEAVER:
			# Zero local offset so palm sits dead-on the Cleaver GripSocket!
			_target_model_pos = Vector3.ZERO
			_target_model_rot = Vector3.ZERO
		Pose.PUMP_FIST:
			_target_model_pos = Vector3(0.0, 0.048, -0.025)
			_target_model_rot = Vector3(deg_to_rad(8.0), 0.0, deg_to_rad(-16.0 * side_sign))
		Pose.ROCK:
			_target_model_pos = Vector3(0.0, 0.024, -0.080)
			_target_model_rot = Vector3(deg_to_rad(-6.0), 0.0, deg_to_rad(-18.0 * side_sign))
		Pose.PAPER:
			_target_model_pos = Vector3(0.0, 0.034, -0.090)
			_target_model_rot = Vector3(deg_to_rad(2.0), 0.0, 0.0)
		Pose.SCISSORS:
			_target_model_pos = Vector3(0.0, 0.046, -0.086)
			_target_model_rot = Vector3(deg_to_rad(6.0), deg_to_rad(5.0 * side_sign), deg_to_rad(-28.0 * side_sign))
		Pose.INSPECT:
			_target_model_pos = Vector3(0.0, 0.075, 0.02)
			_target_model_rot = Vector3(deg_to_rad(24.0), deg_to_rad(8.0 * side_sign), deg_to_rad(8.0 * side_sign))


func highlight_finger(fname: String, color: Color) -> void:
	clear_finger_highlight()
	if not _attached.get(fname, false):
		return
	_highlighted_finger = fname
	_highlight_color = color


func clear_finger_highlight() -> void:
	if _highlighted_finger != "":
		var mats: Array = _finger_materials.get(_highlighted_finger, [])
		PSXMaterialHelper.set_flash(mats, Color.WHITE, 0.0)
	_highlighted_finger = ""


func get_attached_fingers_screen_order() -> Array[String]:
	# Returns attached fingers sorted left-to-right by their current world X coordinate!
	var items: Array[Dictionary] = []
	for fname in FINGER_ORDER:
		if _attached.get(fname, false):
			var wx := get_finger_chop_world_pos(fname).x
			items.append({"name": fname, "x": wx})
	items.sort_custom(func(a, b): return a["x"] < b["x"])
	var result: Array[String] = []
	for it in items:
		result.append(String(it["name"]))
	return result


func get_finger_chop_world_pos(fname: String) -> Vector3:
	var fnode := _finger_nodes.get(fname) as Node3D
	if fnode != null:
		# Aim just forward of the knuckle base where the cleaver cleanly severs the digit
		return fnode.to_global(Vector3(0.0, 0.0, -0.016))
	return global_position + Vector3(0.0, 0.02, 0.0)


func play_pump_beat(beat_index: int) -> void:
	set_pose(Pose.PUMP_FIST)
	var amp := 1.0 + float(beat_index) * 0.18
	_impulse_pos += Vector3(0.0, 0.078 * amp, 0.015)
	_impulse_rot += Vector3(deg_to_rad(24.0 * amp), 0.0, 0.0)


func play_pump_slam(beat_index: int) -> void:
	var amp := 1.0 + float(beat_index) * 0.16
	_impulse_pos = Vector3(0.0, -0.028 * amp, -0.022)
	_impulse_rot = Vector3(deg_to_rad(-14.0 * amp), 0.0, 0.0)


func play_throw(choice_index: int) -> void:
	match choice_index:
		0:
			set_pose(Pose.ROCK)
		1:
			set_pose(Pose.PAPER)
		2:
			set_pose(Pose.SCISSORS)
	_impulse_pos = Vector3(0.0, -0.025, -0.068)
	_impulse_rot = Vector3(deg_to_rad(-14.0), 0.0, deg_to_rad(randf_range(-5.0, 5.0)))


func play_hit_recoil() -> void:
	_impulse_pos = Vector3(randf_range(-0.025, 0.025), 0.055, 0.115)
	_impulse_rot = Vector3(deg_to_rad(28.0), deg_to_rad(randf_range(-14.0, 14.0)), deg_to_rad(randf_range(-18.0, 18.0)))
	trigger_flash(Color(1.0, 0.18, 0.16), 0.92)


func play_win_punch() -> void:
	_impulse_pos = Vector3(0.0, 0.022, -0.045)
	_impulse_rot = Vector3(deg_to_rad(-8.0), 0.0, 0.0)
	trigger_flash(Color(1.0, 0.92, 0.68), 0.45)


func play_sweep_steal() -> void:
	set_pose(Pose.PAPER)
	_impulse_pos = Vector3(0.0, -0.012, -0.22)
	_impulse_rot = Vector3(deg_to_rad(-10.0), deg_to_rad(14.0), deg_to_rad(-12.0))


func trigger_flash(color: Color, amount: float = 0.85) -> void:
	_flash_color = color
	_flash_amount = clampf(amount, 0.0, 1.0)
	PSXMaterialHelper.set_flash(_all_materials, _flash_color, _flash_amount)


func get_attached_count() -> int:
	var count := 0
	for fname in FINGER_ORDER:
		if _attached.get(fname, false):
			count += 1
	return count


func get_missing_count() -> int:
	return FINGER_ORDER.size() - get_attached_count()


func sever_specific_finger(fname: String) -> Dictionary:
	if not _attached.get(fname, false):
		return {"severed": false, "name": "", "world_pos": global_position}

	if _highlighted_finger == fname:
		clear_finger_highlight()

	_attached[fname] = false
	_severed_stack.append(fname)
	var fnode := _finger_nodes.get(fname) as Node3D
	var snode := _stump_nodes.get(fname) as Node3D
	var world_pos := get_finger_chop_world_pos(fname)
	if fnode != null:
		fnode.visible = false
	if snode != null:
		snode.visible = true

	_impulse_pos += Vector3(0.0, 0.022, 0.028)
	_impulse_rot += Vector3(deg_to_rad(8.0), 0.0, deg_to_rad(randf_range(-6.0, 6.0)))
	trigger_flash(Color(0.96, 0.12, 0.12), 0.72)
	return {"severed": true, "name": fname, "world_pos": world_pos}


func sever_next_finger() -> Dictionary:
	for fname in SEVER_ORDER:
		if _attached.get(fname, false):
			return sever_specific_finger(fname)
	return {"severed": false, "name": "", "world_pos": global_position}


func reattach_finger() -> Dictionary:
	var fname := ""
	if not _severed_stack.is_empty():
		fname = _severed_stack.pop_back()
	else:
		for cand in SEVER_ORDER:
			if not _attached.get(cand, false):
				fname = cand
				break
	if fname == "":
		return {"reattached": false, "name": ""}

	_attached[fname] = true
	_finger_pop_scale[fname] = 1.48
	var fnode := _finger_nodes.get(fname) as Node3D
	var snode := _stump_nodes.get(fname) as Node3D
	if fnode != null:
		fnode.visible = true
		fnode.scale = Vector3.ONE * 1.48
	if snode != null:
		snode.visible = false

	_impulse_pos += Vector3(0.0, -0.018, -0.015)
	_impulse_rot += Vector3(deg_to_rad(-7.0), 0.0, deg_to_rad(5.0))
	trigger_flash(Color(0.95, 0.86, 0.62), 0.48)
	return {"reattached": true, "name": fname}


func restore_all_fingers() -> void:
	clear_finger_highlight()
	_severed_stack.clear()
	for fname in FINGER_ORDER:
		_attached[fname] = true
		_finger_pop_scale[fname] = 1.0
		var fnode := _finger_nodes.get(fname) as Node3D
		var snode := _stump_nodes.get(fname) as Node3D
		if fnode != null:
			fnode.visible = true
			fnode.scale = Vector3.ONE
		if snode != null:
			snode.visible = false


func _get_finger_target_angles(fname: String) -> Dictionary:
	# Note: horizontal splay (py) flips sign on mirrored left hand!
	var s := -1.0 if is_left_hand else 1.0
	match _current_pose:
		Pose.IDLE:
			if fname == "Thumb":
				return {"px": -16.0, "py": -6.0 * s, "dx": -18.0}
			return {"px": -24.0, "py": 0.0, "dx": -28.0}

		Pose.REST_LEFT:
			if fname == "Thumb":
				return {"px": -10.0, "py": 4.0 * s, "dx": -10.0}
			return {"px": -14.0, "py": 0.0, "dx": -16.0}

		Pose.ON_BLOCK:
			# Spread fingers wide and flat on the chopping block for crisp selection!
			match fname:
				"Thumb":
					return {"px": -2.0, "py": 18.0 * s, "dx": -2.0}
				"Index":
					return {"px": 0.0, "py": 13.0 * s, "dx": -2.0}
				"Middle":
					return {"px": 0.0, "py": 1.0 * s, "dx": -2.0}
				"Ring":
					return {"px": 0.0, "py": -11.0 * s, "dx": -2.0}
				"Pinky":
					return {"px": 0.0, "py": -22.0 * s, "dx": -2.0}

		Pose.GRAB_PIN:
			if fname == "Thumb":
				return {"px": -32.0, "py": -18.0 * s, "dx": -34.0}
			return {"px": -52.0, "py": 0.0, "dx": -56.0}

		Pose.HOLD_CLEAVER:
			# Tight hammer-fist gripping the wooden cleaver handle with thumb braced along the spine!
			if fname == "Thumb":
				return {"px": -26.0, "py": -22.0 * s, "dx": -34.0}
			return {"px": -82.0, "py": 0.0, "dx": -92.0}

		Pose.PUMP_FIST, Pose.ROCK:
			if fname == "Thumb":
				return {"px": -42.0, "py": -34.0 * s, "dx": -58.0}
			return {"px": -88.0, "py": 0.0, "dx": -96.0}

		Pose.PAPER:
			match fname:
				"Thumb":
					return {"px": -2.0, "py": 16.0 * s, "dx": -4.0}
				"Index":
					return {"px": 4.0, "py": 10.0 * s, "dx": 2.0}
				"Middle":
					return {"px": 5.0, "py": 0.0, "dx": 2.0}
				"Ring":
					return {"px": 4.0, "py": -9.0 * s, "dx": 2.0}
				"Pinky":
					return {"px": 2.0, "py": -18.0 * s, "dx": 0.0}

		Pose.SCISSORS:
			match fname:
				"Thumb":
					return {"px": -48.0, "py": -40.0 * s, "dx": -62.0}
				"Index":
					return {"px": 4.0, "py": 15.0 * s, "dx": 3.0}
				"Middle":
					return {"px": 4.0, "py": -15.0 * s, "dx": 3.0}
				"Ring":
					return {"px": -92.0, "py": 0.0, "dx": -98.0}
				"Pinky":
					return {"px": -94.0, "py": 0.0, "dx": -98.0}

		Pose.INSPECT:
			match fname:
				"Thumb":
					return {"px": -8.0, "py": 12.0 * s, "dx": -10.0}
				"Index":
					return {"px": -6.0, "py": 8.0 * s, "dx": -8.0}
				"Middle":
					return {"px": -8.0, "py": 0.0, "dx": -10.0}
				"Ring":
					return {"px": -10.0, "py": -7.0 * s, "dx": -12.0}
				"Pinky":
					return {"px": -12.0, "py": -14.0 * s, "dx": -14.0}

	return {"px": -20.0, "py": 0.0, "dx": -20.0}


func _process(delta: float) -> void:
	_time += delta

	if _attached_socket != null and is_instance_valid(_attached_socket):
		# Follow the Cleaver wooden handle socket tightly in 1-to-1 lockstep!
		var st := clampf(delta * 26.0, 0.0, 1.0)
		var target_basis := _attached_socket.global_transform.basis.orthonormalized()
		var cur_basis := global_transform.basis.orthonormalized()
		var blended_basis := cur_basis.slerp(target_basis, st)
		global_position = global_position.lerp(_attached_socket.global_position, st)
		global_transform = Transform3D(blended_basis.scaled(_base_scale), global_position)
	else:
		var wt := clampf(delta * 9.5, 0.0, 1.0)
		global_position = global_position.lerp(_target_world_pos, wt)
		global_rotation = Vector3(
			lerp_angle(global_rotation.x, _target_world_rot.x, wt),
			lerp_angle(global_rotation.y, _target_world_rot.y, wt),
			lerp_angle(global_rotation.z, _target_world_rot.z, wt)
		)
		scale = _base_scale

	# Decay full-hand impact flash
	if _flash_amount > 0.001:
		_flash_amount = maxf(_flash_amount - delta * 4.5, 0.0)
		PSXMaterialHelper.set_flash(_all_materials, _flash_color, _flash_amount)

	# Pulsing highlight glow on targeted finger during chop selection!
	if _highlighted_finger != "" and _flash_amount <= 0.05:
		var pulse := 0.36 + 0.28 * (0.5 + 0.5 * sin(_time * 10.0))
		var fmats: Array = _finger_materials.get(_highlighted_finger, [])
		PSXMaterialHelper.set_flash(fmats, _highlight_color, pulse)

	var impulse_decay := clampf(delta * 10.5, 0.0, 1.0)
	_impulse_pos = _impulse_pos.lerp(Vector3.ZERO, impulse_decay)
	_impulse_rot = _impulse_rot.lerp(Vector3.ZERO, impulse_decay)

	var phase := (2.4 if is_enemy else 0.0) + (1.2 if is_left_hand else 0.0)
	var hover_amp := 0.0012 if _current_pose == Pose.ON_BLOCK else 0.0042
	var hover_y := sin(_time * 2.1 + phase) * hover_amp
	var hover_roll := cos(_time * 1.35 + phase) * deg_to_rad(0.3 if _current_pose == Pose.ON_BLOCK else 1.3)

	var desired_pos := _target_model_pos + _impulse_pos + Vector3(0.0, hover_y, 0.0)
	var desired_rot := _target_model_rot + _impulse_rot + Vector3(0.0, 0.0, hover_roll)

	var t := clampf(delta * pose_snap_speed, 0.0, 1.0)
	model_root.position = model_root.position.lerp(desired_pos, t)
	model_root.rotation = model_root.rotation.lerp(desired_rot, t)

	for idx in range(FINGER_ORDER.size()):
		var fname := FINGER_ORDER[idx]
		var fnode := _finger_nodes.get(fname) as Node3D
		var dnode := _distal_nodes.get(fname) as Node3D
		if fnode == null:
			continue

		var angles := _get_finger_target_angles(fname)
		var is_hl := (fname == _highlighted_finger)
		var lift_deg := (8.0 + 3.0 * sin(_time * 10.0)) if is_hl else 0.0
		var micro := sin(_time * 2.6 + float(idx) * 0.7 + phase) * (1.6 if _current_pose == Pose.IDLE else 0.3)
		var rest_rot: Vector3 = _finger_rest_rot.get(fname, Vector3.ZERO)

		var target_frot := Vector3(
			rest_rot.x + deg_to_rad(float(angles["px"]) + lift_deg + micro),
			rest_rot.y + deg_to_rad(float(angles["py"])),
			rest_rot.z
		)
		fnode.rotation = fnode.rotation.lerp(target_frot, t)

		if dnode != null:
			var target_drot := Vector3(deg_to_rad(float(angles["dx"]) + micro * 0.6), 0.0, 0.0)
			dnode.rotation = dnode.rotation.lerp(target_drot, t)

		var sc: float = _finger_pop_scale.get(fname, 1.0)
		var desired_sc := 1.08 if is_hl else 1.0
		if absf(sc - desired_sc) > 0.002:
			sc = lerpf(sc, desired_sc, clampf(delta * 11.0, 0.0, 1.0))
			_finger_pop_scale[fname] = sc
			fnode.scale = Vector3.ONE * sc
