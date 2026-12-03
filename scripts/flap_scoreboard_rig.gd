class_name FlapScoreboardRig
extends Node3D

# Split wall-mounted flip-card scoreboards flanking the shadowy opponent on the back wall:
#   HOME = mounted on the LEFT wall (from player POV)
#   AWAY = mounted on the RIGHT wall (from player POV)
# Hinged bone-white number flaps hang on twin brass rings and physically flip on every score!

const MONO_FONT := preload("res://assets/fonts/buckshot_mono.ttf")

var _home_score: int = 0
var _away_score: int = 0

var _home_back_lbl: Label3D
var _home_flip_pivot: Node3D
var _home_flip_front_lbl: Label3D
var _home_tween: Tween = null

var _away_back_lbl: Label3D
var _away_flip_pivot: Node3D
var _away_flip_front_lbl: Label3D
var _away_tween: Tween = null


func _ready() -> void:
	_build_wall_panels()
	set_score(0, 0, true)


func _make_psx_mat(
	albedo: Color,
	rough: float = 0.88,
	metal: float = 0.0,
	tex: Texture2D = null,
	uv_rect: Vector4 = Vector4(0.0, 0.0, 1.0, 1.0)
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/psx_surface.gdshader")
	mat.set_shader_parameter("albedo_color", albedo)
	mat.set_shader_parameter("use_texture", tex != null)
	if tex != null:
		mat.set_shader_parameter("albedo_texture", tex)
		mat.set_shader_parameter("uv_rect", uv_rect)
	mat.set_shader_parameter("roughness_value", rough)
	mat.set_shader_parameter("metallic_value", metal)
	mat.set_shader_parameter("jitter_strength", 0.0)
	return mat


func _build_wall_grime_texture() -> ImageTexture:
	var w := 64
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4091
	for y in range(h):
		var plank_line := (y % 16 == 0)
		for x in range(w):
			var n := rng.randf_range(-0.08, 0.08)
			var grain := sin(float(x) * 0.35 + float(y) * 0.12) * 0.05
			var v := clampf(0.84 + n + grain - (0.28 if plank_line else 0.0), 0.35, 1.0)
			img.set_pixel(x, y, Color(v, v * 0.96, v * 0.90))
	return ImageTexture.create_from_image(img)


func _build_card_paper_texture() -> ImageTexture:
	var w := 32
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7713
	for y in range(h):
		for x in range(w):
			var edge := minf(minf(float(x), float(w - 1 - x)), minf(float(y), float(h - 1 - y)))
			var vig := clampf(edge / 4.0, 0.0, 1.0)
			var stain := rng.randf_range(-0.06, 0.04)
			var v := clampf(lerpf(0.76, 0.98, vig) + stain, 0.62, 1.0)
			img.set_pixel(x, y, Color(v, v * 0.96, v * 0.88))
	return ImageTexture.create_from_image(img)


func _build_wall_panels() -> void:
	# Automatically load drop-in ChatGPT atlas: assets/textures/flap_scoreboard_albedo.png
	var user_atlas := PSXMaterialHelper.try_load_user_texture("flap_scoreboard")
	var has_atlas := (user_atlas != null)
	var full_uv := Vector4(0.0, 0.0, 1.0, 1.0)

	var wall_tex := user_atlas if has_atlas else _build_wall_grime_texture()
	var card_tex := user_atlas if has_atlas else _build_card_paper_texture()

	# Subtle dim basement back wall right behind the mounted HOME & AWAY panels
	var wall_mat := _make_psx_mat(
		Color(0.32, 0.30, 0.28, 1.0) if has_atlas else Color(0.065, 0.055, 0.048, 1.0),
		0.96, 0.0, wall_tex, Vector4(0.03, 0.52, 0.62, 0.97) if has_atlas else full_uv
	)
	var back_wall := MeshInstance3D.new()
	var bwm := BoxMesh.new()
	bwm.size = Vector3(2.8, 1.6, 0.04)
	back_wall.mesh = bwm
	back_wall.position = Vector3(0.0, 0.32, -0.04)
	back_wall.material_override = wall_mat
	add_child(back_wall)

	var frame_mat := _make_psx_mat(
		Color.WHITE if has_atlas else Color(0.10, 0.085, 0.075, 1.0),
		0.88, 0.25, user_atlas if has_atlas else null, Vector4(0.52, 0.03, 0.97, 0.48) if has_atlas else full_uv
	)
	var steel_mat := _make_psx_mat(
		Color(0.85, 0.85, 0.85, 1.0) if has_atlas else Color(0.26, 0.24, 0.22, 1.0),
		0.55, 0.70, user_atlas if has_atlas else null, Vector4(0.52, 0.03, 0.97, 0.48) if has_atlas else full_uv
	)
	var brass_mat := _make_psx_mat(
		Color.WHITE if has_atlas else Color(0.62, 0.48, 0.24, 1.0),
		0.50, 0.68, user_atlas if has_atlas else null, Vector4(0.66, 0.52, 0.97, 0.97) if has_atlas else full_uv
	)
	var card_mat := _make_psx_mat(
		Color.WHITE if has_atlas else Color(0.84, 0.79, 0.68, 1.0),
		0.84, 0.0, card_tex, Vector4(0.03, 0.03, 0.48, 0.48) if has_atlas else full_uv
	)
	var card_dark_mat := _make_psx_mat(Color(0.15, 0.13, 0.11, 1.0), 0.90, 0.05)

	# LEFT wall panel: HOME (from player POV, left of the shadowy opponent)
	var home_mount := Node3D.new()
	home_mount.name = "HomeWallPanel"
	home_mount.position = Vector3(-0.52, 0.25, 0.0)
	home_mount.rotation = Vector3(0.0, deg_to_rad(14.0), 0.0)
	add_child(home_mount)
	var home_parts := _build_single_wall_panel(
		home_mount, "HOME", Color(0.95, 0.84, 0.48),
		frame_mat, steel_mat, brass_mat, card_mat, card_dark_mat
	)
	_home_back_lbl = home_parts["back_lbl"]
	_home_flip_pivot = home_parts["pivot"]
	_home_flip_front_lbl = home_parts["front_lbl"]

	# RIGHT wall panel: AWAY (from player POV, right of the shadowy opponent)
	var away_mount := Node3D.new()
	away_mount.name = "AwayWallPanel"
	away_mount.position = Vector3(0.52, 0.25, 0.0)
	away_mount.rotation = Vector3(0.0, deg_to_rad(-14.0), 0.0)
	add_child(away_mount)
	var away_parts := _build_single_wall_panel(
		away_mount, "AWAY", Color(0.90, 0.36, 0.28),
		frame_mat, steel_mat, brass_mat, card_mat, card_dark_mat
	)
	_away_back_lbl = away_parts["back_lbl"]
	_away_flip_pivot = away_parts["pivot"]
	_away_flip_front_lbl = away_parts["front_lbl"]


func _build_single_wall_panel(
	parent: Node3D,
	header_text: String,
	header_col: Color,
	frame_mat: ShaderMaterial,
	steel_mat: ShaderMaterial,
	brass_mat: ShaderMaterial,
	card_mat: ShaderMaterial,
	card_dark_mat: ShaderMaterial
) -> Dictionary:
	# Wall-mounted dark metal backing plate bolted flush to the wall (no floor post!)
	var plate := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.225, 0.265, 0.018)
	plate.mesh = pm
	plate.material_override = frame_mat
	parent.add_child(plate)

	# Top & bottom steel trim strips
	for sy in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.236, 0.013, 0.024)
		rail.mesh = rm
		rail.position = Vector3(0.0, sy * 0.132, 0.002)
		rail.material_override = steel_mat
		parent.add_child(rail)

	# 4 corner wall-mounting rivets
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var bolt := MeshInstance3D.new()
			var bm := CylinderMesh.new()
			bm.top_radius = 0.006
			bm.bottom_radius = 0.006
			bm.height = 0.010
			bm.radial_segments = 6
			bolt.mesh = bm
			bolt.rotation.x = PI * 0.5
			bolt.position = Vector3(sx * 0.098, sy * 0.114, 0.010)
			bolt.material_override = steel_mat
			parent.add_child(bolt)

	# Tiny wall-mounted brass gallery light hood & faint localized sconce light
	var hood := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.14, 0.014, 0.044)
	hood.mesh = hm
	hood.position = Vector3(0.0, 0.150, 0.026)
	hood.material_override = brass_mat
	parent.add_child(hood)

	var sconce := OmniLight3D.new()
	sconce.position = Vector3(0.0, 0.115, 0.13)
	sconce.light_color = Color(1.0, 0.84, 0.56)
	sconce.light_energy = 0.34
	sconce.omni_range = 0.58
	parent.add_child(sconce)

	# Stencil header (HOME or AWAY)
	var hdr := Label3D.new()
	hdr.text = header_text
	hdr.font = MONO_FONT
	hdr.font_size = 44
	hdr.outline_size = 6
	hdr.pixel_size = 0.00088
	hdr.shaded = false
	hdr.modulate = header_col
	hdr.outline_modulate = Color(0.04, 0.03, 0.025, 0.95)
	hdr.position = Vector3(0.0, 0.095, 0.013)
	parent.add_child(hdr)

	# Static recessed backing card (visible underneath while top flap flips up!)
	var back_card := MeshInstance3D.new()
	var bcm := BoxMesh.new()
	bcm.size = Vector3(0.168, 0.156, 0.004)
	back_card.mesh = bcm
	back_card.position = Vector3(0.0, -0.024, 0.011)
	back_card.material_override = card_mat
	parent.add_child(back_card)

	var back_lbl := Label3D.new()
	back_lbl.text = "0"
	back_lbl.font = MONO_FONT
	back_lbl.font_size = 118
	back_lbl.outline_size = 0
	back_lbl.pixel_size = 0.00098
	back_lbl.shaded = false
	back_lbl.modulate = Color(0.09, 0.075, 0.065, 1.0)
	back_lbl.position = Vector3(0.0, -0.028, 0.015)
	parent.add_child(back_lbl)

	# Twin brass binder rings along top hinge
	for rx in [-0.046, 0.046]:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.007
		tm.outer_radius = 0.011
		tm.rings = 10
		tm.ring_segments = 6
		ring.mesh = tm
		ring.rotation = Vector3(0.0, PI * 0.5, 0.0)
		ring.position = Vector3(rx, 0.056, 0.017)
		ring.material_override = brass_mat
		parent.add_child(ring)

	# Hinged flipping flap card pivoted along the top binder rings
	var pivot := Node3D.new()
	pivot.position = Vector3(0.0, 0.054, 0.017)
	parent.add_child(pivot)

	var flap_mesh := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.168, 0.156, 0.005)
	flap_mesh.mesh = fm
	flap_mesh.position = Vector3(0.0, -0.078, 0.0)
	flap_mesh.material_override = card_mat
	pivot.add_child(flap_mesh)

	var flap_back_trim := MeshInstance3D.new()
	var fbm := BoxMesh.new()
	fbm.size = Vector3(0.158, 0.146, 0.002)
	flap_back_trim.mesh = fbm
	flap_back_trim.position = Vector3(0.0, -0.078, -0.003)
	flap_back_trim.material_override = card_dark_mat
	pivot.add_child(flap_back_trim)

	var front_lbl := Label3D.new()
	front_lbl.text = "0"
	front_lbl.font = MONO_FONT
	front_lbl.font_size = 118
	front_lbl.outline_size = 0
	front_lbl.pixel_size = 0.00098
	front_lbl.shaded = false
	front_lbl.modulate = Color(0.09, 0.075, 0.065, 1.0)
	front_lbl.position = Vector3(0.0, -0.082, 0.004)
	pivot.add_child(front_lbl)

	return {
		"back_lbl": back_lbl,
		"pivot": pivot,
		"front_lbl": front_lbl,
	}


