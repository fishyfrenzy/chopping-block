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
	MENU_DISPLAY,
}

const FINGER_ORDER: Array[String] = ["Thumb", "Index", "Middle", "Ring", "Pinky"]
const SEVER_ORDER: Array[String] = ["Pinky", "Ring", "Thumb", "Middle", "Index"]
const LUCKY_RING_MODEL := preload("res://assets/models/lucky_ring.glb")

@export var is_enemy: bool = false
@export var is_left_hand: bool = false
@export var hand_tint: Color = Color(1.0, 0.96, 0.92, 1.0)
@export var pose_snap_speed: float = 16.0

@onready var model_root: Node3D = $Model

var _home_pos: Vector3
var _home_basis: Basis = Basis.IDENTITY
var _base_scale: Vector3 = Vector3.ONE
var _target_world_pos: Vector3
var _target_world_basis: Basis = Basis.IDENTITY
var _attached_socket: Node3D = null

var _finger_nodes: Dictionary = {}
var _distal_nodes: Dictionary = {}
var _stump_nodes: Dictionary = {}
var _finger_rest_rot: Dictionary = {}
var _finger_pop_scale: Dictionary = {}
var _finger_materials: Dictionary = {}
var _stump_materials: Dictionary = {}
var _attached: Dictionary = {}
var _severed_stack: Array[String] = []

var _thumb_ring_node: Node3D = null
var _lucky_ring_equipped: bool = false

var _all_materials: Array[ShaderMaterial] = []
var _current_pose: Pose = Pose.IDLE

var _highlighted_finger: String = ""
var _highlight_color: Color = Color(1.0, 0.85, 0.35)
var _highlight_soft_mode: bool = false
var _ambient_glow_active: bool = false
var _ambient_glow_color: Color = Color(1.0, 0.78, 0.38)
var _stump_glow_active: bool = false
var _stump_glow_hot: String = ""
var _menu_selected_finger: String = ""
var _menu_finger_impulse: Dictionary = {}

var _time: float = 0.0
var _target_model_pos: Vector3 = Vector3.ZERO
var _target_model_rot: Vector3 = Vector3.ZERO
var _impulse_pos: Vector3 = Vector3.ZERO
var _impulse_rot: Vector3 = Vector3.ZERO
var _direct_pos_offset: Vector3 = Vector3.ZERO
var _direct_rot_offset: Vector3 = Vector3.ZERO
var use_unscaled_time: bool = false
var _last_tick_usec: int = 0
var _flash_amount: float = 0.0
var _flash_color: Color = Color.WHITE
var _idle_drum_cooldown: float = 2.5
var _idle_drum_time: float = -1.0
var _idle_drum_sequence: Array[String] = []


