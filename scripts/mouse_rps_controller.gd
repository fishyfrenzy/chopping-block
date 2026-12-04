class_name MouseRPSController
extends Node3D

# 100% Mouse-Driven Tactile RPS Throw Controller:
#   Pump 1 (Up -> Down): "ROCK" desk tap
#   Pump 2 (Up -> Down): "PAPER" desk tap
#   Pump 3 (Up -> Down): "SCISSORS" desk tap
#   4th Rise (Up): Bullet-Time Slow-Motion + 3 highlighted desk zones + live-morphing 3D fingers
#   Whip Down ("SHOOT!"): Early lock-in at ~25% travel + velocity-reactive slam crunch!
# Purely visual/physical feel (no SFX). All feel parameters exposed as @export for Inspector tuning.

signal pump_beat_hit(beat_index: int, beat_word: String)
signal slow_mo_entered()
signal throw_slammed(choice_index: int, slam_intensity: float)

enum State {
	INACTIVE,
	PUMPING,
	SLOW_MO_AIM,
}

const MONO_FONT := preload("res://assets/fonts/buckshot_mono.ttf")
const BEAT_WORDS: Array[String] = ["ROCK", "PAPER", "SCISSORS"]
const ZONE_X_POSITIONS: Array[float] = [-0.072, 0.040, 0.152]
const ZONE_Z_POS: float = 0.025
const ZONE_Y_POS: float = 0.039

@export_group("Pump Cadence (Short Wrist Flick)")
@export var pump_up_delta_px: float = 46.0
@export var pump_down_delta_px: float = 46.0
@export var pump_vertical_sensitivity: float = 0.0115
@export var pump_hand_rest_height: float = 0.032
@export var pump_hand_lift_height: float = 0.145

@export_group("Slow-Mo Aim & Early Lock-In")
@export_range(0.08, 0.65, 0.01) var slow_mo_timescale: float = 0.22
@export var slam_travel_px: float = 82.0
@export_range(0.05, 0.70, 0.01) var slam_lock_in_fraction: float = 0.25
@export_range(0.25, 0.95, 0.01) var zone_steer_width_frac: float = 0.52
@export var slow_mo_cam_pitch_deg: float = -4.5
@export var slow_mo_cam_fov_offset: float = -7.0

@export_group("Velocity-Reactive Slam Feel")
@export var slam_speed_min_px_s: float = 420.0
@export var slam_speed_max_px_s: float = 2200.0
@export var hitstop_min_sec: float = 0.042
@export var hitstop_max_sec: float = 0.135
@export var trauma_min: float = 0.34
@export var trauma_max: float = 0.92

var _player_hand: HandController = null
var _enemy_hand: HandController = null
var _camera_rig: CameraRig = null
var _lamp_rig: LampSway = null

var _state: State = State.INACTIVE
var _pump_count: int = 0
var _armed_apex: bool = false
var _accum_up_px: float = 0.0
var _accum_down_px: float = 0.0
var _hand_lift: float = 0.0
var _target_hand_lift: float = 0.0

var _selected_choice: int = 1
var _sign_locked: bool = false
var _slam_accum_px: float = 0.0
var _vel_samples: Array[Dictionary] = []

var _last_tick_usec: int = 0
var _unscaled_time: float = 0.0

# 3D Diegetic Visuals (3 Desk Zones + Subtle Cadence Cue)
var _zones_root: Node3D = null
var _zone_fill_mats: Array[StandardMaterial3D] = []
var _zone_border_mats: Array[StandardMaterial3D] = []
var _zone_labels: Array[Label3D] = []
var _cadence_label: Label3D = null
var _cadence_flash_timer: float = 0.0
var _zone_fade: float = 0.0


func _ready() -> void:
	_last_tick_usec = Time.get_ticks_usec()
	_build_desk_zones()
	_build_cadence_cue()


func _exit_tree() -> void:
	if Engine.time_scale < 0.99:
		Engine.time_scale = 1.0


