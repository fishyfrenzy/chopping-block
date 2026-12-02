class_name HandController
extends Node3D

enum Pose {
	IDLE,
	PUMP_FIST,
	ROCK,
	PAPER,
	SCISSORS,
	INSPECT,
}

const FINGER_ORDER: Array[String] = ["Thumb", "Index", "Middle", "Ring", "Pinky"]
# Sever order when paying ante (Pinky first so Index/Middle remain as long as possible)
const SEVER_ORDER: Array[String] = ["Pinky", "Ring", "Thumb", "Middle", "Index"]

@export var is_enemy: bool = false
@export var hand_tint: Color = Color(1.0, 0.96, 0.92, 1.0)
@export var pose_snap_speed: float = 18.0

@onready var model_root: Node3D = $Model

var _finger_nodes: Dictionary = {}
var _distal_nodes: Dictionary = {}
var _stump_nodes: Dictionary = {}
var _finger_rest_rot: Dictionary = {}
var _finger_pop_scale: Dictionary = {}
var _attached: Dictionary = {}
var _severed_stack: Array[String] = []

var _materials: Array[ShaderMaterial] = []
var _current_pose: Pose = Pose.IDLE

# Procedural springy animation state
var _time: float = 0.0
var _target_model_pos: Vector3 = Vector3.ZERO
var _target_model_rot: Vector3 = Vector3.ZERO
var _impulse_pos: Vector3 = Vector3.ZERO
var _impulse_rot: Vector3 = Vector3.ZERO
var _flash_amount: float = 0.0
var _flash_color: Color = Color.WHITE


