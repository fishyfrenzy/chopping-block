class_name MouseRPSController
extends Node3D

# 100% Mouse-Driven Tactile RPS Throw Controller:
#   Pump 1 (Up -> Down): "ROCK" desk tap
#   Pump 2 (Up -> Down): "PAPER" desk tap
#   Pump 3 (Up -> Down): "SCISSORS" desk tap
#   4th Rise (Up): Bullet-Time Slow-Motion + Soft Bottom Screen-Thirds Overlay (ROCK / PAPER / SCISSORS + icons)
#                  + live-morphing 3D fingers!
#   Whip Down OR Click in Third ("SHOOT!"): Early lock-in at ~25% travel + velocity-reactive slam crunch!
# All feel parameters exposed as @export for Inspector tuning.

signal pump_beat_hit(beat_index: int, beat_word: String)
signal slow_mo_entered()
signal choice_hovered(choice_index: int)
signal throw_slammed(choice_index: int, slam_intensity: float)

enum State {
	INACTIVE,
	PUMPING,
	SLOW_MO_AIM,
}

const MONO_FONT := preload("res://assets/fonts/buckshot_mono.ttf")
const BEAT_WORDS: Array[String] = ["ROCK", "PAPER", "SCISSORS"]
const HAND_ZONE_X: Array[float] = [-0.045, 0.040, 0.125]

@export_group("Pump Cadence (Short Wrist Flick)")
@export var hold_to_throw_mode: bool = true
@export var pump_up_delta_px: float = 44.0
@export var pump_down_delta_px: float = 44.0
@export var pump_vertical_sensitivity: float = 0.0118
@export var pump_hand_rest_height: float = 0.032
@export var pump_hand_lift_height: float = 0.145

@export_group("Slow-Mo Aim & Early Lock-In")
@export_range(0.08, 0.65, 0.01) var slow_mo_timescale: float = 0.22
@export var slam_travel_px: float = 54.0
@export_range(0.05, 0.70, 0.01) var slam_lock_in_fraction: float = 0.42
@export_range(0.01, 0.25, 0.005) var fan_top_half_width_frac: float = 0.042
@export_range(0.05, 0.45, 0.01) var fan_top_y_frac: float = 0.20
@export_range(0.55, 0.95, 0.01) var fan_bottom_y_frac: float = 0.72
@export var slow_mo_cam_pitch_deg: float = -2.2
@export var slow_mo_cam_fov_offset: float = -5.5

@export_group("Velocity-Reactive Slam Feel")
@export var slam_speed_min_px_s: float = 380.0
@export var slam_speed_max_px_s: float = 2000.0
@export var hitstop_min_sec: float = 0.042
@export var hitstop_max_sec: float = 0.135
@export var trauma_min: float = 0.34
@export var trauma_max: float = 0.92

var _player_hand: HandController = null
var _enemy_hand: HandController = null
var _camera_rig: CameraRig = null
var _lamp_rig: LampSway = null

var _state: State = State.INACTIVE
var _mouse_held: bool = false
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

# Big Head-Height Cadence Typography (Matches WIN / LOSE / TIE Smoke Presence)
var _cadence_label: Label3D = null
var _cadence_flash_timer: float = 0.0

# 2D Soft-Gradient Bottom Screen-Thirds RPS Selector Overlay (ROCK | PAPER | SCISSORS)
var _overlay_layer: CanvasLayer = null
var _overlay_root: Control = null
var _third_glows: Array[TextureRect] = []
var _third_labels: Array[Label] = []
var _third_icons: Array[TextureRect] = []
var _third_contents: Array[Control] = []
var _overlay_fade: float = 0.0


func _ready() -> void:
	_last_tick_usec = Time.get_ticks_usec()
	_build_cadence_cue()
	_build_screen_thirds_overlay()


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
	_mouse_held = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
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
		_cadence_label.text = "HOLD!" if (hold_to_throw_mode and not _mouse_held) else "PUMP x3"
		_cadence_label.modulate = Color(0.96, 0.89, 0.72, 0.84)
		_cadence_label.visible = true

	if _overlay_root != null:
		_overlay_root.visible = false
		_overlay_root.modulate.a = 0.0
		_overlay_fade = 0.0


func deactivate(reset_hands: bool = false) -> void:
	_state = State.INACTIVE
	_mouse_held = false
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
	if _overlay_root != null:
		_overlay_root.visible = false
		_overlay_root.modulate.a = 0.0
		_overlay_fade = 0.0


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


