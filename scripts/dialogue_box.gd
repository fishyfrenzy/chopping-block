class_name DialogueBox
extends CanvasLayer

signal line_finished
signal advance_requested

const MONO_FONT_PATH := "res://assets/fonts/buckshot_mono.ttf"
const DIALOGUE_CSV_PATH := "res://data/dialogue.csv"

var _audio: AudioManager = null
var _lines: Dictionary = {}
var _root: Control
var _strip: PanelContainer
var _vbox: VBoxContainer
var _text_label: Label
var _hint_label: Label

var _full_text: String = ""
var _shown_chars: int = 0
var _char_accum: float = 0.0
var _chars_per_sec: float = 34.0
var _typing: bool = false
var _awaiting_advance: bool = false
var _persistent_mode: bool = false
var _time: float = 0.0
var _blip_counter: int = 0


func _ready() -> void:
	layer = 40
	load_dialogue_csv()
	_build_ui()
	visible = false


func setup(audio_mgr: AudioManager) -> void:
	_audio = audio_mgr


func load_dialogue_csv(path: String = DIALOGUE_CSV_PATH) -> void:
	_lines.clear()
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var header := f.get_csv_line()
	var id_col := header.find("id")
	var text_col := header.find("text")
	var speed_col := header.find("speed")
	var mode_col := header.find("mode")
	if id_col < 0 or text_col < 0:
		f.close()
		return
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() <= maxi(id_col, text_col):
			continue
		var line_id := row[id_col].strip_edges()
		if line_id == "":
			continue
		var speed_val := 34.0
		if speed_col >= 0 and row.size() > speed_col and row[speed_col].strip_edges().is_valid_float():
			speed_val = maxf(row[speed_col].strip_edges().to_float(), 6.0)
		var mode_val := row[mode_col].strip_edges() if (mode_col >= 0 and row.size() > mode_col) else "wait"
		_lines[line_id] = {
			"text": row[text_col],
			"speed": speed_val,
			"mode": mode_val,
		}
	f.close()


func _build_ui() -> void:
	var font_res: FontFile = null
	if ResourceLoader.exists(MONO_FONT_PATH):
		font_res = load(MONO_FONT_PATH) as FontFile
		if font_res != null:
			font_res.antialiasing = TextServer.FONT_ANTIALIASING_NONE

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Stark Buckshot Roulette style flat black bar positioned cleanly below the focused 3D subject
	var center := CenterContainer.new()
	center.anchor_left = 0.0
	center.anchor_right = 1.0
	center.anchor_top = 0.66
	center.anchor_bottom = 0.66
	center.offset_top = -36
	center.offset_bottom = 48
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	_strip = PanelContainer.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.010, 0.008, 0.008, 0.93)
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_top = 0
	sb.border_width_bottom = 0
	sb.corner_radius_top_left = 0
	sb.corner_radius_top_right = 0
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.content_margin_left = 26.0
	sb.content_margin_right = 26.0
	sb.content_margin_top = 13.0
	sb.content_margin_bottom = 11.0
	_strip.add_theme_stylebox_override("panel", sb)
	center.add_child(_strip)

	_vbox = VBoxContainer.new()
	_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_vbox.add_theme_constant_override("separation", 5)
	_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(_vbox)

	_text_label = Label.new()
	_text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text_label.add_theme_font_size_override("font_size", 21)
	_text_label.add_theme_color_override("font_color", Color(0.93, 0.88, 0.78, 1.0))
	_text_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.98))
	_text_label.add_theme_constant_override("shadow_offset_x", 2)
	_text_label.add_theme_constant_override("shadow_offset_y", 2)
	if font_res != null:
		_text_label.add_theme_font_override("font", font_res)
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(_text_label)

	_hint_label = Label.new()
	_hint_label.text = "[ SPACE / CLICK ]"
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 11)
	_hint_label.add_theme_color_override("font_color", Color(0.62, 0.56, 0.46, 0.80))
	if font_res != null:
		_hint_label.add_theme_font_override("font", font_res)
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.visible = false
	_vbox.add_child(_hint_label)


func is_blocking() -> bool:
	return visible and not _persistent_mode


func say_id(line_id: String, fallback_text: String = "", fallback_speed: float = 34.0) -> void:
	var txt := fallback_text
	var spd := fallback_speed
	if _lines.has(line_id):
		var entry: Dictionary = _lines[line_id]
		txt = str(entry.get("text", fallback_text))
		spd = float(entry.get("speed", fallback_speed))
	if txt.strip_edges() == "":
		return
	await say_and_wait(txt, spd)


func show_persistent_id(line_id: String, fallback_text: String = "", fallback_speed: float = 42.0) -> void:
	var txt := fallback_text
	var spd := fallback_speed
	if _lines.has(line_id):
		var entry: Dictionary = _lines[line_id]
		txt = str(entry.get("text", fallback_text))
		spd = float(entry.get("speed", fallback_speed))
	if txt.strip_edges() == "":
		hide_dialogue()
		return
	show_persistent(txt, spd)


func say_and_wait(text: String, speed: float = 34.0) -> void:
	_persistent_mode = false
	_full_text = text
	_shown_chars = 0
	_char_accum = 0.0
	_chars_per_sec = speed
	_typing = true
	_awaiting_advance = true
	_blip_counter = 0
	_text_label.text = ""
	_hint_label.visible = false
	visible = true
	await advance_requested


func show_persistent(text: String, speed: float = 42.0) -> void:
	_persistent_mode = true
	_full_text = text
	_shown_chars = 0
	_char_accum = 0.0
	_chars_per_sec = speed
	_typing = true
	_awaiting_advance = false
	_blip_counter = 0
	_text_label.text = ""
	_hint_label.visible = false
	visible = true


func hide_dialogue() -> void:
	_typing = false
	_awaiting_advance = false
	_persistent_mode = false
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta

	if _typing:
		_char_accum += delta * _chars_per_sec
		var target_chars := mini(int(_char_accum), _full_text.length())
		if target_chars > _shown_chars:
			for c_idx in range(_shown_chars, target_chars):
				var ch := _full_text.substr(c_idx, 1)
				if ch != " " and ch != "." and ch != ",":
					_blip_counter += 1
					if _blip_counter % 2 == 1 and _audio != null:
						_audio.play_dialogue_blip()
			_shown_chars = target_chars
			_text_label.text = _full_text.substr(0, _shown_chars)
			if _shown_chars >= _full_text.length():
				_typing = false
				_hint_label.visible = not _persistent_mode
				line_finished.emit()
	elif _hint_label.visible:
		_hint_label.modulate.a = 0.45 + 0.45 * (0.5 + 0.5 * sin(_time * 4.5))


func _input(event: InputEvent) -> void:
	if not visible or _persistent_mode:
		return
	var triggered := false
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and (k.keycode == KEY_SPACE or k.keycode == KEY_ENTER):
			triggered = true
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			triggered = true

	if not triggered:
		return

	get_viewport().set_input_as_handled()
	if _typing:
		_shown_chars = _full_text.length()
		_text_label.text = _full_text
		_typing = false
		_hint_label.visible = true
		line_finished.emit()
	elif _awaiting_advance:
		_awaiting_advance = false
		advance_requested.emit()
