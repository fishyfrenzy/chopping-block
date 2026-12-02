class_name MainMenu
extends CanvasLayer

signal selection_changed(index: int)
signal new_run_requested
signal continue_requested
signal exit_requested

const GRUNGE_SHADER := preload("res://shaders/menu_grunge_overlay.gdshader")
const FINGER_ICON_TEX := preload("res://assets/ui/menu_finger_icon.png")

const MENU_ITEMS: Array[Dictionary] = [
	{"id": "new_run", "label": "New Run", "size": 30},
	{"id": "continue", "label": "Continue", "size": 30},
	{"id": "tutorial", "label": "Tutorial", "size": 25},
	{"id": "credits", "label": "Credits", "size": 25},
	{"id": "exit", "label": "Exit Game", "size": 25},
]

const ROW_HEIGHT: float = 54.0
const ROW_SPACING: float = 8.0

var _selected_idx: int = 0
var _has_save: bool = false
var _active: bool = false
var _modal_open: String = ""

var _root: Control
var _backdrop: ColorRect
var _menu_group: Control
var _selector_bar: Panel
var _finger_icon: TextureRect
var _item_buttons: Array[Button] = []
var _item_labels: Array[Label] = []
var _continue_tag: Label
var _status_toast: Label

var _modal_dim: ColorRect
var _modal_panel: PanelContainer
var _modal_title: Label
var _modal_body: RichTextLabel
var _modal_back_btn: Button

var _bar_tween: Tween = null
var _icon_tween: Tween = null
var _toast_tween: Tween = null


func _ready() -> void:
	layer = 12
	_build_ui()
	visible = false


func show_menu(has_saved_run: bool, initial_index: int = 0) -> void:
	_has_save = has_saved_run
	_active = true
	_modal_open = ""
	_modal_dim.visible = false
	visible = true
	_refresh_continue_visual()

	_selected_idx = clampi(initial_index, 0, MENU_ITEMS.size() - 1)
	_apply_selection_visuals(true)
	# Fade menu UI in crisply
	_root.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 1.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	selection_changed.emit(_selected_idx)


func hide_menu() -> void:
	_active = false
	_modal_open = ""
	_modal_dim.visible = false
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		if not _active:
			visible = false
	)


func is_menu_active() -> bool:
	return _active


func get_selected_index() -> int:
	return _selected_idx


func show_toast(msg: String) -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_status_toast.text = msg
	_status_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(_status_toast, "modulate:a", 0.0, 0.35)


func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return

	if _modal_open != "":
		if k.keycode == KEY_ESCAPE or k.keycode == KEY_SPACE or k.keycode == KEY_ENTER or k.keycode == KEY_BACKSPACE:
			_close_modal()
			get_viewport().set_input_as_handled()
		return

	if k.keycode == KEY_W or k.keycode == KEY_UP:
		_move_selection(-1)
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_S or k.keycode == KEY_DOWN:
		_move_selection(1)
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_SPACE or k.keycode == KEY_ENTER:
		_activate_selected()
		get_viewport().set_input_as_handled()


func _move_selection(dir: int) -> void:
	var next_idx := (_selected_idx + dir + MENU_ITEMS.size()) % MENU_ITEMS.size()
	if next_idx == _selected_idx:
		return
	_selected_idx = next_idx
	_apply_selection_visuals(false)
	selection_changed.emit(_selected_idx)


func _select_index(idx: int) -> void:
	if not _active or _modal_open != "":
		return
	if idx == _selected_idx or idx < 0 or idx >= MENU_ITEMS.size():
		return
	_selected_idx = idx
	_apply_selection_visuals(false)
	selection_changed.emit(_selected_idx)


func _activate_selected() -> void:
	if not _active or _modal_open != "":
		return
	var item_id: String = MENU_ITEMS[_selected_idx]["id"]
	match item_id:
		"new_run":
			new_run_requested.emit()
		"continue":
			if _has_save:
				continue_requested.emit()
			else:
				show_toast("NO SAVED RUN — START A NEW RUN FIRST")
				_shake_selector_bar()
		"tutorial":
			_open_modal("tutorial")
		"credits":
			_open_modal("credits")
		"exit":
			exit_requested.emit()