func handle_mouse_button(pressed: bool, mouse_pos: Vector2) -> bool:
	if _state == State.INACTIVE:
		return false

	if hold_to_throw_mode:
		if pressed:
			_mouse_held = true
			if _state == State.PUMPING and _cadence_label != null:
				if _pump_count == 0:
					_cadence_label.text = "PUMP x3"
				elif _pump_count >= 3:
					_cadence_label.text = "LIFT!"
				_cadence_label.modulate = Color(1.0, 0.90, 0.56, 0.92)
			elif _state == State.SLOW_MO_AIM:
				_update_zone_from_mouse_pos(mouse_pos)
				_apply_live_hand_sign_pose()
			return true
		else:
			if not _mouse_held:
				return false
			_mouse_held = false
			if _state == State.SLOW_MO_AIM:
				# Release throws whichever sign is currently aimed (even after roaming left/right/bottom!)
				_update_zone_from_mouse_pos(mouse_pos)
				_apply_live_hand_sign_pose()
				var intensity := maxf(_compute_slam_intensity(), 0.62)
				_complete_whip_slam(intensity)
				return true
			elif _state == State.PUMPING:
				# Released before Slow-Mo: relax fist down while preserving pump count
				_armed_apex = false
				_accum_up_px = 0.0
				_accum_down_px = 0.0
				_target_hand_lift = 0.0
				if _cadence_label != null and _pump_count == 0:
					_cadence_label.text = "HOLD!"
					_cadence_label.modulate = Color(0.96, 0.89, 0.72, 0.84)
				return true
		return false

	# Classic Flick mode (toggled off in Settings): clicking in Slow-Mo slams immediately
	if pressed and _state == State.SLOW_MO_AIM:
		if not _sign_locked:
			_update_zone_from_mouse_pos(mouse_pos)
			_apply_live_hand_sign_pose()
		_complete_whip_slam(0.72)
		return true
	return false


func handle_mouse_click(mouse_pos: Vector2) -> bool:
	return handle_mouse_button(true, mouse_pos)


func _process_pump_motion(dy: float) -> void:
	if hold_to_throw_mode and not _mouse_held:
		return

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
					_cadence_label.text = BEAT_WORDS[_pump_count]
					_cadence_label.modulate = Color(1.0, 0.90, 0.56, 0.92)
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
			_cadence_label.text = word + "!"
		else:
			_cadence_label.text = "LIFT!"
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

	# Initialize selection from current root viewport mouse position using the angled fan hitbox
	var root_vp := get_tree().root
	if root_vp != null:
		_update_zone_from_mouse_pos(root_vp.get_mouse_position())
	_apply_live_hand_sign_pose()

	if _overlay_root != null:
		_overlay_root.visible = true
	if _cadence_label != null:
		_cadence_label.text = "RELEASE!" if hold_to_throw_mode else "SHOOT!"
		_cadence_label.modulate = Color(1.0, 0.92, 0.52, 0.96)
		_cadence_label.visible = true
		_cadence_flash_timer = 0.24

	slow_mo_entered.emit()


func _process_slow_mo_motion(mouse_pos: Vector2, dy: float) -> void:
	var now_usec := Time.get_ticks_usec()

	if hold_to_throw_mode:
		# Free aim mode while LMB stays held: move left, right, up, or all the way to the bottom freely!
		# Selection NEVER locks or slams until the player releases the mouse button!
		var prev_choice := _selected_choice
		_update_zone_from_mouse_pos(mouse_pos)
		if _selected_choice != prev_choice:
			_apply_live_hand_sign_pose()
			choice_hovered.emit(_selected_choice)

		if dy > 0.0:
			_vel_samples.append({"t": now_usec, "dy": dy})
		var root_vp := get_tree().root
		if root_vp != null:
			var vp_h := maxf(root_vp.get_visible_rect().size.y, 1.0)
			var ny := clampf(mouse_pos.y / vp_h, 0.0, 1.0)
			# Smoothly hover hand height with cursor Y (staying hovering above the block until release!)
			_target_hand_lift = clampf(1.0 - inverse_lerp(0.18, 0.88, ny) * 0.72, 0.28, 1.0)
		return

	# Classic Flick mode: angled fan steering until early downward lock-in, auto-slam at full travel
	if not _sign_locked:
		var prev_choice := _selected_choice
		_update_zone_from_mouse_pos(mouse_pos)
		if _selected_choice != prev_choice:
			_apply_live_hand_sign_pose()
			choice_hovered.emit(_selected_choice)

	if dy > 0.0:
		_slam_accum_px += dy
		_vel_samples.append({"t": now_usec, "dy": dy})
		var progress := clampf(_slam_accum_px / maxf(slam_travel_px, 10.0), 0.0, 1.0)
		_target_hand_lift = clampf(1.0 - progress, 0.0, 1.0)

		# Early downward lock-in prevents messy wrist finish from accidentally flipping sign mid-slam!
		if not _sign_locked and progress >= slam_lock_in_fraction:
			_sign_locked = true
			if _cadence_label != null:
				_cadence_label.text = BEAT_WORDS[_selected_choice] + "!"
				_cadence_label.modulate = Color(1.0, 0.95, 0.58, 1.0)
				_cadence_flash_timer = 0.22

		if progress >= 1.0:
			_complete_whip_slam(-1.0)
	elif dy < 0.0 and not _sign_locked:
		# Before lock-in, lifting back up lets the player keep hovering & re-aiming
		_slam_accum_px = maxf(_slam_accum_px + dy * 0.85, 0.0)
		var progress := clampf(_slam_accum_px / maxf(slam_travel_px, 10.0), 0.0, 1.0)
		_target_hand_lift = clampf(1.0 - progress, 0.0, 1.0)