func setup(player_hand: HandController, enemy_hand: HandController, camera_rig: CameraRig, lamp_rig: LampSway) -> void:
	_player_hand = player_hand
	_enemy_hand = enemy_hand
	_camera_rig = camera_rig
	_lamp_rig = lamp_rig


func is_active() -> bool:
	return _state != State.INACTIVE


func is_in_slow_mo() -> bool:
	return _state == State.SLOW_MO_AIM


func get_pump_count() -> int:
	return _pump_count


func get_selected_choice() -> int:
	return _selected_choice


func is_sign_locked() -> bool:
	return _sign_locked


func compute_hitstop_sec(slam_intensity: float) -> float:
	return lerpf(hitstop_min_sec, hitstop_max_sec, clampf(slam_intensity, 0.0, 1.0))


func compute_slam_trauma(slam_intensity: float) -> float:
	return lerpf(trauma_min, trauma_max, clampf(slam_intensity, 0.0, 1.0))


func activate() -> void:
	_state = State.PUMPING
	_pump_count = 0
	_armed_apex = false
	_accum_up_px = 0.0
	_accum_down_px = 0.0
	_hand_lift = 0.0
	_target_hand_lift = 0.0
	_selected_choice = 1
	_sign_locked = false
	_slam_accum_px = 0.0
	_vel_samples.clear()
	_cadence_flash_timer = 0.0
	Engine.time_scale = 1.0

	if _player_hand != null:
		_player_hand.use_unscaled_time = true
		_player_hand.set_pose(HandController.Pose.PUMP_FIST)
		_player_hand.move_to_world_transform(Vector3(0.165, pump_hand_rest_height, 0.255), Vector3(0.0, deg_to_rad(-10.0), 0.0))
		_player_hand.set_direct_mouse_offset(Vector3.ZERO, Vector3.ZERO)

	if _enemy_hand != null:
		_enemy_hand.set_pose(HandController.Pose.PUMP_FIST)
		_enemy_hand.move_to_world_transform(Vector3(-0.12, 0.024, -0.25), Vector3(0.0, PI, 0.0))

	if _cadence_label != null:
		_cadence_label.text = "FLICK UP / DOWN  (0 / 3)"
		_cadence_label.modulate = Color(0.95, 0.88, 0.72, 0.72)
		_cadence_label.visible = true


func deactivate(reset_hands: bool = false) -> void:
	_state = State.INACTIVE
	_sign_locked = false
	_vel_samples.clear()
	Engine.time_scale = 1.0

	if _player_hand != null:
		_player_hand.clear_direct_mouse_offset()
		if reset_hands:
			_player_hand.return_to_home()
			_player_hand.set_pose(HandController.Pose.IDLE)
	if _enemy_hand != null and reset_hands:
		_enemy_hand.return_to_home()
		_enemy_hand.set_pose(HandController.Pose.IDLE)

	if _cadence_label != null:
		_cadence_label.visible = false
	if _zones_root != null:
		_zones_root.visible = false
		_zone_fade = 0.0


func handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if _state == State.INACTIVE:
		return

	var dy := event.relative.y
	if absf(dy) > 160.0:
		# Ignore OS cursor warp jumps
		return

	if _state == State.PUMPING:
		_process_pump_motion(dy)
	elif _state == State.SLOW_MO_AIM:
		_process_slow_mo_motion(event.position, dy)


