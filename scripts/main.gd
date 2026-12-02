extends Node

enum Phase {
	MAIN_MENU,
	ANTE,
	CHOOSE,
	PLAYER_CHOP_SELECT,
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
const CURSOR_FINGER_TEX := preload("res://assets/ui/cursor_finger.png")
const CURSOR_CLEAVER_TEX := preload("res://assets/ui/cursor_cleaver.png")
const CURSOR_FINGER_HOTSPOT := Vector2(4, 4)
const CURSOR_CLEAVER_HOTSPOT := Vector2(14, 34)
const SAVE_PATH := "user://chopping_block_save.json"

# 3D Scene References
@onready var audio: AudioManager = $AudioManager
@onready var dev_menu: DevMenu = $DevMenu
@onready var main_menu: MainMenu = $MainMenu
@onready var hud_layer: CanvasLayer = $HUD
@onready var subviewport_container: SubViewportContainer = $PSXViewportContainer
@onready var world_root: Node3D = $PSXViewportContainer/SubViewport/World
@onready var camera_rig: CameraRig = $PSXViewportContainer/SubViewport/World/Camera3D
@onready var lamp_rig: LampSway = $PSXViewportContainer/SubViewport/World/OverheadLamp
@onready var overhead_spot: SpotLight3D = $PSXViewportContainer/SubViewport/World/OverheadLamp/OverheadSpot
@onready var desk_root: Node3D = $PSXViewportContainer/SubViewport/World/Desk
@onready var chopping_block: Node3D = $PSXViewportContainer/SubViewport/World/ChoppingBlock
@onready var player_left_hand: HandController = $PSXViewportContainer/SubViewport/World/PlayerLeftHand
@onready var player_right_hand: HandController = $PSXViewportContainer/SubViewport/World/PlayerRightHand
@onready var enemy_left_hand: HandController = $PSXViewportContainer/SubViewport/World/EnemyLeftHand
@onready var enemy_right_hand: HandController = $PSXViewportContainer/SubViewport/World/EnemyRightHand
@onready var cleaver_rig: CleaverRig = $PSXViewportContainer/SubViewport/World/CleaverRig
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

@onready var chop_panel: HBoxContainer = $HUD/BottomBar/ChopActions
@onready var chop_prev_button: Button = $HUD/BottomBar/ChopActions/PrevFingerButton
@onready var chop_confirm_button: Button = $HUD/BottomBar/ChopActions/ConfirmChopButton
@onready var chop_next_button: Button = $HUD/BottomBar/ChopActions/NextFingerButton

@onready var between_panel: HBoxContainer = $HUD/BottomBar/BetweenActions
@onready var reattach_button: Button = $HUD/BottomBar/BetweenActions/ReattachButton
@onready var continue_button: Button = $HUD/BottomBar/BetweenActions/ContinueButton

@onready var gameover_panel: HBoxContainer = $HUD/BottomBar/GameOverActions
@onready var restart_button: Button = $HUD/BottomBar/GameOverActions/RestartButton

# Core Game State
var _phase: Phase = Phase.MAIN_MENU
var _paused_phase: Phase = Phase.ANTE
var _has_active_run: bool = false
var _menu_boot_silent: bool = true
var _round_num: int = 1
var _rounds_cleared: int = 0
var _total_fingers_won: int = 0

var _wins_needed: int = 2
var _ante_required: int = 1
var _ante_total_to_pay: int = 0
var _ante_remaining: int = 0
var _round_quota: int = 3

var _player_score: int = 0
var _enemy_score: int = 0
var _jar_count: int = 0
var _anted_this_round: int = 0
var _round_cleared_flag: bool = false

# Interactive Finger Selection State (when Player cuts their OWN Left Hand for Ante)
var _chop_candidates: Array[String] = []
var _chop_selected_idx: int = 0

var _table_ante_nodes: Array[Node3D] = []
var _screen_flash_amount: float = 0.0
var _screen_flash_color: Color = Color(0.95, 0.15, 0.12)
var _impact_light_energy: float = 0.0
var _callout_fade_tween: Tween = null
var _active_cursor_mode: int = -1
var _cursor_finger_tex: Texture2D = null
var _cursor_cleaver_tex: Texture2D = null
var _blood_splatter_holder: Node3D = null
var _menu_mouse_in_hand_circle: bool = false
var _menu_chopping: bool = false
var _menu_cached_left_severed: Array[String] = []


func _ready() -> void:
	randomize()
	PSXMaterialHelper.apply_psx_materials(desk_root, "desk", Color(0.96, 0.94, 0.90, 1.0), 0.0)
	PSXMaterialHelper.apply_psx_materials(chopping_block, "chopping_block", Color.WHITE, 0.0)

	_blood_splatter_holder = Node3D.new()
	_blood_splatter_holder.name = "BloodSplatters"
	world_root.add_child(_blood_splatter_holder)

	ante_button.pressed.connect(_on_ante_pressed)
	rock_button.pressed.connect(func(): _on_throw_selected(ThrowChoice.ROCK))
	paper_button.pressed.connect(func(): _on_throw_selected(ThrowChoice.PAPER))
	scissors_button.pressed.connect(func(): _on_throw_selected(ThrowChoice.SCISSORS))
	chop_prev_button.pressed.connect(func(): _cycle_chop_selection(-1))
	chop_next_button.pressed.connect(func(): _cycle_chop_selection(1))
	chop_confirm_button.pressed.connect(_on_confirm_player_chop)
	reattach_button.pressed.connect(_on_reattach_pressed)
	continue_button.pressed.connect(_on_continue_pressed)
	restart_button.pressed.connect(_start_new_run)

	dev_menu.setup(subviewport_container, world_root, camera_rig, lamp_rig, overhead_spot, cleaver_rig, audio)
	dev_menu.request_test_player_chop.connect(_dev_trigger_player_chop)
	dev_menu.request_test_enemy_chop.connect(_dev_trigger_enemy_chop)
	dev_menu.request_drop_jar_finger.connect(_dev_drop_jar_finger)
	dev_menu.request_restore_fingers.connect(_dev_restore_all_fingers)

	main_menu.setup(audio, subviewport_container, camera_rig)
	main_menu.selection_changed.connect(_on_menu_selection_changed)
	main_menu.option_confirmed.connect(_on_menu_option_confirmed)
	main_menu.modal_closed.connect(_on_menu_modal_closed)

	_cursor_finger_tex = _prepare_cursor_texture(CURSOR_FINGER_TEX)
	_cursor_cleaver_tex = _prepare_cursor_texture(CURSOR_CLEAVER_TEX)
	_update_cursor()
	_enter_main_menu(true)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	_update_cursor()

	if _screen_flash_amount > 0.001:
		_screen_flash_amount = maxf(_screen_flash_amount - delta * 3.8, 0.0)
		var mat := subviewport_container.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("screen_flash_color", Vector3(_screen_flash_color.r, _screen_flash_color.g, _screen_flash_color.b))
			mat.set_shader_parameter("screen_flash_amount", _screen_flash_amount)

