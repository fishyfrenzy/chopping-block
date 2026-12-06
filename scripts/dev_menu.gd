class_name DevMenu
extends CanvasLayer

signal request_test_player_chop
signal request_test_enemy_chop
signal request_drop_jar_finger
signal request_restore_fingers
signal request_swap_opponent
signal request_open_shop
signal request_toggle_host

var _subviewport_container: SubViewportContainer
var _world_root: Node3D
var _camera_rig: CameraRig
var _lamp_rig: LampSway
var _overhead_spot: SpotLight3D
var _cleaver_rig: CleaverRig
var _audio: AudioManager

var _toggle_btn: Button
var _drawer: PanelContainer
var _status_label: Label
var _enemy_logic_label: Label
var _notes_edit: TextEdit

var _defaults: Dictionary = {}
var _current: Dictionary = {}
var _sliders: Dictionary = {}
var _value_labels: Dictionary = {}
var _select_checks: Array[CheckBox] = []


func setup(
	subviewport_container: SubViewportContainer,
	world_root: Node3D,
	camera_rig: CameraRig,
	lamp_rig: LampSway,
	overhead_spot: SpotLight3D,
	cleaver_rig: CleaverRig,
	audio: AudioManager
) -> void:
	_subviewport_container = subviewport_container
	_world_root = world_root
	_camera_rig = camera_rig
	_lamp_rig = lamp_rig
	_overhead_spot = overhead_spot
	_cleaver_rig = cleaver_rig
	_audio = audio

	_capture_defaults()
	_build_ui()


func is_menu_open() -> bool:
	return _drawer != null and _drawer.visible


func is_typing_notes() -> bool:
	return _notes_edit != null and _notes_edit.has_focus()


func toggle_menu() -> void:
	if _drawer == null:
		return
	_drawer.visible = not _drawer.visible
	_toggle_btn.text = "[F1] CLOSE" if _drawer.visible else "[F1] DEV"


func update_enemy_logic_debug(profile: Dictionary, active_probs: Array[int], triggered: Array[String]) -> void:
	if _enemy_logic_label == null:
		return
	if profile.is_empty():
		_enemy_logic_label.text = "(No active opponent)"
		return
	var cname := String(profile.get("codename", "UNKNOWN"))
	var kind := "SPECIAL (1-RULE)" if bool(profile.get("is_special", false)) else "MULTI-RULE"
	var base: Array = profile.get("base_probs", [34, 33, 33])
	var lines: PackedStringArray = PackedStringArray()
	lines.append("%s  [%s]" % [cname, kind])
	lines.append("Base: R%d%%  P%d%%  S%d%%" % [int(base[0]), int(base[1]), int(base[2])])
	if active_probs.size() >= 3:
		lines.append("Live: R%d%%  P%d%%  S%d%%" % [active_probs[0], active_probs[1], active_probs[2]])
	var rules: Array = profile.get("rules", [])
	for r in rules:
		if r is Dictionary:
			var rlbl := String(r.get("label", ""))
			var mark := "* " if triggered.has(rlbl) else "- "
			lines.append(mark + rlbl)
	_enemy_logic_label.text = "\n".join(lines)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			if k.keycode == KEY_F1 or k.keycode == KEY_QUOTELEFT:
				toggle_menu()
				get_viewport().set_input_as_handled()


func _capture_defaults() -> void:
	var post_mat := _subviewport_container.material as ShaderMaterial
	_defaults = {
		"pixelation_shrink": float(_subviewport_container.stretch_shrink),
		"color_levels": float(post_mat.get_shader_parameter("color_levels")) if post_mat else 31.0,
		"dither_strength": float(post_mat.get_shader_parameter("dither_strength")) if post_mat else 0.96,
		"vertex_jitter": 0.00,
		"vignette_intensity": float(post_mat.get_shader_parameter("vignette_intensity")) if post_mat else 1.50,
		"scanline_strength": float(post_mat.get_shader_parameter("scanline_strength")) if post_mat else 0.0,
		"spot_energy": _overhead_spot.light_energy,
		"spot_angle": _overhead_spot.spot_angle,
		"lamp_x": _lamp_rig.position.x,
		"lamp_y": _lamp_rig.position.y,
		"volumetric_alpha": 0.40,
		"camera_fov": _camera_rig.fov,
		"camera_z": _camera_rig.position.z,
		"player_chop_yaw": _cleaver_rig.player_chop_yaw_deg,
		"enemy_chop_yaw": _cleaver_rig.enemy_chop_yaw_deg,
		"cleaver_hover_h": _cleaver_rig.hover_height,
		"ambience_db": _audio.ambience_volume_db,
		"sfx_trim_db": _audio.sfx_trim_db,
	}
	_current = _defaults.duplicate()