func _update_zone_from_mouse_pos(mouse_pos: Vector2) -> void:
	# Angled fan / cone hitbox radiating from near SHOOT! (top-center) down to the 3 bottom panels:
	#   - Narrow PAPER corridor near the top so diagonal down-left / down-right flicks immediately hit ROCK / SCISSORS!
	#   - Fans smoothly outward to exact 1/3 and 2/3 dividers across the bottom ROCK / PAPER / SCISSORS panels!
	var root_vp := get_tree().root
	if root_vp == null:
		return
	var vp_size := root_vp.get_visible_rect().size
	var vp_w := maxf(vp_size.x, 1.0)
	var vp_h := maxf(vp_size.y, 1.0)

	var nx := clampf(mouse_pos.x / vp_w, 0.0, 1.0)
	var ny := clampf(mouse_pos.y / vp_h, 0.0, 1.0)
	var span_y := maxf(fan_bottom_y_frac - fan_top_y_frac, 0.05)
	var t := clampf((ny - fan_top_y_frac) / span_y, 0.0, 1.0)

	var left_bound := lerpf(0.5 - fan_top_half_width_frac, 0.3333, t)
	var right_bound := lerpf(0.5 + fan_top_half_width_frac, 0.6667, t)

	if nx < left_bound:
		_selected_choice = 0
	elif nx <= right_bound:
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