func _process_pump_motion(dy: float) -> void:
	if dy < 0.0:
		var up_px := -dy
		_accum_up_px += up_px
		_accum_down_px = maxf(_accum_down_px - up_px * 0.5, 0.0)
		_target_hand_lift = clampf(_target_hand_lift + up_px * pump_vertical_sensitivity, 0.0, 1.0)

		if _pump_count < 3:
			if not _armed_apex and _accum_up_px >= pump_up_delta_px:
				_armed_apex = true
				_accum_down_px = 0.0
				# Mirror subtle pump rise on enemy hand across the desk
				if _enemy_hand != null:
					_enemy_hand.play_pump_beat(_pump_count)
				if _cadence_label != null:
					_cadence_label.text = BEAT_WORDS[_pump_count] + " — TAP DOWN"
					_cadence_label.modulate = Color(1.0, 0.90, 0.56, 0.88)
		else:
			# 4th Rise after 3 completed pumps -> Bullet-Time Slow-Motion!
			if _accum_up_px >= pump_up_delta_px:
				_enter_slow_mo_aim()
	elif dy > 0.0:
		var down_px := dy
		_target_hand_lift = clampf(_target_hand_lift - down_px * pump_vertical_sensitivity * 1.15, 0.0, 1.0)
		if _armed_apex:
			_accum_down_px += down_px
			_accum_up_px = maxf(_accum_up_px - down_px * 0.4, 0.0)
			if _accum_down_px >= pump_down_delta_px:
				_register_pump_tap()


func _register_pump_tap() -> void:
	var beat_idx := _pump_count
	_pump_count += 1
	_armed_apex = false
	_accum_up_px = 0.0
	_accum_down_px = 0.0
	_target_hand_lift = 0.0
	_hand_lift = 0.0

	if _player_hand != null:
		_player_hand.play_pump_slam(beat_idx)
	if _enemy_hand != null:
		_enemy_hand.play_pump_slam(beat_idx)
	if _camera_rig != null:
		_camera_rig.add_trauma(0.14 + float(beat_idx) * 0.06)
	if _lamp_rig != null:
		_lamp_rig.add_impulse(0.35 + float(beat_idx) * 0.16)

	var word := BEAT_WORDS[clampi(beat_idx, 0, 2)]
	if _cadence_label != null:
		if _pump_count < 3:
			_cadence_label.text = "%s!  (%d / 3)" % [word, _pump_count]
		else:
			_cadence_label.text = "SCISSORS!  —  LIFT TO AIM!"
		_cadence_label.modulate = Color(1.0, 0.88, 0.44, 1.0)
		_cadence_flash_timer = 0.28

	pump_beat_hit.emit(beat_idx, word)


func _enter_slow_mo_aim() -> void:
	_state = State.SLOW_MO_AIM
	_sign_locked = false
	_slam_accum_px = 0.0
	_vel_samples.clear()
	_target_hand_lift = 1.0
	_hand_lift = 1.0

	# Bullet-Time Slow-Motion (enemy & world slow way down while player hand stays crisp via unscaled time!)
	Engine.time_scale = slow_mo_timescale

	if _camera_rig != null:
		_camera_rig.set_focus_look(Vector3(slow_mo_cam_pitch_deg, 0.0, 0.0), slow_mo_cam_fov_offset)
	if _enemy_hand != null:
		_enemy_hand.play_pump_beat(3)

	# Initialize selection from current viewport mouse X so steering is immediate
	var vp := get_viewport()
	if vp != null:
		_update_zone_from_mouse_x(vp.get_mouse_position().x)
	_apply_live_hand_sign_pose()

	if _zones_root != null:
		_zones_root.visible = true
	if _cadence_label != null:
		_cadence_label.text = "STEER & WHIP DOWN!"
		_cadence_label.modulate = Color(1.0, 0.92, 0.52, 0.95)
		_cadence_label.visible = true

	slow_mo_entered.emit()