func _build_ui() -> void:
	layer = 20

	# Whisper-quiet corner toggle (always clickable even on Mac keyboards without F1)
	_toggle_btn = Button.new()
	_toggle_btn.text = "[F1] DEV"
	_toggle_btn.anchor_left = 1.0
	_toggle_btn.anchor_top = 1.0
	_toggle_btn.anchor_right = 1.0
	_toggle_btn.anchor_bottom = 1.0
	_toggle_btn.offset_left = -92.0
	_toggle_btn.offset_top = -32.0
	_toggle_btn.offset_right = -12.0
	_toggle_btn.offset_bottom = -10.0
	_toggle_btn.add_theme_font_size_override("font_size", 11)
	_toggle_btn.modulate = Color(1.0, 1.0, 1.0, 0.42)
	_toggle_btn.mouse_entered.connect(func(): _toggle_btn.modulate.a = 0.92)
	_toggle_btn.mouse_exited.connect(func(): _toggle_btn.modulate.a = 0.42)
	_style_button(_toggle_btn, Color(0.03, 0.025, 0.025, 0.72), Color(0.32, 0.28, 0.24, 0.45))
	_toggle_btn.pressed.connect(toggle_menu)
	add_child(_toggle_btn)

	# Scrollable right-hand Dev Drawer
	_drawer = PanelContainer.new()
	_drawer.visible = false
	_drawer.anchor_left = 1.0
	_drawer.anchor_top = 0.0
	_drawer.anchor_right = 1.0
	_drawer.anchor_bottom = 1.0
	_drawer.offset_left = -388.0
	_drawer.offset_top = 48.0
	_drawer.offset_right = -12.0
	_drawer.offset_bottom = -52.0

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.045, 0.045, 0.93)
	bg.border_color = Color(0.55, 0.42, 0.30, 0.95)
	bg.set_border_width_all(2)
	bg.set_content_margin_all(10)
	_drawer.add_theme_stylebox_override("panel", bg)
	add_child(_drawer)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_drawer.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(vbox)

	var title := Label.new()
	title.text = "DEV TUNING & FEEDBACK MENU"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.48))
	vbox.add_child(title)

	# --- 1. PSX / VISUALS ---
	_add_section_header(vbox, "PSX / VISUALS")
	_add_slider(vbox, "pixelation_shrink", "Pixelation (1=Sharp, 4=Chunky)", 1.0, 4.0, 1.0, func(v):
		_subviewport_container.stretch_shrink = int(round(v))
	)
	_add_slider(vbox, "color_levels", "Color Depth Levels", 8.0, 64.0, 1.0, func(v):
		_set_post("color_levels", v)
	)
	_add_slider(vbox, "dither_strength", "Bayer Dither", 0.0, 1.5, 0.02, func(v):
		_set_post("dither_strength", v)
	)
	_add_slider(vbox, "vertex_jitter", "Vertex Jitter", 0.0, 1.0, 0.05, func(v):
		PSXMaterialHelper.set_jitter_recursive(_world_root, v)
	)
	_add_slider(vbox, "vignette_intensity", "Vignette", 0.0, 1.5, 0.02, func(v):
		_set_post("vignette_intensity", v)
	)
	_add_slider(vbox, "scanline_strength", "Scanlines", 0.0, 0.25, 0.005, func(v):
		_set_post("scanline_strength", v)
	)

	# --- 2. LAMP & CAMERA ---
	_add_section_header(vbox, "LAMP & CAMERA")
	_add_slider(vbox, "spot_energy", "Spotlight Energy", 1.0, 14.0, 0.2, func(v):
		_overhead_spot.light_energy = v
	)
	_add_slider(vbox, "spot_angle", "Spotlight Angle", 25.0, 75.0, 1.0, func(v):
		_overhead_spot.spot_angle = v
	)
	_add_slider(vbox, "lamp_x", "Lamp Shift X", -0.4, 0.5, 0.02, func(v):
		_lamp_rig.position.x = v
	)
	_add_slider(vbox, "lamp_y", "Lamp Height Y", 1.0, 1.8, 0.02, func(v):
		_lamp_rig.position.y = v
	)
	_add_slider(vbox, "volumetric_alpha", "Volumetric Beam", 0.0, 0.6, 0.02, func(v):
		_lamp_rig.set_beam_alpha(v)
	)
	_add_slider(vbox, "camera_fov", "Camera FOV", 38.0, 70.0, 1.0, func(v):
		_camera_rig.set_base_fov(v)
	)
	_add_slider(vbox, "camera_z", "Camera Distance Z", 0.55, 1.35, 0.02, func(v):
		_camera_rig.set_base_z(v)
	)

	# --- 3. CLEAVER ANGLE & HEIGHT ---
	_add_section_header(vbox, "CLEAVER ALIGNMENT")
	_add_slider(vbox, "player_chop_yaw", "Player Chop Yaw (deg)", -180.0, 180.0, 2.0, func(v):
		_cleaver_rig.player_chop_yaw_deg = v
		_cleaver_rig.refresh_hover_if_active()
	)
	_add_slider(vbox, "enemy_chop_yaw", "Enemy Chop Yaw (deg)", -180.0, 180.0, 2.0, func(v):
		_cleaver_rig.enemy_chop_yaw_deg = v
		_cleaver_rig.refresh_hover_if_active()
	)
	_add_slider(vbox, "cleaver_hover_h", "Cleaver Hover Height", 0.08, 0.25, 0.005, func(v):
		_cleaver_rig.hover_height = v
		_cleaver_rig.refresh_hover_if_active()
	)

	# --- 4. AUDIO MIX & FINGER SELECT AUDITION ---
	_add_section_header(vbox, "AUDIO & FINGER SELECT SFX")
	_add_slider(vbox, "ambience_db", "Ambience Volume (dB)", -30.0, 0.0, 0.5, func(v):
		_audio.set_ambience_volume(v)
	)
	_add_slider(vbox, "sfx_trim_db", "SFX Trim (dB)", -15.0, 10.0, 0.5, func(v):
		_audio.set_sfx_trim(v)
	)

	var sfx_hint := Label.new()
	sfx_hint.text = "Check sounds to include in Finger Select pool:"
	sfx_hint.add_theme_font_size_override("font_size", 12)
	sfx_hint.add_theme_color_override("font_color", Color(0.76, 0.72, 0.66))
	vbox.add_child(sfx_hint)

	_select_checks.clear()
	for i in range(AudioManager.SELECT_NAMES.size()):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var cb := CheckBox.new()
		cb.text = AudioManager.SELECT_NAMES[i]
		cb.button_pressed = _audio.select_enabled[i]
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.add_theme_font_size_override("font_size", 12)
		var idx := i
		cb.toggled.connect(func(on): _audio.set_select_enabled(idx, on))
		row.add_child(cb)
		_select_checks.append(cb)

		var play_b := Button.new()
		play_b.text = "PLAY"
		play_b.add_theme_font_size_override("font_size", 11)
		_style_button(play_b, Color(0.14, 0.12, 0.10), Color(0.55, 0.45, 0.34))
		play_b.pressed.connect(func(): _audio.preview_select_sound(idx))
		row.add_child(play_b)
		vbox.add_child(row)

	# Quick SFX audition bar
	var audition_grid := GridContainer.new()
	audition_grid.columns = 2
	audition_grid.add_theme_constant_override("h_separation", 6)
	audition_grid.add_theme_constant_override("v_separation", 4)
	_add_small_btn(audition_grid, "Play Chop SFX", func(): _audio.play_finger_chop())
	_add_small_btn(audition_grid, "Play Reattach SFX", func(): _audio.play_finger_reattach())
	_add_small_btn(audition_grid, "Play Wind-Up", func(): _audio.start_chop_windup())
	_add_small_btn(audition_grid, "Stop Wind-Up", func(): _audio.stop_chop_windup())
	_add_small_btn(audition_grid, "Play RPS Beat", func(): _audio.play_rps_beat(1))
	_add_small_btn(audition_grid, "Play Jar Drop", func(): _audio.play_jar_drop())
	vbox.add_child(audition_grid)

	# --- 5. QUICK TEST TRIGGERS ---
	_add_section_header(vbox, "QUICK PLAYTEST TRIGGERS")
	var test_grid := GridContainer.new()
	test_grid.columns = 2
	test_grid.add_theme_constant_override("h_separation", 6)
	test_grid.add_theme_constant_override("v_separation", 4)
	_add_small_btn(test_grid, "Test Player Chop", func(): request_test_player_chop.emit())
	_add_small_btn(test_grid, "Test Enemy Chop", func(): request_test_enemy_chop.emit())
	_add_small_btn(test_grid, "Drop Jar Finger", func(): request_drop_jar_finger.emit())
	_add_small_btn(test_grid, "Restore Fingers", func(): request_restore_fingers.emit())
	_add_small_btn(test_grid, "Swap Opponent", func(): request_swap_opponent.emit())
	_add_small_btn(test_grid, "Open Coat Shop", func(): request_open_shop.emit())
	_add_small_btn(test_grid, "Toggle Host", func(): request_toggle_host.emit())
	vbox.add_child(test_grid)

	# --- 5b. ACTIVE ENEMY LOGIC INSPECTOR ---
	_add_section_header(vbox, "ACTIVE ENEMY LOGIC")
	_enemy_logic_label = Label.new()
	_enemy_logic_label.text = "(Waiting for opponent...)"
	_enemy_logic_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_enemy_logic_label.add_theme_font_size_override("font_size", 11)
	_enemy_logic_label.add_theme_color_override("font_color", Color(0.88, 0.82, 0.68))
	vbox.add_child(_enemy_logic_label)

	# --- 6. FEEDBACK LOOP EXPORT ---
	_add_section_header(vbox, "EXPORT FEEDBACK FOR NEXT BUILD")
	_notes_edit = TextEdit.new()
	_notes_edit.placeholder_text = "Optional notes (e.g. 'loved this cleaver angle, make jar brighter')..."
	_notes_edit.custom_minimum_size = Vector2(0, 56)
	_notes_edit.add_theme_font_size_override("font_size", 12)
	vbox.add_child(_notes_edit)

	var export_row := HBoxContainer.new()
	export_row.add_theme_constant_override("separation", 6)

	var copy_btn := Button.new()
	copy_btn.text = "COPY TUNING REPORT"
	copy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_btn.add_theme_font_size_override("font_size", 13)
	_style_button(copy_btn, Color(0.24, 0.18, 0.08), Color(0.96, 0.78, 0.36))
	copy_btn.pressed.connect(_copy_tuning_report)
	export_row.add_child(copy_btn)

	var reset_btn := Button.new()
	reset_btn.text = "RESET"
	reset_btn.add_theme_font_size_override("font_size", 12)
	_style_button(reset_btn, Color(0.18, 0.08, 0.08), Color(0.75, 0.32, 0.32))
	reset_btn.pressed.connect(_reset_all_sliders)
	export_row.add_child(reset_btn)
	vbox.add_child(export_row)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color(0.45, 0.98, 0.68))
	vbox.add_child(_status_label)


