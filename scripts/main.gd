extends Node

enum Phase {
	ANTE,
	CHOOSE,
	RESOLVING,
	BETWEEN_ROUNDS,
	GAME_OVER,
}

enum ThrowChoice {
	ROCK = 0,
	PAPER = 1,
	SCISSORS = 2,
}

const CHOICE_NAMES: Array[String] = ["ROCK", "PAPER", "SCISSORS"]
const SEVERED_FINGER_MODEL := preload("res://assets/models/severed_finger.glb")

# 3D Scene References
@onready var subviewport_container: SubViewportContainer = $PSXViewportContainer
@onready var camera_rig: CameraRig = $PSXViewportContainer/SubViewport/World/Camera3D
@onready var lamp_rig: LampSway = $PSXViewportContainer/SubViewport/World/OverheadLamp
@onready var desk_root: Node3D = $PSXViewportContainer/SubViewport/World/Desk
@onready var player_hand: HandController = $PSXViewportContainer/SubViewport/World/PlayerHand
@onready var enemy_hand: HandController = $PSXViewportContainer/SubViewport/World/EnemyHand
@onready var finger_jar: FingerJarRig = $PSXViewportContainer/SubViewport/World/FingerJarRig
@onready var table_ante_holder: Node3D = $PSXViewportContainer/SubViewport/World/TableAnteFingers
@onready var impact_light: OmniLight3D = $PSXViewportContainer/SubViewport/World/ImpactLight

# Minimal HUD References
@onready var round_label: Label = $HUD/TopBar/RoundLabel
@onready var score_label: Label = $HUD/TopBar/ScoreLabel
@onready var jar_label: Label = $HUD/TopBar/JarLabel
@onready var center_callout: Label = $HUD/CenterOverlay/CalloutLabel
@onready var sub_callout: Label = $HUD/CenterOverlay/SubCalloutLabel

@onready var ante_panel: HBoxContainer = $HUD/BottomBar/AnteActions
@onready var ante_button: Button = $HUD/BottomBar/AnteActions/AnteButton

@onready var rps_panel: HBoxContainer = $HUD/BottomBar/RPSActions
@onready var rock_button: Button = $HUD/BottomBar/RPSActions/RockButton
@onready var paper_button: Button = $HUD/BottomBar/RPSActions/PaperButton
@onready var scissors_button: Button = $HUD/BottomBar/RPSActions/ScissorsButton

@onready var between_panel: HBoxContainer = $HUD/BottomBar/BetweenActions
@onready var reattach_button: Button = $HUD/BottomBar/BetweenActions/ReattachButton
@onready var continue_button: Button = $HUD/BottomBar/BetweenActions/ContinueButton

@onready var gameover_panel: HBoxContainer = $HUD/BottomBar/GameOverActions
@onready var restart_button: Button = $HUD/BottomBar/GameOverActions/RestartButton

# Core Step 1 Game State
var _phase: Phase = Phase.ANTE
var _round_num: int = 1
var _rounds_cleared: int = 0
var _total_fingers_won: int = 0

var _wins_needed: int = 2
var _ante_required: int = 1
var _round_quota: int = 3

var _player_score: int = 0
var _enemy_score: int = 0
var _jar_count: int = 0
var _anted_this_round: int = 0
var _round_cleared_flag: bool = false
var _last_match_won: bool = false

var _table_ante_nodes: Array[Node3D] = []
var _screen_flash_amount: float = 0.0
var _screen_flash_color: Color = Color(0.95, 0.15, 0.12)
var _impact_light_energy: float = 0.0
var _callout_fade_tween: Tween = null