func _shake_selector_bar() -> void:
	var orig_x := _selector_bar.position.x
	var tw := create_tween()
	tw.tween_property(_selector_bar, "position:x", orig_x - 8.0, 0.04)
	tw.tween_property(_selector_bar, "position:x", orig_x + 7.0, 0.05)
	tw.tween_property(_selector_bar, "position:x", orig_x - 4.0, 0.04)
	tw.tween_property(_selector_bar, "position:x", orig_x, 0.04)


func _apply_selection_visuals(instant: bool) -> void:
	var target_y := float(_selected_idx) * (ROW_HEIGHT + ROW_SPACING)
	if instant:
		_selector_bar.position.y = target_y
	else:
		if _bar_tween != null and _bar_tween.is_valid():
			_bar_tween.kill()
		_bar_tween = create_tween()
		_bar_tween.tween_property(_selector_bar, "position:y", target_y, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		if _icon_tween != null and _icon_tween.is_valid():
			_icon_tween.kill()
		_finger_icon.position.x = 12.0
		_icon_tween = create_tween()
		_icon_tween.tween_property(_finger_icon, "position:x", 22.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_icon_tween.tween_property(_finger_icon, "position:x", 15.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)

	for i in range(MENU_ITEMS.size()):
		var lbl := _item_labels[i]
		var is_sel := (i == _selected_idx)
		var is_disabled_cont: bool = (str(MENU_ITEMS[i]["id"]) == "continue" and not _has_save)
		if is_sel:
			if is_disabled_cont:
				lbl.add_theme_color_override("font_color", Color(0.36, 0.28, 0.24))
			else:
				lbl.add_theme_color_override("font_color", Color(0.09, 0.04, 0.04))
			lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.0))
		else:
			if is_disabled_cont:
				lbl.add_theme_color_override("font_color", Color(0.56, 0.46, 0.44, 0.65))
			else:
				lbl.add_theme_color_override("font_color", Color(0.95, 0.90, 0.82))
			lbl.add_theme_color_override("font_shadow_color", Color(0.06, 0.01, 0.01, 0.92))

	_refresh_continue_visual()


func _refresh_continue_visual() -> void:
	if _continue_tag == null:
		return
	_continue_tag.visible = not _has_save
	var is_sel := (_selected_idx == 1)
	_continue_tag.add_theme_color_override(
		"font_color",
		Color(0.42, 0.18, 0.16) if is_sel else Color(0.84, 0.56, 0.48, 0.78)
	)


func _open_modal(which: String) -> void:
	_modal_open = which
	if which == "tutorial":
		_modal_title.text = "HOW TO PLAY"
		_modal_body.text = (
			"[b][color=#f2c97d]1. PAY THE ANTE (SELF-CHOP)[/color][/b]\n"
			+ "Before each round begins, lay your Left Hand on the block and choose which of [b]your own fingers[/b] to sever as the ante.\n\n"
			+ "[b][color=#f2c97d]2. RIGHT-HAND ROCK • PAPER • SCISSORS[/color][/b]\n"
			+ "Throw [b][1] ROCK[/b], [b][2] PAPER[/b], or [b][3] SCISSORS[/b] in Best-of-3 clashes. Every clash you win forces the dealer to sever one of [b]their own fingers[/b] into your Finger Jar.\n\n"
			+ "[b][color=#f2c97d]3. MEET THE JAR QUOTA & SURVIVE[/color][/b]\n"
			+ "Hit the round's Jar Quota to advance. Between rounds, spend Jar fingers ([b][R][/b]) to reattach missing digits on your Left Hand — run out of fingers and the house wins.\n\n"
			+ "[b][color=#d9a679]CONTROLS[/color][/b]\n"
			+ "• Chop Selection: Hover with Cleaver cursor + Click, or [b][A / D][/b] + [b][SPACE][/b]\n"
			+ "• Menu / Pause: [b][ESC][/b]   •   Mute: [b][M][/b]   •   Dev Menu: [b][F1 / ~][/b]"
		)
	else:
		_modal_title.text = "CREDITS"
		_modal_body.text = (
			"[b][color=#f2c97d]CHOPPING BLOCK[/color][/b]\n"
			+ "PSX / PS2 Grungy Tabletop Roguelike Prototype\n\n"
			+ "[b][color=#d9a679]DESIGN, ART DIRECTION & PLAYTESTING[/color][/b]\n"
			+ "fishyfrenzy\n\n"
			+ "[b][color=#d9a679]ENGINE & TOOLCHAIN[/color][/b]\n"
			+ "Built in Godot 4.3 (GL Compatibility Renderer)\n"
			+ "Procedural Low-Poly PS2 Models, Custom PSX Shaders & Pixel UI\n\n"
			+ "[b][color=#d9a679]AUDIO[/color][/b]\n"
			+ "Custom horror ambience, fleshy impacts, and wet break Foley.\n\n"
			+ "[color=#a68f7a]Keep your fingers close. Don't let the house collect.[/color]"
		)
	_modal_dim.visible = true


