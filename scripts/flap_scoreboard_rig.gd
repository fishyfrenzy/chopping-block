class_name FlapScoreboardRig
extends Node3D

# Mechanical tabletop / wall-mounted flip-card scoreboard behind the enemy: HOME vs AWAY.
# Hinged bone-white number cards hang on twin brass binder rings and physically flip over
# whenever a clash point is scored or reset.

const MONO_FONT := preload("res://assets/fonts/buckshot_mono.ttf")

var _home_score: int = 0
var _away_score: int = 0

var _home_back_lbl: Label3D
var _home_flip_pivot: Node3D
var _home_flip_front_lbl: Label3D
var _home_flip_back_lbl: Label3D
var _home_tween: Tween = null

var _away_back_lbl: Label3D
var _away_flip_pivot: Node3D
var _away_flip_front_lbl: Label3D
var _away_flip_back_lbl: Label3D
var _away_tween: Tween = null


func _ready() -> void:
	_build_board()
	set_score(0, 0, true)


func _make_psx_mat(albedo: Color, rough: float = 0.85, metal: float = 0.0, em_col: Color = Color.BLACK, em_energy: float = 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/psx_surface.gdshader")
	mat.set_shader_parameter("albedo_color", albedo)
	mat.set_shader_parameter("use_texture", false)
	mat.set_shader_parameter("roughness_value", rough)
	mat.set_shader_parameter("metallic_value", metal)
	mat.set_shader_parameter("emission_color", em_col)
	mat.set_shader_parameter("emission_energy", em_energy)
	mat.set_shader_parameter("jitter_strength", 0.0)
	return mat


func _build_board() -> void:
	var frame_mat := _make_psx_mat(Color(0.10, 0.085, 0.075, 1.0), 0.88, 0.25)
	var steel_mat := _make_psx_mat(Color(0.28, 0.26, 0.24, 1.0), 0.55, 0.70)
	var brass_mat := _make_psx_mat(Color(0.62, 0.48, 0.24, 1.0), 0.50, 0.68)
	var card_mat := _make_psx_mat(Color(0.84, 0.79, 0.68, 1.0), 0.82, 0.0)
	var card_dark_mat := _make_psx_mat(Color(0.16, 0.14, 0.12, 1.0), 0.88, 0.05)

	# Dark weathered metal easel / hanging frame
	var back_plate := MeshInstance3D.new()
	var bpm := BoxMesh.new()
	bpm.size = Vector3(0.42, 0.25, 0.022)
	back_plate.mesh = bpm
	back_plate.material_override = frame_mat
	add_child(back_plate)

	# Top & bottom steel trim rails
	for sy in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.432, 0.014, 0.028)
		rail.mesh = rm
		rail.position = Vector3(0.0, sy * 0.125, 0.002)
		rail.material_override = steel_mat
		add_child(rail)

	# Support stand post descending into the dark behind the desk
	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.012
	pm.bottom_radius = 0.016
	pm.height = 0.55
	pm.radial_segments = 8
	post.mesh = pm
	post.position = Vector3(0.0, -0.38, -0.012)
	post.material_override = steel_mat
	add_child(post)

	# Center vertical divider
	var div := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(0.010, 0.236, 0.028)
	div.mesh = dm
	div.position = Vector3(0.0, 0.0, 0.003)
	div.material_override = steel_mat
	add_child(div)

	# Overhead tiny brass gallery hood + warm sconce light so HOME / AWAY is always legible in the shadows
	var hood := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.24, 0.016, 0.048)
	hood.mesh = hm
	hood.position = Vector3(0.0, 0.145, 0.028)
	hood.material_override = brass_mat
	add_child(hood)

	var sconce := OmniLight3D.new()
	sconce.position = Vector3(0.0, 0.12, 0.13)
	sconce.light_color = Color(1.0, 0.84, 0.56)
	sconce.light_energy = 0.42
	sconce.omni_range = 0.65
	add_child(sconce)

	# Build left (HOME) and right (AWAY) flip-card assemblies
	var home_parts := _build_side(-0.102, "HOME", Color(0.95, 0.84, 0.48), card_mat, card_dark_mat, brass_mat)
	_home_back_lbl = home_parts["back_lbl"]
	_home_flip_pivot = home_parts["pivot"]
	_home_flip_front_lbl = home_parts["front_lbl"]
	_home_flip_back_lbl = home_parts["under_lbl"]

	var away_parts := _build_side(0.102, "AWAY", Color(0.90, 0.34, 0.28), card_mat, card_dark_mat, brass_mat)
	_away_back_lbl = away_parts["back_lbl"]
	_away_flip_pivot = away_parts["pivot"]
	_away_flip_front_lbl = away_parts["front_lbl"]
	_away_flip_back_lbl = away_parts["under_lbl"]