func _ready() -> void:
	randomize()
	PSXMaterialHelper.apply_psx_materials(desk_root, "desk", Color(0.95, 0.92, 0.88, 1.0), 0.35)

	ante_button.pressed.connect(_on_ante_pressed)
	rock_button.pressed.connect(func(): _on_throw_selected(ThrowChoice.ROCK))
	paper_button.pressed.connect(func(): _on_throw_selected(ThrowChoice.PAPER))
	scissors_button.pressed.connect(func(): _on_throw_selected(ThrowChoice.SCISSORS))
	reattach_button.pressed.connect(_on_reattach_pressed)
	continue_button.pressed.connect(_on_continue_pressed)
	restart_button.pressed.connect(_start_new_run)

	_start_new_run()


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	if _screen_flash_amount > 0.001:
		_screen_flash_amount = maxf(_screen_flash_amount - delta * 3.8, 0.0)
		var mat := subviewport_container.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("screen_flash_color", Vector3(_screen_flash_color.r, _screen_flash_color.g, _screen_flash_color.b))
			mat.set_shader_parameter("screen_flash_amount", _screen_flash_amount)

	if _impact_light_energy > 0.01:
		_impact_light_energy = maxf(_impact_light_energy - delta * 18.0, 0.0)
		impact_light.light_energy = _impact_light_energy


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return

	match _phase:
		Phase.ANTE:
			if key.keycode == KEY_SPACE or key.keycode == KEY_ENTER:
				_on_ante_pressed()
		Phase.CHOOSE:
			if key.keycode == KEY_1 or key.keycode == KEY_Q:
				_on_throw_selected(ThrowChoice.ROCK)
			elif key.keycode == KEY_2 or key.keycode == KEY_W:
				_on_throw_selected(ThrowChoice.PAPER)
			elif key.keycode == KEY_3 or key.keycode == KEY_E:
				_on_throw_selected(ThrowChoice.SCISSORS)
		Phase.BETWEEN_ROUNDS:
			if key.keycode == KEY_R:
				_on_reattach_pressed()
			elif key.keycode == KEY_SPACE or key.keycode == KEY_ENTER:
				_on_continue_pressed()
		Phase.GAME_OVER:
			if key.keycode == KEY_SPACE or key.keycode == KEY_ENTER:
				_start_new_run()


# ---------------------------------------------------------------------------
# Run & Round Setup
# ---------------------------------------------------------------------------

func _start_new_run() -> void:
	Engine.time_scale = 1.0
	_round_num = 1
	_rounds_cleared = 0
	_total_fingers_won = 0
	_jar_count = 0
	_anted_this_round = 0
	_round_cleared_flag = false
	_last_match_won = false

	_clear_table_ante_meshes()
	finger_jar.clear_jar()
	player_hand.restore_all_fingers()
	enemy_hand.restore_all_fingers()
	player_hand.set_pose(player_hand.Pose.IDLE)
	enemy_hand.set_pose(enemy_hand.Pose.IDLE)
	camera_rig.reset_focus()

	_setup_round(_round_num)


func _setup_round(round_number: int) -> void:
	_round_num = round_number
	_wins_needed = 2 if _round_num <= 2 else 3
	_ante_required = mini(_round_num, 5)
	_round_quota = _get_quota_for_round(_round_num)
	_player_score = 0
	_enemy_score = 0
	_anted_this_round = 0
	_round_cleared_flag = false
	_last_match_won = false

	_clear_table_ante_meshes()
	player_hand.set_pose(player_hand.Pose.IDLE)
	enemy_hand.set_pose(enemy_hand.Pose.IDLE)
	camera_rig.reset_focus()

	# Check if player has any fingers left at all
	var total_available: int = player_hand.get_attached_count() + _jar_count
	if total_available <= 0:
		_enter_game_over()
		return

	_phase = Phase.ANTE
	_update_ui()
	var bo_text := "BEST OF %d" % (_wins_needed * 2 - 1)
	_show_callout("ROUND %d" % _round_num, "%s  •  ANTE %d  •  QUOTA %d" % [bo_text, _ante_required, _round_quota], Color(0.96, 0.88, 0.72), 1.9)


func _get_quota_for_round(r: int) -> int:
	match r:
		1:
			return 3
		2:
			return 5
		3:
			return 8
		4:
			return 11
		_:
			return 11 + (r - 4) * 3


# ---------------------------------------------------------------------------
# Phase 1: Ante Fingers onto the Desk
# ---------------------------------------------------------------------------