func _complete_whip_slam(override_intensity: float = -1.0) -> void:
	var chosen := _selected_choice
	var intensity := override_intensity if override_intensity >= 0.0 else _compute_slam_intensity()

	# Exit slow-mo immediately for full-speed crunchy impact!
	Engine.time_scale = 1.0
	_state = State.INACTIVE
	_sign_locked = false
	_vel_samples.clear()

	if _cadence_label != null:
		_cadence_label.visible = false
	if _overlay_root != null:
		_overlay_root.visible = false
		_overlay_root.modulate.a = 0.0
		_overlay_fade = 0.0

	if _player_hand != null:
		_player_hand.clear_direct_mouse_offset()
		var hand_x := HAND_ZONE_X[chosen]
		_player_hand.move_to_world_transform(
			Vector3(hand_x + 0.04, 0.038, 0.175),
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

	# Smooth crisp unscaled vertical lift & hand lean on player's 3D right hand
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
			var target_x := HAND_ZONE_X[_selected_choice] + 0.04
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
			var pop := 1.0 + sin((_cadence_flash_timer / 0.28) * PI) * 0.20
			_cadence_label.scale = Vector3.ONE * pop
	elif _cadence_label != null:
		_cadence_label.scale = _cadence_label.scale.lerp(Vector3.ONE, clampf(real_dt * 14.0, 0.0, 1.0))

	# Smoothly animate the 2D Soft-Gradient Bottom Screen-Thirds Overlay during Slow-Mo!
	if _state == State.SLOW_MO_AIM and _overlay_root != null:
		_overlay_fade = lerpf(_overlay_fade, 1.0, clampf(real_dt * 12.0, 0.0, 1.0))
		_overlay_root.modulate.a = _overlay_fade
		var pulse := 0.5 + 0.5 * sin(_unscaled_time * 7.5)
		for i in range(3):
			var selected := (i == _selected_choice)
			var locked_sel := selected and _sign_locked
			var target_glow_a := 0.92 if locked_sel else ((0.64 + pulse * 0.14) if selected else (0.04 if _sign_locked else 0.10))
			var target_lbl_col: Color
			var target_icon_col: Color
			var target_scale := 1.12 if locked_sel else (1.06 if selected else 0.92)
			if locked_sel:
				target_lbl_col = Color(1.0, 0.97, 0.78, 1.0)
				target_icon_col = Color(1.0, 0.96, 0.72, 1.0)
			elif selected:
				target_lbl_col = Color(1.0, 0.91, 0.56, 1.0)
				target_icon_col = Color(1.0, 0.89, 0.54, 0.98)
			else:
				var dim := 0.28 if _sign_locked else 0.58
				target_lbl_col = Color(0.84, 0.79, 0.69, dim)
				target_icon_col = Color(0.80, 0.75, 0.65, dim * 0.92)

			var g_rect := _third_glows[i]
			g_rect.modulate.a = lerpf(g_rect.modulate.a, target_glow_a, clampf(real_dt * 16.0, 0.0, 1.0))
			_third_labels[i].modulate = _third_labels[i].modulate.lerp(target_lbl_col, clampf(real_dt * 18.0, 0.0, 1.0))
			_third_icons[i].modulate = _third_icons[i].modulate.lerp(target_icon_col, clampf(real_dt * 18.0, 0.0, 1.0))
			var c_box := _third_contents[i]
			c_box.pivot_offset = c_box.size * 0.5
			c_box.scale = c_box.scale.lerp(Vector2.ONE * target_scale, clampf(real_dt * 18.0, 0.0, 1.0))


func _build_cadence_cue() -> void:
	# Big bold head-height text matching SmokeCalloutRig's WIN/LOSE/TIE visual size & readability!
	_cadence_label = Label3D.new()
	_cadence_label.name = "PumpCadenceCue"
	_cadence_label.text = ""
	_cadence_label.font = MONO_FONT
	_cadence_label.font_size = 78
	_cadence_label.outline_size = 12
	_cadence_label.pixel_size = 0.00124
	_cadence_label.shaded = false
	_cadence_label.no_depth_test = true
	_cadence_label.render_priority = 6
	_cadence_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_cadence_label.position = Vector3(0.03, 0.395, -0.22)
	_cadence_label.modulate = Color(0.96, 0.89, 0.72, 0.88)
	_cadence_label.outline_modulate = Color(0.02, 0.015, 0.01, 0.96)
	_cadence_label.visible = false
	add_child(_cadence_label)


func _make_vertical_gradient_tex(colors: PackedColorArray, offsets: PackedFloat32Array) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = offsets
	grad.colors = colors
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 4
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_LINEAR
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	return tex


func _build_screen_thirds_overlay() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.name = "RPSScreenThirdsLayer"
	_overlay_layer.layer = 10
	add_child(_overlay_layer)

	_overlay_root = Control.new()
	_overlay_root.name = "RPSScreenThirdsRoot"
	_overlay_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_root.visible = false
	_overlay_root.modulate.a = 0.0
	_overlay_layer.add_child(_overlay_root)

	# Soft vertical dark gradient along the bottom 36% of the screen (no hard edges!)
	var bottom_band := Control.new()
	bottom_band.name = "BottomBand"
	bottom_band.anchor_left = 0.0
	bottom_band.anchor_right = 1.0
	bottom_band.anchor_top = 0.64
	bottom_band.anchor_bottom = 1.0
	bottom_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_root.add_child(bottom_band)

	var base_grad := TextureRect.new()
	base_grad.set_anchors_preset(Control.PRESET_FULL_RECT)
	base_grad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	base_grad.stretch_mode = TextureRect.STRETCH_SCALE
	base_grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base_grad.texture = _make_vertical_gradient_tex(
		PackedColorArray([
			Color(0.025, 0.020, 0.016, 0.0),
			Color(0.025, 0.020, 0.016, 0.22),
			Color(0.020, 0.016, 0.013, 0.64),
			Color(0.014, 0.011, 0.009, 0.86),
		]),
		PackedFloat32Array([0.0, 0.38, 0.78, 1.0])
	)
	bottom_band.add_child(base_grad)

	var thirds_row := HBoxContainer.new()
	thirds_row.name = "ScreenThirdsRow"
	thirds_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	thirds_row.add_theme_constant_override("separation", 0)
	thirds_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_band.add_child(thirds_row)

	var highlight_grad_tex := _make_vertical_gradient_tex(
		PackedColorArray([
			Color(1.0, 0.80, 0.36, 0.0),
			Color(1.0, 0.78, 0.34, 0.05),
			Color(1.0, 0.80, 0.36, 0.20),
			Color(1.0, 0.84, 0.42, 0.38),
		]),
		PackedFloat32Array([0.0, 0.38, 0.78, 1.0])
	)
	var divider_grad_tex := _make_vertical_gradient_tex(
		PackedColorArray([
			Color(0.92, 0.84, 0.66, 0.0),
			Color(0.92, 0.84, 0.66, 0.14),
			Color(0.92, 0.84, 0.66, 0.26),
		]),
		PackedFloat32Array([0.0, 0.55, 1.0])
	)

	var icons: Array[ImageTexture] = [
		_build_rock_icon_texture(),
		_build_paper_icon_texture(),
		_build_scissors_icon_texture(),
	]

	for i in range(3):
		var col := Control.new()
		col.name = "Third_" + BEAT_WORDS[i]
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thirds_row.add_child(col)

		# Soft upward warm-gold gradient glow illuminating the active third
		var glow := TextureRect.new()
		glow.set_anchors_preset(Control.PRESET_FULL_RECT)
		glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glow.stretch_mode = TextureRect.STRETCH_SCALE
		glow.texture = highlight_grad_tex
		glow.modulate.a = 0.0
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(glow)
		_third_glows.append(glow)

		# Delicate vertical fade-out divider between thirds
		if i > 0:
			var div := TextureRect.new()
			div.anchor_left = 0.0
			div.anchor_right = 0.0
			div.anchor_top = 0.22
			div.anchor_bottom = 1.0
			div.offset_right = 1.5
			div.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			div.stretch_mode = TextureRect.STRETCH_SCALE
			div.texture = divider_grad_tex
			div.mouse_filter = Control.MOUSE_FILTER_IGNORE
			col.add_child(div)

		# Centered label + icon directly underneath at the bottom of the third
		var center := CenterContainer.new()
		center.anchor_left = 0.0
		center.anchor_right = 1.0
		center.anchor_top = 0.28
		center.anchor_bottom = 1.0
		center.offset_bottom = -16.0
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(center)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 8)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center.add_child(vbox)
		_third_contents.append(vbox)

		var lbl := Label.new()
		lbl.text = BEAT_WORDS[i]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", MONO_FONT)
		lbl.add_theme_font_size_override("font_size", 28)
		lbl.add_theme_constant_override("outline_size", 6)
		lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.96))
		lbl.modulate = Color(0.86, 0.80, 0.70, 0.65)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(lbl)
		_third_labels.append(lbl)

		var icon_center := CenterContainer.new()
		icon_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(icon_center)

		var icon_rect := TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(58, 58)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture = icons[i]
		icon_rect.modulate = Color(0.84, 0.79, 0.69, 0.65)
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_center.add_child(icon_rect)
		_third_icons.append(icon_rect)