func _process_slow_mo_motion(mouse_pos: Vector2, dy: float) -> void:
	var now_usec := Time.get_ticks_usec()

	# Horizontal steering live-morphs 3D fingers ONLY until downward lock-in triggers!
	if not _sign_locked:
		var prev_choice := _selected_choice
		_update_zone_from_mouse_x(mouse_pos.x)
		if _selected_choice != prev_choice:
			_apply_live_hand_sign_pose()

	if dy > 0.0:
		_slam_accum_px += dy
		_vel_samples.append({"t": now_usec, "dy": dy})
		var progress := clampf(_slam_accum_px / maxf(slam_travel_px, 10.0), 0.0, 1.0)
		_target_hand_lift = clampf(1.0 - progress, 0.0, 1.0)

		# Early downward lock-in (~25% travel) prevents diagonal wrist flicks from changing sign mid-slam!
		if not _sign_locked and progress >= slam_lock_in_fraction:
			_sign_locked = true
			if _cadence_label != null:
				_cadence_label.text = BEAT_WORDS[_selected_choice] + " LOCKED!"
				_cadence_label.modulate = Color(1.0, 0.94, 0.56, 1.0)

		if progress >= 1.0:
			_complete_whip_slam()
	elif dy < 0.0 and not _sign_locked:
		# Before lock-in, lifting back up lets the player keep hovering & re-aiming
		_slam_accum_px = maxf(_slam_accum_px + dy * 0.85, 0.0)
		var progress := clampf(_slam_accum_px / maxf(slam_travel_px, 10.0), 0.0, 1.0)
		_target_hand_lift = clampf(1.0 - progress, 0.0, 1.0)


func _update_zone_from_mouse_x(mouse_x: float) -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var vp_w := maxf(vp.get_visible_rect().size.x, 1.0)
	var half_band := vp_w * clampf(zone_steer_width_frac, 0.2, 0.95) * 0.5
	var center_x := vp_w * 0.5
	var norm := clampf((mouse_x - (center_x - half_band)) / maxf(half_band * 2.0, 1.0), 0.0, 1.0)
	if norm < 0.3333:
		_selected_choice = 0
	elif norm < 0.6667:
		_selected_choice = 1
	else:
		_selected_choice = 2


func _apply_live_hand_sign_pose() -> void:
	if _player_hand == null:
		return
	match _selected_choice:
		0:
			_player_hand.set_pose(HandController.Pose.ROCK)
		1:
			_player_hand.set_pose(HandController.Pose.PAPER)
		2:
			_player_hand.set_pose(HandController.Pose.SCISSORS)


func _compute_slam_intensity() -> float:
	var now_usec := Time.get_ticks_usec()
	var window_usec := 95000 # 95ms real-time velocity sampling window
	var total_dy := 0.0
	var earliest_t := now_usec
	for s in _vel_samples:
		var t: int = int(s["t"])
		if now_usec - t <= window_usec:
			total_dy += float(s["dy"])
			if t < earliest_t:
				earliest_t = t
	var span_sec := maxf(float(now_usec - earliest_t) * 0.000001, 0.022)
	var speed_px_s := total_dy / span_sec
	return clampf(inverse_lerp(slam_speed_min_px_s, slam_speed_max_px_s, speed_px_s), 0.0, 1.0)


func _complete_whip_slam() -> void:
	var chosen := _selected_choice
	var intensity := _compute_slam_intensity()

	# Exit slow-mo immediately for full-speed crunchy impact!
	Engine.time_scale = 1.0
	_state = State.INACTIVE
	_sign_locked = false
	_vel_samples.clear()

	if _cadence_label != null:
		_cadence_label.visible = false
	if _zones_root != null:
		_zones_root.visible = false
		_zone_fade = 0.0

	if _player_hand != null:
		_player_hand.clear_direct_mouse_offset()
		var zone_x := ZONE_X_POSITIONS[chosen]
		_player_hand.move_to_world_transform(
			Vector3(zone_x + 0.035, 0.038, 0.175),
			Vector3(0.0, deg_to_rad((1.0 - float(chosen)) * 6.0), 0.0)
		)
		_player_hand.play_throw(chosen)

	throw_slammed.emit(chosen, intensity)