func _on_ante_pressed() -> void:
	if _phase != Phase.ANTE:
		return

	var total_available: int = player_hand.get_attached_count() + _jar_count
	if total_available <= 0:
		_enter_game_over()
		return

	_phase = Phase.RESOLVING
	_update_ui()

	var to_pay := mini(_ante_required, total_available)
	_anted_this_round = 0

	camera_rig.set_focus_look(Vector3(-4.0, 0.0, 0.0), -2.0)

	for i in range(to_pay):
		var spawn_from := player_hand.global_position + Vector3(0.0, 0.05, -0.04)
		if player_hand.get_attached_count() > 0:
			var res: Dictionary = player_hand.sever_next_finger()
			if res.get("severed", false):
				spawn_from = res["world_pos"]
		elif _jar_count > 0:
			_jar_count -= 1
			finger_jar.pop_one_finger()
			spawn_from = finger_jar.global_position + Vector3(0.0, 0.22, 0.0)

		_anted_this_round += 1
		_spawn_table_ante_finger(spawn_from, i, to_pay)
		camera_rig.add_trauma(0.32)
		lamp_rig.add_impulse(0.65)
		_trigger_screen_flash(Color(0.88, 0.14, 0.12), 0.45)
		_update_ui()
		await get_tree().create_timer(0.19).timeout

	await get_tree().create_timer(0.22).timeout
	camera_rig.reset_focus()
	_phase = Phase.CHOOSE
	_update_ui()
	_show_callout("MAKE YOUR THROW", "", Color(0.95, 0.90, 0.80), 0.85)