func _ready() -> void:
	_last_tick_usec = Time.get_ticks_usec()
	_home_pos = global_position
	_home_basis = global_transform.basis.orthonormalized()
	_base_scale = scale
	_target_world_pos = _home_pos
	_target_world_basis = _home_basis

	# Stagger initial finger drum gestures so all 4 hands feel alive and independent
	_idle_drum_cooldown = randf_range(1.6, 4.4)
	if is_enemy and not is_left_hand:
		_idle_drum_sequence = ["Pinky", "Ring", "Middle", "Index"]
	elif not is_enemy and not is_left_hand:
		_idle_drum_sequence = ["Index", "Middle", "Index"]
	else:
		_idle_drum_sequence = ["Index", "Middle", "Ring", "Pinky"]

	var tex_key := "hand_enemy" if is_enemy else "hand_modular"
	var fallback_key := "hand_modular" if is_enemy else ""
	var has_custom_enemy_tex := is_enemy and PSXMaterialHelper.try_load_user_texture("hand_enemy") != null
	var tint := Color.WHITE if has_custom_enemy_tex else (Color(0.68, 0.66, 0.72, 1.0) if is_enemy else hand_tint)
	_all_materials = PSXMaterialHelper.apply_psx_materials(
		model_root,
		tex_key,
		tint,
		0.0,
		fallback_key
	)
	var fade_start := 0.130 if is_enemy else 0.148
	var fade_end := 0.255 if is_enemy else 0.312
	for sm in _all_materials:
		sm.set_shader_parameter("z_fade_start", fade_start)
		sm.set_shader_parameter("z_fade_end", fade_end)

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
		_stump_materials[fname] = _collect_shader_materials(snode)
		if fnode != null:
			_finger_rest_rot[fname] = fnode.rotation
		else:
			_finger_rest_rot[fname] = Vector3.ZERO
		if snode != null:
			snode.visible = false

	# Seat the Player hand Thumb deeply into the palm meat so it NEVER looks detached when splayed/inspected!
	# (Strictly player hands only — Enemy model stays 100% untouched!)
	if not is_enemy:
		var thumb_node_fix := _finger_nodes.get("Thumb") as Node3D
		var thumb_stump_fix := _stump_nodes.get("Thumb") as Node3D
		var side_inward := -1.0 if is_left_hand else 1.0
		var thumb_tuck := Vector3(0.0115 * side_inward, 0.002, 0.0065)
		if thumb_node_fix != null:
			thumb_node_fix.position += thumb_tuck
			var prox_thumb := thumb_node_fix.find_child("Proximal_Thumb", true, false) as Node3D
			if prox_thumb != null:
				# Extend proximal base +1cm deeper into palm while keeping the distal knuckle at z = -0.036 exact!
				prox_thumb.scale = Vector3(1.06, 1.06, 1.28)
				prox_thumb.position.z += 0.0101
		if thumb_stump_fix != null:
			thumb_stump_fix.position += thumb_tuck

	# Mount the wearable Golden Lucky Ring snugly around the Thumb proximal phalanx (hidden until equipped)
	var thumb_node := _finger_nodes.get("Thumb") as Node3D
	if thumb_node != null and not is_enemy:
		_thumb_ring_node = LUCKY_RING_MODEL.instantiate() as Node3D
		_thumb_ring_node.name = "EquippedLuckyRing"
		thumb_node.add_child(_thumb_ring_node)
		PSXMaterialHelper.apply_psx_materials(_thumb_ring_node, "lucky_ring", Color.WHITE, 0.0)
		_thumb_ring_node.position = Vector3(0.0, 0.0, -0.017)
		_thumb_ring_node.scale = Vector3.ONE * 0.94
		_thumb_ring_node.visible = false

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
	_target_world_basis = Basis.from_euler(rot).orthonormalized()


func snap_to_world_transform(pos: Vector3, rot: Vector3) -> void:
	move_to_world_transform(pos, rot)
	global_transform = Transform3D(_target_world_basis.scaled(_base_scale), _target_world_pos)


func trigger_menu_finger(finger_idx: int) -> void:
	var clamped := clampi(finger_idx, 0, FINGER_ORDER.size() - 1)
	var fname := FINGER_ORDER[clamped]
	_menu_selected_finger = fname
	_menu_finger_impulse[fname] = 1.0
	# Subtle sympathetic wrist rock toward the moving finger
	var roll_bias := (float(clamped) - 2.0) * 0.75
	_impulse_rot += Vector3(deg_to_rad(1.6), 0.0, deg_to_rad(-roll_bias))
	_impulse_pos += Vector3(0.0, 0.004, 0.0)


func clear_menu_finger() -> void:
	_menu_selected_finger = ""
	_menu_finger_impulse.clear()
	clear_finger_highlight()


func attach_to_socket(socket: Node3D) -> void:
	_attached_socket = socket
	set_pose(Pose.HOLD_CLEAVER)


func detach_from_socket() -> void:
	_attached_socket = null


func return_to_home() -> void:
	_attached_socket = null
	_target_world_pos = _home_pos
	_target_world_basis = _home_basis


func get_home_pos() -> Vector3:
	return _home_pos