func _set_post(param: String, val: Variant) -> void:
	var post_mat := _subviewport_container.material as ShaderMaterial
	if post_mat != null:
		post_mat.set_shader_parameter(param, val)


func _add_section_header(parent: VBoxContainer, text: String) -> void:
	var sep := HSeparator.new()
	parent.add_child(sep)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.76, 0.44))
	parent.add_child(lbl)


func _add_slider(parent: VBoxContainer, key: String, label_text: String, min_v: float, max_v: float, step: float, on_change: Callable) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 1)

	var header := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 12)
	header.add_child(lbl)

	var val_lbl := Label.new()
	val_lbl.text = "%.2f" % float(_current.get(key, min_v))
	val_lbl.add_theme_font_size_override("font_size", 12)
	val_lbl.add_theme_color_override("font_color", Color(0.92, 0.86, 0.72))
	header.add_child(val_lbl)
	row.add_child(header)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step
	slider.value = float(_current.get(key, min_v))
	slider.value_changed.connect(func(v: float):
		_current[key] = v
		val_lbl.text = "%d" % int(round(v)) if step >= 1.0 else "%.2f" % v
		on_change.call(v)
	)
	val_lbl.text = "%d" % int(round(slider.value)) if step >= 1.0 else "%.2f" % slider.value
	row.add_child(slider)

	_sliders[key] = slider
	_value_labels[key] = val_lbl
	parent.add_child(row)