	if _impact_light_energy > 0.01:
		_impact_light_energy = maxf(_impact_light_energy - delta * 18.0, 0.0)
		impact_light.light_energy = _impact_light_energy


func _prepare_cursor_texture(src: Texture2D) -> Texture2D:
	if src == null:
		return null
	var img := src.get_image()
	if img == null:
		return src
	if img.is_compressed():
		img.decompress()
	return ImageTexture.create_from_image(img)


func _update_cursor() -> void:
	var want_cleaver_play := (_phase == Phase.PLAYER_CHOP_SELECT) and (dev_menu == null or not dev_menu.is_menu_open())
	var want_cleaver_menu := (_phase == Phase.MAIN_MENU) and _menu_mouse_in_hand_circle and not _menu_chopping and (main_menu == null or not main_menu.is_modal_open())
	var want_cleaver := want_cleaver_play or want_cleaver_menu
	var mode := 1 if want_cleaver else 0
	if mode == _active_cursor_mode:
		return
	_active_cursor_mode = mode
	var tex: Texture2D = _cursor_cleaver_tex if want_cleaver else _cursor_finger_tex
	var hotspot: Vector2 = CURSOR_CLEAVER_HOTSPOT if want_cleaver else CURSOR_FINGER_HOTSPOT
	if tex != null:
		Input.set_custom_mouse_cursor(tex, Input.CURSOR_ARROW, hotspot)
		Input.set_custom_mouse_cursor(tex, Input.CURSOR_POINTING_HAND, hotspot)


func _window_to_subviewport(window_pos: Vector2) -> Dictionary:
	var sv := subviewport_container.get_child(0) as SubViewport
	if sv == null or subviewport_container.size.x <= 0.0 or subviewport_container.size.y <= 0.0:
		return {"valid": false, "pos": Vector2.ZERO, "size": Vector2.ZERO}
	var local_pos := window_pos - subviewport_container.global_position
	var sv_pos := Vector2(
		local_pos.x * (float(sv.size.x) / subviewport_container.size.x),
		local_pos.y * (float(sv.size.y) / subviewport_container.size.y)
	)
	return {"valid": true, "pos": sv_pos, "size": Vector2(sv.size)}


func _pick_finger_under_mouse(window_pos: Vector2) -> int:
	if _chop_candidates.is_empty():
		return -1
	var sv_info := _window_to_subviewport(window_pos)
	if not sv_info["valid"]:
		return -1
	var sv_pos: Vector2 = sv_info["pos"]
	var sv_size: Vector2 = sv_info["size"]
	var best_idx := -1
	var best_dist := sv_size.x * 0.065
	for i in range(_chop_candidates.size()):
		var wpos := player_left_hand.get_finger_chop_world_pos(_chop_candidates[i])
		if camera_rig.is_position_behind(wpos):
			continue
		var screen_pt := camera_rig.unproject_position(wpos)
		var d := sv_pos.distance_to(screen_pt)
		if d < best_dist:
			best_dist = d
			best_idx = i
	return best_idx


func _is_mouse_in_menu_hand_circle(window_pos: Vector2) -> bool:
	var sv_info := _window_to_subviewport(window_pos)
	if not sv_info["valid"]:
		return false
	var sv_pos: Vector2 = sv_info["pos"]
	var sv_size: Vector2 = sv_info["size"]
	var hand_center_world := player_left_hand.global_position + Vector3(0.0, 0.015, -0.055)
	if camera_rig.is_position_behind(hand_center_world):
		return false
	var hand_center_sv := camera_rig.unproject_position(hand_center_world)
	var circle_radius := sv_size.y * 0.37
	return sv_pos.distance_to(hand_center_sv) <= circle_radius


func _pick_menu_finger_under_mouse(window_pos: Vector2) -> int:
	var sv_info := _window_to_subviewport(window_pos)
	if not sv_info["valid"]:
		return -1
	var sv_pos: Vector2 = sv_info["pos"]
	var sv_size: Vector2 = sv_info["size"]
	var best_idx := -1
	var best_dist := sv_size.x * 0.08
	for i in range(HandController.FINGER_ORDER.size()):
		var fname := HandController.FINGER_ORDER[i]
		var wpos := player_left_hand.get_finger_chop_world_pos(fname)
		if camera_rig.is_position_behind(wpos):
			continue
		var screen_pt := camera_rig.unproject_position(wpos)
		var d := sv_pos.distance_to(screen_pt)
		if d < best_dist:
			best_dist = d
			best_idx = i
	return best_idx


func _unhandled_input(event: InputEvent) -> void:
	if dev_menu.is_typing_notes():
		return

	# Main Menu Easter Egg: circular hitbox around Left Hand switches to Cleaver cursor,
	# hovering each finger scrolls the menu, and clicking chops that finger to confirm!
	if _phase == Phase.MAIN_MENU:
		if event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			var in_circle := (not _menu_chopping and not main_menu.is_modal_open() and _is_mouse_in_menu_hand_circle(mm.position))
			_menu_mouse_in_hand_circle = in_circle
			if in_circle:
				var hovered := _pick_menu_finger_under_mouse(mm.position)
				if hovered >= 0:
					main_menu.select_from_hand_hover(hovered)
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not _menu_chopping and not main_menu.is_modal_open():
				if _is_mouse_in_menu_hand_circle(mb.position):
					var clicked := _pick_menu_finger_under_mouse(mb.position)
					main_menu.activate_from_hand_click(clicked if clicked >= 0 else main_menu.get_selected_index())
			return

	# Allow hovering and clicking fingers directly with the Cleaver cursor during Ante self-chop selection
	if _phase == Phase.PLAYER_CHOP_SELECT and not dev_menu.is_menu_open():
		if event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			var hovered := _pick_finger_under_mouse(mm.position)
			if hovered >= 0 and hovered != _chop_selected_idx:
				_chop_selected_idx = hovered
				_apply_chop_highlight()
				audio.play_finger_select_tick()
				_update_ui()
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				var clicked := _pick_finger_under_mouse(mb.position)
				if clicked >= 0:
					if clicked != _chop_selected_idx:
						_chop_selected_idx = clicked
						_apply_chop_highlight()
						_update_ui()
					_on_confirm_player_chop()
			return

	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode == KEY_M:
		audio.toggle_mute()
		return
	if key.keycode == KEY_ESCAPE and _phase != Phase.MAIN_MENU and _phase != Phase.RESOLVING:
		_enter_main_menu(false)
		return

	match _phase:
		Phase.MAIN_MENU:
			return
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
		Phase.PLAYER_CHOP_SELECT:
			if key.keycode == KEY_A or key.keycode == KEY_LEFT:
				_cycle_chop_selection(-1)
			elif key.keycode == KEY_D or key.keycode == KEY_RIGHT:
				_cycle_chop_selection(1)
			elif key.keycode == KEY_SPACE or key.keycode == KEY_ENTER:
				_on_confirm_player_chop()
		Phase.BETWEEN_ROUNDS:
			if key.keycode == KEY_R:
				_on_reattach_pressed()
			elif key.keycode == KEY_SPACE or key.keycode == KEY_ENTER:
				_on_continue_pressed()
		Phase.GAME_OVER:
			if key.keycode == KEY_SPACE or key.keycode == KEY_ENTER:
				_start_new_run()


# ---------------------------------------------------------------------------
# Main Menu Staging, Finger Selector Choreography & Save/Continue Persistence
# ---------------------------------------------------------------------------

func _enter_main_menu(instant: bool = false) -> void:
	if _has_active_run and _phase != Phase.MAIN_MENU and _phase != Phase.GAME_OVER:
		_paused_phase = _phase if _phase != Phase.RESOLVING else Phase.ANTE
		_save_run_state()

	_phase = Phase.MAIN_MENU
	_menu_chopping = false
	_menu_mouse_in_hand_circle = false
	hud_layer.visible = false
	if dev_menu != null:
		if dev_menu.is_menu_open():
			dev_menu.toggle_menu()
		dev_menu.visible = false