func set_direct_mouse_offset(pos_offset: Vector3, rot_offset: Vector3) -> void:
	_direct_pos_offset = pos_offset
	_direct_rot_offset = rot_offset


func clear_direct_mouse_offset() -> void:
	_direct_pos_offset = Vector3.ZERO
	_direct_rot_offset = Vector3.ZERO
	use_unscaled_time = false


func set_pose(pose: Pose) -> void:
	_current_pose = pose
	var side_sign := -1.0 if is_left_hand else 1.0
	match pose:
		Pose.IDLE:
			_target_model_pos = Vector3(0.0, 0.011, 0.0)
			_target_model_rot = Vector3(deg_to_rad(1.0), 0.0, deg_to_rad(-1.8 * side_sign))
		Pose.REST_LEFT:
			_target_model_pos = Vector3(0.0, 0.007, 0.0)
			_target_model_rot = Vector3(0.0, deg_to_rad(-6.0 * side_sign), deg_to_rad(1.2 * side_sign))
		Pose.ON_BLOCK:
			_target_model_pos = Vector3(0.0, 0.014, 0.0)
			_target_model_rot = Vector3(0.0, 0.0, 0.0)
		Pose.MENU_DISPLAY:
			_target_model_pos = Vector3(0.0, 0.010, 0.0)
			_target_model_rot = Vector3(0.0, 0.0, 0.0)
		Pose.GRAB_PIN:
			_target_model_pos = Vector3(0.0, 0.018, 0.0)
			_target_model_rot = Vector3(deg_to_rad(-6.0), 0.0, deg_to_rad(-22.0 * side_sign))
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


func highlight_finger(fname: String, color: Color, soft_glow_only: bool = false) -> void:
	if _highlighted_finger == fname and _highlight_soft_mode == soft_glow_only and _highlight_color.is_equal_approx(color):
		return
	clear_finger_highlight()
	if not _attached.get(fname, false):
		return
	_highlighted_finger = fname
	_highlight_color = color
	_highlight_soft_mode = soft_glow_only


func clear_finger_highlight() -> void:
	if _highlighted_finger != "":
		var mats: Array = _finger_materials.get(_highlighted_finger, [])
		PSXMaterialHelper.set_flash(mats, Color.WHITE, 0.0)
	_highlighted_finger = ""
	_highlight_soft_mode = false


func set_ambient_hand_glow(active: bool, color: Color = Color(1.0, 0.78, 0.38)) -> void:
	if _ambient_glow_active == active and _ambient_glow_color.is_equal_approx(color):
		return
	_ambient_glow_active = active
	_ambient_glow_color = color
	if not active and _flash_amount <= 0.001:
		PSXMaterialHelper.set_flash(_all_materials, Color.WHITE, 0.0)


func set_missing_stumps_glow(active: bool, hot_stump: String = "") -> void:
	if _stump_glow_active == active and _stump_glow_hot == hot_stump:
		return
	_stump_glow_active = active
	_stump_glow_hot = hot_stump
	if not active:
		for fname in FINGER_ORDER:
			var smats: Array = _stump_materials.get(fname, [])
			PSXMaterialHelper.set_flash(smats, Color.WHITE, 0.0)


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


func is_finger_attached(fname: String) -> bool:
	return bool(_attached.get(fname, false))


func equip_lucky_ring(equipped: bool) -> void:
	_lucky_ring_equipped = equipped and is_finger_attached("Thumb")
	if _thumb_ring_node != null:
		_thumb_ring_node.visible = _lucky_ring_equipped


func set_ring_visual_hidden_for_menu(hide_visual: bool) -> void:
	if _thumb_ring_node != null:
		_thumb_ring_node.visible = (false if hide_visual else _lucky_ring_equipped)


func has_lucky_ring() -> bool:
	return _lucky_ring_equipped


