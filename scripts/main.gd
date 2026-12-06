extends Node

enum Phase {
	MAIN_MENU,
	RING_PICK,
	ANTE,
	CHOOSE,
	PLAYER_CHOP_SELECT,
	TIE_CHOP_ENEMY_SELECT,
	RESOLVING,
	BETWEEN_ROUNDS,
	SHOP,
	GAME_OVER,
}

enum ThrowChoice {
	ROCK = 0,
	PAPER = 1,
	SCISSORS = 2,
}

const CHOICE_NAMES: Array[String] = ["ROCK", "PAPER", "SCISSORS"]
# Extensible heuristic power ranking for rings worn by the Player; Dealer AI always targets the highest-ranked ring first!
const RING_POWER_RANKING: Dictionary = {
	"lucky_ring": 100,
}
const SEVERED_FINGER_MODEL := preload("res://assets/models/severed_finger.glb")
const LUCKY_RING_MODEL := preload("res://assets/models/lucky_ring.glb")
const CURSOR_FINGER_TEX := preload("res://assets/ui/cursor_finger.png")
const CURSOR_CLEAVER_TEX := preload("res://assets/ui/cursor_cleaver.png")
const CURSOR_FINGER_HOTSPOT := Vector2(4, 4)
const CURSOR_CLEAVER_HOTSPOT := Vector2(14, 34)
const SAVE_PATH := "user://chopping_block_save.json"
const PROFILE_PATH := "user://chopping_block_profile.json"

# 3D Scene References
@onready var audio: AudioManager = $AudioManager
@onready var dev_menu: DevMenu = $DevMenu
@onready var main_menu: MainMenu = $MainMenu
@onready var dialogue_box: DialogueBox = $DialogueBox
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
@onready var pot_tray: PotTrayRig = $PSXViewportContainer/SubViewport/World/PotTrayRig
@onready var flap_board: FlapScoreboardRig = $PSXViewportContainer/SubViewport/World/FlapScoreboardRig
@onready var smoke_callout: SmokeCalloutRig = $PSXViewportContainer/SubViewport/World/SmokeCalloutRig
@onready var opponent_rig: OpponentRig = $PSXViewportContainer/SubViewport/World/OpponentRig
@onready var host_rig: HostNarratorRig = $PSXViewportContainer/SubViewport/World/HostNarratorRig
@onready var merchant_rig: TrenchCoatMerchantRig = $PSXViewportContainer/SubViewport/World/TrenchCoatMerchantRig
@onready var jewelry_box: JewelryBoxRig = $PSXViewportContainer/SubViewport/World/JewelryBoxRig
@onready var diegetic_odds: DiegeticOddsRig = $PSXViewportContainer/SubViewport/World/DiegeticOddsRig
@onready var table_ante_holder: Node3D = $PSXViewportContainer/SubViewport/World/TableAnteFingers
@onready var impact_light: OmniLight3D = $PSXViewportContainer/SubViewport/World/ImpactLight
@onready var tutorial_glow_light: OmniLight3D = $PSXViewportContainer/SubViewport/World/TutorialGlowLight
@onready var mouse_rps: MouseRPSController = $PSXViewportContainer/SubViewport/World/MouseRPSController
@onready var finger_grabber: FingerPhysicsGrabber = $PSXViewportContainer/SubViewport/World/FingerPhysicsGrabber

# Minimal HUD References
@onready var round_label: Label = $HUD/TopBar/RoundLabel
@onready var score_label: Label = $HUD/TopBar/ScoreLabel
@onready var jar_label: Label = $HUD/TopBar/JarLabel
@onready var callout_strip: PanelContainer = $HUD/CenterOverlay/CalloutStrip
@onready var center_callout: Label = $HUD/CenterOverlay/CalloutStrip/VBox/CalloutLabel
@onready var sub_callout: Label = $HUD/CenterOverlay/CalloutStrip/VBox/SubCalloutLabel

@onready var ring_pick_panel: HBoxContainer = $HUD/BottomBar/RingPickActions
@onready var equip_ring_button: Button = $HUD/BottomBar/RingPickActions/EquipRingButton

@onready var ante_panel: HBoxContainer = $HUD/BottomBar/AnteActions
@onready var ante_button: Button = $HUD/BottomBar/AnteActions/AnteButton
@onready var ante_jar_button: Button = $HUD/BottomBar/AnteActions/AnteJarButton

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
@onready var reequip_ring_button: Button = $HUD/BottomBar/BetweenActions/ReequipRingButton
@onready var continue_button: Button = $HUD/BottomBar/BetweenActions/ContinueButton

@onready var shop_panel: HBoxContainer = $HUD/BottomBar/ShopActions
@onready var shop_item1_button: Button = $HUD/BottomBar/ShopActions/ShopItem1Button
@onready var shop_item2_button: Button = $HUD/BottomBar/ShopActions/ShopItem2Button
@onready var shop_item3_button: Button = $HUD/BottomBar/ShopActions/ShopItem3Button
@onready var leave_shop_button: Button = $HUD/BottomBar/ShopActions/LeaveShopButton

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
var _bo3_in_cycle: int = 0
var _opponent_variant_idx: int = 0
var _shop_hovered_idx: int = -1
var _shop_buying: bool = false

var _wins_needed: int = 2
var _ante_required: int = 1
var _ante_total_to_pay: int = 0
var _ante_remaining: int = 0
var _round_quota: int = 3

const ANTE_IDLE_ENEMY_FIRST_SEC := 10.0

var _player_score: int = 0
var _enemy_score: int = 0
var _jar_count: int = 0
var _anted_this_round: int = 0
var _enemy_anted_this_round: int = 0
var _ante_idle_timer: float = 0.0
var _enemy_ante_busy: bool = false
var _round_cleared_flag: bool = false

# Lucky Ring & Composable Enemy Logic State (Base % + Modular Logic Rules)
var _lucky_ring_equipped: bool = false
var _lucky_ring_reclaimed: bool = false
var _enemy_probs: Array[int] = [34, 33, 33]
var _enemy_probs_round: int = -1
var _enemy_profile: Dictionary = {}
var _match_throw_index: int = 0
var _last_player_throw: int = -1
var _prev_player_throw: int = -1
var _last_enemy_throw: int = -1
var _last_clash_outcome: int = -99
var _host_tell_shown_for_round: int = -1

# Buckshot-Style Guided Intro & Soft Backlight Focus Glow State
var _intro_tutorial_active: bool = false
var _tut_glow_halo: MeshInstance3D = null
var _tut_glow_halo_mat: StandardMaterial3D = null
var _tut_glow_target_pos: Vector3 = Vector3(0.45, 0.14, 0.06)
var _tut_glow_target_energy: float = 0.0
var _tut_glow_current_energy: float = 0.0
var _tut_glow_target_halo_scale: float = 0.38
var _tut_glow_current_halo_scale: float = 0.38
var _tut_glow_color: Color = Color(1.0, 0.80, 0.36)
var _tut_glow_time: float = 0.0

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
	_build_tutorial_glow_halo()

	continue_button.pressed.connect(_on_continue_pressed)
	leave_shop_button.pressed.connect(_on_leave_shop_pressed)
	restart_button.pressed.connect(func(): _start_new_run(false))

	mouse_rps.setup(player_right_hand, enemy_right_hand, camera_rig, lamp_rig)
	mouse_rps.pump_beat_hit.connect(_on_mouse_rps_pump_beat)
	mouse_rps.slow_mo_entered.connect(_on_mouse_rps_slow_mo)
	mouse_rps.choice_hovered.connect(_on_mouse_rps_choice_hovered)
	mouse_rps.throw_slammed.connect(_on_mouse_rps_slammed)

	finger_grabber.setup(
		camera_rig,
		subviewport_container,
		player_left_hand,
		pot_tray,
		finger_jar,
		jewelry_box,
		func(): return _jar_count
	)
	finger_grabber.prop_picked_up.connect(_on_grabber_prop_picked_up)
	finger_grabber.finger_plucked_from_jar.connect(_on_grabber_finger_plucked_from_jar)
	finger_grabber.ring_plucked_from_box.connect(_on_grabber_ring_plucked_from_box)
	finger_grabber.finger_snapped_to_stump.connect(_on_grabber_finger_snapped_to_stump)
	finger_grabber.finger_anted_physically.connect(_on_grabber_finger_anted)
	finger_grabber.finger_returned_to_jar.connect(_on_grabber_finger_returned_to_jar)
	finger_grabber.ring_snapped_to_thumb.connect(_on_grabber_ring_snapped_to_thumb)
	finger_grabber.finger_lost_off_desk.connect(_on_grabber_finger_lost_off_desk)
	finger_grabber.ring_lost_off_desk.connect(_on_grabber_ring_lost_off_desk)

	dialogue_box.setup(audio)

	dev_menu.setup(subviewport_container, world_root, camera_rig, lamp_rig, overhead_spot, cleaver_rig, audio)
	dev_menu.request_test_player_chop.connect(_dev_trigger_player_chop)
	dev_menu.request_test_enemy_chop.connect(_dev_trigger_enemy_chop)
	dev_menu.request_drop_jar_finger.connect(_dev_drop_jar_finger)
	dev_menu.request_restore_fingers.connect(_dev_restore_all_fingers)
	dev_menu.request_swap_opponent.connect(_dev_swap_opponent)
	dev_menu.request_open_shop.connect(_dev_open_shop)
	dev_menu.request_toggle_host.connect(_dev_toggle_host)

	mouse_rps.hold_to_throw_mode = _load_rps_hold_setting()
	main_menu.setup(audio, subviewport_container, camera_rig, mouse_rps)
	main_menu.selection_changed.connect(_on_menu_selection_changed)
	main_menu.option_confirmed.connect(_on_menu_option_confirmed)
	main_menu.modal_closed.connect(_on_menu_modal_closed)
	main_menu.rps_mode_changed.connect(_on_rps_mode_changed)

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

	_update_tutorial_glow(delta)

	# If a new BO3 starts and the player sits idle for 10 seconds without anteing,
	# the Dealer steps in and chops their own ante first to make the next step unmistakable!
	if _phase == Phase.ANTE and not _enemy_ante_busy and not _intro_tutorial_active:
		var dev_open := (dev_menu != null and dev_menu.is_menu_open())
		var dlg_blocking := (dialogue_box != null and dialogue_box.is_blocking())
		var player_busy := (finger_grabber != null and (finger_grabber.is_carrying() or finger_grabber.get_loose_finger_count() > 0))
		if not dev_open and not dlg_blocking and not player_busy and _ante_remaining > 0 and _anted_this_round == 0 and _enemy_anted_this_round < _ante_total_to_pay:
			_ante_idle_timer += delta
			if _ante_idle_timer >= ANTE_IDLE_ENEMY_FIRST_SEC:
				_ante_idle_timer = 0.0
				_trigger_enemy_impatient_ante()
		else:
			_ante_idle_timer = 0.0
	else:
		_ante_idle_timer = 0.0


func _build_tutorial_glow_halo() -> void:
	if tutorial_glow_light == null:
		return
	var tex_size := 64
	var img := Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	var half := float(tex_size - 1) * 0.5
	for y in range(tex_size):
		for x in range(tex_size):
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var falloff := pow(clampf(1.0 - r, 0.0, 1.0), 2.35)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, falloff))
	var glow_tex := ImageTexture.create_from_image(img)

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	_tut_glow_halo_mat = StandardMaterial3D.new()
	_tut_glow_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tut_glow_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tut_glow_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_tut_glow_halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_tut_glow_halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_tut_glow_halo_mat.no_depth_test = false
	_tut_glow_halo_mat.albedo_texture = glow_tex
	_tut_glow_halo_mat.albedo_color = Color(1.0, 0.80, 0.36, 0.0)

	_tut_glow_halo = MeshInstance3D.new()
	_tut_glow_halo.name = "TutorialGlowHalo"
	_tut_glow_halo.mesh = quad
	_tut_glow_halo.material_override = _tut_glow_halo_mat
	_tut_glow_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tut_glow_halo.visible = false
	tutorial_glow_light.add_child(_tut_glow_halo)


func _set_tutorial_focus(world_pos: Vector3, glow_color: Color, glow_energy: float, cam_rot_deg: Vector3, cam_fov_offset: float, halo_scale: float = 0.38) -> void:
	if _tut_glow_current_energy < 0.04 and tutorial_glow_light != null:
		tutorial_glow_light.global_position = world_pos
	_tut_glow_target_pos = world_pos
	_tut_glow_color = glow_color
	_tut_glow_target_energy = glow_energy
	_tut_glow_target_halo_scale = halo_scale
	camera_rig.set_focus_look(cam_rot_deg, cam_fov_offset)


func _clear_tutorial_focus(reset_camera: bool = true) -> void:
	_tut_glow_target_energy = 0.0
	if reset_camera:
		camera_rig.reset_focus()