func _close_modal() -> void:
	_modal_open = ""
	_modal_dim.visible = false


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# 1) Grungy blood-crimson butcher-ledger wash on left, transparent over right-side 3D hand
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = GRUNGE_SHADER
	_backdrop.material = mat
	_root.add_child(_backdrop)

	# 2) Top-left bold grungy title emblem (slightly tilted like reference)
	var title_box := Control.new()
	title_box.position = Vector2(54, 42)
	title_box.size = Vector2(460, 155)
	title_box.rotation_degrees = -3.2
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(title_box)

	var slash_bg := Panel.new()
	slash_bg.position = Vector2(-12, 8)
	slash_bg.size = Vector2(396, 126)
	slash_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var slash_style := StyleBoxFlat.new()
	slash_style.bg_color = Color(0.06, 0.02, 0.02, 0.78)
	slash_style.border_width_left = 5
	slash_style.border_width_bottom = 3
	slash_style.border_color = Color(0.76, 0.14, 0.12, 0.95)
	slash_style.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	slash_style.shadow_size = 8
	slash_style.shadow_offset = Vector2(4, 6)
	slash_bg.add_theme_stylebox_override("panel", slash_style)
	title_box.add_child(slash_bg)

	var title_top := Label.new()
	title_top.text = "CHOPPING"
	title_top.position = Vector2(10, 12)
	title_top.add_theme_font_size_override("font_size", 46)
	title_top.add_theme_color_override("font_color", Color(0.95, 0.90, 0.80))
	title_top.add_theme_color_override("font_shadow_color", Color(0.08, 0.01, 0.01, 0.95))
	title_top.add_theme_constant_override("shadow_offset_x", 3)
	title_top.add_theme_constant_override("shadow_offset_y", 3)
	title_box.add_child(title_top)

	var title_bot := Label.new()
	title_bot.text = "BLOCK"
	title_bot.position = Vector2(12, 54)
	title_bot.add_theme_font_size_override("font_size", 54)
	title_bot.add_theme_color_override("font_color", Color(0.86, 0.16, 0.14))
	title_bot.add_theme_color_override("font_shadow_color", Color(0.04, 0.01, 0.01, 0.98))
	title_bot.add_theme_constant_override("shadow_offset_x", 4)
	title_bot.add_theme_constant_override("shadow_offset_y", 4)
	title_box.add_child(title_bot)

	var subtitle := Label.new()
	subtitle.text = "BLOOD & BONE TABLETOP RPS"
	subtitle.position = Vector2(14, 114)
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.82, 0.72, 0.58, 0.92))
	title_box.add_child(subtitle)

	# 3) Middle-left slightly tilted menu list (echoing Odyssey's tilted white bar + icon!)
	_menu_group = Control.new()
	_menu_group.position = Vector2(64, 248)
	_menu_group.size = Vector2(460, 340)
	_menu_group.rotation_degrees = -3.0
	_menu_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_menu_group)

	# Sliding bone-parchment highlight bar
	_selector_bar = Panel.new()
	_selector_bar.position = Vector2(-14, 0)
	_selector_bar.size = Vector2(448, ROW_HEIGHT)
	_selector_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_style := StyleBoxFlat.new()
	bar_style.bg_color = Color(0.90, 0.84, 0.72, 0.97)
	bar_style.border_width_left = 4
	bar_style.border_width_top = 2
	bar_style.border_width_right = 2
	bar_style.border_width_bottom = 3
	bar_style.border_color = Color(0.46, 0.10, 0.09, 0.96)
	bar_style.corner_radius_top_left = 2
	bar_style.corner_radius_top_right = 2
	bar_style.corner_radius_bottom_right = 2
	bar_style.corner_radius_bottom_left = 2
	bar_style.shadow_color = Color(0.04, 0.01, 0.01, 0.78)
	bar_style.shadow_size = 7
	bar_style.shadow_offset = Vector2(4, 5)
	_selector_bar.add_theme_stylebox_override("panel", bar_style)
	_menu_group.add_child(_selector_bar)

	# Pixelized severed finger icon inside the left side of the highlight bar!
	_finger_icon = TextureRect.new()
	_finger_icon.texture = FINGER_ICON_TEX
	_finger_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_finger_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_finger_icon.position = Vector2(15, 11)
	_finger_icon.size = Vector2(56, 30)
	_finger_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_selector_bar.add_child(_finger_icon)

	# Build the 5 menu rows
	for i in range(MENU_ITEMS.size()):
		var item := MENU_ITEMS[i]
		var y := float(i) * (ROW_HEIGHT + ROW_SPACING)

		var btn := Button.new()
		btn.flat = true
		btn.position = Vector2(-14, y)
		btn.size = Vector2(448, ROW_HEIGHT)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty_sb := StyleBoxEmpty.new()
		btn.add_theme_stylebox_override("normal", empty_sb)
		btn.add_theme_stylebox_override("hover", empty_sb)
		btn.add_theme_stylebox_override("pressed", empty_sb)
		btn.add_theme_stylebox_override("focus", empty_sb)
		var captured_i := i
		btn.mouse_entered.connect(func(): _select_index(captured_i))
		btn.pressed.connect(func():
			_select_index(captured_i)
			_activate_selected()
		)
		_menu_group.add_child(btn)
		_item_buttons.append(btn)

		var lbl := Label.new()
		lbl.text = item["label"]
		lbl.position = Vector2(72, y + 6)
		lbl.size = Vector2(340, ROW_HEIGHT - 12)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", int(item["size"]))
		lbl.add_theme_constant_override("shadow_offset_x", 2)
		lbl.add_theme_constant_override("shadow_offset_y", 2)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_menu_group.add_child(lbl)
		_item_labels.append(lbl)

		if item["id"] == "continue":
			_continue_tag = Label.new()
			_continue_tag.text = "[NO SAVE]"
			_continue_tag.position = Vector2(236, y + 15)
			_continue_tag.add_theme_font_size_override("font_size", 14)
			_continue_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_menu_group.add_child(_continue_tag)

	# Small toast message below menu stack
	_status_toast = Label.new()
	_status_toast.position = Vector2(72, 608)
	_status_toast.add_theme_font_size_override("font_size", 15)
	_status_toast.add_theme_color_override("font_color", Color(1.0, 0.56, 0.42))
	_status_toast.modulate.a = 0.0
	_status_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_status_toast)

	# 4) Bottom grungy tarnished-brass control strip (echoing the clean bottom bar of reference)
	var bottom_bar := Panel.new()
	bottom_bar.anchor_left = 0.0
	bottom_bar.anchor_right = 1.0
	bottom_bar.anchor_top = 1.0
	bottom_bar.anchor_bottom = 1.0
	bottom_bar.offset_top = -44
	bottom_bar.offset_bottom = 0
	bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bb_style := StyleBoxFlat.new()
	bb_style.bg_color = Color(0.05, 0.03, 0.03, 0.94)
	bb_style.border_width_top = 2
	bb_style.border_color = Color(0.58, 0.44, 0.24, 0.92)
	bottom_bar.add_theme_stylebox_override("panel", bb_style)
	_root.add_child(bottom_bar)

	var left_hint := Label.new()
	left_hint.text = "CHOPPING BLOCK  •  v0.8.0"
	left_hint.anchor_top = 0.0
	left_hint.anchor_bottom = 1.0
	left_hint.offset_left = 26
	left_hint.offset_right = 340
	left_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	left_hint.add_theme_font_size_override("font_size", 14)
	left_hint.add_theme_color_override("font_color", Color(0.76, 0.68, 0.54, 0.88))
	bottom_bar.add_child(left_hint)

	var right_hint := Label.new()
	right_hint.text = "[W / S / UP / DOWN] Select     •     [SPACE / ENTER / CLICK] Confirm"
	right_hint.anchor_left = 1.0
	right_hint.anchor_right = 1.0
	right_hint.anchor_top = 0.0
	right_hint.anchor_bottom = 1.0
	right_hint.offset_left = -620
	right_hint.offset_right = -26
	right_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	right_hint.add_theme_font_size_override("font_size", 14)
	right_hint.add_theme_color_override("font_color", Color(0.92, 0.85, 0.72, 0.95))
	bottom_bar.add_child(right_hint)

	# 5) Tutorial & Credits Modal Overlay
	_modal_dim = ColorRect.new()
	_modal_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_dim.color = Color(0.02, 0.01, 0.01, 0.82)
	_modal_dim.visible = false
	_root.add_child(_modal_dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_dim.add_child(center)

	_modal_panel = PanelContainer.new()
	_modal_panel.custom_minimum_size = Vector2(720, 520)
	var mp_style := StyleBoxFlat.new()
	mp_style.bg_color = Color(0.07, 0.04, 0.04, 0.97)
	mp_style.border_width_left = 3
	mp_style.border_width_top = 3
	mp_style.border_width_right = 3
	mp_style.border_width_bottom = 3
	mp_style.border_color = Color(0.64, 0.46, 0.28, 0.96)
	mp_style.content_margin_left = 28
	mp_style.content_margin_right = 28
	mp_style.content_margin_top = 22
	mp_style.content_margin_bottom = 22
	_modal_panel.add_theme_stylebox_override("panel", mp_style)
	center.add_child(_modal_panel)

	var m_vbox := VBoxContainer.new()
	m_vbox.add_theme_constant_override("separation", 16)
	_modal_panel.add_child(m_vbox)

	_modal_title = Label.new()
	_modal_title.add_theme_font_size_override("font_size", 28)
	_modal_title.add_theme_color_override("font_color", Color(0.95, 0.86, 0.68))
	m_vbox.add_child(_modal_title)

	var sep := HSeparator.new()
	m_vbox.add_child(sep)

	_modal_body = RichTextLabel.new()
	_modal_body.bbcode_enabled = true
	_modal_body.fit_content = false
	_modal_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_modal_body.add_theme_font_size_override("normal_font_size", 16)
	_modal_body.add_theme_color_override("default_color", Color(0.90, 0.85, 0.78))
	m_vbox.add_child(_modal_body)

	_modal_back_btn = Button.new()
	_modal_back_btn.text = "[ESC / SPACE] BACK TO MENU"
	_modal_back_btn.custom_minimum_size = Vector2(260, 42)
	_modal_back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var b_norm := StyleBoxFlat.new()
	b_norm.bg_color = Color(0.14, 0.06, 0.06, 0.95)
	b_norm.border_width_left = 2
	b_norm.border_width_top = 2
	b_norm.border_width_right = 2
	b_norm.border_width_bottom = 2
	b_norm.border_color = Color(0.74, 0.56, 0.34, 0.95)
	_modal_back_btn.add_theme_stylebox_override("normal", b_norm)
	var b_hov := b_norm.duplicate() as StyleBoxFlat
	b_hov.bg_color = Color(0.24, 0.10, 0.09, 0.98)
	b_hov.border_color = Color(0.96, 0.80, 0.48, 1.0)
	_modal_back_btn.add_theme_stylebox_override("hover", b_hov)
	_modal_back_btn.add_theme_stylebox_override("focus", b_hov)
	_modal_back_btn.pressed.connect(_close_modal)
	m_vbox.add_child(_modal_back_btn)