	# Keep the top-down right-side Left Hand composition pure & unobstructed (hide lamp cage, keep spotlight!)
	enemy_left_hand.visible = false
	enemy_right_hand.visible = false
	player_right_hand.visible = false
	cleaver_rig.visible = false
	cleaver_rig.snap_to_rest()
	finger_jar.visible = false
	table_ante_holder.visible = false
	if _blood_splatter_holder != null:
		_blood_splatter_holder.visible = false
	var lamp_mesh := lamp_rig.get_node_or_null("LampModel") as Node3D
	if lamp_mesh != null:
		lamp_mesh.visible = false
	var lamp_cone := lamp_rig.get_node_or_null("VolumetricLightCone") as Node3D
	if lamp_cone != null:
		lamp_cone.visible = false

	# Cache active run's severed fingers and show all 5 fingers intact on YOUR LEFT HAND for menu choreography
	_menu_cached_left_severed = player_left_hand.get_severed_fingers()
	player_left_hand.restore_all_fingers()
	player_left_hand.visible = true
	player_left_hand.detach_from_socket()
	player_left_hand.clear_finger_highlight()
	var menu_hand_pos := Vector3(0.088, 0.048, 0.055)
	var menu_hand_rot := Vector3(0.0, deg_to_rad(8.0), 0.0)
	if instant:
		player_left_hand.snap_to_world_transform(menu_hand_pos, menu_hand_rot)
	else:
		player_left_hand.move_to_world_transform(menu_hand_pos, menu_hand_rot)
	player_left_hand.set_pose(HandController.Pose.MENU_DISPLAY)

	camera_rig.set_menu_mode(true, instant)
	_menu_boot_silent = instant
	var can_continue := _has_active_run or FileAccess.file_exists(SAVE_PATH)
	var start_idx := 1 if (_has_active_run and _paused_phase != Phase.GAME_OVER) else 0
	main_menu.show_menu(can_continue, start_idx)
	_menu_boot_silent = false


func _leave_main_menu_to_table() -> void:
	_menu_chopping = false
	_menu_mouse_in_hand_circle = false
	main_menu.hide_menu()
	hud_layer.visible = true
	if dev_menu != null:
		dev_menu.visible = true

	enemy_left_hand.visible = true
	enemy_right_hand.visible = true
	player_left_hand.visible = true
	player_right_hand.visible = true
	cleaver_rig.visible = true
	cleaver_rig.snap_to_rest()
	finger_jar.visible = true
	table_ante_holder.visible = true
	if _blood_splatter_holder != null:
		_blood_splatter_holder.visible = true
	var lamp_mesh := lamp_rig.get_node_or_null("LampModel") as Node3D
	if lamp_mesh != null:
		lamp_mesh.visible = true
	var lamp_cone := lamp_rig.get_node_or_null("VolumetricLightCone") as Node3D
	if lamp_cone != null:
		lamp_cone.visible = true

	player_left_hand.clear_menu_finger()
	camera_rig.set_menu_mode(false, false)


func _on_menu_selection_changed(idx: int) -> void:
	if _phase != Phase.MAIN_MENU or _menu_chopping:
		return
	# Move Thumb -> Index -> Middle -> Ring -> Pinky on YOUR LEFT HAND in sync with menu selector!
	player_left_hand.trigger_menu_finger(idx)
	if not _menu_boot_silent:
		audio.play_finger_select_tick()


func _on_menu_option_confirmed(item_id: String, finger_idx: int) -> void:
	if _phase != Phase.MAIN_MENU or _menu_chopping:
		return
	_menu_chopping = true
	_menu_mouse_in_hand_circle = false
	main_menu.set_input_locked(true)

	# Chop the selected finger on YOUR LEFT HAND before executing the menu action!
	var fname := HandController.FINGER_ORDER[clampi(finger_idx, 0, HandController.FINGER_ORDER.size() - 1)]
	var chop_pt := player_left_hand.get_finger_chop_world_pos(fname)

	cleaver_rig.visible = true
	await cleaver_rig.play_menu_chop_slam(chop_pt)
	audio.play_finger_chop()

	var res: Dictionary = player_left_hand.sever_specific_finger(fname)
	var sever_pos: Vector3 = res.get("world_pos", chop_pt)
	if res.get("severed", false):
		BloodFX.spawn_chop_spurt(
			world_root,
			sever_pos,
			res.get("spurt_dir", Vector3(0.0, 0.2, -1.0)),
			res.get("stump_node", null),
			null
		)

	camera_rig.add_trauma(0.72)
	lamp_rig.add_impulse(1.1)
	_pulse_impact_light(Color(1.0, 0.16, 0.14), 4.2)
	_trigger_screen_flash(Color(0.95, 0.12, 0.12), 0.65)
	await _do_hit_stop(0.065)
	await get_tree().create_timer(0.36).timeout

	match item_id:
		"new_run":
			_on_menu_new_run()
		"continue":
			_on_menu_continue()
		"tutorial":
			cleaver_rig.visible = false
			cleaver_rig.snap_to_rest()
			main_menu.open_tutorial()
		"settings":
			cleaver_rig.visible = false
			cleaver_rig.snap_to_rest()
			main_menu.open_settings()
		"exit":
			_on_menu_exit()


const CARRIED_FINGER_MODEL_POS := Vector3(-0.048, -0.012, -0.118)
const GRAB_PIN_MODEL_POS := Vector3(0.0, 0.018, 0.0)
const GRAB_PIN_MODEL_ROT := Vector3(-0.10472, 0.0, -0.38397) # (-6 deg, 0, -22 deg)


func _compute_right_hand_pos_for_carried_finger(target_world_pos: Vector3, hand_rot: Vector3) -> Vector3:
	var model_basis := Basis.from_euler(GRAB_PIN_MODEL_ROT)
	var held_in_hand := GRAB_PIN_MODEL_POS + model_basis * CARRIED_FINGER_MODEL_POS
	var held_world_offset := Basis.from_euler(hand_rot).scaled(player_right_hand.scale) * held_in_hand
	return target_world_pos - held_world_offset


func _attach_carried_finger_to_right_hand(local_yaw_deg: float = -54.0) -> Node3D:
	var held := SEVERED_FINGER_MODEL.instantiate() as Node3D
	player_right_hand.model_root.add_child(held)
	PSXMaterialHelper.apply_psx_materials(held, "severed_finger", Color(0.96, 0.91, 0.86, 1.0), 0.0)
	held.scale = Vector3.ONE * 1.04
	# Pinched cleanly at the tips of Right Hand's Thumb & Index, pre-angled slightly (-28 deg) so it twists into place
	held.position = CARRIED_FINGER_MODEL_POS
	held.rotation = Vector3(deg_to_rad(6.0), deg_to_rad(local_yaw_deg), deg_to_rad(-8.0))
	return held


func _twist_carried_finger_into_stump(held: Node3D, press_pt: Vector3, fwd_dir: Vector3, base_pitch_deg: float, approach_yaw: float) -> void:
	# 1. Seat the severed base lightly against the bloody stump
	var seat_rot := Vector3(deg_to_rad(base_pitch_deg), approach_yaw, deg_to_rad(-7.0))
	var seat_pos := _compute_right_hand_pos_for_carried_finger(press_pt + fwd_dir * 0.005, seat_rot)
	player_right_hand.move_to_world_transform(seat_pos, seat_rot)
	await get_tree().create_timer(0.18).timeout

	# Soft fleshy contact tick right before twisting it home
	audio.play_finger_select_tick()