func _add_small_btn(parent: Node, label: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = label
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 11)
	_style_button(b, Color(0.11, 0.10, 0.10), Color(0.45, 0.38, 0.30))
	b.pressed.connect(cb)
	parent.add_child(b)


func _style_button(btn: Button, bg_col: Color, border_col: Color) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg_col
	normal.border_color = border_col
	normal.set_border_width_all(1)
	normal.set_content_margin_all(5)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg_col.lightened(0.14)
	hover.border_color = border_col.lightened(0.25)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)


func _reset_all_sliders() -> void:
	for key in _defaults.keys():
		var sl := _sliders.get(key) as HSlider
		if sl != null:
			sl.value = float(_defaults[key])
	_status_label.text = "Reset all sliders to build defaults."


func _copy_tuning_report() -> void:
	var lines: Array[String] = []
	lines.append("## CHOPPING BLOCK — Dev Menu Tuning Report")
	lines.append("### Changed Settings")
	var any_changed := false
	for key in _defaults.keys():
		var def_v: float = float(_defaults[key])
		var cur_v: float = float(_current[key])
		if absf(cur_v - def_v) > 0.001:
			any_changed = true
			lines.append("- `%s`: `%.3f` (was `%.3f`)" % [key, cur_v, def_v])
	if not any_changed:
		lines.append("- (No sliders changed from defaults)")

	lines.append("### Enabled Finger Select SFX")
	for n in _audio.get_enabled_select_names():
		lines.append("- " + n)

	var notes := _notes_edit.text.strip_edges()
	if notes != "":
		lines.append("### Notes")
		lines.append(notes)

	var report := "\n".join(lines)
	DisplayServer.clipboard_set(report)
	_status_label.text = "COPIED TO CLIPBOARD! Paste straight into chat."