func _update_tutorial_glow(delta: float) -> void:
	if tutorial_glow_light == null:
		return
	_tut_glow_time += delta
	_tut_glow_current_energy = lerpf(_tut_glow_current_energy, _tut_glow_target_energy, clampf(delta * 5.2, 0.0, 1.0))
	_tut_glow_current_halo_scale = lerpf(_tut_glow_current_halo_scale, _tut_glow_target_halo_scale, clampf(delta * 5.2, 0.0, 1.0))
	tutorial_glow_light.global_position = tutorial_glow_light.global_position.lerp(_tut_glow_target_pos, clampf(delta * 6.0, 0.0, 1.0))
	tutorial_glow_light.light_color = tutorial_glow_light.light_color.lerp(_tut_glow_color, clampf(delta * 6.0, 0.0, 1.0))

	var breath := 1.0 + sin(_tut_glow_time * 2.5) * 0.08
	tutorial_glow_light.light_energy = _tut_glow_current_energy * breath if _tut_glow_current_energy > 0.01 else 0.0

	if _tut_glow_halo != null and _tut_glow_halo_mat != null:
		var show_halo := _tut_glow_current_energy > 0.02
		_tut_glow_halo.visible = show_halo
		if show_halo:
			var sc := _tut_glow_current_halo_scale * (1.0 + sin(_tut_glow_time * 2.5) * 0.04)
			_tut_glow_halo.scale = Vector3.ONE * sc
			var alpha := clampf((_tut_glow_current_energy / 1.5) * 0.40 * breath, 0.0, 0.44)
			_tut_glow_halo_mat.albedo_color = Color(
				tutorial_glow_light.light_color.r,
				tutorial_glow_light.light_color.g,
				tutorial_glow_light.light_color.b,
				alpha
			)