func _process(_delta: float) -> void:
	var now_usec := Time.get_ticks_usec()
	var real_dt := clampf(float(now_usec - _last_tick_usec) * 0.000001, 0.001, 0.05) if _last_tick_usec > 0 else 0.016
	_last_tick_usec = now_usec
	_unscaled_time += real_dt

	if _state == State.INACTIVE:
		return

	# Smooth crisp unscaled vertical lift & zone steering on player's 3D right hand
	_hand_lift = lerpf(_hand_lift, _target_hand_lift, clampf(real_dt * 28.0, 0.0, 1.0))

	if _player_hand != null:
		if _state == State.PUMPING:
			var y_pos := lerpf(pump_hand_rest_height, pump_hand_lift_height, _hand_lift)
			var pitch := deg_to_rad(lerpf(-6.0, 22.0, _hand_lift))
			_player_hand.move_to_world_transform(
				Vector3(0.165, y_pos, 0.255 - _hand_lift * 0.03),
				Vector3(0.0, deg_to_rad(-10.0), 0.0)
			)
			_player_hand.set_direct_mouse_offset(Vector3.ZERO, Vector3(pitch, 0.0, 0.0))
		elif _state == State.SLOW_MO_AIM:
			var target_x := ZONE_X_POSITIONS[_selected_choice] + 0.035
			var y_pos := lerpf(0.044, pump_hand_lift_height + 0.025, _hand_lift)
			var pitch := deg_to_rad(lerpf(-10.0, 18.0, _hand_lift))
			var yaw := deg_to_rad((1.0 - float(_selected_choice)) * 7.5)
			_player_hand.move_to_world_transform(
				Vector3(target_x, y_pos, lerpf(0.18, 0.24, _hand_lift)),
				Vector3(0.0, yaw, 0.0)
			)
			_player_hand.set_direct_mouse_offset(Vector3.ZERO, Vector3(pitch, 0.0, 0.0))

	if _cadence_flash_timer > 0.0:
		_cadence_flash_timer = maxf(_cadence_flash_timer - real_dt, 0.0)
		if _cadence_label != null:
			var pop := 1.0 + sin((_cadence_flash_timer / 0.28) * PI) * 0.22
			_cadence_label.scale = Vector3.ONE * pop
	elif _cadence_label != null:
		_cadence_label.scale = _cadence_label.scale.lerp(Vector3.ONE, clampf(real_dt * 14.0, 0.0, 1.0))

	# Update 3 Desk Zone Highlights during Slow-Mo
	if _state == State.SLOW_MO_AIM and _zones_root != null:
		_zone_fade = lerpf(_zone_fade, 1.0, clampf(real_dt * 14.0, 0.0, 1.0))
		var pulse := 0.5 + 0.5 * sin(_unscaled_time * 10.0)
		for i in range(3):
			var selected := (i == _selected_choice)
			var locked_sel := selected and _sign_locked
			var fill_col: Color
			var border_col: Color
			var lbl_col: Color
			if locked_sel:
				fill_col = Color(1.0, 0.88, 0.42, 0.34 * _zone_fade)
				border_col = Color(1.0, 0.96, 0.68, 0.98 * _zone_fade)
				lbl_col = Color(1.0, 0.98, 0.82, 1.0 * _zone_fade)
			elif selected:
				fill_col = Color(1.0, 0.78, 0.34, (0.20 + pulse * 0.08) * _zone_fade)
				border_col = Color(1.0, 0.86, 0.46, (0.82 + pulse * 0.16) * _zone_fade)
				lbl_col = Color(1.0, 0.92, 0.64, 0.98 * _zone_fade)
			else:
				var dim := 0.25 if _sign_locked else 0.52
				fill_col = Color(0.55, 0.48, 0.38, 0.06 * dim * _zone_fade)
				border_col = Color(0.75, 0.66, 0.52, 0.36 * dim * _zone_fade)
				lbl_col = Color(0.84, 0.78, 0.66, 0.55 * dim * _zone_fade)

			_zone_fill_mats[i].albedo_color = fill_col
			_zone_border_mats[i].albedo_color = border_col
			_zone_labels[i].modulate = lbl_col
			var target_ls := 1.18 if locked_sel else (1.08 if selected else 0.92)
			_zone_labels[i].scale = _zone_labels[i].scale.lerp(Vector3.ONE * target_ls, clampf(real_dt * 18.0, 0.0, 1.0))