# ---------------------------------------------------------------------------
# Crisp Procedural Anti-Aliased RPS Icons (Bone/Gold Silhouette + Dark Outline)
# ---------------------------------------------------------------------------

static func _sd_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / maxf(ba.dot(ba), 0.00001), 0.0, 1.0)
	return (pa - ba * h).length()


static func _sd_convex_polygon(p: Vector2, pts: PackedVector2Array) -> float:
	var n := pts.size()
	var d := (p - pts[0]).dot(p - pts[0])
	var s := 1.0
	for i in range(n):
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var e := b - a
		var w := p - a
		var b_proj := w - e * clampf(w.dot(e) / maxf(e.dot(e), 0.00001), 0.0, 1.0)
		d = minf(d, b_proj.dot(b_proj))
		var c1 := p.y >= a.y
		var c2 := p.y < b.y
		var c3 := e.x * w.y > e.y * w.x
		if (c1 and c2 and c3) or (not c1 and not c2 and not c3):
			s = -s
	return s * sqrt(d)


func _build_rock_icon_texture() -> ImageTexture:
	# Bold faceted stone boulder with chiseled bevel lines
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var poly := PackedVector2Array([
		Vector2(14, 42),
		Vector2(10, 27),
		Vector2(21, 13),
		Vector2(41, 12),
		Vector2(54, 24),
		Vector2(52, 43),
		Vector2(38, 52),
		Vector2(22, 51),
	])
	for y in range(sz):
		for x in range(sz):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var sd := _sd_convex_polygon(p, poly)
			if sd > 3.2:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var outer_a := clampf((2.8 - sd) / 1.4, 0.0, 1.0)
			if sd > 0.2:
				img.set_pixel(x, y, Color(0.04, 0.03, 0.02, outer_a * 0.92))
			else:
				# Subtle faceted stone shading & crisp inner bevel ridge
				var shade := 0.95
				if p.y > 35.0 and p.x > 26.0:
					shade = 0.72
				elif p.x < 24.0 and p.y < 30.0:
					shade = 1.0
				else:
					shade = 0.86
				var ridge1 := _sd_segment(p, Vector2(21, 13), Vector2(31, 31))
				var ridge2 := _sd_segment(p, Vector2(31, 31), Vector2(52, 26))
				var ridge3 := _sd_segment(p, Vector2(31, 31), Vector2(23, 50))
				var r_min := minf(ridge1, minf(ridge2, ridge3))
				if r_min < 1.35:
					shade *= lerpf(0.45, 1.0, clampf((r_min - 0.5) / 0.85, 0.0, 1.0))
				img.set_pixel(x, y, Color(shade, shade * 0.97, shade * 0.90, 1.0))
	return ImageTexture.create_from_image(img)