func _load_profile_dict() -> Dictionary:
	if not FileAccess.file_exists(PROFILE_PATH):
		return {}
	var f := FileAccess.open(PROFILE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return (parsed as Dictionary) if (parsed is Dictionary) else {}


func _save_profile_dict(data: Dictionary) -> void:
	var f := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()


func _has_seen_intro() -> bool:
	return bool(_load_profile_dict().get("intro_v2_seen", false))


func _mark_intro_seen() -> void:
	var data := _load_profile_dict()
	data["intro_v2_seen"] = true
	_save_profile_dict(data)


func _load_rps_hold_setting() -> bool:
	return bool(_load_profile_dict().get("rps_hold_to_throw", true))


func _on_rps_mode_changed(hold_to_throw: bool) -> void:
	var data := _load_profile_dict()
	data["rps_hold_to_throw"] = hold_to_throw
	_save_profile_dict(data)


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
	var want_cleaver_play := (_phase == Phase.PLAYER_CHOP_SELECT or _phase == Phase.TIE_CHOP_ENEMY_SELECT) and (dev_menu == null or not dev_menu.is_menu_open())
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


func _pick_finger_under_mouse(window_pos: Vector2, target_hand: HandController = null) -> int:
	if _chop_candidates.is_empty():
		return -1
	var hand := target_hand if target_hand != null else player_left_hand
	var sv_info := _window_to_subviewport(window_pos)
	if not sv_info["valid"]:
		return -1
	var sv_pos: Vector2 = sv_info["pos"]
	var sv_size: Vector2 = sv_info["size"]
	var best_idx := -1
	var best_dist := sv_size.x * 0.065
	for i in range(_chop_candidates.size()):
		var wpos := hand.get_finger_chop_world_pos(_chop_candidates[i])
		if camera_rig.is_position_behind(wpos):
			continue
		var screen_pt := camera_rig.unproject_position(wpos)
		var d := sv_pos.distance_to(screen_pt)
		if d < best_dist:
			best_dist = d
			best_idx = i
	return best_idx


func _pick_shop_item_under_mouse(window_pos: Vector2) -> int:
	if merchant_rig == null or not merchant_rig.visible or not merchant_rig.is_coat_open():
		return -1
	var sv_info := _window_to_subviewport(window_pos)
	if not sv_info["valid"]:
		return -1
	var sv_pos: Vector2 = sv_info["pos"]
	var sv_size: Vector2 = sv_info["size"]
	var best_idx := -1
	var best_dist := sv_size.y * 0.14
	for i in range(merchant_rig.get_item_count()):
		if not merchant_rig.is_item_available(i):
			continue
		var wpos := merchant_rig.get_item_world_pos(i)
		if camera_rig.is_position_behind(wpos):
			continue
		var screen_pt := camera_rig.unproject_position(wpos)
		var d := sv_pos.distance_to(screen_pt)
		if d < best_dist:
			best_dist = d
			best_idx = i
	return best_idx


func _is_mouse_over_jewelry_ring(window_pos: Vector2) -> bool:
	if jewelry_box == null or not jewelry_box.visible or not jewelry_box.has_lucky_ring() or not jewelry_box.is_open():
		return false
	var sv_info := _window_to_subviewport(window_pos)
	if not sv_info["valid"]:
		return false
	var sv_pos: Vector2 = sv_info["pos"]
	var sv_size: Vector2 = sv_info["size"]
	var ring_w := jewelry_box.get_ring_world_pos()
	if camera_rig.is_position_behind(ring_w):
		return false
	var screen_pt := camera_rig.unproject_position(ring_w)
	return sv_pos.distance_to(screen_pt) <= sv_size.y * 0.16


func _can_equip_ring_now() -> bool:
	if _lucky_ring_reclaimed:
		return false
	if _phase == Phase.RING_PICK:
		return jewelry_box.has_lucky_ring() and player_left_hand.is_finger_attached("Thumb")
	if _phase == Phase.BETWEEN_ROUNDS:
		return (not _lucky_ring_equipped) and jewelry_box.has_lucky_ring() and player_left_hand.is_finger_attached("Thumb")
	return false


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


func _is_mouse_over_player_left_hand(window_pos: Vector2) -> bool:
	if player_left_hand == null or not player_left_hand.visible:
		return false
	var sv_info := _window_to_subviewport(window_pos)
	if not sv_info["valid"]:
		return false
	var sv_pos: Vector2 = sv_info["pos"]
	var sv_size: Vector2 = sv_info["size"]
	var hand_w := player_left_hand.global_position + Vector3(0.0, 0.015, -0.055)
	if camera_rig.is_position_behind(hand_w):
		return false
	return sv_pos.distance_to(camera_rig.unproject_position(hand_w)) <= sv_size.y * 0.22


func _is_mouse_over_cleaver(window_pos: Vector2) -> bool:
	if cleaver_rig == null or not cleaver_rig.visible:
		return false
	var sv_info := _window_to_subviewport(window_pos)
	if not sv_info["valid"]:
		return false
	var sv_pos: Vector2 = sv_info["pos"]
	var sv_size: Vector2 = sv_info["size"]
	var cl_w := cleaver_rig.global_position + Vector3(0.0, 0.0, -0.04)
	if camera_rig.is_position_behind(cl_w):
		return false
	return sv_pos.distance_to(camera_rig.unproject_position(cl_w)) <= sv_size.y * 0.16


func _sync_tactile_controllers() -> void:
	if mouse_rps != null:
		if _phase == Phase.CHOOSE:
			if not mouse_rps.is_active():
				mouse_rps.activate()
		else:
			if mouse_rps.is_active():
				mouse_rps.deactivate(false)

	if finger_grabber != null:
		var allow_grab := (_phase == Phase.RING_PICK or _phase == Phase.ANTE or _phase == Phase.BETWEEN_ROUNDS)
		finger_grabber.enabled = allow_grab
		finger_grabber.ante_drop_enabled = (_phase == Phase.ANTE and _ante_remaining > 0)
		finger_grabber.jar_pluck_enabled = (_phase == Phase.ANTE or _phase == Phase.BETWEEN_ROUNDS)
		finger_grabber.ring_pluck_enabled = _can_equip_ring_now()
		finger_grabber.stump_snap_enabled = (_phase == Phase.BETWEEN_ROUNDS or _phase == Phase.ANTE)
		if not allow_grab:
			finger_grabber.release_without_throw()
			if player_left_hand != null:
				player_left_hand.set_ambient_hand_glow(false)
			if pot_tray != null:
				pot_tray.set_ante_highlight(false, false)
			if finger_jar != null:
				finger_jar.set_grab_highlight(false, false)


func _unhandled_input(event: InputEvent) -> void:
	if dev_menu.is_typing_notes():
		return
	if dialogue_box != null and dialogue_box.is_blocking():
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

	# 100% Mouse-Driven RPS Throw (Hold & Release default, or Classic Flick via Settings!)
	if _phase == Phase.CHOOSE and not dev_menu.is_menu_open():
		if event is InputEventMouseMotion:
			mouse_rps.handle_mouse_motion(event as InputEventMouseMotion)
			return
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mouse_rps.handle_mouse_button(mb.pressed, mb.position):
					return

	# Physical Mouse Grab-and-Drag (Loose Fingers, Jar Pluck, Lucky Ring, Ante Plate, Magnetic Stump Snap!)
	if finger_grabber != null and finger_grabber.enabled and not dev_menu.is_menu_open():
		if event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			finger_grabber.handle_mouse_motion(mm.position)
			return
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					if finger_grabber.try_begin_grab(mb.position):
						return
					# During ANTE, clicking your Left Hand or the Cleaver starts the physical self-chop!
					if _phase == Phase.ANTE and _ante_remaining > 0 and player_left_hand.get_attached_count() > 0:
						if _is_mouse_over_player_left_hand(mb.position) or _is_mouse_over_cleaver(mb.position):
							_on_ante_pressed()
							return
				else:
					if finger_grabber.try_release_grab(mb.position):
						return

	# Trench Coat Merchant Shop: hover & click wares hanging directly inside the open trench coat!
	if _phase == Phase.SHOP and not _shop_buying and not dev_menu.is_menu_open():
		if event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			var hovered := _pick_shop_item_under_mouse(mm.position)
			if hovered != _shop_hovered_idx:
				_shop_hovered_idx = hovered
				merchant_rig.set_hovered_item(hovered)
				if hovered >= 0:
					audio.play_finger_select_tick()
			return
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				var clicked := _pick_shop_item_under_mouse(mb.position)
				if clicked >= 0:
					_on_buy_shop_item(clicked)
					return

	# 100% Mouse-Driven Cleaver Aim & Click during self-chop or tie enemy-chop selection
	if (_phase == Phase.PLAYER_CHOP_SELECT or _phase == Phase.TIE_CHOP_ENEMY_SELECT) and not dev_menu.is_menu_open():
		var target_hand := enemy_left_hand if _phase == Phase.TIE_CHOP_ENEMY_SELECT else player_left_hand
		if event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			var hovered := _pick_finger_under_mouse(mm.position, target_hand)
			if hovered >= 0 and hovered != _chop_selected_idx:
				_chop_selected_idx = hovered
				_apply_chop_highlight()
				audio.play_finger_select_tick()
				_update_ui()
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				var clicked := _pick_finger_under_mouse(mb.position, target_hand)
				if clicked >= 0:
					if clicked != _chop_selected_idx:
						_chop_selected_idx = clicked
						_apply_chop_highlight()
						audio.play_finger_select_tick()
						_update_ui()
					_on_confirm_active_chop()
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

	# Spacebar ONLY for advancing dialogue (handled in DialogueBox) and simple continue!
	match _phase:
		Phase.BETWEEN_ROUNDS:
			if key.keycode == KEY_SPACE or key.keycode == KEY_ENTER:
				_on_continue_pressed()
		Phase.SHOP:
			if key.keycode == KEY_SPACE or key.keycode == KEY_ENTER:
				_on_leave_shop_pressed()
		Phase.GAME_OVER:
			if key.keycode == KEY_SPACE or key.keycode == KEY_ENTER:
				_start_new_run(false)


# ---------------------------------------------------------------------------
# Main Menu Staging, Finger Selector Choreography & Save/Continue Persistence
# ---------------------------------------------------------------------------

func _enter_main_menu(instant: bool = false) -> void:
	if mouse_rps != null:
		mouse_rps.deactivate(false)
	if finger_grabber != null:
		finger_grabber.enabled = false
		finger_grabber.clear_all_loose_props(false)
	if _has_active_run and _phase != Phase.MAIN_MENU and _phase != Phase.GAME_OVER:
		_paused_phase = _phase if (_phase != Phase.RESOLVING and _phase != Phase.SHOP) else Phase.ANTE
		_save_run_state()

	_phase = Phase.MAIN_MENU
	_intro_tutorial_active = false
	_menu_chopping = false
	_menu_mouse_in_hand_circle = false
	if dialogue_box != null:
		dialogue_box.hide_dialogue()
	_clear_tutorial_focus(false)
	_hide_callout()
	if smoke_callout != null:
		smoke_callout.clear_all()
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
	pot_tray.visible = false
	if flap_board != null:
		flap_board.visible = false
	if opponent_rig != null:
		opponent_rig.visible = false
	if host_rig != null:
		host_rig.snap_hidden()
	if merchant_rig != null:
		merchant_rig.visible = false
	jewelry_box.visible = false
	diegetic_odds.set_active(false, false)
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
	player_left_hand.set_ring_visual_hidden_for_menu(true)
	player_left_hand.visible = true
	player_left_hand.detach_from_socket()
	player_left_hand.clear_finger_highlight()
	player_left_hand.set_ambient_hand_glow(false)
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
	player_left_hand.set_ring_visual_hidden_for_menu(false)
	player_right_hand.visible = true
	cleaver_rig.visible = true
	cleaver_rig.snap_to_rest()
	finger_jar.visible = true
	pot_tray.visible = true
	if flap_board != null:
		flap_board.visible = true
	if opponent_rig != null:
		opponent_rig.snap_seated(_opponent_variant_idx)
	if merchant_rig != null:
		merchant_rig.visible = false
	jewelry_box.visible = true
	diegetic_odds.set_probabilities(_enemy_probs)
	diegetic_odds.set_active(_lucky_ring_equipped, false)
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
			_on_menu_tutorial()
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
	_start_new_run(not _has_seen_intro())
	_save_run_state()


func _on_menu_tutorial() -> void:
	_menu_cached_left_severed.clear()
	_has_active_run = true
	cleaver_rig.visible = false
	cleaver_rig.snap_to_rest()
	await _play_menu_reattach_animation()
	_leave_main_menu_to_table()
	_start_new_run(true)
	_save_run_state()


func _on_menu_continue() -> void:
	if _has_active_run and _paused_phase != Phase.GAME_OVER:
		_leave_main_menu_to_table()
		player_left_hand.apply_severed_fingers(_menu_cached_left_severed)
		player_left_hand.equip_lucky_ring(_lucky_ring_equipped)
		diegetic_odds.set_probabilities(_enemy_probs)
		diegetic_odds.set_active(_lucky_ring_equipped, false)
		_phase = _paused_phase
		if _phase == Phase.PLAYER_CHOP_SELECT:
			player_right_hand.attach_to_socket(cleaver_rig.grip_socket)
			player_left_hand.move_to_world_transform(Vector3(0.03, 0.048, 0.145), Vector3.ZERO)
			player_left_hand.set_pose(HandController.Pose.ON_BLOCK)
			_apply_chop_highlight()
		elif _phase == Phase.TIE_CHOP_ENEMY_SELECT:
			player_right_hand.attach_to_socket(cleaver_rig.grip_socket)
			enemy_left_hand.move_to_world_transform(Vector3(0.03, 0.048, -0.105), Vector3(0.0, PI, 0.0))
			enemy_left_hand.set_pose(HandController.Pose.ON_BLOCK)
			_apply_chop_highlight()
		elif _phase == Phase.RING_PICK:
			_enter_ring_pick()
			return
		else:
			_reset_all_hands_home()
			camera_rig.reset_focus()
		_update_ui()
		return

	if _load_run_state():
		_has_active_run = true
		_leave_main_menu_to_table()
		if not _lucky_ring_equipped and _round_num == 1 and _jar_count == 0 and player_left_hand.get_attached_count() == 5:
			_intro_tutorial_active = not _has_seen_intro()
			_enter_ring_pick()
		else:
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
		"bo3_in_cycle": _bo3_in_cycle,
		"opponent_variant_idx": _opponent_variant_idx,
		"jar_count": _jar_count,
		"lucky_ring_equipped": _lucky_ring_equipped,
		"lucky_ring_reclaimed": _lucky_ring_reclaimed,
		"shop_items": jewelry_box.get_stored_item_ids(),
		"enemy_probs": _enemy_probs,
		"enemy_probs_round": _enemy_probs_round,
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
	_bo3_in_cycle = clampi(int(data.get("bo3_in_cycle", 0)), 0, 3)
	_opponent_variant_idx = maxi(int(data.get("opponent_variant_idx", 0)), 0)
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

	_lucky_ring_reclaimed = bool(data.get("lucky_ring_reclaimed", _round_num > 1))
	_lucky_ring_equipped = (not _lucky_ring_reclaimed) and bool(data.get("lucky_ring_equipped", false)) and player_left_hand.is_finger_attached("Thumb")
	player_left_hand.equip_lucky_ring(_lucky_ring_equipped)
	jewelry_box.clear_shop_items()
	jewelry_box.set_ring_in_box((not _lucky_ring_equipped) and (not _lucky_ring_reclaimed))
	jewelry_box.snap_lid(false)
	var saved_items: Variant = data.get("shop_items", [])
	if saved_items is Array:
		for item_id_var in (saved_items as Array):
			var sid := String(item_id_var)
			for cat in TrenchCoatMerchantRig.SHOP_CATALOG:
				if String(cat["id"]) == sid:
					jewelry_box.add_shop_item_instant(sid, int(cat["shape"]), cat["color"])
					break

	if opponent_rig != null:
		opponent_rig.snap_seated(_opponent_variant_idx)
	if host_rig != null:
		host_rig.snap_hidden()
	if merchant_rig != null:
		merchant_rig.visible = false

	_roll_enemy_strategy(_round_num)
	var saved_probs: Variant = data.get("enemy_probs", [])
	if saved_probs is Array and (saved_probs as Array).size() == 3:
		var sp := saved_probs as Array
		_enemy_profile["base_probs"] = [int(sp[0]), int(sp[1]), int(sp[2])]
		_enemy_probs_round = int(data.get("enemy_probs_round", _round_num))
		_refresh_live_enemy_odds()
	diegetic_odds.set_active(_lucky_ring_equipped, false)
	return true


func _clear_save_file() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


# ---------------------------------------------------------------------------
# Run & Round Setup + Composable Enemy Logic Profiles & Dynamic Odds
# ---------------------------------------------------------------------------

func _reset_match_throw_history() -> void:
	_match_throw_index = 0
	_last_player_throw = -1
	_prev_player_throw = -1
	_last_enemy_throw = -1
	_last_clash_outcome = -99


func _build_match_context() -> Dictionary:
	var repeated := (_last_player_throw >= 0 and _last_player_throw == _prev_player_throw)
	return EnemyLogic.make_context(
		_match_throw_index,
		_last_player_throw,
		_last_enemy_throw,
		_last_clash_outcome,
		repeated,
		_player_score,
		_enemy_score,
		_wins_needed,
		enemy_left_hand.get_missing_count() if enemy_left_hand != null else 0
	)


func _refresh_live_enemy_odds() -> void:
	if _enemy_profile.is_empty():
		return
	var eval := EnemyLogic.evaluate_probs(_enemy_profile, _build_match_context())
	var probs: Array[int] = eval["probs"]
	_enemy_probs = [probs[0], probs[1], probs[2]]
	if diegetic_odds != null:
		diegetic_odds.set_probabilities(_enemy_probs)
	if dev_menu != null:
		var trig: Array[String] = []
		for t in eval.get("triggered_rules", []):
			trig.append(String(t))
		dev_menu.update_enemy_logic_debug(_enemy_profile, _enemy_probs, trig)


func _roll_enemy_strategy(round_number: int) -> void:
	var prev_id := String(_enemy_profile.get("id", ""))
	_enemy_profile = EnemyLogic.build_profile_for_round(round_number, prev_id)
	_enemy_probs_round = round_number
	_reset_match_throw_history()
	_refresh_live_enemy_odds()


func _pick_enemy_throw() -> ThrowChoice:
	if _enemy_profile.is_empty():
		_roll_enemy_strategy(_round_num)
	var eval := EnemyLogic.pick_throw(_enemy_profile, _build_match_context())
	var probs: Array[int] = eval["probs"]
	_enemy_probs = [probs[0], probs[1], probs[2]]
	return int(eval["choice"]) as ThrowChoice


func _start_new_run(with_intro: bool = false) -> void:
	Engine.time_scale = 1.0
	_has_active_run = true
	_intro_tutorial_active = with_intro
	_round_num = 1
	_rounds_cleared = 0
	_total_fingers_won = 0
	_bo3_in_cycle = 0
	_opponent_variant_idx = 0
	_shop_hovered_idx = -1
	_shop_buying = false
	_jar_count = 0
	_anted_this_round = 0
	_enemy_anted_this_round = 0
	_ante_idle_timer = 0.0
	_enemy_ante_busy = false
	_round_cleared_flag = false
	_lucky_ring_equipped = false
	_lucky_ring_reclaimed = false
	_enemy_probs_round = -1
	_enemy_profile = {}
	_host_tell_shown_for_round = -1
	_reset_match_throw_history()

	if dialogue_box != null:
		dialogue_box.hide_dialogue()
	_clear_tutorial_focus(false)
	_hide_callout()
	if smoke_callout != null:
		smoke_callout.clear_all()

	_clear_table_ante_meshes()
	if _blood_splatter_holder != null:
		for ch in _blood_splatter_holder.get_children():
			ch.queue_free()
	finger_jar.clear_jar()
	cleaver_rig.return_to_rest()
	audio.stop_chop_windup()

	player_left_hand.restore_all_fingers()
	player_left_hand.equip_lucky_ring(false)
	player_right_hand.restore_all_fingers()
	enemy_left_hand.visible = true
	enemy_right_hand.visible = true
	enemy_left_hand.restore_all_fingers()
	enemy_right_hand.restore_all_fingers()

	if opponent_rig != null:
		opponent_rig.snap_seated(_opponent_variant_idx)
	if host_rig != null:
		host_rig.snap_hidden()
	if merchant_rig != null:
		merchant_rig.visible = false

	jewelry_box.reset_with_lucky_ring(false)
	diegetic_odds.set_active(false, false)
	_roll_enemy_strategy(1)

	_reset_all_hands_home()
	camera_rig.reset_focus()
	_enter_ring_pick()


func _enter_ring_pick() -> void:
	_wins_needed = 2
	_ante_required = 1
	_round_quota = _get_quota_for_round(1)
	_player_score = 0
	_enemy_score = 0
	if flap_board != null:
		flap_board.set_score(0, 0, true)

	if _intro_tutorial_active:
		# Beat 1: Host briefly materializes in the dark behind the opponent to offer the Lucky Ring courtesy
		_phase = Phase.RESOLVING
		_update_ui()
		_hide_callout()
		if host_rig != null:
			host_rig.fade_in(1, true, 1.05)
		jewelry_box.open_lid(0.46)
		camera_rig.set_focus_look(Vector3(5.0, -1.8, 0.0), -2.5)
		await get_tree().create_timer(0.65).timeout
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return
		await dialogue_box.say_id("intro_ring_1", "ALLOW ME TO OFFER A SMALL COURTESY.")
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return
		# Tilt down onto the open Jewelry Box as the Host slips quietly back into the shadows
		if host_rig != null:
			host_rig.fade_out(1.0)
		_set_tutorial_focus(
			jewelry_box.global_position + Vector3(0.06, 0.11, -0.11),
			Color(1.0, 0.78, 0.34),
			1.45,
			Vector3(-13.5, -18.5, 0.0),
			-10.0,
			0.36
		)
		await dialogue_box.say_id("intro_ring_2", "PUT IT ON. SEE IF THE NUMBERS SAVE YOU.")
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return
		_phase = Phase.RING_PICK
		player_left_hand.move_to_world_transform(Vector3(-0.08, 0.055, 0.25), Vector3(0.0, -0.08, 0.0))
		player_left_hand.set_pose(HandController.Pose.INSPECT)
		_update_ui()
		dialogue_box.show_persistent_id("intro_ring_prompt", "IT WON'T BITE... THE CLEAVER MIGHT.")
		return

	_phase = Phase.RING_PICK
	player_left_hand.move_to_world_transform(Vector3(-0.08, 0.055, 0.25), Vector3(0.0, -0.08, 0.0))
	player_left_hand.set_pose(HandController.Pose.INSPECT)
	_update_ui()
	jewelry_box.open_lid(0.42)
	camera_rig.set_focus_look(Vector3(-4.5, -10.5, 0.0), -4.0)
	_show_callout("LUCKY RING", "DRAG RING FROM BOX ONTO YOUR LEFT THUMB", Color(1.0, 0.86, 0.42), 0.0)


func _on_equip_lucky_ring() -> void:
	if not _can_equip_ring_now():
		return
	var from_ring_pick := (_phase == Phase.RING_PICK)
	_phase = Phase.RESOLVING
	_update_ui()
	if _intro_tutorial_active:
		dialogue_box.hide_dialogue()
		_clear_tutorial_focus(false)

	jewelry_box.set_ring_hovered(false)
	if not jewelry_box.is_open():
		jewelry_box.open_lid(0.22)
		await get_tree().create_timer(0.22).timeout

	# Lift Player Left Hand into the warm spotlight so the Thumb is ready for the Golden Lucky Ring
	player_left_hand.move_to_world_transform(Vector3(-0.04, 0.068, 0.22), Vector3(0.0, -0.06, 0.0))
	player_left_hand.set_pose(HandController.Pose.INSPECT)

	# 1. Reach Right Hand into the open Jewelry Box and pinch the Golden Lucky Ring out!
	var box_ring_pt := jewelry_box.get_ring_world_pos()
	var pick_yaw := deg_to_rad(-32.0)
	var pick_hover_rot := Vector3(deg_to_rad(-8.0), pick_yaw, 0.0)
	var pick_dip_rot := Vector3(deg_to_rad(-18.0), pick_yaw, 0.0)
	player_right_hand.set_pose(HandController.Pose.GRAB_PIN)
	player_right_hand.move_to_world_transform(
		_compute_right_hand_pos_for_carried_finger(box_ring_pt + Vector3(0.0, 0.075, 0.0), pick_hover_rot),
		pick_hover_rot
	)
	await get_tree().create_timer(0.26).timeout

	player_right_hand.move_to_world_transform(
		_compute_right_hand_pos_for_carried_finger(box_ring_pt + Vector3(0.0, 0.006, 0.0), pick_dip_rot),
		pick_dip_rot
	)
	await get_tree().create_timer(0.18).timeout

	# Pluck the gleaming Lucky Ring from the velvet cushion!
	jewelry_box.set_ring_in_box(false)
	audio.play_jar_drop()
	var carried_ring := LUCKY_RING_MODEL.instantiate() as Node3D
	player_right_hand.model_root.add_child(carried_ring)
	PSXMaterialHelper.apply_psx_materials(carried_ring, "lucky_ring", Color.WHITE, 0.0)
	carried_ring.position = CARRIED_FINGER_MODEL_POS
	carried_ring.scale = Vector3.ONE * 1.12
	carried_ring.rotation = Vector3(deg_to_rad(8.0), deg_to_rad(-24.0), deg_to_rad(18.0))

	# 2. Lift ring out of chest & swing across to Left Hand Thumb
	player_right_hand.move_to_world_transform(
		_compute_right_hand_pos_for_carried_finger(box_ring_pt + Vector3(0.0, 0.09, 0.0), pick_hover_rot),
		pick_hover_rot
	)
	camera_rig.set_focus_look(Vector3(-4.0, 1.0, 0.0), -3.5)
	jewelry_box.close_lid(0.32)
	await get_tree().create_timer(0.22).timeout

	var thumb_ring_pt := player_left_hand.get_thumb_ring_world_pos()
	var slip_yaw := deg_to_rad(44.0)
	var slip_hover_rot := Vector3(deg_to_rad(-6.0), slip_yaw, deg_to_rad(-6.0))
	var slip_seat_rot := Vector3(deg_to_rad(-12.0), slip_yaw, deg_to_rad(8.0))
	player_right_hand.move_to_world_transform(
		_compute_right_hand_pos_for_carried_finger(thumb_ring_pt + Vector3(0.04, 0.045, -0.025), slip_hover_rot),
		slip_hover_rot
	)
	await get_tree().create_timer(0.28).timeout

	# 3. Slide the golden ring snugly onto Left Hand Thumb!
	player_right_hand.move_to_world_transform(
		_compute_right_hand_pos_for_carried_finger(thumb_ring_pt, slip_seat_rot),
		slip_seat_rot
	)
	await get_tree().create_timer(0.20).timeout

	if is_instance_valid(carried_ring):
		carried_ring.visible = false
		carried_ring.queue_free()

	_lucky_ring_equipped = true
	player_left_hand.equip_lucky_ring(true)
	audio.play_finger_select_tick()
	camera_rig.add_trauma(0.18)
	_pulse_impact_light(Color(1.0, 0.86, 0.38), 1.8)
	if not _intro_tutorial_active:
		_show_callout("LUCKY RING EQUIPPED", "DEALER'S ODDS REVEALED  •  PROTECT YOUR THUMB", Color(1.0, 0.88, 0.44), 1.55)

	# Materialize the diegetic 3D Rock / Paper / Scissors odds above the table!
	diegetic_odds.set_probabilities(_enemy_probs)
	diegetic_odds.set_active(true, false)
	await get_tree().create_timer(0.26).timeout

	player_right_hand.return_to_home()
	player_right_hand.set_pose(HandController.Pose.IDLE)
	await get_tree().create_timer(0.32).timeout

	if from_ring_pick and _intro_tutorial_active:
		# Beat 2a: Tilt up onto floating 3D RPS Odds with soft golden backlight halo
		_set_tutorial_focus(
			diegetic_odds.global_position + Vector3(0.0, 0.02, -0.14),
			Color(1.0, 0.80, 0.36),
			1.55,
			Vector3(6.5, 0.0, 0.0),
			-9.5,
			0.56
		)
		await get_tree().create_timer(0.36).timeout
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return
		await dialogue_box.say_id("intro_odds_1", "EVERY PLAYER HERE HAS A LEAN.")
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return

		# Beat 2b: Tilt down onto Player's Left Hand & Thumb with warm amber glow behind it
		var inspect_hand_pos := Vector3(-0.04, 0.072, 0.22)
		player_left_hand.move_to_world_transform(inspect_hand_pos, Vector3(0.0, -0.06, 0.0))
		player_left_hand.set_pose(HandController.Pose.INSPECT)
		_set_tutorial_focus(
			inspect_hand_pos + Vector3(0.0, 0.05, -0.11),
			Color(1.0, 0.72, 0.30),
			1.35,
			Vector3(-18.5, 5.5, 0.0),
			-9.0,
			0.36
		)
		await get_tree().create_timer(0.36).timeout
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return
		await dialogue_box.say_id("intro_thumb_1", "A RING ONLY SERVES ATTACHED FLESH.")
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return

		dialogue_box.hide_dialogue()
		_clear_tutorial_focus(true)
		await get_tree().create_timer(0.22).timeout
		_setup_round(1)
	elif from_ring_pick:
		_setup_round(1)
	else:
		player_left_hand.move_to_world_transform(Vector3(-0.10, 0.06, 0.24), Vector3(0.0, -0.12, 0.0))
		player_left_hand.set_pose(HandController.Pose.INSPECT)
		camera_rig.set_focus_look(Vector3(-5.0, 3.5, 0.0), -2.5)
		_phase = Phase.BETWEEN_ROUNDS
		_save_run_state()
		_update_ui()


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
	_wins_needed = 2
	_ante_required = mini(1 + ((_round_num - 1) / 3), 3)
	_round_quota = _get_quota_for_round(_round_num)
	_player_score = 0
	_enemy_score = 0
	_anted_this_round = 0
	_enemy_anted_this_round = 0
	_ante_idle_timer = 0.0
	_enemy_ante_busy = false
	_round_cleared_flag = false
	if flap_board != null:
		flap_board.set_score(0, 0, true)

	# Roll a fresh Dealer strategy whenever entering a new round!
	if _enemy_probs_round != _round_num:
		_roll_enemy_strategy(_round_num)
	diegetic_odds.set_probabilities(_enemy_probs)
	diegetic_odds.set_active(_lucky_ring_equipped, false)
	jewelry_box.close_lid(0.28)

	_clear_table_ante_meshes()
	cleaver_rig.return_to_rest()
	enemy_left_hand.visible = true
	enemy_right_hand.visible = true
	# Fresh enemy hand each round if they're missing digits
	if enemy_left_hand.get_attached_count() < 5:
		enemy_left_hand.restore_all_fingers()
	_reset_all_hands_home()
	camera_rig.reset_focus()

	var total_available: int = player_left_hand.get_attached_count() + _jar_count
	if total_available <= 0:
		_enter_game_over()
		return

	_ante_total_to_pay = mini(_ante_required, total_available)
	_ante_remaining = _ante_total_to_pay
	_anted_this_round = 0

	if _intro_tutorial_active and _round_num == 1:
		# Beat 3: Dealer goes FIRST to demonstrate anteing into the Pot Tray!
		_phase = Phase.RESOLVING
		_save_run_state()
		_update_ui()
		_hide_callout()
		_set_tutorial_focus(
			pot_tray.global_position + Vector3(0.05, 0.08, -0.11),
			Color(1.0, 0.44, 0.24),
			1.45,
			Vector3(-8.5, 9.5, 0.0),
			-8.0,
			0.40
		)
		await get_tree().create_timer(0.38).timeout
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return
		await dialogue_box.say_id("intro_ante_1", "ONE FINGER TO PLAY. ALLOW ME TO GO FIRST.")
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return

		# Dealer immediately chops their own finger into the Pot Tray first!
		dialogue_box.hide_dialogue()
		_clear_tutorial_focus(false)
		_enemy_ante_busy = true
		await _play_enemy_ante_chops(_ante_total_to_pay, true)
		_enemy_ante_busy = false
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return

		# Tilt subtly back to Player's Left Hand & empty Jar to make their turn unmistakable
		_set_tutorial_focus(
			player_left_hand.global_position + Vector3(0.0, 0.05, -0.06),
			Color(1.0, 0.72, 0.34),
			1.25,
			Vector3(-12.0, 8.0, 0.0),
			-6.0,
			0.36
		)
		await get_tree().create_timer(0.28).timeout
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return
		await dialogue_box.say_id("intro_ante_2", "YOUR TURN. THE GLASS IS EMPTY... YOUR HAND ISN'T... YET.")
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return
		_clear_tutorial_focus(true)
		_phase = Phase.ANTE
		_update_ui()
		dialogue_box.show_persistent_id("intro_ante_prompt", "MATCH MY ANTE. JUST ONE.")
		return

	# Occasional Host tell delivery (guaranteed on Match 2 to introduce NPC habits, rare on later matches!)
	var tell_lines: Array = _enemy_profile.get("host_tell_lines", [])
	if bool(_enemy_profile.get("show_host_tell", false)) and not tell_lines.is_empty() and _host_tell_shown_for_round != _round_num:
		_host_tell_shown_for_round = _round_num
		_phase = Phase.RESOLVING
		_save_run_state()
		_update_ui()
		_hide_callout()
		var shoulder_side := 1 if (_round_num % 2 == 0) else -1
		if host_rig != null:
			host_rig.fade_in(shoulder_side, true, 1.0)
		camera_rig.set_focus_look(Vector3(5.8, -1.8 * float(shoulder_side), 0.0), -3.0)
		await get_tree().create_timer(0.75).timeout
		if _phase == Phase.MAIN_MENU:
			return
		for line_var in tell_lines:
			var line_txt := String(line_var)
			if line_txt != "":
				await dialogue_box.say_and_wait(line_txt, 34.0)
				if _phase == Phase.MAIN_MENU:
					return
		dialogue_box.hide_dialogue()
		if host_rig != null:
			host_rig.fade_out(1.15)
		camera_rig.reset_focus()
		await get_tree().create_timer(0.32).timeout
		if _phase == Phase.MAIN_MENU:
			return

	_phase = Phase.ANTE
	_save_run_state()
	_update_ui()
	_show_callout("ANTE %d" % _ante_total_to_pay, "CLICK HAND TO CHOP  •  OR DRAG FROM JAR TO TRAY", Color(0.96, 0.88, 0.72), 2.1)


func _get_quota_for_round(r: int) -> int:
	match r:
		1:
			return 2
		2:
			return 4
		3:
			return 7
		4:
			return 11
		_:
			return 11 + (r - 4) * 4


# ---------------------------------------------------------------------------
# Phase 1: Symmetrical Ante — Pay From Your Hand OR From Your Jar, Then Dealer Matches!
# ---------------------------------------------------------------------------

func _on_ante_pressed() -> void:
	if _phase != Phase.ANTE or _ante_remaining <= 0:
		return
	if player_left_hand.get_attached_count() <= 0:
		# No attached fingers left — automatically pull from Jar if available
		if _jar_count > 0:
			_on_ante_from_jar_pressed()
		return

	if _intro_tutorial_active:
		dialogue_box.hide_dialogue()
		_clear_tutorial_focus(false)

	_phase = Phase.RESOLVING
	_update_ui()
	await _begin_player_self_chop_selection()


func _on_ante_from_jar_pressed() -> void:
	if _phase != Phase.ANTE or _ante_remaining <= 0 or _jar_count <= 0:
		return

	if _intro_tutorial_active:
		dialogue_box.hide_dialogue()
		_clear_tutorial_focus(false)

	_phase = Phase.RESOLVING
	_update_ui()

	# Physically reach into your Finger Jar, pluck 1 severed finger out, and drop it into the Pot Tray!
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
	await get_tree().create_timer(0.24).timeout

	player_right_hand.move_to_world_transform(
		_compute_right_hand_pos_for_carried_finger(jar_mouth + Vector3(0.0, -0.14, 0.0), jar_dip_rot),
		jar_dip_rot
	)
	await get_tree().create_timer(0.18).timeout

	_jar_count -= 1
	finger_jar.pop_one_finger()
	audio.play_jar_drop()
	var held := _attach_carried_finger_to_right_hand(-36.0)
	_update_ui()

	# Lift cleanly out of the glass jar and carry over to the Pot Tray
	player_right_hand.move_to_world_transform(
		_compute_right_hand_pos_for_carried_finger(jar_mouth + Vector3(0.0, 0.05, 0.0), jar_lift_rot),
		jar_lift_rot
	)
	await get_tree().create_timer(0.18).timeout

	var drop_pt := pot_tray.get_tray_center_world_pos() + Vector3(0.0, 0.085, 0.0)
	var drop_yaw := deg_to_rad(46.0)
	var drop_rot := Vector3(deg_to_rad(-10.0), drop_yaw, 0.0)
	player_right_hand.move_to_world_transform(
		_compute_right_hand_pos_for_carried_finger(drop_pt, drop_rot),
		drop_rot
	)
	camera_rig.set_focus_look(Vector3(-3.5, 5.5, 0.0), -2.0)
	await get_tree().create_timer(0.22).timeout

	if is_instance_valid(held):
		held.visible = false
		held.queue_free()
	player_right_hand.set_pose(HandController.Pose.IDLE)
	_spawn_table_ante_finger(drop_pt, _anted_this_round, maxi(_ante_total_to_pay, 1))
	_anted_this_round += 1
	_ante_remaining = maxi(_ante_remaining - 1, 0)
	camera_rig.add_trauma(0.18)
	_update_ui()
	await get_tree().create_timer(0.26).timeout

	player_right_hand.return_to_home()
	await _continue_player_ante_payment()


func _continue_player_ante_payment() -> void:
	if _ante_remaining > 0:
		var has_hand := player_left_hand.get_attached_count() > 0
		var has_jar := _jar_count > 0
		# If player has BOTH options, return cleanly to Phase.ANTE so they can pick Chop OR Jar for the next finger!
		if has_hand and has_jar:
			player_right_hand.detach_from_socket()
			player_right_hand.return_to_home()
			player_right_hand.set_pose(HandController.Pose.IDLE)
			cleaver_rig.lift_after_chop()
			player_left_hand.clear_finger_highlight()
			player_left_hand.return_to_home()
			player_left_hand.set_pose(HandController.Pose.REST_LEFT)
			camera_rig.reset_focus()
			_phase = Phase.ANTE
			_update_ui()
			var plural := "FINGER" if _ante_remaining == 1 else "FINGERS"
			_show_callout("ANTE %d MORE %s" % [_ante_remaining, plural], "CHOP OWN HAND OR PULL FROM JAR", Color(0.96, 0.88, 0.72), 1.4)
			return
		if has_hand:
			await _begin_player_self_chop_selection()
			return
		if has_jar:
			_phase = Phase.ANTE
			await _on_ante_from_jar_pressed()
			return

	# Player finished anteing — return hands home & have the Dealer match the exact same Ante into the Pot Tray!
	player_right_hand.detach_from_socket()
	player_right_hand.return_to_home()
	player_right_hand.set_pose(HandController.Pose.IDLE)
	cleaver_rig.lift_after_chop()
	player_left_hand.clear_finger_highlight()
	player_left_hand.return_to_home()
	player_left_hand.set_pose(HandController.Pose.REST_LEFT)
	camera_rig.reset_focus()
	await get_tree().create_timer(0.28).timeout

	# Dealer matches any remaining Ante owed into the Pot Tray (skipping if Dealer already went first!)
	var enemy_owes := maxi(_anted_this_round - _enemy_anted_this_round, 0)
	if enemy_owes > 0:
		_enemy_ante_busy = true
		await _play_enemy_ante_chops(enemy_owes, false)
		_enemy_ante_busy = false

	if _intro_tutorial_active:
		# Beat 4: Tilt gently onto the loaded Pot Tray + warm gold glow behind it
		_hide_callout()
		_set_tutorial_focus(
			pot_tray.global_position + Vector3(-0.02, 0.07, -0.11),
			Color(1.0, 0.78, 0.34),
			1.55,
			Vector3(-8.5, 14.0, 0.0),
			-8.5,
			0.38
		)
		await get_tree().create_timer(0.34).timeout
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return
		await dialogue_box.say_id("intro_bo3_1", "A FINGER FOR A FINGER...")
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return
		await dialogue_box.say_id("intro_bo3_2", "WINNER TAKES ALL.")
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return
		dialogue_box.hide_dialogue()
		_clear_tutorial_focus(true)
		_intro_tutorial_active = false
		_mark_intro_seen()
		_phase = Phase.CHOOSE
		_update_ui()
		return

	camera_rig.reset_focus()
	_phase = Phase.CHOOSE
	_update_ui()
	var bo_num := _wins_needed * 2 - 1
	_show_callout("POT SET — %d FINGERS" % pot_tray.get_finger_count(), "BEST OF %d  •  WINNER TAKES THE POT" % bo_num, Color(0.96, 0.90, 0.76), 1.35)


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
	var sub := "HOVER & CLICK A FINGER TO CHOP"
	if _ante_remaining > 1:
		sub = "ANTE %d MORE   •   " % _ante_remaining + sub
	_show_callout("CHOOSE YOUR FINGER", sub, Color(1.0, 0.44, 0.34), 1.5)


func _cycle_chop_selection(dir: int) -> void:
	if (_phase != Phase.PLAYER_CHOP_SELECT and _phase != Phase.TIE_CHOP_ENEMY_SELECT) or _chop_candidates.is_empty():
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
	if _phase == Phase.TIE_CHOP_ENEMY_SELECT:
		enemy_left_hand.highlight_finger(fname, Color(1.0, 0.84, 0.30))
		cleaver_rig.hover_over_target(enemy_left_hand.get_finger_chop_world_pos(fname), false)
	else:
		player_left_hand.highlight_finger(fname, Color(1.0, 0.38, 0.24))
		cleaver_rig.hover_over_target(player_left_hand.get_finger_chop_world_pos(fname), false)


func _on_confirm_active_chop() -> void:
	if _phase == Phase.TIE_CHOP_ENEMY_SELECT:
		await _on_confirm_tie_enemy_chop()
	elif _phase == Phase.PLAYER_CHOP_SELECT:
		await _on_confirm_player_chop()


func _on_confirm_player_chop() -> void:
	if _phase != Phase.PLAYER_CHOP_SELECT or _chop_candidates.is_empty():
		return
	_phase = Phase.RESOLVING
	_update_ui()

	var fname := _chop_candidates[_chop_selected_idx]
	var chop_pt := player_left_hand.get_finger_chop_world_pos(fname)

	_show_callout("CHOP", _format_finger_label(fname) + " SEVERED", Color(0.92, 0.30, 0.26), 0.78)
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

	# If the player chopped their Lucky-Ring Thumb, pop the ring back into the Jewelry Box & flicker out the Odds!
	if res.get("dropped_ring", false):
		_lucky_ring_equipped = false
		var ring_from: Vector3 = res.get("ring_world_pos", sever_pos)
		jewelry_box.return_ring_from_world(ring_from)
		diegetic_odds.set_active(false, true)
		_show_callout("LUCKY RING LOST!", "RETURNED TO JEWELRY BOX", Color(1.0, 0.72, 0.28), 1.45)

	camera_rig.add_trauma(0.78)
	lamp_rig.add_impulse(1.3)
	_pulse_impact_light(Color(1.0, 0.14, 0.12), 4.6)
	_trigger_screen_flash(Color(0.95, 0.12, 0.12), 0.72)
	await _do_hit_stop(0.075)

	# Spawn the freshly chopped finger cleanly ABOVE the blood splatter on the Chopping Block!
	var pop_vel := Vector3(randf_range(-0.016, 0.016), 0.085, randf_range(-0.016, 0.010))
	var pop_ang := Vector3(randf_range(-1.1, 1.1), randf_range(-1.4, 1.4), randf_range(-1.1, 1.1))
	var spawn_x := clampf(sever_pos.x, -0.05, 0.12)
	var spawn_z := clampf(sever_pos.z - 0.01, -0.04, 0.08)
	var spawn_pos := Vector3(spawn_x, maxf(sever_pos.y, 0.052) + 0.014, spawn_z)
	finger_grabber.spawn_loose_finger(spawn_pos, pop_vel, pop_ang, "chop")

	# Pull hand & cleaver cleanly back so the player can grab the glowing loose finger and drop it into the Pot Tray!
	player_right_hand.detach_from_socket()
	player_right_hand.return_to_home()
	player_right_hand.set_pose(HandController.Pose.IDLE)
	cleaver_rig.lift_after_chop()
	player_left_hand.clear_finger_highlight()
	player_left_hand.return_to_home()
	player_left_hand.set_pose(HandController.Pose.REST_LEFT)
	camera_rig.reset_focus()
	await get_tree().create_timer(0.24).timeout

	_phase = Phase.ANTE
	_update_ui()
	_show_callout("GRAB & ANTE", "DRAG YOUR FINGER INTO THE POT TRAY", Color(0.98, 0.86, 0.56), 1.6)


func _spawn_table_ante_finger(from_world: Vector3, _slot_index: int, _total_slots: int) -> void:
	# Every wagered or severed finger goes cleanly into the Pot Tray beside the Chopping Block!
	pot_tray.add_finger_from_world(from_world)


func _play_delayed_tray_thud(delay_sec: float) -> void:
	await get_tree().create_timer(delay_sec).timeout
	if is_inside_tree():
		audio.play_finger_select_tick()


func _clear_table_ante_meshes() -> void:
	for n in _table_ante_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_table_ante_nodes.clear()
	if pot_tray != null:
		pot_tray.reset_instant()
	if finger_grabber != null:
		finger_grabber.clear_all_loose_props(false)


# ---------------------------------------------------------------------------
# Phase 1b: Dealer Matches the Ante Into the Pot Tray Before BO3 Begins!
# ---------------------------------------------------------------------------

func _trigger_enemy_impatient_ante() -> void:
	if _enemy_ante_busy or _phase != Phase.ANTE:
		return
	var to_chop := maxi(_ante_total_to_pay - _enemy_anted_this_round, 0)
	if to_chop <= 0:
		return
	_enemy_ante_busy = true
	_phase = Phase.RESOLVING
	_update_ui()

	await _play_enemy_ante_chops(to_chop, true)
	_enemy_ante_busy = false

	if _phase == Phase.MAIN_MENU or _phase == Phase.GAME_OVER:
		return
	camera_rig.reset_focus()
	_phase = Phase.ANTE
	_update_ui()
	var plural := "FINGER" if _ante_remaining == 1 else "FINGERS"
	var hint := "CLICK YOUR HAND TO CHOP" if _jar_count <= 0 else "CLICK YOUR HAND OR DRAG FROM JAR"
	_show_callout("MATCH THE DEALER (%d %s)" % [_ante_remaining, plural], hint, Color(1.0, 0.84, 0.44), 2.4)


func _play_enemy_ante_chops(count: int, is_first_ante: bool = false) -> void:
	enemy_left_hand.move_to_world_transform(Vector3(0.03, 0.048, -0.105), Vector3(0.0, PI, 0.0))
	enemy_left_hand.set_pose(HandController.Pose.ON_BLOCK)
	enemy_right_hand.attach_to_socket(cleaver_rig.grip_socket)
	player_left_hand.set_pose(HandController.Pose.REST_LEFT)
	player_right_hand.set_pose(HandController.Pose.IDLE)

	camera_rig.set_focus_look(Vector3(-5.2, 0.5, 0.0), -4.5)
	var plural := "FINGER" if count == 1 else "FINGERS"
	var title := "DEALER ANTES FIRST" if is_first_ante else "DEALER MATCHES ANTE"
	_show_callout(title, "CHOPPING %d %s INTO THE POT" % [count, plural], Color(0.96, 0.86, 0.50), 1.0)
	await get_tree().create_timer(0.36).timeout

	for i in range(count):
		if enemy_left_hand.get_attached_count() <= 0:
			enemy_left_hand.restore_all_fingers()
		var candidates := enemy_left_hand.get_attached_fingers_screen_order()
		var chosen_name := candidates[randi() % candidates.size()]
		var scan_steps := mini(candidates.size(), 3 if count > 1 else 4)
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
			await get_tree().create_timer(0.13 if step < scan_steps - 1 else 0.24).timeout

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

		camera_rig.add_trauma(0.74)
		lamp_rig.add_impulse(1.25)
		_pulse_impact_light(Color(1.0, 0.82, 0.35), 4.2)
		_trigger_screen_flash(Color(1.0, 0.26, 0.18), 0.45)
		await _do_hit_stop(0.065)

		pot_tray.add_finger_from_world(sever_pos)
		_enemy_anted_this_round += 1
		_play_delayed_tray_thud(0.24)
		_update_ui()
		await get_tree().create_timer(0.32).timeout

	enemy_right_hand.detach_from_socket()
	cleaver_rig.lift_after_chop()
	enemy_left_hand.clear_finger_highlight()
	enemy_left_hand.return_to_home()
	enemy_left_hand.set_pose(HandController.Pose.REST_LEFT)
	enemy_right_hand.return_to_home()
	enemy_right_hand.set_pose(HandController.Pose.IDLE)
	await get_tree().create_timer(0.34).timeout


func _play_enemy_self_chop() -> void:
	# Kept for Dev Menu quick-test trigger
	await _play_enemy_ante_chops(1, false)
	camera_rig.reset_focus()
	_phase = Phase.CHOOSE
	_update_ui()


# ---------------------------------------------------------------------------
# Phase 2: 100% Mouse-Driven RPS Throw (3 Pumps -> Slow-Mo Aim -> Whip Slam)
# ---------------------------------------------------------------------------

func _on_mouse_rps_pump_beat(beat_index: int, _beat_word: String) -> void:
	audio.play_rps_beat(beat_index)
	_pulse_impact_light(Color(1.0, 0.84, 0.52), 0.75 + float(beat_index) * 0.35)


func _on_mouse_rps_slow_mo() -> void:
	audio.play_coat_rustle()
	_pulse_impact_light(Color(0.92, 0.88, 0.74), 1.45)


func _on_mouse_rps_choice_hovered(_choice_index: int) -> void:
	audio.play_dialogue_blip()


func _on_mouse_rps_slammed(choice_index: int, slam_intensity: float) -> void:
	if _phase != Phase.CHOOSE:
		return
	_phase = Phase.RESOLVING
	_update_ui()

	var player_choice: ThrowChoice = choice_index as ThrowChoice
	var enemy_choice: ThrowChoice = _pick_enemy_throw()
	camera_rig.set_focus_look(Vector3(-2.8, -1.5, 0.0), -2.5)

	enemy_right_hand.play_throw(int(enemy_choice))

	# Velocity-reactive slam crunch (hitstop, camera punch, lamp sway & flash scale with whip speed!)
	var slam_trauma := mouse_rps.compute_slam_trauma(slam_intensity)
	var slam_hitstop := mouse_rps.compute_hitstop_sec(slam_intensity)
	var slam_lamp := lerpf(0.65, 1.65, slam_intensity)
	var slam_light_scale := lerpf(0.75, 1.30, slam_intensity)

	camera_rig.add_trauma(slam_trauma)
	lamp_rig.add_impulse(slam_lamp)

	var outcome := _evaluate_rps(player_choice, enemy_choice)
	audio.play_rps_finale(outcome)
	if outcome == 1:
		_pulse_impact_light(Color(1.0, 0.86, 0.42), 4.2 * slam_light_scale)
		_trigger_screen_flash(Color(1.0, 0.84, 0.40), clampf(0.32 + slam_intensity * 0.24, 0.0, 0.75))
	elif outcome == -1:
		_pulse_impact_light(Color(1.0, 0.16, 0.14), 4.6 * slam_light_scale)
		_trigger_screen_flash(Color(0.96, 0.12, 0.12), clampf(0.48 + slam_intensity * 0.28, 0.0, 0.85))
	else:
		_pulse_impact_light(Color(0.85, 0.88, 0.92), 2.5 * slam_light_scale)
		_trigger_screen_flash(Color(0.85, 0.85, 0.90), clampf(0.18 + slam_intensity * 0.16, 0.0, 0.45))

	await _do_hit_stop(slam_hitstop)

	if outcome == 1:
		_player_score += 1
		if flap_board != null:
			flap_board.set_score(_player_score, _enemy_score, false)
			audio.play_flap_flip()
		player_right_hand.play_win_punch()
		enemy_right_hand.play_hit_recoil()
		camera_rig.add_trauma(0.28 + slam_intensity * 0.25)
		if smoke_callout != null:
			smoke_callout.show_outcome("WIN", Color(0.96, 0.88, 0.62, 1.0))

	elif outcome == -1:
		_enemy_score += 1
		if flap_board != null:
			flap_board.set_score(_player_score, _enemy_score, false)
			audio.play_flap_flip()
		player_right_hand.play_hit_recoil()
		enemy_right_hand.play_win_punch()
		camera_rig.add_trauma(0.44 + slam_intensity * 0.30)
		if smoke_callout != null:
			smoke_callout.show_outcome("LOSE", Color(0.92, 0.40, 0.34, 1.0))

	else:
		player_right_hand.trigger_flash(Color(0.9, 0.9, 0.95), 0.35)
		enemy_right_hand.trigger_flash(Color(0.9, 0.9, 0.95), 0.35)
		camera_rig.add_trauma(0.26 + slam_intensity * 0.16)
		if smoke_callout != null:
			smoke_callout.show_outcome("TIE", Color(0.86, 0.84, 0.80, 1.0))

	# Record match history & immediately refresh live enemy probabilities for the next throw!
	_prev_player_throw = _last_player_throw
	_last_player_throw = int(player_choice)
	_last_enemy_throw = int(enemy_choice)
	_last_clash_outcome = outcome
	_match_throw_index += 1
	_refresh_live_enemy_odds()

	_update_ui()
	await get_tree().create_timer(0.85).timeout
	if outcome == 0:
		await _begin_tie_chop_sequence()
	else:
		await _after_clash_continue()


# ---------------------------------------------------------------------------
# Tactile Physics Grabber Callbacks (Jar Pluck, Ante Drop, Magnetic Stump/Ring Snap, Roll-Off Loss)
# ---------------------------------------------------------------------------

func _on_grabber_prop_picked_up(_prop: GrabbableProp) -> void:
	audio.play_finger_select_tick()


func _on_grabber_finger_plucked_from_jar(_prop: GrabbableProp) -> void:
	if _jar_count > 0:
		_jar_count -= 1
		finger_jar.pop_one_finger_instant()
	audio.play_jar_drop()
	if _intro_tutorial_active and _phase == Phase.ANTE:
		dialogue_box.hide_dialogue()
		_clear_tutorial_focus(false)
	_update_ui()


func _on_grabber_ring_plucked_from_box(_prop: GrabbableProp) -> void:
	audio.play_jar_drop()
	if _intro_tutorial_active and _phase == Phase.RING_PICK:
		dialogue_box.hide_dialogue()
		_clear_tutorial_focus(false)
	# Lift Left Hand into the warm spotlight so the Thumb ring socket is super clear!
	player_left_hand.move_to_world_transform(Vector3(-0.04, 0.068, 0.22), Vector3(0.0, -0.06, 0.0))
	player_left_hand.set_pose(HandController.Pose.INSPECT)
	camera_rig.set_focus_look(Vector3(-4.0, 1.0, 0.0), -3.5)


func _on_grabber_finger_snapped_to_stump(_prop: GrabbableProp, finger_name: String) -> void:
	var res: Dictionary = player_left_hand.reattach_specific_finger(finger_name)
	if res.get("reattached", false):
		audio.play_finger_reattach()
		camera_rig.add_trauma(0.24)
		lamp_rig.add_impulse(0.36)
		_pulse_impact_light(Color(0.96, 0.45, 0.32), 0.95)
		_show_callout(
			"REATTACHED " + _format_finger_label(String(res["name"])),
			"LEFT HAND %d / 5" % player_left_hand.get_attached_count(),
			Color(0.94, 0.86, 0.66),
			0.95
		)
	if _can_equip_ring_now():
		jewelry_box.open_lid(0.32)
	_save_run_state()
	_update_ui()


func _on_grabber_finger_anted(_prop: GrabbableProp) -> void:
	if _phase != Phase.ANTE or _ante_remaining <= 0:
		return
	if _intro_tutorial_active:
		dialogue_box.hide_dialogue()
		_clear_tutorial_focus(false)

	_anted_this_round += 1
	_ante_remaining = maxi(_ante_remaining - 1, 0)
	audio.play_finger_select_tick()
	camera_rig.add_trauma(0.18)
	_pulse_impact_light(Color(1.0, 0.80, 0.36), 1.4)
	_update_ui()

	if _ante_remaining <= 0:
		_phase = Phase.RESOLVING
		_update_ui()
		await get_tree().create_timer(0.36).timeout
		await _continue_player_ante_payment()
	else:
		var plural := "FINGER" if _ante_remaining == 1 else "FINGERS"
		_show_callout("ANTE %d MORE %s" % [_ante_remaining, plural], "CLICK HAND TO CHOP  •  OR DRAG FROM JAR", Color(0.96, 0.88, 0.72), 1.4)


func _on_grabber_finger_returned_to_jar(_prop: GrabbableProp) -> void:
	_jar_count += 1
	finger_jar.drop_finger(0.0)
	audio.play_jar_drop()
	_update_ui()


func _on_grabber_ring_snapped_to_thumb(_prop: GrabbableProp) -> void:
	var from_ring_pick := (_phase == Phase.RING_PICK)
	_phase = Phase.RESOLVING
	_lucky_ring_equipped = true
	player_left_hand.equip_lucky_ring(true)
	jewelry_box.close_lid(0.30)
	audio.play_peg_click()
	audio.play_finger_select_tick()
	camera_rig.add_trauma(0.22)
	_pulse_impact_light(Color(1.0, 0.86, 0.38), 1.8)
	_update_ui()

	diegetic_odds.set_probabilities(_enemy_probs)
	diegetic_odds.set_active(true, false)
	if not _intro_tutorial_active:
		_show_callout("LUCKY RING EQUIPPED", "DEALER'S ODDS REVEALED  •  PROTECT YOUR THUMB", Color(1.0, 0.88, 0.44), 1.45)
	await get_tree().create_timer(0.36).timeout

	if from_ring_pick and _intro_tutorial_active:
		# Beat 2a: Tilt up onto floating 3D RPS Odds with soft golden backlight halo
		_set_tutorial_focus(
			diegetic_odds.global_position + Vector3(0.0, 0.02, -0.14),
			Color(1.0, 0.80, 0.36),
			1.55,
			Vector3(6.5, 0.0, 0.0),
			-9.5,
			0.56
		)
		await get_tree().create_timer(0.36).timeout
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return
		await dialogue_box.say_id("intro_odds_1", "EVERY PLAYER HERE HAS A LEAN.")
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return

		# Beat 2b: Tilt down onto Player's Left Hand & Thumb with warm amber glow behind it
		var inspect_hand_pos := Vector3(-0.04, 0.072, 0.22)
		player_left_hand.move_to_world_transform(inspect_hand_pos, Vector3(0.0, -0.06, 0.0))
		player_left_hand.set_pose(HandController.Pose.INSPECT)
		_set_tutorial_focus(
			inspect_hand_pos + Vector3(0.0, 0.05, -0.11),
			Color(1.0, 0.72, 0.30),
			1.35,
			Vector3(-18.5, 5.5, 0.0),
			-9.0,
			0.36
		)
		await get_tree().create_timer(0.36).timeout
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return
		await dialogue_box.say_id("intro_thumb_1", "A RING ONLY SERVES ATTACHED FLESH.")
		if not _intro_tutorial_active or _phase == Phase.MAIN_MENU:
			return

		dialogue_box.hide_dialogue()
		_clear_tutorial_focus(true)
		await get_tree().create_timer(0.22).timeout
		_setup_round(1)
	elif from_ring_pick:
		_setup_round(1)
	else:
		player_left_hand.move_to_world_transform(Vector3(-0.10, 0.06, 0.24), Vector3(0.0, -0.12, 0.0))
		player_left_hand.set_pose(HandController.Pose.INSPECT)
		camera_rig.set_focus_look(Vector3(-5.0, 3.5, 0.0), -2.5)
		_phase = Phase.BETWEEN_ROUNDS
		_save_run_state()
		_update_ui()


func _on_grabber_finger_lost_off_desk(_prop: GrabbableProp) -> void:
	# Genuine physical comedy: fumbled finger rolled off the desk edge into the dark abyss!
	audio.play_footstep(-2.0)
	camera_rig.add_trauma(0.28)
	_trigger_screen_flash(Color(0.90, 0.14, 0.12), 0.30)
	_show_callout("FINGER LOST!", "IT ROLLED OFF THE DESK", Color(1.0, 0.42, 0.30), 1.4)
	_update_ui()

	# Prevent softlock if player somehow lost their very last finger off the desk!
	if _phase == Phase.ANTE and _ante_remaining > 0:
		var total_left := player_left_hand.get_attached_count() + _jar_count + finger_grabber.get_loose_finger_count()
		if total_left <= 0:
			_enter_game_over()


func _on_grabber_ring_lost_off_desk(_prop: GrabbableProp) -> void:
	# Return dropped ring back to the open Jewelry Box so tutorial / ring equip never softlocks
	audio.play_jar_drop()
	jewelry_box.set_ring_in_box(true)
	jewelry_box.open_lid(0.24)
	_show_callout("RING DROPPED", "RETURNED TO JEWELRY BOX", Color(1.0, 0.80, 0.38), 1.15)
	_update_ui()


# ---------------------------------------------------------------------------
# Tie Escalation: Mutual Chop Into Pot + Heuristic Ring-Power-Ranking Dealer AI
# ---------------------------------------------------------------------------

func _get_player_finger_ring_id(finger_name: String) -> String:
	if finger_name == "Thumb" and _lucky_ring_equipped and player_left_hand.is_finger_attached("Thumb"):
		return "lucky_ring"
	return ""


func _get_player_finger_power_rank(finger_name: String) -> int:
	var ring_id := _get_player_finger_ring_id(finger_name)
	if ring_id != "":
		return int(RING_POWER_RANKING.get(ring_id, 50))
	return 0


func _choose_enemy_target_player_finger(candidates: Array[String]) -> String:
	# Heuristic AI: always evaluate equipped rings by RING_POWER_RANKING and cut the highest-ranked ringed finger!
	var best_power := -1
	var top_picks: Array[String] = []
	for fname in candidates:
		var pwr := _get_player_finger_power_rank(fname)
		if pwr > best_power:
			best_power = pwr
			top_picks = [fname]
		elif pwr == best_power:
			top_picks.append(fname)
	if top_picks.is_empty():
		return candidates[0] if not candidates.is_empty() else ""
	return top_picks[randi() % top_picks.size()]


func _begin_tie_chop_sequence() -> void:
	# Step 1: Player chooses which ENEMY Left Hand finger to chop into the Pot Tray!
	if enemy_left_hand.get_attached_count() <= 0:
		await _play_enemy_tie_retaliation_chop()
		return

	enemy_left_hand.move_to_world_transform(Vector3(0.03, 0.048, -0.105), Vector3(0.0, PI, 0.0))
	enemy_left_hand.set_pose(HandController.Pose.ON_BLOCK)
	player_right_hand.attach_to_socket(cleaver_rig.grip_socket)
	player_left_hand.set_pose(HandController.Pose.REST_LEFT)
	enemy_right_hand.set_pose(HandController.Pose.IDLE)

	camera_rig.set_focus_look(Vector3(-5.2, 0.2, 0.0), -4.5)
	await get_tree().create_timer(0.32).timeout

	_chop_candidates = enemy_left_hand.get_attached_fingers_screen_order()
	if _chop_candidates.is_empty():
		await _play_enemy_tie_retaliation_chop()
		return

	_chop_selected_idx = _chop_candidates.size() / 2
	_phase = Phase.TIE_CHOP_ENEMY_SELECT
	_apply_chop_highlight()
	_update_ui()
	_show_callout("CHOOSE DEALER'S FINGER", "HOVER & CLICK DEALER'S FINGER TO CHOP", Color(1.0, 0.82, 0.34), 1.6)


func _on_confirm_tie_enemy_chop() -> void:
	if _phase != Phase.TIE_CHOP_ENEMY_SELECT or _chop_candidates.is_empty():
		return
	_phase = Phase.RESOLVING
	_update_ui()

	var fname := _chop_candidates[_chop_selected_idx]
	var chop_pt := enemy_left_hand.get_finger_chop_world_pos(fname)

	_show_callout("CHOP", "DEALER'S " + _format_finger_label(fname) + " INTO THE POT", Color(0.96, 0.80, 0.38), 0.80)
	await cleaver_rig.play_chop_windup_and_slam(chop_pt, false)
	audio.play_finger_chop()

	var res: Dictionary = enemy_left_hand.sever_specific_finger(fname)
	var sever_pos: Vector3 = res.get("world_pos", chop_pt)
	if res.get("severed", false):
		BloodFX.spawn_chop_spurt(
			world_root,
			sever_pos,
			res.get("spurt_dir", Vector3(0.0, 0.2, 1.0)),
			res.get("stump_node", null),
			_blood_splatter_holder
		)

	camera_rig.add_trauma(0.76)
	lamp_rig.add_impulse(1.28)
	_pulse_impact_light(Color(1.0, 0.82, 0.35), 4.2)
	_trigger_screen_flash(Color(1.0, 0.30, 0.20), 0.50)
	await _do_hit_stop(0.070)

	pot_tray.add_finger_from_world(sever_pos)
	_play_delayed_tray_thud(0.24)
	_update_ui()
	await get_tree().create_timer(0.32).timeout

	# Pull back cleanly before Dealer's turn to retaliate on YOUR hand!
	player_right_hand.detach_from_socket()
	player_right_hand.return_to_home()
	player_right_hand.set_pose(HandController.Pose.IDLE)
	cleaver_rig.lift_after_chop()
	enemy_left_hand.clear_finger_highlight()
	enemy_left_hand.return_to_home()
	enemy_left_hand.set_pose(HandController.Pose.REST_LEFT)
	await get_tree().create_timer(0.28).timeout

	await _play_enemy_tie_retaliation_chop()


func _play_enemy_tie_retaliation_chop() -> void:
	# Step 2: Dealer uses Ring Power Ranking heuristic AI to target your highest-ranked ringed finger into the Pot!
	var candidates := player_left_hand.get_attached_fingers_screen_order()
	if candidates.is_empty():
		await _after_clash_continue()
		return

	player_left_hand.move_to_world_transform(Vector3(0.03, 0.048, 0.145), Vector3.ZERO)
	player_left_hand.set_pose(HandController.Pose.ON_BLOCK)
	enemy_right_hand.attach_to_socket(cleaver_rig.grip_socket)
	player_right_hand.set_pose(HandController.Pose.IDLE)
	enemy_left_hand.set_pose(HandController.Pose.REST_LEFT)

	var chosen_name := _choose_enemy_target_player_finger(candidates)
	var targeting_ring := (_get_player_finger_ring_id(chosen_name) != "")

	camera_rig.set_focus_look(Vector3(-5.2, 0.0, 0.0), -4.5)
	if targeting_ring:
		_show_callout("DEALER EYES YOUR RING", "RETALIATING INTO THE POT", Color(1.0, 0.34, 0.24), 1.1)
	else:
		_show_callout("DEALER'S CUT", "CHOPPING YOUR FINGER INTO THE POT", Color(1.0, 0.36, 0.28), 1.0)
	await get_tree().create_timer(0.36).timeout

	var scan_steps := mini(candidates.size(), 4)
	var prev_scan_name := ""
	for step in range(scan_steps):
		var scan_name := candidates[step % candidates.size()]
		if step == scan_steps - 1:
			scan_name = chosen_name
		player_left_hand.highlight_finger(scan_name, Color(1.0, 0.28, 0.22))
		cleaver_rig.hover_over_target(player_left_hand.get_finger_chop_world_pos(scan_name), true)
		if scan_name != prev_scan_name:
			audio.play_finger_select_tick()
			prev_scan_name = scan_name
		await get_tree().create_timer(0.14 if step < scan_steps - 1 else 0.28).timeout

	var chop_pt := player_left_hand.get_finger_chop_world_pos(chosen_name)
	await cleaver_rig.play_chop_windup_and_slam(chop_pt, true)
	audio.play_finger_chop()

	var res: Dictionary = player_left_hand.sever_specific_finger(chosen_name)
	var sever_pos: Vector3 = res.get("world_pos", chop_pt)
	if res.get("severed", false):
		BloodFX.spawn_chop_spurt(
			world_root,
			sever_pos,
			res.get("spurt_dir", Vector3(0.0, 0.2, -1.0)),
			res.get("stump_node", null),
			_blood_splatter_holder
		)

	if res.get("dropped_ring", false):
		_lucky_ring_equipped = false
		var ring_from: Vector3 = res.get("ring_world_pos", sever_pos)
		jewelry_box.return_ring_from_world(ring_from)
		diegetic_odds.set_active(false, true)
		_show_callout("LUCKY RING SEVERED!", "THE DEALER TOOK YOUR SIGHT", Color(1.0, 0.52, 0.24), 1.55)

	camera_rig.add_trauma(0.82)
	lamp_rig.add_impulse(1.35)
	_pulse_impact_light(Color(1.0, 0.14, 0.12), 4.8)
	_trigger_screen_flash(Color(0.96, 0.12, 0.12), 0.78)
	await _do_hit_stop(0.075)

	pot_tray.add_finger_from_world(sever_pos)
	_play_delayed_tray_thud(0.24)
	_update_ui()
	await get_tree().create_timer(0.36).timeout

	enemy_right_hand.detach_from_socket()
	cleaver_rig.lift_after_chop()
	player_left_hand.clear_finger_highlight()
	player_left_hand.return_to_home()
	player_left_hand.set_pose(HandController.Pose.REST_LEFT)
	enemy_right_hand.return_to_home()
	enemy_right_hand.set_pose(HandController.Pose.IDLE)
	await get_tree().create_timer(0.30).timeout

	await _after_clash_continue()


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
# Match End -> Dump Pot into Jar / Enemy Pulls & Dumps Pot -> Between Rounds
# ---------------------------------------------------------------------------

func _resolve_match_win() -> void:
	camera_rig.set_focus_look(Vector3(-3.5, 9.2, 0.0), -2.2)

	var pot_count := pot_tray.get_finger_count()
	if smoke_callout != null:
		smoke_callout.show_outcome("MATCH WON", Color(0.96, 0.86, 0.50, 1.0))

	# Physically grab the Pot Tray with your Right Hand, lift it over the Jar, and pour every finger in!
	await pot_tray.play_dump_into_jar(finger_jar, player_right_hand, func():
		_jar_count += 1
		_total_fingers_won += 1
		_play_delayed_jar_clink(0.12)
		camera_rig.add_trauma(0.16)
		_update_ui()
	)
	_round_cleared_flag = true
	_rounds_cleared += 1
	_bo3_in_cycle = mini(_bo3_in_cycle + 1, 3)
	_update_ui()

	if _round_num == 1 and not _lucky_ring_reclaimed:
		await _reclaim_lucky_ring_after_round_one()
	_enter_between_rounds()


func _resolve_match_loss() -> void:
	_round_cleared_flag = false
	camera_rig.set_focus_look(Vector3(-2.5, 4.5, 0.0), -1.5)
	if smoke_callout != null:
		smoke_callout.show_outcome("MATCH LOST", Color(0.94, 0.34, 0.30, 1.0))

	# Enemy pulls the loaded Pot Tray back to their side, dumps all fingers into the dark, and shoves it back!
	# ~1s after dumping, play one jar drop sound per finger echoing from the Dealer's side!
	await pot_tray.play_enemy_steal_and_dump(enemy_right_hand, func(dumped_count: int):
		audio.play_rps_finale(-1)
		camera_rig.add_trauma(0.68)
		lamp_rig.add_impulse(1.2)
		_trigger_screen_flash(Color(0.92, 0.10, 0.12), 0.65)
		for i in range(dumped_count):
			_play_delayed_jar_clink(0.95 + float(i) * 0.22)
		_update_ui()
	)
	_bo3_in_cycle = mini(_bo3_in_cycle + 1, 3)
	_update_ui()

	if player_left_hand.get_attached_count() + _jar_count <= 0:
		_enter_game_over()
	else:
		if _round_num == 1 and not _lucky_ring_reclaimed:
			await _reclaim_lucky_ring_after_round_one()
		_enter_between_rounds()


func _reclaim_lucky_ring_after_round_one() -> void:
	if _lucky_ring_reclaimed:
		return
	_phase = Phase.RESOLVING
	_update_ui()
	_hide_callout()

	# Lift Left Hand into view while the Butcher Host fades in over the opponent's shoulder
	player_left_hand.move_to_world_transform(Vector3(-0.10, 0.06, 0.24), Vector3(0.0, -0.12, 0.0))
	player_left_hand.set_pose(HandController.Pose.INSPECT)
	camera_rig.set_focus_look(Vector3(5.5, -1.8, 0.0), -2.5)
	if host_rig != null:
		host_rig.fade_in(1, true, 1.0)
	await get_tree().create_timer(0.45).timeout

	if dialogue_box != null:
		await dialogue_box.say_id("ring_reclaim_1", "A COURTESY... NOT A KEEPSAKE.")

	# Reclaim the Lucky Ring: strip it off the player's finger, shut the box, flicker off odds
	_lucky_ring_equipped = false
	_lucky_ring_reclaimed = true
	player_left_hand.equip_lucky_ring(false)
	jewelry_box.set_ring_in_box(false)
	jewelry_box.close_lid(0.28)
	diegetic_odds.set_active(false, true)
	audio.play_peg_click()
	_pulse_impact_light(Color(1.0, 0.80, 0.36), 1.45)
	camera_rig.add_trauma(0.18)
	_save_run_state()
	await get_tree().create_timer(0.32).timeout

	if dialogue_box != null:
		await dialogue_box.say_id("ring_reclaim_2", "FROM HERE ON, READ THEIR HANDS.")
		dialogue_box.hide_dialogue()

	if host_rig != null:
		host_rig.fade_out(1.2)
	await get_tree().create_timer(0.25).timeout


func _enter_between_rounds() -> void:
	_phase = Phase.BETWEEN_ROUNDS
	enemy_right_hand.set_pose(HandController.Pose.IDLE)
	enemy_left_hand.set_pose(HandController.Pose.REST_LEFT)
	player_right_hand.set_pose(HandController.Pose.IDLE)
	# Lift Player's Left Hand clearly into the volumetric light so missing fingers & reattaching feel tactile!
	player_left_hand.move_to_world_transform(Vector3(-0.10, 0.06, 0.24), Vector3(0.0, -0.12, 0.0))
	player_left_hand.set_pose(HandController.Pose.INSPECT)
	camera_rig.set_focus_look(Vector3(-5.0, 3.5, 0.0), -2.5)
	if _can_equip_ring_now():
		jewelry_box.open_lid(0.32)
	_update_ui()
	if player_left_hand.get_missing_count() > 0 and _jar_count > 0:
		_show_callout("REATTACH", "DRAG FINGERS FROM JAR ONTO MISSING STUMPS", Color(0.95, 0.86, 0.64), 2.4)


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
		_show_callout("REATTACHED " + _format_finger_label(String(res["name"])), "LEFT HAND %d / 5" % player_left_hand.get_attached_count(), Color(0.94, 0.86, 0.66), 0.85)
	await get_tree().create_timer(0.20).timeout

	# Return Right Hand home & keep Left Hand lifted cleanly for any additional reattaches
	player_right_hand.return_to_home()
	player_right_hand.set_pose(HandController.Pose.IDLE)
	player_left_hand.move_to_world_transform(Vector3(-0.10, 0.06, 0.24), Vector3(0.0, -0.12, 0.0))
	player_left_hand.set_pose(HandController.Pose.INSPECT)
	camera_rig.set_focus_look(Vector3(-5.0, 3.5, 0.0), -2.5)

	_phase = Phase.BETWEEN_ROUNDS
	if _can_equip_ring_now():
		jewelry_box.open_lid(0.32)
	_save_run_state()
	_update_ui()


func _play_delayed_jar_clink(delay_sec: float) -> void:
	await get_tree().create_timer(delay_sec).timeout
	if is_inside_tree():
		audio.play_jar_drop()


func _on_continue_pressed() -> void:
	if _phase != Phase.BETWEEN_ROUNDS:
		return
	if _bo3_in_cycle >= 3:
		await _enter_trench_coat_shop()
	else:
		await _transition_to_next_opponent()


# ---------------------------------------------------------------------------
# Opponent Walk-Out / Walk-In Choreography & 3-BO3 Trench Coat Merchant Shop
# ---------------------------------------------------------------------------

func _retract_enemy_hands() -> void:
	enemy_left_hand.move_to_world_transform(Vector3(0.18, -0.02, -0.54), Vector3(0.0, PI, 0.0))
	enemy_right_hand.move_to_world_transform(Vector3(-0.18, -0.02, -0.54), Vector3(0.0, PI, 0.0))
	await get_tree().create_timer(0.28).timeout
	enemy_left_hand.visible = false
	enemy_right_hand.visible = false


func _present_enemy_hands() -> void:
	enemy_left_hand.restore_all_fingers()
	enemy_right_hand.restore_all_fingers()
	enemy_left_hand.snap_to_world_transform(Vector3(0.18, -0.02, -0.54), Vector3(0.0, PI, 0.0))
	enemy_right_hand.snap_to_world_transform(Vector3(-0.18, -0.02, -0.54), Vector3(0.0, PI, 0.0))
	enemy_left_hand.visible = true
	enemy_right_hand.visible = true
	enemy_left_hand.return_to_home()
	enemy_right_hand.return_to_home()
	enemy_left_hand.set_pose(HandController.Pose.REST_LEFT)
	enemy_right_hand.set_pose(HandController.Pose.IDLE)
	await get_tree().create_timer(0.30).timeout


func _transition_to_next_opponent() -> void:
	_phase = Phase.RESOLVING
	_update_ui()
	_hide_callout()
	if host_rig != null:
		host_rig.fade_out(2.0)
	if _round_num == 1 and not _lucky_ring_reclaimed:
		_lucky_ring_reclaimed = true
		_lucky_ring_equipped = false
		player_left_hand.equip_lucky_ring(false)
		jewelry_box.set_ring_in_box(false)
	jewelry_box.close_lid(0.24)
	diegetic_odds.set_active(false, false)
	player_left_hand.return_to_home()
	player_left_hand.set_pose(HandController.Pose.REST_LEFT)
	player_right_hand.return_to_home()
	player_right_hand.set_pose(HandController.Pose.IDLE)
	camera_rig.set_focus_look(Vector3(4.5, 0.0, 0.0), -1.5)

	# 1. Current opponent pulls hands off table, stands up, and walks away into the dark
	await _retract_enemy_hands()
	if opponent_rig != null:
		await opponent_rig.play_stand_and_walk_away(audio, 1.0)

	# Flip scoreboard back to 0 - 0 while the chair sits empty
	if flap_board != null:
		flap_board.set_score(0, 0, false)
		audio.play_flap_flip()
	await get_tree().create_timer(0.26).timeout

	# 2. A new stranger walks in from the dark, sits down, and lays fresh hands on the desk
	_opponent_variant_idx += 1
	if opponent_rig != null:
		await opponent_rig.play_walk_in_and_sit(_opponent_variant_idx, audio, -1.0)
	await _present_enemy_hands()

	camera_rig.reset_focus()
	_setup_round(_round_num + 1)


func _enter_trench_coat_shop() -> void:
	_phase = Phase.RESOLVING
	_shop_hovered_idx = -1
	_shop_buying = false
	_update_ui()
	_hide_callout()
	if host_rig != null:
		host_rig.fade_out(2.2)
	jewelry_box.close_lid(0.24)
	diegetic_odds.set_active(false, false)
	player_left_hand.return_to_home()
	player_left_hand.set_pose(HandController.Pose.REST_LEFT)
	player_right_hand.return_to_home()
	player_right_hand.set_pose(HandController.Pose.IDLE)

	# 1. Opponent #3 shadow stands up and walks away
	camera_rig.set_focus_look(Vector3(3.0, 0.0, 0.0), -2.0)
	await _retract_enemy_hands()
	if opponent_rig != null:
		await opponent_rig.play_stand_and_walk_away(audio, 1.0)
	await get_tree().create_timer(0.28).timeout

	# 2. Trench Coat Merchant walks center frame holding closed coat from outside
	if merchant_rig != null:
		await merchant_rig.play_walk_in_closed(audio)
		# 3. Zoom in ~50% (FOV ~33 deg) right as he opens his coat so item titles & prices are razor-clear!
		camera_rig.set_focus_look(Vector3(7.5, 0.0, 0.0), -23.0)
		await merchant_rig.play_open_coat(audio)

	_phase = Phase.SHOP
	_update_ui()


func _fly_finger_into_merchant_pocket(from_world: Vector3, pocket_pos: Vector3, pocket_side: int) -> void:
	var fnode := SEVERED_FINGER_MODEL.instantiate() as Node3D
	world_root.add_child(fnode)
	PSXMaterialHelper.apply_psx_materials(fnode, "hand", Color.WHITE, 0.0)
	fnode.scale = Vector3.ONE * 1.10
	fnode.global_position = from_world

	var apex := from_world.lerp(pocket_pos, 0.5) + Vector3(0.0, 0.22, 0.0)
	var tw := create_tween()
	tw.tween_property(fnode, "global_position", apex, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(fnode, "rotation", Vector3(2.8, 4.2, -1.6), 0.44)
	tw.tween_property(fnode, "global_position", pocket_pos, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished

	if is_instance_valid(fnode):
		fnode.queue_free()
	if merchant_rig != null:
		merchant_rig.pulse_pocket(pocket_side)
	audio.play_coat_rustle()


func _on_buy_shop_item(idx: int) -> void:
	if _phase != Phase.SHOP or _shop_buying or merchant_rig == null:
		return
	if not merchant_rig.is_item_available(idx):
		return

	var info: Dictionary = merchant_rig.get_item_info(idx)
	var cost: int = int(info.get("cost", 1))
	if _jar_count < cost:
		if smoke_callout != null:
			smoke_callout.show_outcome("NEED %d IN JAR" % cost, Color(0.92, 0.42, 0.34, 1.0))
		audio.play_finger_select_tick()
		return

	_shop_buying = true
	_shop_hovered_idx = -1
	merchant_rig.set_hovered_item(-1)
	_update_ui()

	# 1. Pay finger currency: pop severed fingers from Jar and toss them straight into his coat pocket!
	var jar_mouth := finger_jar.drop_point.global_position
	for _c in range(cost):
		_jar_count -= 1
		finger_jar.pop_one_finger()
		audio.play_jar_drop()
		_update_ui()
		var pinfo := merchant_rig.get_next_pocket_world_pos()
		await _fly_finger_into_merchant_pocket(jar_mouth, pinfo["pos"], int(pinfo["side"]))
		await get_tree().create_timer(0.06).timeout

	# 2. Ease camera slightly toward your open Jewelry Box as the purchased item arcs inside!
	camera_rig.set_focus_look(Vector3(-4.5, -8.5, 0.0), -8.0)
	var item_from := merchant_rig.get_item_world_pos(idx)
	merchant_rig.mark_item_sold(idx)
	audio.play_peg_click()
	await jewelry_box.add_shop_item_from_world(
		String(info.get("id", "trinket")),
		int(info.get("shape", 0)),
		info.get("color", Color(0.95, 0.84, 0.44)),
		item_from
	)
	if smoke_callout != null:
		smoke_callout.show_outcome("STORED IN BOX", Color(0.96, 0.86, 0.50, 1.0))
	await get_tree().create_timer(0.45).timeout

	# Return smoothly to tight zoomed-in shop view
	camera_rig.set_focus_look(Vector3(7.5, 0.0, 0.0), -23.0)
	_shop_buying = false
	_save_run_state()
	_update_ui()


func _on_leave_shop_pressed() -> void:
	if _phase != Phase.SHOP or _shop_buying:
		return
	_phase = Phase.RESOLVING
	_shop_hovered_idx = -1
	_update_ui()
	_hide_callout()
	jewelry_box.close_lid(0.28)
	camera_rig.set_focus_look(Vector3(3.0, 0.0, 0.0), -2.0)

	# 1. Trench Coat Merchant closes coat & walks off into the darkness
	if merchant_rig != null:
		await merchant_rig.play_close_and_exit(audio)

	# 2. Reset 3-BO3 cycle, flip scoreboard to 0 - 0, and walk in a new opponent!
	_bo3_in_cycle = 0
	if flap_board != null:
		flap_board.set_score(0, 0, false)
		audio.play_flap_flip()
	await get_tree().create_timer(0.22).timeout

	_opponent_variant_idx += 1
	camera_rig.set_focus_look(Vector3(3.5, 0.0, 0.0), -1.0)
	if opponent_rig != null:
		await opponent_rig.play_walk_in_and_sit(_opponent_variant_idx, audio, -1.0)
	await _present_enemy_hands()

	camera_rig.reset_focus()
	_setup_round(_round_num + 1)


func _enter_game_over() -> void:
	_phase = Phase.GAME_OVER
	_has_active_run = false
	_clear_save_file()
	if host_rig != null:
		host_rig.fade_out(1.6)
	diegetic_odds.set_active(false, false)
	player_left_hand.set_pose(HandController.Pose.INSPECT)
	enemy_right_hand.set_pose(HandController.Pose.IDLE)
	camera_rig.set_focus_look(Vector3(-7.0, 0.0, 0.0), 4.0)
	_trigger_screen_flash(Color(0.85, 0.08, 0.10), 0.85)
	_update_ui()
	_show_callout("CHOPPED.", "MATCHES WON: %d   •   FINGERS WON: %d" % [_rounds_cleared, _total_fingers_won], Color(0.92, 0.28, 0.26), 0.0)


# ---------------------------------------------------------------------------
# Minimal HUD & Visual Feedback Helpers
# ---------------------------------------------------------------------------

func _format_finger_label(fname: String) -> String:
	var up := fname.to_upper()
	return "RING FINGER" if up == "RING" else up


func _update_ui() -> void:
	_sync_tactile_controllers()

	if _phase == Phase.SHOP:
		round_label.text = "MERCHANT  •  CLICK WARES TO BUY"
	else:
		var match_slot := mini(_bo3_in_cycle + (0 if _phase == Phase.BETWEEN_ROUNDS else 1), 3)
		round_label.text = "BO3  %d / 3  •  MATCH %d" % [maxi(match_slot, 1), _round_num]
	# Score is physically tracked on the HOME / AWAY Flap Panel behind the enemy
	score_label.text = ""

	var pot_now := pot_tray.get_finger_count() if pot_tray != null else 0
	if pot_now > 0:
		jar_label.text = "POT %d  •  JAR %d  •  HAND %d/5" % [pot_now, _jar_count, player_left_hand.get_attached_count()]
	else:
		jar_label.text = "JAR %d  •  HAND %d/5" % [_jar_count, player_left_hand.get_attached_count()]
	jar_label.modulate = Color(0.92, 0.84, 0.66)

	# 100% mouse-driven gameplay: hide all RPS/Ante/Chop/Reattach/Ring/Shop-item action buttons!
	# Keep Spacebar / button strictly for simple Continue / Leave Shop / Play Again.
	ring_pick_panel.visible = false
	ante_panel.visible = false
	rps_panel.visible = false
	chop_panel.visible = false
	between_panel.visible = (_phase == Phase.BETWEEN_ROUNDS)
	shop_panel.visible = (_phase == Phase.SHOP)
	gameover_panel.visible = (_phase == Phase.GAME_OVER)

	if _phase == Phase.BETWEEN_ROUNDS:
		reattach_button.visible = false
		reequip_ring_button.visible = false
		if _bo3_in_cycle >= 3:
			continue_button.text = "[SPACE] VISIT MERCHANT"
		else:
			continue_button.text = "[SPACE] NEXT OPPONENT (%d/3)" % (_bo3_in_cycle + 1)

	elif _phase == Phase.SHOP:
		shop_item1_button.visible = false
		shop_item2_button.visible = false
		shop_item3_button.visible = false
		leave_shop_button.disabled = _shop_buying


func _hide_callout() -> void:
	if _callout_fade_tween != null and _callout_fade_tween.is_valid():
		_callout_fade_tween.kill()
	center_callout.text = ""
	sub_callout.text = ""
	if callout_strip != null:
		callout_strip.visible = false
		callout_strip.modulate.a = 0.0


func _show_callout(title: String, subtitle: String, color: Color, hold_seconds: float) -> void:
	if _callout_fade_tween != null and _callout_fade_tween.is_valid():
		_callout_fade_tween.kill()

	if title == "" and subtitle == "":
		_hide_callout()
		return

	center_callout.text = title
	center_callout.modulate = color
	sub_callout.text = subtitle
	sub_callout.visible = (subtitle != "")
	sub_callout.modulate = Color(0.78, 0.72, 0.62, 0.92)

	callout_strip.visible = true
	callout_strip.modulate.a = 1.0

	if hold_seconds > 0.0:
		_callout_fade_tween = create_tween()
		_callout_fade_tween.tween_interval(hold_seconds)
		_callout_fade_tween.tween_property(callout_strip, "modulate:a", 0.0, 0.24)
		_callout_fade_tween.tween_callback(func(): callout_strip.visible = false)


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
	_intro_tutorial_active = false
	if dialogue_box != null:
		dialogue_box.hide_dialogue()
	_clear_tutorial_focus(false)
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
	_intro_tutorial_active = false
	if dialogue_box != null:
		dialogue_box.hide_dialogue()
	_clear_tutorial_focus(false)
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


func _dev_swap_opponent() -> void:
	if _phase == Phase.RESOLVING or _phase == Phase.MAIN_MENU or _phase == Phase.SHOP:
		return
	_intro_tutorial_active = false
	if dialogue_box != null:
		dialogue_box.hide_dialogue()
	_clear_tutorial_focus(false)
	if dev_menu.is_menu_open():
		dev_menu.toggle_menu()
	await _transition_to_next_opponent()


func _dev_open_shop() -> void:
	if _phase == Phase.RESOLVING or _phase == Phase.MAIN_MENU or _phase == Phase.SHOP:
		return
	_intro_tutorial_active = false
	if dialogue_box != null:
		dialogue_box.hide_dialogue()
	_clear_tutorial_focus(false)
	if dev_menu.is_menu_open():
		dev_menu.toggle_menu()
	# Ensure at least 3 Jar fingers when testing via Dev Menu so purchases can be tested immediately
	while _jar_count < 3:
		_jar_count += 1
		finger_jar.drop_finger(0.0)
	_bo3_in_cycle = 3
	await _enter_trench_coat_shop()


func _dev_toggle_host() -> void:
	if host_rig == null:
		return
	if host_rig.is_present():
		host_rig.fade_out(1.4)
	else:
		host_rig.fade_in(1, true, 1.2)