func _build_desk_zones() -> void:
	_zones_root = Node3D.new()
	_zones_root.name = "RPSDeskZones"
	_zones_root.visible = false
	add_child(_zones_root)

	var zone_w := 0.104
	var zone_d := 0.195
	var edge_t := 0.0045
	var edge_h := 0.0018

	for i in range(3):
		var znode := Node3D.new()
		znode.name = "Zone_" + BEAT_WORDS[i]
		znode.position = Vector3(ZONE_X_POSITIONS[i], ZONE_Y_POS, ZONE_Z_POS)
		_zones_root.add_child(znode)

		var fill_mat := StandardMaterial3D.new()
		fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fill_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fill_mat.albedo_color = Color(1.0, 0.80, 0.36, 0.0)
		fill_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_zone_fill_mats.append(fill_mat)

		var fill := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = Vector3(zone_w - edge_t * 2.0, 0.0008, zone_d - edge_t * 2.0)
		fill.mesh = fm
		fill.material_override = fill_mat
		fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		znode.add_child(fill)

		var border_mat := StandardMaterial3D.new()
		border_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		border_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		border_mat.albedo_color = Color(1.0, 0.86, 0.48, 0.0)
		border_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_zone_border_mats.append(border_mat)

		# 4 crisp border rails forming the zone frame on top of the chopping block
		var edges := [
			[Vector3(zone_w, edge_h, edge_t), Vector3(0.0, 0.0008, zone_d * 0.5)],
			[Vector3(zone_w, edge_h, edge_t), Vector3(0.0, 0.0008, -zone_d * 0.5)],
			[Vector3(edge_t, edge_h, zone_d), Vector3(zone_w * 0.5, 0.0008, 0.0)],
			[Vector3(edge_t, edge_h, zone_d), Vector3(-zone_w * 0.5, 0.0008, 0.0)],
		]
		for e in edges:
			var em := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = e[0]
			em.mesh = bm
			em.position = e[1]
			em.material_override = border_mat
			em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			znode.add_child(em)

		var lbl := Label3D.new()
		lbl.text = BEAT_WORDS[i]
		lbl.font = MONO_FONT
		lbl.font_size = 36
		lbl.outline_size = 10
		lbl.pixel_size = 0.00056
		lbl.shaded = false
		lbl.no_depth_test = true
		lbl.render_priority = 5
		lbl.rotation.x = deg_to_rad(-76.0)
		lbl.position = Vector3(0.0, 0.006, 0.015)
		lbl.modulate = Color(1.0, 0.92, 0.68, 0.0)
		lbl.outline_modulate = Color(0.02, 0.015, 0.01, 0.98)
		znode.add_child(lbl)
		_zone_labels.append(lbl)


func _build_cadence_cue() -> void:
	_cadence_label = Label3D.new()
	_cadence_label.name = "PumpCadenceCue"
	_cadence_label.text = ""
	_cadence_label.font = MONO_FONT
	_cadence_label.font_size = 38
	_cadence_label.outline_size = 10
	_cadence_label.pixel_size = 0.00062
	_cadence_label.shaded = false
	_cadence_label.no_depth_test = true
	_cadence_label.render_priority = 6
	_cadence_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_cadence_label.position = Vector3(0.04, 0.18, -0.02)
	_cadence_label.modulate = Color(0.96, 0.88, 0.66, 0.85)
	_cadence_label.outline_modulate = Color(0.02, 0.015, 0.01, 0.96)
	_cadence_label.visible = false
	add_child(_cadence_label)