func get_thumb_ring_world_pos() -> Vector3:
	if _thumb_ring_node != null:
		return _thumb_ring_node.global_position
	var thumb_node := _finger_nodes.get("Thumb") as Node3D
	if thumb_node != null:
		return thumb_node.to_global(Vector3(0.0, 0.0, -0.017))
	return global_position + Vector3(0.0, 0.02, 0.0)


func sever_specific_finger(fname: String) -> Dictionary:
	if not _attached.get(fname, false):
		return {"severed": false, "name": "", "world_pos": global_position}

	if _highlighted_finger == fname:
		clear_finger_highlight()

	var dropped_ring := false
	var ring_world_pos := get_thumb_ring_world_pos()
	if fname == "Thumb" and _lucky_ring_equipped:
		dropped_ring = true
		_lucky_ring_equipped = false
		if _thumb_ring_node != null:
			_thumb_ring_node.visible = false

	_attached[fname] = false
	_severed_stack.append(fname)
	var fnode := _finger_nodes.get(fname) as Node3D
	var snode := _stump_nodes.get(fname) as Node3D
	var world_pos := get_finger_chop_world_pos(fname)
	if fnode != null:
		fnode.visible = false
	if snode != null:
		snode.visible = true

	var spurt_dir := (-global_transform.basis.z).normalized()
	_impulse_pos += Vector3(0.0, 0.022, 0.028)
	_impulse_rot += Vector3(deg_to_rad(8.0), 0.0, deg_to_rad(randf_range(-6.0, 6.0)))
	trigger_flash(Color(0.96, 0.12, 0.12), 0.72)
	return {
		"severed": true,
		"name": fname,
		"world_pos": world_pos,
		"stump_node": snode,
		"spurt_dir": spurt_dir,
		"dropped_ring": dropped_ring,
		"ring_world_pos": ring_world_pos,
	}


func sever_next_finger() -> Dictionary:
	for fname in SEVER_ORDER:
		if _attached.get(fname, false):
			return sever_specific_finger(fname)
	return {"severed": false, "name": "", "world_pos": global_position}


func peek_next_reattach_finger() -> String:
	if not _severed_stack.is_empty():
		return _severed_stack.back()
	for cand in SEVER_ORDER:
		if not _attached.get(cand, false):
			return cand
	return ""


func get_finger_stump_world_pos(fname: String) -> Vector3:
	var snode := _stump_nodes.get(fname) as Node3D
	if snode != null:
		return snode.global_position
	return get_finger_chop_world_pos(fname)


func get_finger_reattach_slot(fname: String) -> Dictionary:
	var stump_pos := get_finger_stump_world_pos(fname)
	var fnode := _finger_nodes.get(fname) as Node3D
	if fnode != null:
		var mid_pos := fnode.to_global(Vector3(0.0, 0.0, -0.042))
		var fwd_dir := (-fnode.global_transform.basis.z).normalized()
		return {"mid_pos": mid_pos, "fwd_dir": fwd_dir, "stump_pos": stump_pos}
	return {"mid_pos": stump_pos, "fwd_dir": Vector3(0.0, 0.0, -1.0), "stump_pos": stump_pos}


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
	_finger_pop_scale[fname] = 1.18
	var fnode := _finger_nodes.get(fname) as Node3D
	var snode := _stump_nodes.get(fname) as Node3D
	if fnode != null:
		fnode.visible = true
		fnode.scale = Vector3.ONE * 1.18
	if snode != null:
		snode.visible = false

	_impulse_pos += Vector3(0.0, -0.018, -0.015)
	_impulse_rot += Vector3(deg_to_rad(-7.0), 0.0, deg_to_rad(5.0))
	trigger_flash(Color(0.90, 0.34, 0.26), 0.22)
	return {"reattached": true, "name": fname}


func get_missing_fingers() -> Array[String]:
	var missing: Array[String] = []
	for fname in FINGER_ORDER:
		if not _attached.get(fname, false):
			missing.append(fname)
	return missing