func _build_side(
	x_pos: float,
	header_text: String,
	header_col: Color,
	card_mat: ShaderMaterial,
	card_dark_mat: ShaderMaterial,
	brass_mat: ShaderMaterial
) -> Dictionary:
	# Stencil header (HOME / AWAY)
	var hdr := Label3D.new()
	hdr.text = header_text
	hdr.font = MONO_FONT
	hdr.font_size = 42
	hdr.outline_size = 6
	hdr.pixel_size = 0.00086
	hdr.shaded = false
	hdr.modulate = header_col
	hdr.outline_modulate = Color(0.04, 0.03, 0.025, 0.95)
	hdr.position = Vector3(x_pos, 0.090, 0.015)
	add_child(hdr)

	# Static recessed backing card (visible underneath while top flap flips over!)
	var back_card := MeshInstance3D.new()
	var bcm := BoxMesh.new()
	bcm.size = Vector3(0.156, 0.148, 0.004)
	back_card.mesh = bcm
	back_card.position = Vector3(x_pos, -0.022, 0.013)
	back_card.material_override = card_mat
	add_child(back_card)

	var back_lbl := Label3D.new()
	back_lbl.text = "0"
	back_lbl.font = MONO_FONT
	back_lbl.font_size = 112
	back_lbl.outline_size = 0
	back_lbl.pixel_size = 0.00096
	back_lbl.shaded = false
	back_lbl.modulate = Color(0.10, 0.08, 0.07, 1.0)
	back_lbl.position = Vector3(x_pos, -0.026, 0.0168)
	add_child(back_lbl)

	# Twin brass binder rings at the top hinge of the flap card
	for rx in [-0.044, 0.044]:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.007
		tm.outer_radius = 0.011
		tm.rings = 10
		tm.ring_segments = 6
		ring.mesh = tm
		ring.rotation = Vector3(0.0, PI * 0.5, 0.0)
		ring.position = Vector3(x_pos + rx, 0.054, 0.019)
		ring.material_override = brass_mat
		add_child(ring)

	# Hinged flipping flap card pivoted along the top binder rings (y = 0.052)
	var pivot := Node3D.new()
	pivot.position = Vector3(x_pos, 0.052, 0.019)
	add_child(pivot)

	var flap_mesh := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.156, 0.148, 0.005)
	flap_mesh.mesh = fm
	flap_mesh.position = Vector3(0.0, -0.074, 0.0)
	flap_mesh.material_override = card_mat
	pivot.add_child(flap_mesh)

	# Thin dark underside border on back of flap so flip motion reads crisply
	var flap_back_trim := MeshInstance3D.new()
	var fbm := BoxMesh.new()
	fbm.size = Vector3(0.148, 0.140, 0.002)
	flap_back_trim.mesh = fbm
	flap_back_trim.position = Vector3(0.0, -0.074, -0.003)
	flap_back_trim.material_override = card_dark_mat
	pivot.add_child(flap_back_trim)

	var front_lbl := Label3D.new()
	front_lbl.text = "0"
	front_lbl.font = MONO_FONT
	front_lbl.font_size = 112
	front_lbl.outline_size = 0
	front_lbl.pixel_size = 0.00096
	front_lbl.shaded = false
	front_lbl.modulate = Color(0.09, 0.07, 0.06, 1.0)
	front_lbl.position = Vector3(0.0, -0.078, 0.004)
	pivot.add_child(front_lbl)

	var under_lbl := Label3D.new()
	under_lbl.text = ""
	under_lbl.font = MONO_FONT
	under_lbl.font_size = 96
	under_lbl.outline_size = 0
	under_lbl.pixel_size = 0.00090
	under_lbl.shaded = false
	under_lbl.modulate = Color(0.55, 0.50, 0.44, 0.45)
	under_lbl.rotation = Vector3(PI, 0.0, 0.0)
	under_lbl.position = Vector3(0.0, -0.078, -0.005)
	pivot.add_child(under_lbl)

	return {
		"back_lbl": back_lbl,
		"pivot": pivot,
		"front_lbl": front_lbl,
		"under_lbl": under_lbl,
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

	# Underneath shows the NEW number immediately as the OLD flap flips up and over!
	back_lbl.text = str(new_val)
	front_lbl.text = str(old_val)
	pivot.rotation.x = 0.0

	var tw := create_tween()
	# Flip card upward and backward over the brass binder rings (-178 deg), then snap fresh card down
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