func _ready() -> void:
	var tex_key := "hand_enemy" if is_enemy else "hand_modular"
	var fallback_key := "hand_modular" if is_enemy else ""
	var has_custom_enemy_tex := is_enemy and PSXMaterialHelper.try_load_user_texture("hand_enemy") != null
	var tint := Color.WHITE if has_custom_enemy_tex else (Color(0.68, 0.66, 0.72, 1.0) if is_enemy else hand_tint)
	_materials = PSXMaterialHelper.apply_psx_materials(
		model_root,
		tex_key,
		tint,
		0.55,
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
		if fnode != null:
			_finger_rest_rot[fname] = fnode.rotation
		else:
			_finger_rest_rot[fname] = Vector3.ZERO
		if snode != null:
			snode.visible = false

	set_pose(Pose.IDLE)


func set_pose(pose: Pose) -> void:
	_current_pose = pose
	match pose:
		Pose.IDLE:
			_target_model_pos = Vector3(0.0, 0.032, 0.0)
			_target_model_rot = Vector3(deg_to_rad(6.0), 0.0, deg_to_rad(-4.0))
		Pose.PUMP_FIST:
			_target_model_pos = Vector3(0.0, 0.048, -0.025)
			_target_model_rot = Vector3(deg_to_rad(8.0), 0.0, deg_to_rad(-16.0))
		Pose.ROCK:
			_target_model_pos = Vector3(0.0, 0.024, -0.075)
			_target_model_rot = Vector3(deg_to_rad(-6.0), 0.0, deg_to_rad(-18.0))
		Pose.PAPER:
			_target_model_pos = Vector3(0.0, 0.034, -0.085)
			_target_model_rot = Vector3(deg_to_rad(2.0), 0.0, 0.0)
		Pose.SCISSORS:
			_target_model_pos = Vector3(0.0, 0.046, -0.082)
			_target_model_rot = Vector3(deg_to_rad(6.0), deg_to_rad(5.0), deg_to_rad(-28.0))
		Pose.INSPECT:
			# Tilt hand up slightly into the spotlight so missing fingers & stumps are clear
			_target_model_pos = Vector3(0.0, 0.085, 0.035)
			_target_model_rot = Vector3(deg_to_rad(24.0), deg_to_rad(-10.0), deg_to_rad(-8.0))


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
	# 0 = Rock, 1 = Paper, 2 = Scissors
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
	PSXMaterialHelper.set_flash(_materials, _flash_color, _flash_amount)


func get_attached_count() -> int:
	var count := 0
	for fname in FINGER_ORDER:
		if _attached.get(fname, false):
			count += 1
	return count


func get_missing_count() -> int:
	return FINGER_ORDER.size() - get_attached_count()


func sever_next_finger() -> Dictionary:
	for fname in SEVER_ORDER:
		if _attached.get(fname, false):
			_attached[fname] = false
			_severed_stack.append(fname)
			var fnode := _finger_nodes.get(fname) as Node3D
			var snode := _stump_nodes.get(fname) as Node3D
			var world_pos := global_position + Vector3(0.0, 0.04, 0.0)
			if fnode != null:
				world_pos = fnode.global_position
				fnode.visible = false
			if snode != null:
				snode.visible = true
			_impulse_pos += Vector3(0.0, 0.025, 0.032)
			_impulse_rot += Vector3(deg_to_rad(10.0), 0.0, deg_to_rad(-6.0))
			trigger_flash(Color(0.95, 0.15, 0.14), 0.62)
			return {"severed": true, "name": fname, "world_pos": world_pos}
	return {"severed": false, "name": "", "world_pos": global_position}


func reattach_finger() -> Dictionary:
	var fname := ""
	if not _severed_stack.is_empty():
		fname = _severed_stack.pop_back()
	else:
		# Fallback: find any detached finger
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
	# Returns {prox_x, prox_y, dist_x} in degrees (negative X curls finger downward into palm)
	match _current_pose:
		Pose.IDLE:
			if fname == "Thumb":
				return {"px": -16.0, "py": -6.0, "dx": -18.0}
			return {"px": -24.0, "py": 0.0, "dx": -28.0}

		Pose.PUMP_FIST, Pose.ROCK:
			if fname == "Thumb":
				return {"px": -42.0, "py": -34.0, "dx": -58.0}
			return {"px": -88.0, "py": 0.0, "dx": -96.0}

		Pose.PAPER:
			match fname:
				"Thumb":
					return {"px": -2.0, "py": 16.0, "dx": -4.0}
				"Index":
					return {"px": 4.0, "py": 10.0, "dx": 2.0}
				"Middle":
					return {"px": 5.0, "py": 0.0, "dx": 2.0}
				"Ring":
					return {"px": 4.0, "py": -9.0, "dx": 2.0}
				"Pinky":
					return {"px": 2.0, "py": -18.0, "dx": 0.0}

		Pose.SCISSORS:
			match fname:
				"Thumb":
					return {"px": -48.0, "py": -40.0, "dx": -62.0}
				"Index":
					return {"px": 4.0, "py": 15.0, "dx": 3.0}
				"Middle":
					return {"px": 4.0, "py": -15.0, "dx": 3.0}
				"Ring":
					return {"px": -92.0, "py": 0.0, "dx": -98.0}
				"Pinky":
					return {"px": -94.0, "py": 0.0, "dx": -98.0}

		Pose.INSPECT:
			match fname:
				"Thumb":
					return {"px": -10.0, "py": 10.0, "dx": -12.0}
				"Index":
					return {"px": -8.0, "py": 7.0, "dx": -10.0}
				"Middle":
					return {"px": -10.0, "py": 0.0, "dx": -12.0}
				"Ring":
					return {"px": -12.0, "py": -6.0, "dx": -14.0}
				"Pinky":
					return {"px": -14.0, "py": -12.0, "dx": -16.0}

	return {"px": -20.0, "py": 0.0, "dx": -20.0}


func _process(delta: float) -> void:
	_time += delta

	# Decay impact flash
	if _flash_amount > 0.001:
		_flash_amount = maxf(_flash_amount - delta * 4.5, 0.0)
		PSXMaterialHelper.set_flash(_materials, _flash_color, _flash_amount)

	# Decay procedural motion impulses cleanly
	var impulse_decay := clampf(delta * 10.5, 0.0, 1.0)
	_impulse_pos = _impulse_pos.lerp(Vector3.ZERO, impulse_decay)
	_impulse_rot = _impulse_rot.lerp(Vector3.ZERO, impulse_decay)

	# Subtle idle hover breathing (slightly out of phase for enemy)
	var phase := 2.4 if is_enemy else 0.0
	var hover_y := sin(_time * 2.1 + phase) * 0.0045
	var hover_roll := cos(_time * 1.35 + phase) * deg_to_rad(1.4)

	var desired_pos := _target_model_pos + _impulse_pos + Vector3(0.0, hover_y, 0.0)
	var desired_rot := _target_model_rot + _impulse_rot + Vector3(0.0, 0.0, hover_roll)

	var t := clampf(delta * pose_snap_speed, 0.0, 1.0)
	model_root.position = model_root.position.lerp(desired_pos, t)
	model_root.rotation = model_root.rotation.lerp(desired_rot, t)

	# Articulated fingers + reattach pop spring
	for idx in range(FINGER_ORDER.size()):
		var fname := FINGER_ORDER[idx]
		var fnode := _finger_nodes.get(fname) as Node3D
		var dnode := _distal_nodes.get(fname) as Node3D
		if fnode == null:
			continue

		var angles := _get_finger_target_angles(fname)
		var micro := sin(_time * 2.6 + float(idx) * 0.7 + phase) * (1.8 if _current_pose == Pose.IDLE else 0.35)
		var rest_rot: Vector3 = _finger_rest_rot.get(fname, Vector3.ZERO)

		var target_frot := Vector3(
			rest_rot.x + deg_to_rad(float(angles["px"]) + micro),
			rest_rot.y + deg_to_rad(float(angles["py"])),
			rest_rot.z
		)
		fnode.rotation = fnode.rotation.lerp(target_frot, t)

		if dnode != null:
			var target_drot := Vector3(deg_to_rad(float(angles["dx"]) + micro * 0.6), 0.0, 0.0)
			dnode.rotation = dnode.rotation.lerp(target_drot, t)

		var sc: float = _finger_pop_scale.get(fname, 1.0)
		if absf(sc - 1.0) > 0.002:
			sc = lerpf(sc, 1.0, clampf(delta * 11.0, 0.0, 1.0))
			_finger_pop_scale[fname] = sc
			fnode.scale = Vector3.ONE * sc