	# 2. Subtle screw-in twist: gently roll Right Hand wrist (+18 deg) while twisting the finger 28 deg along its bone axis
	var twist_rot := Vector3(deg_to_rad(base_pitch_deg - 2.0), approach_yaw, deg_to_rad(11.0))
	var twist_pos := _compute_right_hand_pos_for_carried_finger(press_pt, twist_rot)
	player_right_hand.move_to_world_transform(twist_pos, twist_rot)
	if is_instance_valid(held):
		var tw := create_tween()
		tw.tween_property(held, "rotation:z", deg_to_rad(20.0), 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await get_tree().create_timer(0.24).timeout


func _play_menu_reattach_animation() -> void:
	var fname := player_left_hand.peek_next_reattach_finger()
	if fname == "":
		_menu_chopping = false
		main_menu.set_input_locked(false)
		return

	_menu_chopping = true
	main_menu.set_input_locked(true)

	var slot: Dictionary = player_left_hand.get_finger_reattach_slot(fname)
	var mid_pos: Vector3 = slot["mid_pos"]
	var fwd_dir: Vector3 = slot["fwd_dir"]

	# Approach naturally from the right/bottom-right so neither palm nor wrist blocks the bloody stump or pinched finger
	var approach_yaw := deg_to_rad(56.0)
	var hover_rot := Vector3(deg_to_rad(-4.0), approach_yaw, deg_to_rad(-5.0))
	var start_rot := Vector3(0.0, approach_yaw, 0.0)

	var hover_finger_pt := mid_pos + fwd_dir * 0.024 + Vector3(0.0, 0.048, 0.0)
	var press_finger_pt := mid_pos + Vector3(0.0, 0.008, 0.0)
	var offscreen_pos := _compute_right_hand_pos_for_carried_finger(hover_finger_pt + Vector3(0.24, 0.07, 0.08), start_rot)
	var hover_pos := _compute_right_hand_pos_for_carried_finger(hover_finger_pt, hover_rot)

	# Align the held severed finger parallel to the exact missing digit (Thumb angles outward vs fingers!)
	var digit_world_yaw := atan2(-fwd_dir.x, -fwd_dir.z)
	var held_local_yaw_deg := rad_to_deg(digit_world_yaw - approach_yaw)

	player_right_hand.visible = true
	player_right_hand.detach_from_socket()
	player_right_hand.clear_finger_highlight()
	player_right_hand.snap_to_world_transform(offscreen_pos, start_rot)
	player_right_hand.set_pose(HandController.Pose.GRAB_PIN)

	var held := _attach_carried_finger_to_right_hand(held_local_yaw_deg)
	# Subtle off-screen jar clink as we pluck a spare finger from the jar
	audio.play_jar_drop()

	# 1. Glide in carrying the severed finger clearly pinched between thumb & index right above the bloody stump
	player_right_hand.move_to_world_transform(hover_pos, hover_rot)
	await get_tree().create_timer(0.32).timeout

	# 2. Seat against the bloody stump and subtly twist it into place
	await _twist_carried_finger_into_stump(held, press_finger_pt, fwd_dir, -10.0, approach_yaw)

	# 3. Wet fleshy snap reattach!
	if is_instance_valid(held):
		held.visible = false
		held.queue_free()
	player_left_hand.reattach_finger()
	audio.play_finger_reattach()
	camera_rig.add_trauma(0.24)
	lamp_rig.add_impulse(0.35)
	_pulse_impact_light(Color(0.96, 0.45, 0.32), 0.75)
	await get_tree().create_timer(0.16).timeout

	# 4. Release pinch and pull Right Hand smoothly back out of frame
	player_right_hand.set_pose(HandController.Pose.IDLE)
	player_right_hand.move_to_world_transform(offscreen_pos, start_rot)
	await get_tree().create_timer(0.26).timeout

	if _phase == Phase.MAIN_MENU:
		player_right_hand.visible = false
		_menu_chopping = false
		main_menu.set_input_locked(false)
		player_left_hand.trigger_menu_finger(main_menu.get_selected_index())


func _on_menu_modal_closed() -> void:
	if _phase != Phase.MAIN_MENU:
		return
	await _play_menu_reattach_animation()


func _on_menu_new_run() -> void:
	_clear_save_file()
	_menu_cached_left_severed.clear()
	_has_active_run = true
	cleaver_rig.visible = false
	cleaver_rig.snap_to_rest()
	await _play_menu_reattach_animation()
	_leave_main_menu_to_table()
	_start_new_run()
	_save_run_state()


func _on_menu_continue() -> void:
	if _has_active_run and _paused_phase != Phase.GAME_OVER:
		_leave_main_menu_to_table()
		player_left_hand.apply_severed_fingers(_menu_cached_left_severed)
		_phase = _paused_phase
		if _phase == Phase.PLAYER_CHOP_SELECT:
			player_right_hand.attach_to_socket(cleaver_rig.grip_socket)
			player_left_hand.move_to_world_transform(Vector3(0.03, 0.048, 0.145), Vector3.ZERO)
			player_left_hand.set_pose(HandController.Pose.ON_BLOCK)
			_apply_chop_highlight()
		else:
			_reset_all_hands_home()
			camera_rig.reset_focus()
		_update_ui()
		return

	if _load_run_state():
		_has_active_run = true
		_leave_main_menu_to_table()
		_setup_round(_round_num)
	else:
		cleaver_rig.visible = false
		cleaver_rig.snap_to_rest()
		await _play_menu_reattach_animation()
		main_menu.show_toast("NO SAVED RUN FOUND")


func _on_menu_exit() -> void:
	if _has_active_run and _phase != Phase.GAME_OVER:
		# Save with true active severed state rather than temporary menu chop
		player_left_hand.apply_severed_fingers(_menu_cached_left_severed)
		_save_run_state()
	if OS.has_feature("web"):
		cleaver_rig.visible = false
		cleaver_rig.snap_to_rest()
		await _play_menu_reattach_animation()
		main_menu.show_toast("CLOSE THIS BROWSER TAB TO EXIT")
		return
	get_tree().quit()


func _save_run_state() -> void:
	var data := {
		"round_num": _round_num,
		"rounds_cleared": _rounds_cleared,
		"total_fingers_won": _total_fingers_won,
		"jar_count": _jar_count,
		"player_left_severed": player_left_hand.get_severed_fingers(),
		"enemy_left_severed": enemy_left_hand.get_severed_fingers(),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()


func _load_run_state() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false
	var data := parsed as Dictionary
	_round_num = maxi(int(data.get("round_num", 1)), 1)
	_rounds_cleared = int(data.get("rounds_cleared", 0))
	_total_fingers_won = int(data.get("total_fingers_won", 0))
	_jar_count = maxi(int(data.get("jar_count", 0)), 0)

	_clear_table_ante_meshes()
	if _blood_splatter_holder != null:
		for ch in _blood_splatter_holder.get_children():
			ch.queue_free()
	finger_jar.clear_jar()
	for i in range(_jar_count):
		finger_jar.drop_finger(float(i) * 0.08)

	player_left_hand.apply_severed_fingers(data.get("player_left_severed", []))
	enemy_left_hand.apply_severed_fingers(data.get("enemy_left_severed", []))
	return true


func _clear_save_file() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


# ---------------------------------------------------------------------------
# Run & Round Setup
# ---------------------------------------------------------------------------

func _start_new_run() -> void:
	Engine.time_scale = 1.0
	_has_active_run = true
	_round_num = 1
	_rounds_cleared = 0
	_total_fingers_won = 0
	_jar_count = 0
	_anted_this_round = 0
	_round_cleared_flag = false

	_clear_table_ante_meshes()
	if _blood_splatter_holder != null:
		for ch in _blood_splatter_holder.get_children():
			ch.queue_free()
	finger_jar.clear_jar()
	cleaver_rig.return_to_rest()
	audio.stop_chop_windup()

	player_left_hand.restore_all_fingers()
	player_right_hand.restore_all_fingers()
	enemy_left_hand.restore_all_fingers()
	enemy_right_hand.restore_all_fingers()

	_reset_all_hands_home()
	camera_rig.reset_focus()
	_setup_round(_round_num)


func _reset_all_hands_home() -> void:
	player_left_hand.clear_finger_highlight()
	enemy_left_hand.clear_finger_highlight()
	player_left_hand.return_to_home()
	player_right_hand.return_to_home()
	enemy_left_hand.return_to_home()
	enemy_right_hand.return_to_home()
	player_left_hand.set_pose(HandController.Pose.REST_LEFT)
	player_right_hand.set_pose(HandController.Pose.IDLE)
	enemy_left_hand.set_pose(HandController.Pose.REST_LEFT)
	enemy_right_hand.set_pose(HandController.Pose.IDLE)


func _setup_round(round_number: int) -> void:
	_round_num = round_number
	_wins_needed = 2 if _round_num <= 2 else 3
	_ante_required = mini(_round_num, 5)
	_round_quota = _get_quota_for_round(_round_num)
	_player_score = 0
	_enemy_score = 0
	_anted_this_round = 0
	_round_cleared_flag = false

	_clear_table_ante_meshes()
	cleaver_rig.return_to_rest()
	# Fresh enemy hand each round if they're missing digits
	if enemy_left_hand.get_attached_count() < 5:
		enemy_left_hand.restore_all_fingers()
	_reset_all_hands_home()
	camera_rig.reset_focus()

	var total_available: int = player_left_hand.get_attached_count() + _jar_count
	if total_available <= 0:
		_enter_game_over()
		return

	_phase = Phase.ANTE
	_save_run_state()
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
# Phase 1: Ante — YOU Choose & Chop Your Own LEFT HAND Finger(s)!
# ---------------------------------------------------------------------------

func _on_ante_pressed() -> void:
	if _phase != Phase.ANTE:
		return

	var total_available: int = player_left_hand.get_attached_count() + _jar_count
	if total_available <= 0:
		_enter_game_over()
		return

	_phase = Phase.RESOLVING
	_update_ui()

	_ante_total_to_pay = mini(_ante_required, total_available)
	_ante_remaining = _ante_total_to_pay
	_anted_this_round = 0

	await _continue_player_ante_payment()


func _continue_player_ante_payment() -> void:
	if _ante_remaining > 0 and player_left_hand.get_attached_count() > 0:
		await _begin_player_self_chop_selection()
		return

	while _ante_remaining > 0 and _jar_count > 0:
		_jar_count -= 1
		finger_jar.pop_one_finger()
		var spawn_from := finger_jar.global_position + Vector3(0.0, 0.22, 0.0)
		_spawn_table_ante_finger(spawn_from, _anted_this_round, maxi(_ante_total_to_pay, 1))
		_anted_this_round += 1
		_ante_remaining -= 1
		camera_rig.add_trauma(0.25)
		_update_ui()
		await get_tree().create_timer(0.22).timeout

	player_right_hand.detach_from_socket()
	player_right_hand.return_to_home()
	player_right_hand.set_pose(HandController.Pose.IDLE)
	cleaver_rig.lift_after_chop()
	player_left_hand.clear_finger_highlight()
	player_left_hand.return_to_home()
	player_left_hand.set_pose(HandController.Pose.REST_LEFT)
	camera_rig.reset_focus()
	await get_tree().create_timer(0.32).timeout

	_phase = Phase.CHOOSE
	_update_ui()
	_show_callout("MAKE YOUR THROW", "RIGHT HAND RPS", Color(0.95, 0.90, 0.80), 0.9)


func _begin_player_self_chop_selection() -> void:
	# Lay YOUR Left Hand splayed flat on the Chopping Block while YOUR Right Hand grabs the Cleaver!
	player_left_hand.move_to_world_transform(Vector3(0.03, 0.048, 0.145), Vector3.ZERO)
	player_left_hand.set_pose(HandController.Pose.ON_BLOCK)
	player_right_hand.attach_to_socket(cleaver_rig.grip_socket)
	enemy_left_hand.set_pose(HandController.Pose.REST_LEFT)
	enemy_right_hand.set_pose(HandController.Pose.IDLE)

	camera_rig.set_focus_look(Vector3(-5.0, 0.0, 0.0), -4.5)
	await get_tree().create_timer(0.32).timeout

	_chop_candidates = player_left_hand.get_attached_fingers_screen_order()
	if _chop_candidates.is_empty():
		await _continue_player_ante_payment()
		return

	_chop_selected_idx = _chop_candidates.size() / 2
	_phase = Phase.PLAYER_CHOP_SELECT
	_apply_chop_highlight()
	_update_ui()
	var sub := "HOVER / [A / D] AIM   •   CLICK / [SPACE] CHOP"
	if _ante_remaining > 1:
		sub = "PAY %d MORE FINGERS   •   " % _ante_remaining + sub
	_show_callout("CHOOSE YOUR FINGER", sub, Color(1.0, 0.44, 0.34), 1.5)


func _cycle_chop_selection(dir: int) -> void:
	if _phase != Phase.PLAYER_CHOP_SELECT or _chop_candidates.is_empty():
		return
	var new_idx := (_chop_selected_idx + dir + _chop_candidates.size()) % _chop_candidates.size()
	if new_idx == _chop_selected_idx:
		return
	_chop_selected_idx = new_idx
	_apply_chop_highlight()
	audio.play_finger_select_tick()
	_update_ui()


func _apply_chop_highlight() -> void:
	if _chop_candidates.is_empty():
		return
	var fname := _chop_candidates[_chop_selected_idx]
	player_left_hand.highlight_finger(fname, Color(1.0, 0.38, 0.24))
	cleaver_rig.hover_over_target(player_left_hand.get_finger_chop_world_pos(fname), false)


func _on_confirm_player_chop() -> void:
	if _phase != Phase.PLAYER_CHOP_SELECT or _chop_candidates.is_empty():
		return
	_phase = Phase.RESOLVING
	_update_ui()

	var fname := _chop_candidates[_chop_selected_idx]
	var chop_pt := player_left_hand.get_finger_chop_world_pos(fname)

	_show_callout("CHOP!", fname.to_upper() + " SEVERED", Color(1.0, 0.24, 0.24), 0.78)
	await cleaver_rig.play_chop_windup_and_slam(chop_pt, false)
	audio.play_finger_chop()

	var res: Dictionary = player_left_hand.sever_specific_finger(fname)
	var sever_pos: Vector3 = res.get("world_pos", chop_pt)
	if res.get("severed", false):
		BloodFX.spawn_chop_spurt(
			world_root,
			sever_pos,
			res.get("spurt_dir", Vector3(0.0, 0.2, -1.0)),
			res.get("stump_node", null),
			_blood_splatter_holder
		)

	camera_rig.add_trauma(0.78)
	lamp_rig.add_impulse(1.3)
	_pulse_impact_light(Color(1.0, 0.14, 0.12), 4.6)
	_trigger_screen_flash(Color(0.95, 0.12, 0.12), 0.72)
	await _do_hit_stop(0.075)

	_spawn_table_ante_finger(sever_pos, _anted_this_round, maxi(_ante_total_to_pay, 1))
	_anted_this_round += 1
	_ante_remaining = maxi(_ante_remaining - 1, 0)
	_update_ui()
	await get_tree().create_timer(0.28).timeout

	await _continue_player_ante_payment()


func _spawn_table_ante_finger(from_world: Vector3, slot_index: int, total_slots: int) -> void:
	var inst := SEVERED_FINGER_MODEL.instantiate() as Node3D
	table_ante_holder.add_child(inst)
	PSXMaterialHelper.apply_psx_materials(inst, "severed_finger", Color(0.95, 0.88, 0.84, 1.0), 0.0)

	inst.global_position = from_world
	inst.rotation = Vector3(randf_range(-0.3, 0.3), randf_range(0.0, TAU), randf_range(-0.2, 0.2))

	# Settle cleanly along the front edge of the Chopping Block (y = 0.048)
	var spread := 0.044
	var offset_x := 0.04 + (float(slot_index) - float(total_slots - 1) * 0.5) * spread
	var target_pos := Vector3(offset_x, 0.048, 0.115 + randf_range(-0.012, 0.012))
	var target_rot := Vector3(0.0, randf_range(-0.5, 0.5) + PI * 0.5, randf_range(-0.06, 0.06))

	var mid_pos := from_world.lerp(target_pos, 0.5) + Vector3(0.0, 0.09, 0.0)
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
# Phase 2: Crunchy Right-Hand RPS Clash
# ---------------------------------------------------------------------------

func _on_throw_selected(player_choice: ThrowChoice) -> void:
	if _phase != Phase.CHOOSE:
		return
	_phase = Phase.RESOLVING
	_update_ui()

	var enemy_choice: ThrowChoice = (randi() % 3) as ThrowChoice
	camera_rig.set_focus_look(Vector3(-2.5, -2.5, 0.0), -3.2)

	var beat_labels := ["1", "2", "3"]
	for beat in range(3):
		player_right_hand.play_pump_beat(beat)
		enemy_right_hand.play_pump_beat(beat)
		_show_callout(beat_labels[beat], "", Color(0.95, 0.88, 0.72), 0.24)
		await get_tree().create_timer(0.135 - float(beat) * 0.012).timeout

		player_right_hand.play_pump_slam(beat)
		enemy_right_hand.play_pump_slam(beat)
		audio.play_rps_beat(beat)
		camera_rig.add_trauma(0.18 + float(beat) * 0.07)
		lamp_rig.add_impulse(0.45 + float(beat) * 0.2)
		await get_tree().create_timer(0.115 - float(beat) * 0.01).timeout

	player_right_hand.play_throw(int(player_choice))
	enemy_right_hand.play_throw(int(enemy_choice))
	camera_rig.add_trauma(0.55)
	lamp_rig.add_impulse(1.05)

	var outcome := _evaluate_rps(player_choice, enemy_choice)
	audio.play_rps_finale(outcome)
	var detail_str := "%s  VS  %s" % [CHOICE_NAMES[int(player_choice)], CHOICE_NAMES[int(enemy_choice)]]

	if outcome == 1:
		_pulse_impact_light(Color(1.0, 0.86, 0.42), 4.2)
		_trigger_screen_flash(Color(1.0, 0.84, 0.40), 0.40)
	elif outcome == -1:
		_pulse_impact_light(Color(1.0, 0.16, 0.14), 4.6)
		_trigger_screen_flash(Color(0.96, 0.12, 0.12), 0.65)
	else:
		_pulse_impact_light(Color(0.85, 0.88, 0.92), 2.5)
		_trigger_screen_flash(Color(0.85, 0.85, 0.90), 0.22)

	await _do_hit_stop(0.072)

	if outcome == 1:
		_player_score += 1
		player_right_hand.play_win_punch()
		enemy_right_hand.play_hit_recoil()
		camera_rig.add_trauma(0.45)
		_show_callout("CLASH WON!", detail_str + "  —  FOE PAYS A FINGER", Color(0.45, 0.98, 0.68), 1.0)
		_update_ui()
		await get_tree().create_timer(0.65).timeout
		await _play_enemy_self_chop()
		return

	elif outcome == -1:
		_enemy_score += 1
		player_right_hand.play_hit_recoil()
		enemy_right_hand.play_win_punch()
		camera_rig.add_trauma(0.68)
		_show_callout("CLASH LOST", detail_str, Color(1.0, 0.32, 0.36), 1.05)

	else:
		player_right_hand.trigger_flash(Color(0.9, 0.9, 0.95), 0.35)
		enemy_right_hand.trigger_flash(Color(0.9, 0.9, 0.95), 0.35)
		camera_rig.add_trauma(0.32)
		_show_callout("DRAW", detail_str, Color(0.90, 0.86, 0.78), 0.85)

	_update_ui()
	await get_tree().create_timer(0.88).timeout
	await _after_clash_continue()


# ---------------------------------------------------------------------------
# Phase 3: Clash Won — Enemy Chooses & Chops Their Own LEFT HAND Finger!
# ---------------------------------------------------------------------------

func _play_enemy_self_chop() -> void:
	if enemy_left_hand.get_attached_count() <= 0:
		enemy_left_hand.restore_all_fingers()

	# Enemy lays their own Left Hand splayed flat on the Chopping Block and grabs the Cleaver with their Right Hand!
	enemy_left_hand.move_to_world_transform(Vector3(0.03, 0.048, -0.105), Vector3(0.0, PI, 0.0))
	enemy_left_hand.set_pose(HandController.Pose.ON_BLOCK)
	enemy_right_hand.attach_to_socket(cleaver_rig.grip_socket)
	player_left_hand.set_pose(HandController.Pose.REST_LEFT)
	player_right_hand.set_pose(HandController.Pose.IDLE)

	camera_rig.set_focus_look(Vector3(-5.5, 0.5, 0.0), -5.0)
	_show_callout("FOE PAYS UP...", "CHOPPING THEIR OWN HAND", Color(0.96, 0.86, 0.50), 0.95)
	await get_tree().create_timer(0.40).timeout

	var candidates := enemy_left_hand.get_attached_fingers_screen_order()
	var chosen_name := candidates[randi() % candidates.size()]
	var scan_steps := mini(candidates.size() + 1, 5)
	var prev_scan_name := ""
	for step in range(scan_steps):
		var scan_name := candidates[step % candidates.size()]
		if step == scan_steps - 1:
			scan_name = chosen_name
		enemy_left_hand.highlight_finger(scan_name, Color(1.0, 0.85, 0.30))
		cleaver_rig.hover_over_target(enemy_left_hand.get_finger_chop_world_pos(scan_name), true)
		if scan_name != prev_scan_name:
			audio.play_finger_select_tick()
			prev_scan_name = scan_name
		await get_tree().create_timer(0.16 if step < scan_steps - 1 else 0.32).timeout

	var chop_pt := enemy_left_hand.get_finger_chop_world_pos(chosen_name)
	await cleaver_rig.play_chop_windup_and_slam(chop_pt, true)
	audio.play_finger_chop()

	var res: Dictionary = enemy_left_hand.sever_specific_finger(chosen_name)
	var sever_pos: Vector3 = res.get("world_pos", chop_pt)
	if res.get("severed", false):
		BloodFX.spawn_chop_spurt(
			world_root,
			sever_pos,
			res.get("spurt_dir", Vector3(0.0, 0.2, 1.0)),
			res.get("stump_node", null),
			_blood_splatter_holder
		)

	camera_rig.add_trauma(0.82)
	lamp_rig.add_impulse(1.4)
	_pulse_impact_light(Color(1.0, 0.82, 0.35), 4.8)
	_trigger_screen_flash(Color(1.0, 0.26, 0.18), 0.55)
	_show_callout("FOE SEVERED " + chosen_name.to_upper() + "!", "+1 TO YOUR FINGER JAR", Color(0.45, 0.98, 0.68), 1.15)
	await _do_hit_stop(0.08)

	_jar_count += 1
	_total_fingers_won += 1
	_update_ui()

	camera_rig.set_focus_look(Vector3(-3.0, 8.0, 0.0), -2.5)
	_launch_visual_finger_into_jar(sever_pos)
	finger_jar.drop_finger(0.20)
	_play_delayed_jar_clink(0.32)

	await get_tree().create_timer(0.42).timeout
	enemy_right_hand.detach_from_socket()
	cleaver_rig.lift_after_chop()
	enemy_left_hand.clear_finger_highlight()
	enemy_left_hand.return_to_home()
	enemy_left_hand.set_pose(HandController.Pose.REST_LEFT)
	enemy_right_hand.return_to_home()
	enemy_right_hand.set_pose(HandController.Pose.IDLE)

	await get_tree().create_timer(0.45).timeout
	await _after_clash_continue()


func _launch_visual_finger_into_jar(from_world: Vector3) -> void:
	var fly := SEVERED_FINGER_MODEL.instantiate() as Node3D
	table_ante_holder.add_child(fly)
	PSXMaterialHelper.apply_psx_materials(fly, "severed_finger", Color(0.95, 0.90, 0.86, 1.0), 0.0)
	fly.scale = Vector3.ONE * 0.82
	fly.global_position = from_world
	var jar_mouth := finger_jar.drop_point.global_position
	var apex := from_world.lerp(jar_mouth, 0.5) + Vector3(0.0, 0.16, 0.0)
	var tw := create_tween()
	tw.tween_property(fly, "global_position", apex, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(fly, "rotation", Vector3(2.2, 3.8, 1.4), 0.20)
	tw.tween_property(fly, "global_position", jar_mouth, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(fly.queue_free)


func _after_clash_continue() -> void:
	if _player_score >= _wins_needed:
		await _resolve_match_win()
	elif _enemy_score >= _wins_needed:
		await _resolve_match_loss()
	else:
		player_right_hand.set_pose(HandController.Pose.IDLE)
		enemy_right_hand.set_pose(HandController.Pose.IDLE)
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
# Match End -> Jar Payout / Enemy Sweep -> Between Rounds (Reattach Left Hand)
# ---------------------------------------------------------------------------

func _resolve_match_win() -> void:
	camera_rig.set_focus_look(Vector3(-3.5, 9.5, 0.0), -2.2)

	var reclaim_count := _anted_this_round
	var bonus_trophy := 1
	var total_drop := reclaim_count + bonus_trophy

	_show_callout("MATCH WON!", "+%d TO THE JAR" % total_drop, Color(1.0, 0.86, 0.42), 1.45)

	var idx := 0
	for ante_node in _table_ante_nodes:
		if is_instance_valid(ante_node):
			var target := finger_jar.global_position + Vector3(0.0, 0.30, 0.0)
			var tw := create_tween()
			tw.tween_property(ante_node, "global_position", target, 0.22).set_delay(float(idx) * 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.parallel().tween_property(ante_node, "scale", Vector3.ONE * 0.1, 0.22).set_delay(float(idx) * 0.16)
			tw.tween_callback(ante_node.queue_free)
		idx += 1
	_table_ante_nodes.clear()

	for i in range(total_drop):
		_jar_count += 1
		_total_fingers_won += 1
		finger_jar.drop_finger(0.18 + float(i) * 0.22)
		_play_delayed_jar_clink(0.32 + float(i) * 0.22)
		camera_rig.add_trauma(0.16)
		_update_ui()

	await get_tree().create_timer(0.40 + float(total_drop) * 0.22).timeout

	if _jar_count >= _round_quota:
		_round_cleared_flag = true
		_rounds_cleared += 1
		_show_callout("QUOTA CLEARED", "REATTACH LEFT HAND OR ADVANCE", Color(0.45, 0.98, 0.68), 1.6)
	else:
		_round_cleared_flag = false
		_show_callout("NEED %d IN JAR" % _round_quota, "PLAY AGAIN TO CLEAR QUOTA", Color(1.0, 0.82, 0.42), 1.6)

	_enter_between_rounds()


func _resolve_match_loss() -> void:
	_round_cleared_flag = false
	camera_rig.reset_focus()

	enemy_right_hand.play_sweep_steal()
	audio.play_rps_finale(-1)
	camera_rig.add_trauma(0.75)
	lamp_rig.add_impulse(1.3)
	_trigger_screen_flash(Color(0.92, 0.10, 0.12), 0.72)
	_show_callout("ANTE LOST", "THE DEALER TAKES YOUR FINGERS", Color(1.0, 0.30, 0.34), 1.45)

	for ante_node in _table_ante_nodes:
		if is_instance_valid(ante_node):
			var sweep_target := ante_node.global_position + Vector3(randf_range(-0.18, 0.18), 0.02, -0.58)
			var tw := create_tween()
			tw.tween_property(ante_node, "global_position", sweep_target, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.parallel().tween_property(ante_node, "rotation:y", ante_node.rotation.y + randf_range(-5.0, 5.0), 0.32)
			tw.tween_callback(ante_node.queue_free)
	_table_ante_nodes.clear()

	await get_tree().create_timer(1.15).timeout

	if player_left_hand.get_attached_count() + _jar_count <= 0:
		_enter_game_over()
	else:
		_enter_between_rounds()


func _enter_between_rounds() -> void:
	_phase = Phase.BETWEEN_ROUNDS
	enemy_right_hand.set_pose(HandController.Pose.IDLE)
	enemy_left_hand.set_pose(HandController.Pose.REST_LEFT)
	player_right_hand.set_pose(HandController.Pose.IDLE)
	# Lift Player's Left Hand clearly into the volumetric light so missing fingers & reattaching feel tactile!
	player_left_hand.move_to_world_transform(Vector3(-0.10, 0.06, 0.24), Vector3(0.0, -0.12, 0.0))
	player_left_hand.set_pose(HandController.Pose.INSPECT)
	camera_rig.set_focus_look(Vector3(-5.0, 3.5, 0.0), -2.5)
	_update_ui()


func _on_reattach_pressed() -> void:
	if _phase != Phase.BETWEEN_ROUNDS:
		return
	if player_left_hand.get_missing_count() <= 0 or _jar_count <= 0:
		return

	var fname := player_left_hand.peek_next_reattach_finger()
	if fname == "":
		return

	_phase = Phase.RESOLVING
	_update_ui()

	# Present Player Left Hand clearly in the warm spotlight
	player_left_hand.move_to_world_transform(Vector3(-0.06, 0.055, 0.21), Vector3(0.0, -0.08, 0.0))
	player_left_hand.set_pose(HandController.Pose.ON_BLOCK)

	# 1. Reach Right Hand cleanly over the Finger Jar mouth
	var jar_mouth := finger_jar.drop_point.global_position
	var jar_yaw := deg_to_rad(58.0)
	var jar_hover_rot := Vector3(deg_to_rad(-8.0), jar_yaw, 0.0)
	var jar_dip_rot := Vector3(deg_to_rad(-24.0), jar_yaw, 0.0)
	var jar_lift_rot := Vector3(deg_to_rad(-2.0), jar_yaw, 0.0)
	player_right_hand.set_pose(HandController.Pose.GRAB_PIN)
	player_right_hand.move_to_world_transform(
		_compute_right_hand_pos_for_carried_finger(jar_mouth + Vector3(0.0, 0.03, 0.0), jar_hover_rot),
		jar_hover_rot
	)
	camera_rig.set_focus_look(Vector3(-4.0, 7.5, 0.0), -2.5)
	await get_tree().create_timer(0.28).timeout

	# 2. Dip thumb & index into the glass jar and physically pluck a severed finger out!
	player_right_hand.move_to_world_transform(
		_compute_right_hand_pos_for_carried_finger(jar_mouth + Vector3(0.0, -0.14, 0.0), jar_dip_rot),
		jar_dip_rot
	)
	await get_tree().create_timer(0.20).timeout

	_jar_count -= 1
	finger_jar.pop_one_finger()
	audio.play_jar_drop()
	var slot: Dictionary = player_left_hand.get_finger_reattach_slot(fname)
	var mid_pos: Vector3 = slot["mid_pos"]
	var fwd_dir: Vector3 = slot["fwd_dir"]
	var place_yaw := deg_to_rad(52.0)
	var digit_world_yaw := atan2(-fwd_dir.x, -fwd_dir.z)
	var held_local_yaw_deg := rad_to_deg(digit_world_yaw - place_yaw)
	var held := _attach_carried_finger_to_right_hand(held_local_yaw_deg)
	_update_ui()

	# 3. Lift the grabbed severed finger clearly out of the glass jar
	player_right_hand.move_to_world_transform(
		_compute_right_hand_pos_for_carried_finger(jar_mouth + Vector3(0.0, 0.05, 0.0), jar_lift_rot),
		jar_lift_rot
	)
	camera_rig.set_focus_look(Vector3(-5.0, 2.5, 0.0), -3.0)
	await get_tree().create_timer(0.22).timeout

	# 4. Swing across, align inline above the bloody stump on Your Left Hand, and subtly twist it into place!
	slot = player_left_hand.get_finger_reattach_slot(fname)
	mid_pos = slot["mid_pos"]
	fwd_dir = slot["fwd_dir"]
	var place_hover_rot := Vector3(deg_to_rad(-6.0), place_yaw, deg_to_rad(-5.0))
	var hover_pt := mid_pos + fwd_dir * 0.022 + Vector3(0.0, 0.058, 0.0)
	var press_pt := mid_pos + Vector3(0.0, 0.010, 0.0)

	player_right_hand.move_to_world_transform(
		_compute_right_hand_pos_for_carried_finger(hover_pt, place_hover_rot),
		place_hover_rot
	)
	await get_tree().create_timer(0.28).timeout

	await _twist_carried_finger_into_stump(held, press_pt, fwd_dir, -13.0, place_yaw)

	if is_instance_valid(held):
		held.visible = false
		held.queue_free()

	var res: Dictionary = player_left_hand.reattach_finger()
	if res.get("reattached", false):
		audio.play_finger_reattach()
		camera_rig.add_trauma(0.26)
		lamp_rig.add_impulse(0.40)
		_pulse_impact_light(Color(0.96, 0.45, 0.32), 0.90)
		_show_callout("REATTACHED " + String(res["name"]).to_upper(), "LEFT HAND %d / 5" % player_left_hand.get_attached_count(), Color(0.98, 0.90, 0.68), 0.85)
	await get_tree().create_timer(0.20).timeout

	# Return Right Hand home & keep Left Hand lifted cleanly for any additional reattaches
	player_right_hand.return_to_home()
	player_right_hand.set_pose(HandController.Pose.IDLE)
	player_left_hand.move_to_world_transform(Vector3(-0.10, 0.06, 0.24), Vector3(0.0, -0.12, 0.0))
	player_left_hand.set_pose(HandController.Pose.INSPECT)
	camera_rig.set_focus_look(Vector3(-5.0, 3.5, 0.0), -2.5)

	_phase = Phase.BETWEEN_ROUNDS
	_save_run_state()
	_update_ui()


func _play_delayed_jar_clink(delay_sec: float) -> void:
	await get_tree().create_timer(delay_sec).timeout
	if is_inside_tree():
		audio.play_jar_drop()


func _on_continue_pressed() -> void:
	if _phase != Phase.BETWEEN_ROUNDS:
		return
	if _round_cleared_flag:
		_setup_round(_round_num + 1)
	else:
		_setup_round(_round_num)


func _enter_game_over() -> void:
	_phase = Phase.GAME_OVER
	_has_active_run = false
	_clear_save_file()
	player_left_hand.set_pose(HandController.Pose.INSPECT)
	enemy_right_hand.set_pose(HandController.Pose.IDLE)
	camera_rig.set_focus_look(Vector3(-7.0, 0.0, 0.0), 4.0)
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
	jar_label.text = "JAR %d / %d  •  L-HAND %d/5" % [_jar_count, _round_quota, player_left_hand.get_attached_count()]
	jar_label.modulate = Color(0.45, 0.98, 0.68) if quota_met else Color(0.96, 0.88, 0.72)

	ante_panel.visible = (_phase == Phase.ANTE)
	rps_panel.visible = (_phase == Phase.CHOOSE)
	chop_panel.visible = (_phase == Phase.PLAYER_CHOP_SELECT)
	between_panel.visible = (_phase == Phase.BETWEEN_ROUNDS)
	gameover_panel.visible = (_phase == Phase.GAME_OVER)

	if _phase == Phase.ANTE:
		var total_avail: int = player_left_hand.get_attached_count() + _jar_count
		var pay := mini(_ante_required, total_avail)
		var plural := "FINGER" if pay == 1 else "FINGERS"
		ante_button.text = "[SPACE] ANTE %d %s" % [pay, plural]

	elif _phase == Phase.PLAYER_CHOP_SELECT and not _chop_candidates.is_empty():
		var target_name := _chop_candidates[_chop_selected_idx].to_upper()
		chop_confirm_button.text = "[SPACE] CHOP %s" % target_name

	elif _phase == Phase.BETWEEN_ROUNDS:
		var missing: int = player_left_hand.get_missing_count()
		reattach_button.visible = (missing > 0)
		reattach_button.disabled = (_jar_count <= 0)
		if missing > 0:
			reattach_button.text = "[R] REATTACH L-HAND (%d/5)" % player_left_hand.get_attached_count()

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


# ---------------------------------------------------------------------------
# Dev Menu Quick Playtest Triggers
# ---------------------------------------------------------------------------

func _dev_trigger_player_chop() -> void:
	if _phase == Phase.RESOLVING:
		return
	if player_left_hand.get_attached_count() <= 0:
		player_left_hand.restore_all_fingers()
	_ante_total_to_pay = 1
	_ante_remaining = 1
	_phase = Phase.RESOLVING
	_update_ui()
	await _begin_player_self_chop_selection()


func _dev_trigger_enemy_chop() -> void:
	if _phase == Phase.RESOLVING:
		return
	_phase = Phase.RESOLVING
	_update_ui()
	await _play_enemy_self_chop()


func _dev_drop_jar_finger() -> void:
	_jar_count += 1
	finger_jar.drop_finger(0.0)
	_play_delayed_jar_clink(0.16)
	_update_ui()


func _dev_restore_all_fingers() -> void:
	player_left_hand.restore_all_fingers()
	enemy_left_hand.restore_all_fingers()
	_update_ui()