func _build_paper_icon_texture() -> ImageTexture:
	# Clean parchment sheet with folded dog-ear corner and ruled lines
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var sheet := PackedVector2Array([
		Vector2(15, 9),
		Vector2(38, 9),
		Vector2(50, 21),
		Vector2(50, 55),
		Vector2(15, 55),
	])
	var fold_tri := PackedVector2Array([
		Vector2(38, 9),
		Vector2(50, 21),
		Vector2(38, 21),
	])
	for y in range(sz):
		for x in range(sz):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var sd := _sd_convex_polygon(p, sheet)
			if sd > 3.2:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var outer_a := clampf((2.8 - sd) / 1.4, 0.0, 1.0)
			if sd > 0.2:
				img.set_pixel(x, y, Color(0.04, 0.03, 0.02, outer_a * 0.92))
			else:
				var shade := 0.94
				var fold_d := _sd_convex_polygon(p, fold_tri)
				if fold_d <= 0.0:
					shade = 0.72
				# Fold crease & 3 clean text lines across the parchment
				var crease := minf(_sd_segment(p, Vector2(38, 9), Vector2(38, 21)), _sd_segment(p, Vector2(38, 21), Vector2(50, 21)))
				var ln1 := _sd_segment(p, Vector2(21, 29), Vector2(43, 29))
				var ln2 := _sd_segment(p, Vector2(21, 38), Vector2(43, 38))
				var ln3 := _sd_segment(p, Vector2(21, 47), Vector2(36, 47))
				var ink := minf(crease, minf(ln1, minf(ln2, ln3)))
				if ink < 1.55:
					shade *= lerpf(0.28, 1.0, clampf((ink - 0.75) / 0.80, 0.0, 1.0))
				img.set_pixel(x, y, Color(shade, shade * 0.97, shade * 0.90, 1.0))
	return ImageTexture.create_from_image(img)


func _build_scissors_icon_texture() -> ImageTexture:
	# Crisp open scissors: crossed tapered blades, central pivot rivet, and twin finger rings
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var ring_l := Vector2(20.0, 47.0)
	var ring_r := Vector2(44.0, 47.0)
	var pivot := Vector2(32.0, 31.0)
	for y in range(sz):
		for x in range(sz):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			# Two crossed blades from handles through pivot up to sharp tips
			var b1 := _sd_segment(p, Vector2(23, 41), Vector2(47, 11)) - 2.6
			var b2 := _sd_segment(p, Vector2(41, 41), Vector2(17, 11)) - 2.6
			# Twin finger-handle rings at the bottom
			var r1 := absf(p.distance_to(ring_l) - 7.5) - 2.3
			var r2 := absf(p.distance_to(ring_r) - 7.5) - 2.3
			var sd := minf(minf(b1, b2), minf(r1, r2))
			if sd > 2.8:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var outer_a := clampf((2.6 - sd) / 1.3, 0.0, 1.0)
			if sd > 0.2:
				img.set_pixel(x, y, Color(0.04, 0.03, 0.02, outer_a * 0.92))
			else:
				var shade := 0.96 if (p.y < 34.0) else 0.84
				var piv_d := p.distance_to(pivot)
				if piv_d < 2.2:
					shade = 0.28
				img.set_pixel(x, y, Color(shade, shade * 0.97, shade * 0.92, 1.0))
	return ImageTexture.create_from_image(img)