func reattach_specific_finger(fname: String) -> Dictionary:
	if not _attached.has(fname) or _attached.get(fname, false):
		return {"reattached": false, "name": ""}

	_attached[fname] = true
	_severed_stack.erase(fname)
	_finger_pop_scale[fname] = 1.24
	var fnode := _finger_nodes.get(fname) as Node3D
	var snode := _stump_nodes.get(fname) as Node3D
	if fnode != null:
		fnode.visible = true
		fnode.scale = Vector3.ONE * 1.24
	if snode != null:
		snode.visible = false

	_impulse_pos += Vector3(0.0, -0.022, -0.018)
	_impulse_rot += Vector3(deg_to_rad(-8.5), 0.0, deg_to_rad(5.5))
	trigger_flash(Color(0.95, 0.42, 0.28), 0.30)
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


func get_severed_fingers() -> Array[String]:
	var out: Array[String] = []
	for fname in _severed_stack:
		if not _attached.get(fname, true):
			out.append(fname)
	return out


func apply_severed_fingers(severed_list: Array) -> void:
	restore_all_fingers()
	for item in severed_list:
		var fname := str(item)
		if _attached.has(fname):
			_attached[fname] = false
			_severed_stack.append(fname)
			var fnode := _finger_nodes.get(fname) as Node3D
			var snode := _stump_nodes.get(fname) as Node3D
			if fnode != null:
				fnode.visible = false
			if snode != null:
				snode.visible = true