func _spawn_table_ante_finger(from_world: Vector3, slot_index: int, total_slots: int) -> void:
	var inst := SEVERED_FINGER_MODEL.instantiate() as Node3D
	table_ante_holder.add_child(inst)
	PSXMaterialHelper.apply_psx_materials(inst, "severed_finger", Color(0.95, 0.88, 0.84, 1.0), 0.5)

	inst.global_position = from_world
	inst.rotation = Vector3(randf_range(-0.3, 0.3), randf_range(0.0, TAU), randf_range(-0.2, 0.2))

	# Line up neatly on the chopping block center of the wooden desk
	var spread := 0.048
	var offset_x := (float(slot_index) - float(total_slots - 1) * 0.5) * spread + randf_range(-0.008, 0.008)
	var target_pos := Vector3(offset_x, 0.013, 0.055 + randf_range(-0.018, 0.018))
	var target_rot := Vector3(0.0, randf_range(-0.55, 0.55) + (PI * 0.5 if slot_index % 2 == 0 else -PI * 0.5), randf_range(-0.08, 0.08))

	var mid_pos := from_world.lerp(target_pos, 0.5) + Vector3(0.0, 0.11, 0.0)
	var tw := create_tween()
	tw.tween_property(inst, "global_position", mid_pos, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(inst, "rotation", target_rot, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(inst, "global_position", target_pos, 0.12).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

	_table_ante_nodes.append(inst)


func _clear_table_ante_meshes() -> void:
	for n in _table_ante_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_table_ante_nodes.clear()


# ---------------------------------------------------------------------------
# Phase 2 & 3: Crunchy RPS Throw, 3-Beat Pump, Hit-Stop & Finger Jar Physics
# ---------------------------------------------------------------------------

func _on_throw_selected(player_choice: ThrowChoice) -> void:
	if _phase != Phase.CHOOSE:
		return
	_phase = Phase.RESOLVING
	_update_ui()

	var enemy_choice: ThrowChoice = (randi() % 3) as ThrowChoice

	# Slight camera lean-in during tension pump
	camera_rig.set_focus_look(Vector3(-2.2, 0.0, 0.0), -3.2)

	# 3-beat rhythmic table pump ("1... 2... 3...")
	var beat_labels := ["1", "2", "3"]
	for beat in range(3):
		player_hand.play_pump_beat(beat)
		enemy_hand.play_pump_beat(beat)
		_show_callout(beat_labels[beat], "", Color(0.95, 0.88, 0.72), 0.24)
		await get_tree().create_timer(0.135 - float(beat) * 0.012).timeout

		player_hand.play_pump_slam(beat)
		enemy_hand.play_pump_slam(beat)
		camera_rig.add_trauma(0.18 + float(beat) * 0.07)
		lamp_rig.add_impulse(0.45 + float(beat) * 0.2)
		await get_tree().create_timer(0.115 - float(beat) * 0.01).timeout

	# Simultaneous THROW REVEAL!
	player_hand.play_throw(int(player_choice))
	enemy_hand.play_throw(int(enemy_choice))
	camera_rig.add_trauma(0.55)
	lamp_rig.add_impulse(1.1)

	var outcome := _evaluate_rps(player_choice, enemy_choice)
	var detail_str := "%s  VS  %s" % [CHOICE_NAMES[int(player_choice)], CHOICE_NAMES[int(enemy_choice)]]

	# Crisp hit-stop freeze frame + directional impact flash!
	if outcome == 1:
		_pulse_impact_light(Color(1.0, 0.86, 0.42), 4.2)
		_trigger_screen_flash(Color(1.0, 0.84, 0.40), 0.42)
	elif outcome == -1:
		_pulse_impact_light(Color(1.0, 0.16, 0.14), 4.6)
		_trigger_screen_flash(Color(0.96, 0.12, 0.12), 0.65)
	else:
		_pulse_impact_light(Color(0.85, 0.88, 0.92), 2.5)
		_trigger_screen_flash(Color(0.85, 0.85, 0.90), 0.25)

	await _do_hit_stop(0.072)

	# Post-impact reactions & physical finger jar drops!
	if outcome == 1:
		_player_score += 1
		_jar_count += 1
		_total_fingers_won += 1
		player_hand.play_win_punch()
		enemy_hand.play_hit_recoil()
		camera_rig.add_trauma(0.45)

		# Glance subtly toward the Finger Jar as the severed finger drops in!
		camera_rig.set_focus_look(Vector3(-3.0, 7.5, 0.0), -1.8)
		finger_jar.drop_finger(0.06)
		_show_callout("WIN  +1 FINGER", detail_str, Color(0.45, 0.98, 0.68), 1.05)

	elif outcome == -1:
		_enemy_score += 1
		player_hand.play_hit_recoil()
		enemy_hand.play_win_punch()
		camera_rig.add_trauma(0.68)
		_show_callout("CLASH LOST", detail_str, Color(1.0, 0.32, 0.36), 1.05)

	else:
		player_hand.trigger_flash(Color(0.9, 0.9, 0.95), 0.35)
		enemy_hand.trigger_flash(Color(0.9, 0.9, 0.95), 0.35)
		camera_rig.add_trauma(0.32)
		_show_callout("DRAW", detail_str, Color(0.90, 0.86, 0.78), 0.85)

	_update_ui()
	await get_tree().create_timer(0.88).timeout

	# Check match resolution (Best-of-3 / Best-of-5)
	if _player_score >= _wins_needed:
		await _resolve_match_win()
	elif _enemy_score >= _wins_needed:
		await _resolve_match_loss()
	else:
		player_hand.set_pose(player_hand.Pose.IDLE)
		enemy_hand.set_pose(enemy_hand.Pose.IDLE)
		camera_rig.reset_focus()
		_phase = Phase.CHOOSE
		_update_ui()


func _evaluate_rps(p: ThrowChoice, e: ThrowChoice) -> int:
	if p == e:
		return 0
	if (p == ThrowChoice.ROCK and e == ThrowChoice.SCISSORS) \
	or (p == ThrowChoice.PAPER and e == ThrowChoice.ROCK) \
	or (p == ThrowChoice.SCISSORS and e == ThrowChoice.PAPER):
		return 1
	return -1


func _do_hit_stop(real_seconds: float) -> void:
	Engine.time_scale = 0.05
	await get_tree().create_timer(real_seconds, true, false, true).timeout
	Engine.time_scale = 1.0


# ---------------------------------------------------------------------------
# Match End -> Jar Payout / Enemy Sweep -> Between Rounds (Reattach)
# ---------------------------------------------------------------------------

func _resolve_match_win() -> void:
	_last_match_won = true
	camera_rig.set_focus_look(Vector3(-3.5, 9.5, 0.0), -2.2)

	# Reclaim anted fingers from the desk + 1 bonus trophy finger into the Finger Jar!
	var reclaim_count := _anted_this_round
	var bonus_trophy := 1
	var total_drop := reclaim_count + bonus_trophy

	_show_callout("MATCH WON!", "+%d TO THE JAR" % total_drop, Color(1.0, 0.86, 0.42), 1.45)

	# Animate table ante fingers hopping off the wood into the jar
	var idx := 0
	for ante_node in _table_ante_nodes:
		if is_instance_valid(ante_node):
			var target := finger_jar.global_position + Vector3(0.0, 0.28, 0.0)
			var tw := create_tween()
			tw.tween_property(ante_node, "global_position", target, 0.22).set_delay(float(idx) * 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.parallel().tween_property(ante_node, "scale", Vector3.ONE * 0.1, 0.22).set_delay(float(idx) * 0.12)
			tw.tween_callback(ante_node.queue_free)
		idx += 1
	_table_ante_nodes.clear()

	for i in range(total_drop):
		_jar_count += 1
		_total_fingers_won += 1
		finger_jar.drop_finger(0.14 + float(i) * 0.14)
		camera_rig.add_trauma(0.16)
		_update_ui()

	await get_tree().create_timer(0.35 + float(total_drop) * 0.15).timeout

	if _jar_count >= _round_quota:
		_round_cleared_flag = true
		_rounds_cleared += 1
		_show_callout("QUOTA CLEARED", "REATTACH FINGERS OR ADVANCE", Color(0.45, 0.98, 0.68), 1.6)
	else:
		_round_cleared_flag = false
		_show_callout("NEED %d IN JAR" % _round_quota, "PLAY AGAIN TO CLEAR QUOTA", Color(1.0, 0.82, 0.42), 1.6)

	_enter_between_rounds()


func _resolve_match_loss() -> void:
	_last_match_won = false
	_round_cleared_flag = false
	camera_rig.reset_focus()

	enemy_hand.play_sweep_steal()
	camera_rig.add_trauma(0.75)
	lamp_rig.add_impulse(1.3)
	_trigger_screen_flash(Color(0.92, 0.10, 0.12), 0.72)
	_show_callout("ANTE LOST", "THE DEALER TAKES YOUR FINGERS", Color(1.0, 0.30, 0.34), 1.45)

	# Sweep the table ante fingers across the desk into the darkness!
	for ante_node in _table_ante_nodes:
		if is_instance_valid(ante_node):
			var sweep_target := ante_node.global_position + Vector3(randf_range(-0.18, 0.18), 0.02, -0.58)
			var tw := create_tween()
			tw.tween_property(ante_node, "global_position", sweep_target, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.parallel().tween_property(ante_node, "rotation:y", ante_node.rotation.y + randf_range(-5.0, 5.0), 0.32)
			tw.tween_callback(ante_node.queue_free)
	_table_ante_nodes.clear()

	await get_tree().create_timer(1.15).timeout

	if player_hand.get_attached_count() + _jar_count <= 0:
		_enter_game_over()
	else:
		_enter_between_rounds()


func _enter_between_rounds() -> void:
	_phase = Phase.BETWEEN_ROUNDS
	enemy_hand.set_pose(enemy_hand.Pose.IDLE)
	# Tilt player hand nicely into the spotlight so missing fingers / reattaching feel super tactile!
	player_hand.set_pose(player_hand.Pose.INSPECT)
	camera_rig.set_focus_look(Vector3(-7.0, 3.0, 0.0), -2.5)
	_update_ui()


func _on_reattach_pressed() -> void:
	if _phase != Phase.BETWEEN_ROUNDS:
		return
	if player_hand.get_missing_count() <= 0 or _jar_count <= 0:
		return

	_jar_count -= 1
	finger_jar.pop_one_finger()
	var res: Dictionary = player_hand.reattach_finger()
	if res.get("reattached", false):
		camera_rig.add_trauma(0.28)
		lamp_rig.add_impulse(0.42)
		_pulse_impact_light(Color(1.0, 0.88, 0.62), 2.2)
		_show_callout("REATTACHED " + String(res["name"]).to_upper(), "%d / 5 ON HAND" % player_hand.get_attached_count(), Color(0.98, 0.90, 0.68), 0.85)
	_update_ui()


func _on_continue_pressed() -> void:
	if _phase != Phase.BETWEEN_ROUNDS:
		return
	if _round_cleared_flag:
		_setup_round(_round_num + 1)
	else:
		_setup_round(_round_num)


func _enter_game_over() -> void:
	_phase = Phase.GAME_OVER
	player_hand.set_pose(player_hand.Pose.INSPECT)
	enemy_hand.set_pose(enemy_hand.Pose.IDLE)
	camera_rig.set_focus_look(Vector3(-8.0, 0.0, 0.0), 4.0)
	_trigger_screen_flash(Color(0.85, 0.08, 0.10), 0.85)
	_update_ui()
	_show_callout("CHOPPED.", "ROUNDS CLEARED: %d   •   FINGERS WON: %d" % [_rounds_cleared, _total_fingers_won], Color(1.0, 0.28, 0.32), 0.0)


# ---------------------------------------------------------------------------
# Minimal HUD & Visual Feedback Helpers
# ---------------------------------------------------------------------------

func _update_ui() -> void:
	var bo_num := _wins_needed * 2 - 1
	round_label.text = "ROUND %d  •  BO%d" % [_round_num, bo_num]
	score_label.text = "YOU %s   VS   %s FOE" % [_format_pips(_player_score, _wins_needed), _format_pips(_enemy_score, _wins_needed)]

	var quota_met := _jar_count >= _round_quota
	jar_label.text = "JAR %d / %d  •  HAND %d/5" % [_jar_count, _round_quota, player_hand.get_attached_count()]
	jar_label.modulate = Color(0.45, 0.98, 0.68) if quota_met else Color(0.96, 0.88, 0.72)

	ante_panel.visible = (_phase == Phase.ANTE)
	rps_panel.visible = (_phase == Phase.CHOOSE)
	between_panel.visible = (_phase == Phase.BETWEEN_ROUNDS)
	gameover_panel.visible = (_phase == Phase.GAME_OVER)

	if _phase == Phase.ANTE:
		var total_avail: int = player_hand.get_attached_count() + _jar_count
		var pay := mini(_ante_required, total_avail)
		var plural := "FINGER" if pay == 1 else "FINGERS"
		ante_button.text = "[SPACE] ANTE %d %s" % [pay, plural]

	elif _phase == Phase.BETWEEN_ROUNDS:
		var missing: int = player_hand.get_missing_count()
		reattach_button.visible = (missing > 0)
		reattach_button.disabled = (_jar_count <= 0)
		if missing > 0:
			reattach_button.text = "[R] REATTACH FINGER (%d/5)" % player_hand.get_attached_count()

		if _round_cleared_flag:
			var next_ante := mini(_round_num + 1, 5)
			continue_button.text = "[SPACE] ROUND %d (ANTE %d)" % [_round_num + 1, next_ante]
		else:
			continue_button.text = "[SPACE] PLAY ROUND %d AGAIN" % _round_num


func _format_pips(filled: int, total: int) -> String:
	var s := ""
	for i in range(total):
		if i > 0:
			s += " "
		s += "[*]" if i < filled else "[ ]"
	return s


func _show_callout(title: String, subtitle: String, color: Color, hold_seconds: float) -> void:
	if _callout_fade_tween != null and _callout_fade_tween.is_valid():
		_callout_fade_tween.kill()

	center_callout.text = title
	center_callout.modulate = color
	center_callout.modulate.a = 1.0
	center_callout.pivot_offset = center_callout.size * 0.5
	center_callout.scale = Vector2(1.14, 1.14)

	sub_callout.text = subtitle
	sub_callout.visible = (subtitle != "")
	sub_callout.modulate = Color(0.92, 0.88, 0.82, 0.92)

	_callout_fade_tween = create_tween()
	_callout_fade_tween.tween_property(center_callout, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if hold_seconds > 0.0:
		_callout_fade_tween.tween_interval(hold_seconds)
		_callout_fade_tween.tween_property(center_callout, "modulate:a", 0.0, 0.25)
		_callout_fade_tween.parallel().tween_property(sub_callout, "modulate:a", 0.0, 0.25)


func _trigger_screen_flash(color: Color, amount: float) -> void:
	_screen_flash_color = color
	_screen_flash_amount = clampf(amount, 0.0, 1.0)


func _pulse_impact_light(color: Color, energy: float) -> void:
	impact_light.light_color = color
	_impact_light_energy = energy
	impact_light.light_energy = energy