func set_score(home_pts: int, away_pts: int, instant: bool = false) -> void:
	var new_home := clampi(home_pts, 0, 9)
	var new_away := clampi(away_pts, 0, 9)

	if instant:
		if _home_tween != null and _home_tween.is_valid():
			_home_tween.kill()
		if _away_tween != null and _away_tween.is_valid():
			_away_tween.kill()
		_home_score = new_home
		_away_score = new_away
		_home_back_lbl.text = str(new_home)
		_home_flip_front_lbl.text = str(new_home)
		_home_flip_pivot.rotation.x = 0.0
		_away_back_lbl.text = str(new_away)
		_away_flip_front_lbl.text = str(new_away)
		_away_flip_pivot.rotation.x = 0.0
		return

	if new_home != _home_score:
		_flip_side(true, new_home)
	if new_away != _away_score:
		_flip_side(false, new_away)


func _flip_side(is_home: bool, new_val: int) -> void:
	var pivot := _home_flip_pivot if is_home else _away_flip_pivot
	var back_lbl := _home_back_lbl if is_home else _away_back_lbl
	var front_lbl := _home_flip_front_lbl if is_home else _away_flip_front_lbl
	var old_val := _home_score if is_home else _away_score

	if is_home:
		_home_score = new_val
		if _home_tween != null and _home_tween.is_valid():
			_home_tween.kill()
	else:
		_away_score = new_val
		if _away_tween != null and _away_tween.is_valid():
			_away_tween.kill()

	back_lbl.text = str(new_val)
	front_lbl.text = str(old_val)
	pivot.rotation.x = 0.0

	var tw := create_tween()
	tw.tween_property(pivot, "rotation:x", deg_to_rad(-165.0), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		front_lbl.text = str(new_val)
		pivot.rotation.x = deg_to_rad(-18.0)
	)
	tw.tween_property(pivot, "rotation:x", 0.0, 0.14).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

	if is_home:
		_home_tween = tw
	else:
		_away_tween = tw