func _get_finger_target_angles(fname: String) -> Dictionary:
	# Note: horizontal splay (py) flips sign on mirrored left hand!
	var s := -1.0 if is_left_hand else 1.0
	match _current_pose:
		Pose.IDLE:
			if fname == "Thumb":
				return {"px": -8.0, "py": -4.0 * s, "dx": -10.0}
			return {"px": -12.0, "py": 0.0, "dx": -14.0}

		Pose.REST_LEFT:
			if fname == "Thumb":
				return {"px": -5.0, "py": 4.0 * s, "dx": -6.0}
			return {"px": -7.0, "py": 0.0, "dx": -8.0}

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

		Pose.MENU_DISPLAY:
			# Clean, expressive top-down splayed hand for the Main Menu!
			match fname:
				"Thumb":
					return {"px": -5.0, "py": 14.0 * s, "dx": -6.0}
				"Index":
					return {"px": -6.0, "py": 9.0 * s, "dx": -7.0}
				"Middle":
					return {"px": -6.0, "py": 1.0 * s, "dx": -7.0}
				"Ring":
					return {"px": -7.0, "py": -8.0 * s, "dx": -8.0}
				"Pinky":
					return {"px": -8.0, "py": -17.0 * s, "dx": -9.0}

		Pose.GRAB_PIN:
			match fname:
				"Thumb":
					return {"px": -12.0, "py": -30.0 * s, "dx": -18.0}
				"Index":
					return {"px": -14.0, "py": 8.0 * s, "dx": -24.0}
				"Middle":
					return {"px": -52.0, "py": 0.0, "dx": -58.0}
				"Ring":
					return {"px": -70.0, "py": 0.0, "dx": -76.0}
				"Pinky":
					return {"px": -78.0, "py": 0.0, "dx": -82.0}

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
	var now_usec := Time.get_ticks_usec()
	var real_dt := clampf(float(now_usec - _last_tick_usec) * 0.000001, 0.001, 0.05) if _last_tick_usec > 0 else delta
	_last_tick_usec = now_usec
	var eff_delta := real_dt if use_unscaled_time else delta
	_time += eff_delta

	if _attached_socket != null and is_instance_valid(_attached_socket):
		var st := clampf(eff_delta * 26.0, 0.0, 1.0)
		var target_basis := _attached_socket.global_transform.basis.orthonormalized()
		var cur_basis := global_transform.basis.orthonormalized()
		var blended_basis := cur_basis.slerp(target_basis, st)
		var new_pos := global_position.lerp(_attached_socket.global_position, st)
		global_transform = Transform3D(blended_basis.scaled(_base_scale), new_pos)
	else:
		var follow_spd := 24.0 if use_unscaled_time else 10.5
		var wt := clampf(eff_delta * follow_spd, 0.0, 1.0)
		var cur_basis := global_transform.basis.orthonormalized()
		var blended_basis := cur_basis.slerp(_target_world_basis, wt)
		var new_pos := global_position.lerp(_target_world_pos, wt)
		global_transform = Transform3D(blended_basis.scaled(_base_scale), new_pos)

	# Decay full-hand impact flash, or apply subtle ambient next-step glow when idle
	if _flash_amount > 0.001:
		_flash_amount = maxf(_flash_amount - delta * 4.5, 0.0)
		PSXMaterialHelper.set_flash(_all_materials, _flash_color, _flash_amount)
	elif _ambient_glow_active and _highlighted_finger == "":
		var amb_pulse := 0.11 + 0.11 * (0.5 + 0.5 * sin(_time * 2.8))
		PSXMaterialHelper.set_flash(_all_materials, _ambient_glow_color, amb_pulse)

	# Pulsing highlight glow on targeted finger (chop selection or soft ring-socket glow!)
	if _highlighted_finger != "" and _flash_amount <= 0.05:
		var pulse := (0.24 + 0.18 * (0.5 + 0.5 * sin(_time * 4.8))) if _highlight_soft_mode else (0.36 + 0.28 * (0.5 + 0.5 * sin(_time * 10.0)))
		var fmats: Array = _finger_materials.get(_highlighted_finger, [])
		PSXMaterialHelper.set_flash(fmats, _highlight_color, pulse)

	# Direct mesh glow on missing stumps when dragging a loose finger to reattach (no floating light blob!)
	if _stump_glow_active and _flash_amount <= 0.05:
		var spulse := 0.5 + 0.5 * sin(_time * 5.2)
		for fname in FINGER_ORDER:
			if not _attached.get(fname, true):
				var smats: Array = _stump_materials.get(fname, [])
				var is_hot := (fname == _stump_glow_hot)
				var scol := Color(1.0, 0.92, 0.52) if is_hot else Color(1.0, 0.66, 0.36)
				var samt := (0.48 + spulse * 0.18) if is_hot else (0.22 + spulse * 0.12)
				PSXMaterialHelper.set_flash(smats, scol, samt)

	var impulse_decay := clampf(delta * 10.5, 0.0, 1.0)
	_impulse_pos = _impulse_pos.lerp(Vector3.ZERO, impulse_decay)
	_impulse_rot = _impulse_rot.lerp(Vector3.ZERO, impulse_decay)

	var phase := (2.6 if is_enemy else 0.0) + (1.35 if is_left_hand else 0.0)
	var is_resting := (_current_pose == Pose.IDLE or _current_pose == Pose.REST_LEFT)
	var is_on_block := (_current_pose == Pose.ON_BLOCK)
	var is_menu := (_current_pose == Pose.MENU_DISPLAY)
	var missing := get_missing_count()

	# Advance periodic tabletop finger-drumming / nervous flexing wave when resting
	if is_resting:
		if _idle_drum_time >= 0.0:
			_idle_drum_time += delta
			var total_dur := float(_idle_drum_sequence.size()) * 0.125 + 0.34
			if _idle_drum_time > total_dur:
				_idle_drum_time = -1.0
				_idle_drum_cooldown = randf_range(2.8, 5.4)
		else:
			_idle_drum_cooldown -= delta
			if _idle_drum_cooldown <= 0.0:
				_idle_drum_time = 0.0
	else:
		_idle_drum_time = -1.0

	# Organic multi-harmonic breathing, weight shift, and nervous tremor when missing fingers
	var breath_y := 0.0
	var breath_x := 0.0
	var breath_z := 0.0
	var idle_pitch := 0.0
	var idle_yaw := 0.0
	var idle_roll := 0.0

	if is_resting:
		var speed := 1.45 if is_left_hand else 1.75
		breath_y = (sin(_time * speed + phase) * 0.65 + sin(_time * speed * 2.13 + phase * 1.4) * 0.35) * (0.0034 if is_left_hand else 0.0046)
		breath_y = maxf(breath_y, -0.002)
		breath_x = sin(_time * 0.68 + phase * 1.7) * 0.0045
		breath_z = cos(_time * 0.54 + phase) * 0.0038
		idle_pitch = sin(_time * speed * 0.92 + phase + 0.6) * deg_to_rad(1.6 if is_left_hand else 2.2)
		idle_yaw = sin(_time * 0.62 + phase * 0.9) * deg_to_rad(1.8)
		idle_roll = cos(_time * 1.05 + phase) * deg_to_rad(1.5 if is_left_hand else 2.2)
		if _idle_drum_time >= 0.0:
			# Subtle sympathetic palm rock while drumming fingers on the desk
			idle_roll += sin(_idle_drum_time * 11.0) * deg_to_rad(1.5)
			breath_y += 0.0022 * absf(sin(_idle_drum_time * 8.5))
	elif is_menu:
		breath_y = sin(_time * 1.35) * 0.0022
		idle_roll = cos(_time * 0.85) * deg_to_rad(1.0)
	elif is_on_block:
		# Subtle tense breathing + nervous tremor while waiting under the cleaver!
		var tremor_scale := 1.0 + float(missing) * 0.32
		breath_y = sin(_time * 2.8 + phase) * 0.0011
		breath_x = sin(_time * 21.0 + phase) * 0.00055 * tremor_scale
		idle_roll = cos(_time * 1.9 + phase) * deg_to_rad(0.45)
	elif _current_pose == Pose.HOLD_CLEAVER:
		breath_y = sin(_time * 2.2 + phase) * 0.0024
		idle_roll = cos(_time * 1.5 + phase) * deg_to_rad(0.8)
	else:
		breath_y = sin(_time * 2.0 + phase) * 0.0032
		idle_roll = cos(_time * 1.3 + phase) * deg_to_rad(1.1)

	# Adrenaline micro-shiver + low-chance random ambient blood spurts from cut stumps
	# (~1 per minute per cut finger; doubled chance if all 5 fingers are severed!)
	if missing > 0 and not is_menu:
		if is_resting or is_on_block:
			var shiv := float(missing) * 0.00028
			breath_x += sin(_time * 27.0 + phase) * shiv
			idle_roll += cos(_time * 23.0 + phase) * deg_to_rad(0.22 * float(missing))

		var rate_per_finger := (1.0 / 60.0) * (2.0 if missing >= FINGER_ORDER.size() else 1.0)
		var spurt_prob := rate_per_finger * delta
		for sname in FINGER_ORDER:
			if not _attached.get(sname, true):
				var snode := _stump_nodes.get(sname) as Node3D
				if snode != null and snode.visible and randf() < spurt_prob:
					BloodFX.spawn_ambient_stump_spurt(snode)
					_impulse_pos += Vector3(0.0, 0.0035, 0.003)

	var desired_pos := _target_model_pos + _impulse_pos + _direct_pos_offset + Vector3(breath_x, breath_y, breath_z)
	var desired_rot := _target_model_rot + _impulse_rot + _direct_rot_offset + Vector3(idle_pitch, idle_yaw, idle_roll)

	var snap_spd := pose_snap_speed * (1.45 if use_unscaled_time else 1.0)
	var t := clampf(eff_delta * snap_spd, 0.0, 1.0)
	model_root.position = model_root.position.lerp(desired_pos, t)
	model_root.rotation = model_root.rotation.lerp(desired_rot, t)

	for idx in range(FINGER_ORDER.size()):
		var fname := FINGER_ORDER[idx]
		var fnode := _finger_nodes.get(fname) as Node3D
		var dnode := _distal_nodes.get(fname) as Node3D
		if fnode == null:
			continue

		var angles := _get_finger_target_angles(fname)
		var is_hl := (fname == _highlighted_finger) and not _highlight_soft_mode
		var lift_deg := (8.0 + 3.2 * sin(_time * 11.5)) if is_hl else 0.0

		var finger_idle_px := 0.0
		var finger_idle_dx := 0.0
		var finger_idle_py := 0.0

		if is_menu:
			# Decay snappy twitch impulse when menu selector moves across Thumb -> Pinky
			var imp := float(_menu_finger_impulse.get(fname, 0.0))
			if imp > 0.001:
				imp = maxf(imp - delta * 3.8, 0.0)
				_menu_finger_impulse[fname] = imp
			var is_sel := (fname == _menu_selected_finger)
			var base_wave := sin(_time * 1.55 + float(idx) * 0.75) * 2.2
			var sel_lift := (11.0 + 2.5 * sin(_time * 4.5)) if is_sel else 0.0
			var twitch := sin(imp * PI) * 19.0
			finger_idle_px = base_wave + sel_lift + twitch
			finger_idle_dx = (sel_lift * 0.55) - (twitch * 0.45)
			finger_idle_py = (sin(_time * 3.2) * 2.0) if is_sel else (sin(_time * 0.9 + float(idx)) * 0.8)
		elif is_resting:
			# Continuous organic finger curl wave + subtle splay breathing
			var wave := sin(_time * 1.85 + float(idx) * 0.85 + phase)
			var wave2 := cos(_time * 1.12 + float(idx) * 1.3 + phase * 0.7)
			var amp := 4.8 if _current_pose == Pose.IDLE else 3.4
			finger_idle_px = wave * amp + wave2 * (amp * 0.45)
			finger_idle_dx = wave * (amp * 1.15) - wave2 * 1.6
			finger_idle_py = sin(_time * 0.9 + float(idx) * 1.1 + phase) * 1.6

			# Add crisp tabletop finger-drumming / tapping impulse for this finger!
			if _idle_drum_time >= 0.0:
				for step_i in range(_idle_drum_sequence.size()):
					if _idle_drum_sequence[step_i] == fname:
						var local_t := _idle_drum_time - float(step_i) * 0.125
						if local_t >= 0.0 and local_t <= 0.30:
							var u := local_t / 0.30
							var tap_env := sin(u * PI)
							tap_env = pow(tap_env, 0.75)
							var tap_height := 18.0 if not is_left_hand else 12.5
							finger_idle_px += tap_env * tap_height
							finger_idle_dx -= tap_env * (tap_height * 0.65)
		elif is_on_block:
			# Nervous trembling fingers pinned on the chopping block!
			var dread := sin(_time * (16.0 if is_hl else 5.2) + float(idx) * 1.9 + phase)
			finger_idle_px = dread * (2.6 if is_hl else 1.1)
			finger_idle_dx = dread * (2.0 if is_hl else 0.9)
		else:
			finger_idle_px = sin(_time * 2.4 + float(idx) * 0.7 + phase) * 0.8

		var rest_rot: Vector3 = _finger_rest_rot.get(fname, Vector3.ZERO)
		var target_frot := Vector3(
			rest_rot.x + deg_to_rad(float(angles["px"]) + lift_deg + finger_idle_px),
			rest_rot.y + deg_to_rad(float(angles["py"]) + finger_idle_py),
			rest_rot.z
		)
		fnode.rotation = fnode.rotation.lerp(target_frot, t)

		if dnode != null:
			var target_drot := Vector3(deg_to_rad(float(angles["dx"]) + finger_idle_dx), 0.0, 0.0)
			dnode.rotation = dnode.rotation.lerp(target_drot, t)

		var sc: float = _finger_pop_scale.get(fname, 1.0)
		var desired_sc := 1.08 if is_hl else 1.0
		if absf(sc - desired_sc) > 0.002:
			sc = lerpf(sc, desired_sc, clampf(delta * 11.0, 0.0, 1.0))
			_finger_pop_scale[fname] = sc
			fnode.scale = Vector3.ONE * sc
