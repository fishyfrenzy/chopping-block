class_name TrenchCoatMerchantRig
extends Node3D

# Mysterious PSX Trench Coat Merchant who visits after every 3 BO3s.
# Stands cleanly behind the desk edge (zero clipping) with 3-tier articulated cloth flaps
# (upper chest -> waist/pocket -> lower flared hem) that ripple and billow with springy
# secondary cloth lag as he walks, opens his coat, breathes, and closes it.
# Automatically loads drop-in ChatGPT texture: assets/textures/trench_coat_merchant_albedo.png

const MONO_FONT := preload("res://assets/fonts/buckshot_mono.ttf")

# Positioned cleanly BEHIND desk back edge (z = -0.48) and elevated so lower hem never touches desk!
const CENTER_POS := Vector3(0.03, 0.058, -0.58)
const OPEN_FLAP_DEG := 100.0

# Thin, flexible subdivided cloth grid per side (12 horizontal bands x 6 width columns = 72 smooth quads!)
const CLOTH_ROWS := 12
const CLOTH_COLS := 6
const CLOTH_HEIGHT := 0.304
const CLOTH_HALF_THICK := 0.0019

# Exact UV atlas rectangles matching assets/uv_templates/trench_coat_merchant_uv_template.png
const UV_OUTER := Vector4(0.03, 0.03, 0.48, 0.48)
const UV_LINING := Vector4(0.52, 0.03, 0.97, 0.48)
const UV_LAPEL_POCKET := Vector4(0.03, 0.52, 0.48, 0.76)
const UV_HAT_VEST := Vector4(0.52, 0.52, 0.97, 0.76)
const UV_HANDS := Vector4(0.03, 0.80, 0.48, 0.97)
const UV_BRASS := Vector4(0.52, 0.80, 0.97, 0.97)

const SHOP_CATALOG: Array[Dictionary] = [
	{"id": "obsidian_charm", "name": "OBSIDIAN CHARM", "title_3d": "OBSIDIAN\nCHARM", "cost": 1, "color": Color(0.80, 0.46, 0.96, 1.0), "shape": 0},
	{"id": "bone_signet", "name": "BONE SIGNET", "title_3d": "BONE\nSIGNET", "cost": 2, "color": Color(0.98, 0.86, 0.46, 1.0), "shape": 1},
	{"id": "gilded_eye", "name": "GILDED EYE", "title_3d": "GILDED\nEYE", "cost": 3, "color": Color(0.96, 0.36, 0.28, 1.0), "shape": 2},
]

var _body_pivot: Node3D
var _head_pivot: Node3D

# Left & Right flexible 12x6 cloth coat flaps + surface-tracked attachments
var _left_upper_flap: Node3D
var _right_upper_flap: Node3D
var _left_cloth: Dictionary = {}
var _right_cloth: Dictionary = {}

var _left_belt_node: Node3D
var _right_belt_node: Node3D
var _left_pocket_node: Node3D
var _right_pocket_node: Node3D
var _coat_interior_light: OmniLight3D

var _item_slots: Array[Dictionary] = []
var _hovered_idx: int = -1
var _coat_open: bool = false
var _is_walking: bool = false
var _time: float = 0.0
var _open_swing_energy: float = 0.0
var _next_pocket_side: int = 0

# Cloth spring-lag state driven by upper flap angular velocity + walk acceleration
var _prev_left_yaw: float = 0.0
var _prev_right_yaw: float = 0.0
var _prev_world_x: float = 0.0
var _left_cloth_lag: float = 0.0
var _right_cloth_lag: float = 0.0
var _left_cloth_lag_vel: float = 0.0
var _right_cloth_lag_vel: float = 0.0

# Shared static cloth mesh topology (indices & UVs computed once)
var _cloth_outer_uvs: PackedVector2Array = PackedVector2Array()
var _cloth_inner_uvs: PackedVector2Array = PackedVector2Array()
var _cloth_outer_indices_l: PackedInt32Array = PackedInt32Array()
var _cloth_inner_indices_l: PackedInt32Array = PackedInt32Array()
var _cloth_outer_indices_r: PackedInt32Array = PackedInt32Array()
var _cloth_inner_indices_r: PackedInt32Array = PackedInt32Array()


func _ready() -> void:
	_init_cloth_topology()
	_build_merchant()
	visible = false


func _init_cloth_topology() -> void:
	var stride := CLOTH_COLS + 1
	var vcount := (CLOTH_ROWS + 1) * stride
	_cloth_outer_uvs.resize(vcount)
	_cloth_inner_uvs.resize(vcount)

	for r in range(CLOTH_ROWS + 1):
		var v := float(r) / float(CLOTH_ROWS)
		for c in range(CLOTH_COLS + 1):
			var u := float(c) / float(CLOTH_COLS)
			var idx := r * stride + c
			_cloth_outer_uvs[idx] = Vector2(u, v)
			_cloth_inner_uvs[idx] = Vector2(1.0 - u, v)

	_cloth_outer_indices_l.clear()
	_cloth_inner_indices_l.clear()
	_cloth_outer_indices_r.clear()
	_cloth_inner_indices_r.clear()

	for r in range(CLOTH_ROWS):
		for c in range(CLOTH_COLS):
			var i00 := r * stride + c
			var i10 := i00 + 1
			var i01 := (r + 1) * stride + c
			var i11 := i01 + 1

			# Left side (inward = +X, downward = -Y) -> clockwise outer (+Z)
			_cloth_outer_indices_l.append_array([i00, i10, i11, i00, i11, i01])
			_cloth_inner_indices_l.append_array([i00, i11, i10, i00, i01, i11])

			# Right side (inward = -X, downward = -Y) -> mirrored winding
			_cloth_outer_indices_r.append_array([i00, i11, i10, i00, i01, i11])
			_cloth_inner_indices_r.append_array([i00, i10, i11, i00, i11, i01])


func _make_psx_mat(
	albedo: Color,
	rough: float = 0.88,
	metal: float = 0.0,
	em_col: Color = Color.BLACK,
	em_energy: float = 0.0,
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
	mat.set_shader_parameter("emission_color", em_col)
	mat.set_shader_parameter("emission_energy", em_energy)
	mat.set_shader_parameter("jitter_strength", 0.0)
	return mat


func _build_cloth_texture(seed_val: int, weave_strength: float, quilt: bool = false) -> ImageTexture:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	for y in range(size):
		for x in range(size):
			var weave := (((x + y) % 2) * 2 - 1) * weave_strength
			var fold := sin(float(x) * 0.24 + sin(float(y) * 0.08) * 1.4) * 0.08
			var grime := rng.randf_range(-0.07, 0.07)
			var seam := 0.0
			if quilt:
				if ((x + y) % 14 == 0) or ((x - y + 64) % 14 == 0):
					seam = -0.18
			else:
				if x == 2 or x == size - 3:
					seam = -0.14
			var v := clampf(0.86 + weave + fold + grime + seam, 0.42, 1.0)
			img.set_pixel(x, y, Color(v, v * 0.97, v * 0.92))
	return ImageTexture.create_from_image(img)


func _build_merchant() -> void:
	# Automatically load drop-in ChatGPT texture atlas if present!
	var user_atlas := PSXMaterialHelper.try_load_user_texture("trench_coat_merchant")
	var has_atlas := (user_atlas != null)

	var outer_tex := user_atlas if has_atlas else _build_cloth_texture(1337, 0.045, false)
	var lining_tex := user_atlas if has_atlas else _build_cloth_texture(2401, 0.030, true)
	var pocket_tex := user_atlas if has_atlas else _build_cloth_texture(9102, 0.055, false)
	var full_uv := Vector4(0.0, 0.0, 1.0, 1.0)

	var coat_outer_mat := _make_psx_mat(
		Color.WHITE if has_atlas else Color(0.20, 0.165, 0.125, 1.0),
		0.92, 0.04, Color.BLACK, 0.0, outer_tex, UV_OUTER if has_atlas else full_uv
	)
	var coat_lapel_mat := _make_psx_mat(
		Color.WHITE if has_atlas else Color(0.24, 0.195, 0.145, 1.0),
		0.90, 0.04, Color.BLACK, 0.0, pocket_tex, UV_LAPEL_POCKET if has_atlas else full_uv
	)
	var coat_lining_mat := _make_psx_mat(
		Color.WHITE if has_atlas else Color(0.32, 0.11, 0.095, 1.0),
		0.88, 0.02, Color.BLACK, 0.0, lining_tex, UV_LINING if has_atlas else full_uv
	)
	var pocket_mat := _make_psx_mat(
		Color.WHITE if has_atlas else Color(0.14, 0.105, 0.078, 1.0),
		0.94, 0.02, Color.BLACK, 0.0, pocket_tex, UV_LAPEL_POCKET if has_atlas else full_uv
	)
	var shirt_mat := _make_psx_mat(
		Color(0.65, 0.62, 0.60, 1.0) if has_atlas else Color(0.065, 0.058, 0.054, 1.0),
		0.95, 0.02, Color.BLACK, 0.0, outer_tex, UV_HAT_VEST if has_atlas else full_uv
	)
	var skin_mat := _make_psx_mat(
		Color.WHITE if has_atlas else Color(0.46, 0.36, 0.29, 1.0),
		0.85, 0.0, Color.BLACK, 0.0, user_atlas if has_atlas else null, UV_HANDS if has_atlas else full_uv
	)
	var hat_mat := _make_psx_mat(
		Color.WHITE if has_atlas else Color(0.10, 0.088, 0.078, 1.0),
		0.90, 0.05, Color.BLACK, 0.0, outer_tex, UV_HAT_VEST if has_atlas else full_uv
	)
	var brass_mat := _make_psx_mat(
		Color.WHITE if has_atlas else Color(0.72, 0.56, 0.26, 1.0),
		0.45, 0.72, Color.BLACK, 0.0, user_atlas if has_atlas else null, UV_BRASS if has_atlas else full_uv
	)

	_body_pivot = Node3D.new()
	add_child(_body_pivot)

	# Inner dark shirt/vest backing (revealed when trench coat swings wide open)
	var inner_torso := MeshInstance3D.new()
	var itm := CylinderMesh.new()
	itm.top_radius = 0.165
	itm.bottom_radius = 0.185
	itm.height = 0.44
	itm.radial_segments = 10
	inner_torso.mesh = itm
	inner_torso.scale = Vector3(1.22, 1.0, 0.54)
	inner_torso.position = Vector3(0.0, 0.17, -0.055)
	inner_torso.material_override = shirt_mat
	_body_pivot.add_child(inner_torso)

	# Sloped trench coat shoulders + upturned storm collar
	var shoulders := MeshInstance3D.new()
	var shm := CylinderMesh.new()
	shm.top_radius = 0.12
	shm.bottom_radius = 0.23
	shm.height = 0.12
	shm.radial_segments = 10
	shoulders.mesh = shm
	shoulders.scale = Vector3(1.20, 1.0, 0.66)
	shoulders.position = Vector3(0.0, 0.36, -0.02)
	shoulders.material_override = coat_outer_mat
	_body_pivot.add_child(shoulders)

	var collar := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.115
	cm.bottom_radius = 0.102
	cm.height = 0.085
	cm.radial_segments = 8
	collar.mesh = cm
	collar.position = Vector3(0.0, 0.42, -0.02)
	collar.material_override = coat_lapel_mat
	_body_pivot.add_child(collar)

	# Head + wide-brimmed hat (tilts down toward hovered items)
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 0.43, 0.0)
	_body_pivot.add_child(_head_pivot)

	var head := MeshInstance3D.new()
	var hdm := SphereMesh.new()
	hdm.radius = 0.080
	hdm.height = 0.175
	hdm.radial_segments = 8
	hdm.rings = 6
	head.mesh = hdm
	head.position = Vector3(0.0, 0.072, 0.01)
	head.material_override = _make_psx_mat(Color(0.09, 0.08, 0.075, 1.0))
	_head_pivot.add_child(head)

	var eye_mat := _make_psx_mat(Color(0.95, 0.80, 0.42, 1.0), 0.3, 0.0, Color(1.0, 0.80, 0.36), 1.3)
	for sx in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(0.016, 0.006, 0.010)
		eye.mesh = em
		eye.position = Vector3(sx * 0.025, 0.078, 0.082)
		eye.material_override = eye_mat
		_head_pivot.add_child(eye)

	var brim := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.178
	bm.bottom_radius = 0.188
	bm.height = 0.014
	bm.radial_segments = 10
	brim.mesh = bm
	brim.position = Vector3(0.0, 0.122, 0.012)
	brim.rotation = Vector3(deg_to_rad(10.0), 0.0, deg_to_rad(-2.0))
	brim.material_override = hat_mat
	_head_pivot.add_child(brim)

	var crown := MeshInstance3D.new()
	var crm := CylinderMesh.new()
	crm.top_radius = 0.076
	crm.bottom_radius = 0.096
	crm.height = 0.095
	crm.radial_segments = 8
	crown.mesh = crm
	crown.position = Vector3(0.0, 0.172, 0.008)
	crown.rotation = Vector3(deg_to_rad(8.0), 0.0, deg_to_rad(-2.0))
	crown.material_override = hat_mat
	_head_pivot.add_child(crown)

	# --- Left & Right Thin Flexible 12x6 Draped Cloth Coat Flaps ---
	_left_cloth = _build_cloth_coat_flap(
		Vector3(-0.205, 0.34, 0.036), -1.0,
		coat_outer_mat, coat_lapel_mat, coat_lining_mat, pocket_mat, skin_mat, brass_mat
	)
	_left_upper_flap = _left_cloth["pivot"]

	_right_cloth = _build_cloth_coat_flap(
		Vector3(0.205, 0.34, 0.036), 1.0,
		coat_outer_mat, coat_lapel_mat, coat_lining_mat, pocket_mat, skin_mat, brass_mat
	)
	_right_upper_flap = _right_cloth["pivot"]

	# Build initial closed cloth mesh geometry immediately
	_update_cloth_flap(_left_cloth, -1.0, 0.0, 0.0, 0.0)
	_update_cloth_flap(_right_cloth, 1.0, 0.0, 0.0, 0.0)

	# Warm lantern-like interior light (ramps up when coat opens)
	_coat_interior_light = OmniLight3D.new()
	_coat_interior_light.position = Vector3(0.0, 0.21, 0.18)
	_coat_interior_light.light_color = Color(1.0, 0.84, 0.52)
	_coat_interior_light.light_energy = 0.0
	_coat_interior_light.omni_range = 1.05
	_body_pivot.add_child(_coat_interior_light)

	_build_shop_items(brass_mat)


func _build_cloth_coat_flap(
	shoulder_pos: Vector3,
	side: float,
	outer_mat: ShaderMaterial,
	lapel_mat: ShaderMaterial,
	lining_mat: ShaderMaterial,
	pocket_mat: ShaderMaterial,
	skin_mat: ShaderMaterial,
	brass_mat: ShaderMaterial
) -> Dictionary:
	var inward := -side

	var flap_piv := Node3D.new()
	flap_piv.position = shoulder_pos
	flap_piv.rotation = Vector3(0.0, 0.0, deg_to_rad(-2.5 * side))
	_body_pivot.add_child(flap_piv)

	# Continuous thin 12x6 cloth outer surface + inner quilted lining + stitched 3.8mm hem edge
	var outer_mesh := ArrayMesh.new()
	var outer_mi := MeshInstance3D.new()
	outer_mi.mesh = outer_mesh
	outer_mi.material_override = outer_mat
	flap_piv.add_child(outer_mi)

	var inner_mesh := ArrayMesh.new()
	var inner_mi := MeshInstance3D.new()
	inner_mi.mesh = inner_mesh
	inner_mi.material_override = lining_mat
	flap_piv.add_child(inner_mi)

	var trim_mesh := ArrayMesh.new()
	var trim_mi := MeshInstance3D.new()
	trim_mi.mesh = trim_mesh
	trim_mi.material_override = lapel_mat
	flap_piv.add_child(trim_mi)

	# Thin folded notched trench-coat lapel resting flush on the upper cloth
	var lapel := MeshInstance3D.new()
	var lpm := BoxMesh.new()
	lpm.size = Vector3(0.118, 0.082, 0.005)
	lapel.mesh = lpm
	lapel.position = Vector3(inward * 0.072, -0.022, 0.009)
	lapel.rotation.z = side * deg_to_rad(25.0)
	lapel.material_override = lapel_mat
	flap_piv.add_child(lapel)

	# Two subtle brass trench-coat buttons mounted dynamically onto the outer cloth front edge
	var buttons: Array[Node3D] = []
	for b in range(2):
		var btn := MeshInstance3D.new()
		var btm := CylinderMesh.new()
		btm.top_radius = 0.0065
		btm.bottom_radius = 0.0065
		btm.height = 0.004
		btm.radial_segments = 6
		btn.mesh = btm
		btn.rotation.x = PI * 0.5
		btn.material_override = brass_mat
		flap_piv.add_child(btn)
		buttons.append(btn)

	# Merchant's sleeved forearm + pale hand pinching the thin outer cloth edge
	var forearm := MeshInstance3D.new()
	var fam := CylinderMesh.new()
	fam.top_radius = 0.028
	fam.bottom_radius = 0.036
	fam.height = 0.21
	fam.radial_segments = 8
	forearm.mesh = fam
	forearm.position = Vector3(inward * 0.090, -0.104, 0.054)
	forearm.rotation = Vector3(deg_to_rad(12.0), 0.0, side * deg_to_rad(-66.0))
	forearm.material_override = outer_mat
	flap_piv.add_child(forearm)

	var hand_root := Node3D.new()
	flap_piv.add_child(hand_root)

	var hand_palm := MeshInstance3D.new()
	var hpm := BoxMesh.new()
	hpm.size = Vector3(0.050, 0.066, 0.019)
	hand_palm.mesh = hpm
	hand_palm.position = Vector3(-inward * 0.010, 0.0, 0.016)
	hand_palm.rotation = Vector3(0.0, side * deg_to_rad(-16.0), side * deg_to_rad(5.0))
	hand_palm.material_override = skin_mat
	hand_root.add_child(hand_palm)

	for f in range(4):
		var dig := MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(0.030, 0.011, 0.012)
		dig.mesh = dm
		dig.position = Vector3(inward * 0.008, 0.020 - float(f) * 0.014, 0.004)
		dig.material_override = skin_mat
		hand_root.add_child(dig)

	# Thin swaying trench-coat cloth belt tie hanging from the waist
	var belt_pivot := Node3D.new()
	flap_piv.add_child(belt_pivot)
	var belt_seg_top := MeshInstance3D.new()
	var bsm1 := BoxMesh.new()
	bsm1.size = Vector3(0.026, 0.064, 0.0045)
	belt_seg_top.mesh = bsm1
	belt_seg_top.position = Vector3(0.0, -0.032, 0.0)
	belt_seg_top.material_override = lapel_mat
	belt_pivot.add_child(belt_seg_top)

	var belt_lower_piv := Node3D.new()
	belt_lower_piv.position = Vector3(0.0, -0.060, 0.0)
	belt_pivot.add_child(belt_lower_piv)
	var belt_seg_bot := MeshInstance3D.new()
	var bsm2 := BoxMesh.new()
	bsm2.size = Vector3(0.024, 0.060, 0.0040)
	belt_seg_bot.mesh = bsm2
	belt_seg_bot.position = Vector3(0.0, -0.028, 0.0)
	belt_seg_bot.material_override = lapel_mat
	belt_lower_piv.add_child(belt_seg_bot)

	if side < 0.0:
		_left_belt_node = belt_pivot
	else:
		_right_belt_node = belt_pivot

	# Thin stitched interior coat pocket tracking the inner lining smoothly (well above desk!)
	var pocket_root := Node3D.new()
	flap_piv.add_child(pocket_root)

	var pocket_pouch := MeshInstance3D.new()
	var ppm := BoxMesh.new()
	ppm.size = Vector3(0.106, 0.078, 0.008)
	pocket_pouch.mesh = ppm
	pocket_pouch.material_override = pocket_mat
	pocket_root.add_child(pocket_pouch)

	var pocket_rim := MeshInstance3D.new()
	var prm := BoxMesh.new()
	prm.size = Vector3(0.112, 0.009, 0.010)
	pocket_rim.mesh = prm
	pocket_rim.position = Vector3(0.0, 0.036, -0.001)
	pocket_rim.material_override = lapel_mat
	pocket_root.add_child(pocket_rim)

	if side < 0.0:
		_left_pocket_node = pocket_root
	else:
		_right_pocket_node = pocket_root

	return {
		"pivot": flap_piv,
		"outer_mesh": outer_mesh,
		"inner_mesh": inner_mesh,
		"trim_mesh": trim_mesh,
		"pocket": pocket_root,
		"belt": belt_pivot,
		"belt_lower": belt_lower_piv,
		"hand": hand_root,
		"buttons": buttons,
	}


func _eval_cloth_point(side: float, u: float, v: float, open_frac: float, lag: float, walk_trail: float) -> Vector3:
	var inward := -side
	# Gracefully flare coat skirt wider toward the hem, slope the upper V-neck collar, & round lower front corner
	var width := lerpf(0.198, 0.236, pow(v, 1.25))
	var top_collar_cut := smoothstep(0.35, 1.0, u) * smoothstep(0.28, 0.0, v)
	var bot_corner := smoothstep(0.72, 1.0, u) * smoothstep(0.80, 1.0, v)

	var x := inward * (u * width - bot_corner * 0.012)
	var y := -v * CLOTH_HEIGHT - top_collar_cut * 0.030 + bot_corner * 0.016

	# Tailored torso wrap when closed -> graceful S-curve drape when held open by his hands
	var wrap_z := sin(u * PI) * 0.020 * (1.0 - open_frac * 0.65)
	var open_bow := -sin(u * PI) * 0.018 * open_frac * smoothstep(0.05, 0.85, v)
	var s_drape := sin(v * PI * 1.45 - 0.35) * 0.016 * open_frac * smoothstep(0.08, 0.95, u)

	# Organic vertical cloth drape pleats growing gently from stitched shoulder down to free hem
	var fold_env := smoothstep(0.05, 0.92, v)
	var pleat := (sin(u * PI * 3.0 + side * 0.5) * 0.0135 + cos(u * PI * 5.0 - v * 2.2) * 0.0052) * fold_env

	# Travelling fabric ripple + swing inertia + walk hem trail
	var v_bend := pow(v, 1.65)
	var wave_amp := 0.0105 + _open_swing_energy * 0.024
	var wave := sin(_time * 2.35 - v * 4.4 + side * 0.7 - u * 1.45) * wave_amp * v_bend
	var inertia := lag * 0.115 * v_bend * (0.35 + 0.65 * u)
	var hem_flare := (0.018 * open_frac + walk_trail * 0.072) * pow(v, 1.9)

	# Subtle cloth pinch gather right where the merchant's hand grips the front edge (u~0.92, v~0.34)
	var du_h := u - 0.92
	var dv_h := v - 0.34
	var grip_pinch := exp(-(du_h * du_h / 0.032 + dv_h * dv_h / 0.026)) * 0.0065

	var z := wrap_z + open_bow + s_drape + pleat + wave + inertia + hem_flare + grip_pinch
	x += inward * (-0.014 * open_frac - absf(lag) * 0.020) * pow(v, 1.8) * u
	y += absf(wave) * 0.16 * v
	return Vector3(x, y, z)


func _update_cloth_flap(cloth: Dictionary, side: float, open_frac: float, lag: float, walk_trail: float) -> void:
	if cloth.is_empty():
		return
	var inward := -side
	var stride := CLOTH_COLS + 1
	var vcount := (CLOTH_ROWS + 1) * stride

	var center_pts := PackedVector3Array()
	center_pts.resize(vcount)

	for r in range(CLOTH_ROWS + 1):
		var v := float(r) / float(CLOTH_ROWS)
		for c in range(CLOTH_COLS + 1):
			var u := float(c) / float(CLOTH_COLS)
			center_pts[r * stride + c] = _eval_cloth_point(side, u, v, open_frac, lag, walk_trail)

	var outer_verts := PackedVector3Array()
	var inner_verts := PackedVector3Array()
	var outer_norms := PackedVector3Array()
	var inner_norms := PackedVector3Array()
	outer_verts.resize(vcount)
	inner_verts.resize(vcount)
	outer_norms.resize(vcount)
	inner_norms.resize(vcount)

	for r in range(CLOTH_ROWS + 1):
		var r0 := maxi(r - 1, 0)
		var r1 := mini(r + 1, CLOTH_ROWS)
		for c in range(CLOTH_COLS + 1):
			var c0 := maxi(c - 1, 0)
			var c1 := mini(c + 1, CLOTH_COLS)
			var idx := r * stride + c
			var du := center_pts[r * stride + c1] - center_pts[r * stride + c0]
			var dv := center_pts[r1 * stride + c] - center_pts[r0 * stride + c]
			var n := (dv.cross(du) if inward > 0.0 else du.cross(dv))
			if n.length_squared() < 0.000001:
				n = Vector3(0.0, 0.0, 1.0)
			else:
				n = n.normalized()
			var p := center_pts[idx]
			outer_verts[idx] = p + n * CLOTH_HALF_THICK
			inner_verts[idx] = p - n * CLOTH_HALF_THICK
			outer_norms[idx] = n
			inner_norms[idx] = -n

	var outer_mesh: ArrayMesh = cloth["outer_mesh"]
	var inner_mesh: ArrayMesh = cloth["inner_mesh"]
	var trim_mesh: ArrayMesh = cloth["trim_mesh"]

	outer_mesh.clear_surfaces()
	var out_arr := []
	out_arr.resize(Mesh.ARRAY_MAX)
	out_arr[Mesh.ARRAY_VERTEX] = outer_verts
	out_arr[Mesh.ARRAY_NORMAL] = outer_norms
	out_arr[Mesh.ARRAY_TEX_UV] = _cloth_outer_uvs
	out_arr[Mesh.ARRAY_INDEX] = _cloth_outer_indices_l if inward > 0.0 else _cloth_outer_indices_r
	outer_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arr)

	inner_mesh.clear_surfaces()
	var in_arr := []
	in_arr.resize(Mesh.ARRAY_MAX)
	in_arr[Mesh.ARRAY_VERTEX] = inner_verts
	in_arr[Mesh.ARRAY_NORMAL] = inner_norms
	in_arr[Mesh.ARRAY_TEX_UV] = _cloth_inner_uvs
	in_arr[Mesh.ARRAY_INDEX] = _cloth_inner_indices_l if inward > 0.0 else _cloth_inner_indices_r
	inner_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, in_arr)

	# Ultra-thin stitched hem edge along front opening (c = CLOTH_COLS) and bottom hem (r = CLOTH_ROWS)
	var trim_verts := PackedVector3Array()
	var trim_norms := PackedVector3Array()
	var trim_uvs := PackedVector2Array()
	var trim_indices := PackedInt32Array()

	var front_n := Vector3(inward, 0.0, 0.0)
	for r in range(CLOTH_ROWS):
		var i0 := r * stride + CLOTH_COLS
		var i1 := (r + 1) * stride + CLOTH_COLS
		var base_v := trim_verts.size()
		trim_verts.append(outer_verts[i0])
		trim_verts.append(inner_verts[i0])
		trim_verts.append(inner_verts[i1])
		trim_verts.append(outer_verts[i1])
		for _k in range(4):
			trim_norms.append(front_n)
		var v0 := float(r) / float(CLOTH_ROWS)
		var v1 := float(r + 1) / float(CLOTH_ROWS)
		trim_uvs.append_array([Vector2(0.1, v0), Vector2(0.9, v0), Vector2(0.9, v1), Vector2(0.1, v1)])
		trim_indices.append_array([base_v, base_v + 1, base_v + 2, base_v, base_v + 2, base_v + 3])

	var bot_n := Vector3(0.0, -1.0, 0.0)
	for c in range(CLOTH_COLS):
		var i0 := CLOTH_ROWS * stride + c
		var i1 := CLOTH_ROWS * stride + c + 1
		var base_v := trim_verts.size()
		trim_verts.append(outer_verts[i0])
		trim_verts.append(inner_verts[i0])
		trim_verts.append(inner_verts[i1])
		trim_verts.append(outer_verts[i1])
		for _k in range(4):
			trim_norms.append(bot_n)
		var u0 := float(c) / float(CLOTH_COLS)
		var u1 := float(c + 1) / float(CLOTH_COLS)
		trim_uvs.append_array([Vector2(u0, 0.1), Vector2(u0, 0.9), Vector2(u1, 0.9), Vector2(u1, 0.1)])
		trim_indices.append_array([base_v, base_v + 1, base_v + 2, base_v, base_v + 2, base_v + 3])

	trim_mesh.clear_surfaces()
	var tr_arr := []
	tr_arr.resize(Mesh.ARRAY_MAX)
	tr_arr[Mesh.ARRAY_VERTEX] = trim_verts
	tr_arr[Mesh.ARRAY_NORMAL] = trim_norms
	tr_arr[Mesh.ARRAY_TEX_UV] = trim_uvs
	tr_arr[Mesh.ARRAY_INDEX] = trim_indices
	trim_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tr_arr)

	# Keep inner pocket, merchant hand, brass buttons, and waist belt tracking the deforming cloth surface!
	var pocket_node: Node3D = cloth["pocket"]
	if pocket_node != null:
		var pr := 7
		var pc := 3
		var pidx := pr * stride + pc
		var pn := outer_norms[pidx]
		pocket_node.position = inner_verts[pidx] - pn * 0.0045
		pocket_node.rotation = Vector3(-pn.y * 0.40, pn.x * 0.40, 0.0)

	var hand_node: Node3D = cloth["hand"]
	if hand_node != null:
		var hr := 4
		var hc := CLOTH_COLS
		var hidx := hr * stride + hc
		hand_node.position = center_pts[hidx]

	var belt_node: Node3D = cloth["belt"]
	if belt_node != null:
		var br := 5
		var bc := 1
		var bidx := br * stride + bc
		belt_node.position = outer_verts[bidx] + outer_norms[bidx] * 0.005

	var buttons: Array = cloth["buttons"]
	var btn_rows := [3, 6]
	for b in range(mini(buttons.size(), btn_rows.size())):
		var bnode: Node3D = buttons[b]
		var bidx: int = int(btn_rows[b]) * stride + (CLOTH_COLS - 1)
		bnode.position = outer_verts[bidx] + outer_norms[bidx] * 0.0025


func _build_shop_items(brass_mat: ShaderMaterial) -> void:
	_item_slots.clear()
	var slot_positions: Array[Vector3] = [
		Vector3(-0.145, 0.218, 0.052),
		Vector3(0.0, 0.228, 0.052),
		Vector3(0.145, 0.218, 0.052),
	]

	for i in range(SHOP_CATALOG.size()):
		var entry: Dictionary = SHOP_CATALOG[i]
		var slot_root := Node3D.new()
		slot_root.position = slot_positions[i]
		slot_root.visible = false
		_body_pivot.add_child(slot_root)

		var hook_pivot := Node3D.new()
		hook_pivot.position = Vector3(0.0, 0.036, 0.0)
		slot_root.add_child(hook_pivot)

		var hook := MeshInstance3D.new()
		var hkm := CylinderMesh.new()
		hkm.top_radius = 0.004
		hkm.bottom_radius = 0.004
		hkm.height = 0.030
		hkm.radial_segments = 6
		hook.mesh = hkm
		hook.position = Vector3(0.0, -0.012, -0.006)
		hook.material_override = brass_mat
		hook_pivot.add_child(hook)

		var visual_root := Node3D.new()
		visual_root.position = Vector3(0.0, -0.036, 0.0)
		hook_pivot.add_child(visual_root)
		var col: Color = entry["color"]
		var item_mat := _make_psx_mat(col, 0.34, 0.56, col, 0.38)
		var trinket := _create_placeholder_trinket_mesh(int(entry["shape"]), item_mat)
		visual_root.add_child(trinket)

		var name_lbl := Label3D.new()
		name_lbl.text = String(entry["title_3d"])
		name_lbl.font = MONO_FONT
		name_lbl.font_size = 44
		name_lbl.outline_size = 11
		name_lbl.line_spacing = -4.0
		name_lbl.pixel_size = 0.00048
		name_lbl.shaded = false
		name_lbl.no_depth_test = true
		name_lbl.render_priority = 4
		name_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		name_lbl.position = Vector3(0.0, 0.068, 0.030)
		name_lbl.modulate = Color(0.96, 0.91, 0.80, 1.0)
		name_lbl.outline_modulate = Color(0.02, 0.015, 0.012, 0.98)
		slot_root.add_child(name_lbl)

		var cost: int = int(entry["cost"])
		var price_lbl := Label3D.new()
		price_lbl.text = "%d FINGER%s" % [cost, "" if cost == 1 else "S"]
		price_lbl.font = MONO_FONT
		price_lbl.font_size = 38
		price_lbl.outline_size = 10
		price_lbl.pixel_size = 0.00048
		price_lbl.shaded = false
		price_lbl.no_depth_test = true
		price_lbl.render_priority = 4
		price_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		price_lbl.position = Vector3(0.0, -0.056, 0.030)
		price_lbl.modulate = Color(0.96, 0.84, 0.48, 1.0)
		price_lbl.outline_modulate = Color(0.02, 0.015, 0.012, 0.98)
		slot_root.add_child(price_lbl)

		_item_slots.append({
			"id": String(entry["id"]),
			"name": String(entry["name"]),
			"cost": cost,
			"color": col,
			"shape": int(entry["shape"]),
			"root": slot_root,
			"hook_pivot": hook_pivot,
			"visual": visual_root,
			"mat": item_mat,
			"price_lbl": price_lbl,
			"name_lbl": name_lbl,
			"sold": false,
		})


static func create_trinket_visual(shape_idx: int, col: Color) -> Node3D:
	var holder := Node3D.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/psx_surface.gdshader")
	mat.set_shader_parameter("albedo_color", col)
	mat.set_shader_parameter("use_texture", false)
	mat.set_shader_parameter("roughness_value", 0.35)
	mat.set_shader_parameter("metallic_value", 0.58)
	mat.set_shader_parameter("emission_color", col)
	mat.set_shader_parameter("emission_energy", 0.32)
	mat.set_shader_parameter("jitter_strength", 0.0)
	holder.add_child(_create_placeholder_trinket_mesh(shape_idx, mat))
	return holder


static func _create_placeholder_trinket_mesh(shape_idx: int, mat: ShaderMaterial) -> Node3D:
	var root := Node3D.new()
	if shape_idx == 0:
		var m := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.042, 0.054, 0.024)
		m.mesh = pm
		m.material_override = mat
		root.add_child(m)
	elif shape_idx == 1:
		var m := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.014
		tm.outer_radius = 0.027
		tm.rings = 10
		tm.ring_segments = 7
		m.mesh = tm
		m.rotation.x = PI * 0.5
		m.material_override = mat
		root.add_child(m)
	else:
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.025
		sm.height = 0.046
		sm.radial_segments = 6
		sm.rings = 4
		m.mesh = sm
		m.material_override = mat
		root.add_child(m)
	return root


func restock_shop() -> void:
	_hovered_idx = -1
	for slot in _item_slots:
		slot["sold"] = false
		(slot["visual"] as Node3D).visible = true
		var cost: int = int(slot["cost"])
		(slot["price_lbl"] as Label3D).text = "%d FINGER%s" % [cost, "" if cost == 1 else "S"]
		(slot["price_lbl"] as Label3D).modulate = Color(0.96, 0.84, 0.48, 1.0)
		(slot["name_lbl"] as Label3D).visible = true
		(slot["name_lbl"] as Label3D).modulate = Color(0.96, 0.91, 0.80, 1.0)


func get_item_count() -> int:
	return _item_slots.size()


func get_item_info(idx: int) -> Dictionary:
	if idx < 0 or idx >= _item_slots.size():
		return {}
	return _item_slots[idx]


func is_item_available(idx: int) -> bool:
	if idx < 0 or idx >= _item_slots.size():
		return false
	return not bool(_item_slots[idx]["sold"])


func get_item_world_pos(idx: int) -> Vector3:
	if idx < 0 or idx >= _item_slots.size():
		return CENTER_POS + Vector3(0.0, 0.22, 0.06)
	return (_item_slots[idx]["root"] as Node3D).global_position


func get_next_pocket_world_pos() -> Dictionary:
	var side := _next_pocket_side % 2
	_next_pocket_side += 1
	var pnode := _left_pocket_node if side == 0 else _right_pocket_node
	var wpos := pnode.global_position + Vector3(0.0, 0.032, 0.0) if pnode != null else (CENTER_POS + Vector3(-0.16 if side == 0 else 0.16, 0.14, 0.04))
	return {"side": side, "pos": wpos}


func pulse_pocket(side: int) -> void:
	var pnode := _left_pocket_node if side == 0 else _right_pocket_node
	if pnode == null:
		return
	var tw := create_tween()
	tw.tween_property(pnode, "scale", Vector3(1.20, 0.86, 1.28), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(pnode, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func mark_item_sold(idx: int) -> void:
	if idx < 0 or idx >= _item_slots.size():
		return
	_item_slots[idx]["sold"] = true
	(_item_slots[idx]["visual"] as Node3D).visible = false
	var plbl: Label3D = _item_slots[idx]["price_lbl"]
	plbl.text = "SOLD"
	plbl.modulate = Color(0.55, 0.48, 0.42, 0.72)
	var nlbl: Label3D = _item_slots[idx]["name_lbl"]
	nlbl.modulate = Color(0.55, 0.48, 0.42, 0.55)
	if _hovered_idx == idx:
		_hovered_idx = -1


func set_hovered_item(idx: int) -> void:
	_hovered_idx = idx


func is_coat_open() -> bool:
	return _coat_open


func play_walk_in_closed(audio: AudioManager) -> void:
	restock_shop()
	_coat_open = false
	_is_walking = true
	visible = true

	_left_upper_flap.rotation = Vector3(0.0, 0.0, deg_to_rad(2.5))
	_right_upper_flap.rotation = Vector3(0.0, 0.0, deg_to_rad(-2.5))
	_left_cloth_lag = 0.0
	_right_cloth_lag = 0.0
	_left_cloth_lag_vel = 0.0
	_right_cloth_lag_vel = 0.0
	_update_cloth_flap(_left_cloth, -1.0, 0.0, 0.0, 0.0)
	_update_cloth_flap(_right_cloth, 1.0, 0.0, 0.0, 0.0)
	_coat_interior_light.light_energy = 0.0
	for slot in _item_slots:
		(slot["root"] as Node3D).visible = false

	var start_x := -1.48
	position = Vector3(start_x, CENTER_POS.y, CENTER_POS.z)
	_prev_world_x = start_x
	_prev_left_yaw = 0.0
	_prev_right_yaw = 0.0
	rotation = Vector3(0.0, deg_to_rad(78.0), 0.0)
	_body_pivot.position = Vector3.ZERO
	_body_pivot.rotation = Vector3.ZERO

	var steps := 5
	var step_dur := 0.25
	for s in range(steps):
		var frac := float(s + 1) / float(steps)
		var next_x := lerpf(start_x, CENTER_POS.x, frac)
		var sway_sign := 1.0 if (s % 2 == 0) else -1.0
		if audio != null:
			audio.play_footstep(lerpf(-9.0, -1.5, frac))
		var tw := create_tween()
		tw.tween_property(self, "position:x", next_x, step_dur).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "position:y", 0.030, step_dur * 0.48).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(_body_pivot, "rotation:z", deg_to_rad(4.4 * sway_sign), step_dur * 0.48).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "rotation:y", deg_to_rad(-5.5 * sway_sign), step_dur * 0.48).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_head_pivot, "rotation:x", deg_to_rad(9.0), step_dur * 0.48).set_trans(Tween.TRANS_SINE)
		tw.tween_property(_body_pivot, "position:y", 0.0, step_dur * 0.52).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(_body_pivot, "rotation:z", 0.0, step_dur * 0.52).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "rotation:y", 0.0, step_dur * 0.52).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_head_pivot, "rotation:x", deg_to_rad(4.0), step_dur * 0.52).set_trans(Tween.TRANS_SINE)
		await tw.finished

	var turn_tw := create_tween()
	turn_tw.set_parallel(true)
	turn_tw.tween_property(self, "rotation:y", 0.0, 0.30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	turn_tw.tween_property(_body_pivot, "rotation:x", deg_to_rad(4.5), 0.34).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await turn_tw.finished
	await get_tree().create_timer(0.24).timeout


func play_open_coat(audio: AudioManager) -> void:
	# Subtle inward tug anticipation before whipping the thin 12x6 cloth coat flaps wide open!
	var prep_tw := create_tween()
	prep_tw.set_parallel(true)
	prep_tw.tween_property(_left_upper_flap, "rotation:y", deg_to_rad(8.0), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	prep_tw.tween_property(_right_upper_flap, "rotation:y", deg_to_rad(-8.0), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	prep_tw.tween_property(_body_pivot, "rotation:x", deg_to_rad(1.5), 0.12)
	await prep_tw.finished

	if audio != null:
		audio.play_coat_rustle()
	for slot in _item_slots:
		(slot["root"] as Node3D).visible = true

	_open_swing_energy = 1.0
	var open_tw := create_tween()
	open_tw.set_parallel(true)
	open_tw.tween_property(_left_upper_flap, "rotation:y", deg_to_rad(-OPEN_FLAP_DEG), 0.48).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	open_tw.tween_property(_right_upper_flap, "rotation:y", deg_to_rad(OPEN_FLAP_DEG), 0.48).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	open_tw.tween_property(_body_pivot, "rotation:x", deg_to_rad(5.0), 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	open_tw.tween_property(_coat_interior_light, "light_energy", 1.15, 0.38)
	await open_tw.finished

	_coat_open = true
	_is_walking = false


func play_close_and_exit(audio: AudioManager) -> void:
	_coat_open = false
	_hovered_idx = -1
	_is_walking = true

	if audio != null:
		audio.play_coat_rustle()
	var close_tw := create_tween()
	close_tw.set_parallel(true)
	close_tw.tween_property(_left_upper_flap, "rotation:y", 0.0, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT)
	close_tw.tween_property(_right_upper_flap, "rotation:y", 0.0, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT)
	close_tw.tween_property(_body_pivot, "rotation:x", 0.0, 0.32).set_trans(Tween.TRANS_SINE)
	close_tw.tween_property(_coat_interior_light, "light_energy", 0.0, 0.28)
	await close_tw.finished

	for slot in _item_slots:
		(slot["root"] as Node3D).visible = false

	var turn_tw := create_tween()
	turn_tw.tween_property(self, "rotation:y", deg_to_rad(82.0), 0.26).set_trans(Tween.TRANS_SINE)
	await turn_tw.finished

	var steps := 5
	var start_x := position.x
	var end_x := 1.52
	var step_dur := 0.24
	for s in range(steps):
		var frac := float(s + 1) / float(steps)
		var next_x := lerpf(start_x, end_x, frac)
		var sway_sign := 1.0 if (s % 2 == 0) else -1.0
		if audio != null:
			audio.play_footstep(lerpf(-1.5, -10.0, frac))
		var tw := create_tween()
		tw.tween_property(self, "position:x", next_x, step_dur).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "position:y", 0.028, step_dur * 0.48).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "rotation:z", deg_to_rad(4.2 * sway_sign), step_dur * 0.48).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "rotation:y", deg_to_rad(-5.0 * sway_sign), step_dur * 0.48).set_trans(Tween.TRANS_SINE)
		tw.tween_property(_body_pivot, "position:y", 0.0, step_dur * 0.52).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "rotation:z", 0.0, step_dur * 0.52).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "rotation:y", 0.0, step_dur * 0.52).set_trans(Tween.TRANS_SINE)
		await tw.finished

	_is_walking = false
	visible = false


func _process(delta: float) -> void:
	if not visible or delta <= 0.0001:
		return
	var dt := minf(delta, 0.05)
	_time += dt
	_open_swing_energy = maxf(_open_swing_energy - dt * 1.25, 0.0)

	# Compute real cloth spring-damped inertia from upper flap swing velocity & walking motion!
	var l_vel := (_left_upper_flap.rotation.y - _prev_left_yaw) / dt
	var r_vel := (_right_upper_flap.rotation.y - _prev_right_yaw) / dt
	var walk_vel := (position.x - _prev_world_x) / dt
	_prev_left_yaw = _left_upper_flap.rotation.y
	_prev_right_yaw = _right_upper_flap.rotation.y
	_prev_world_x = position.x

	var target_l_lag := clampf(l_vel * 0.085, -0.55, 0.55)
	var target_r_lag := clampf(-r_vel * 0.085, -0.55, 0.55)
	_left_cloth_lag_vel += ((target_l_lag - _left_cloth_lag) * 52.0 - _left_cloth_lag_vel * 8.2) * dt
	_right_cloth_lag_vel += ((target_r_lag - _right_cloth_lag) * 52.0 - _right_cloth_lag_vel * 8.2) * dt
	_left_cloth_lag = clampf(_left_cloth_lag + _left_cloth_lag_vel * dt, -0.60, 0.60)
	_right_cloth_lag = clampf(_right_cloth_lag + _right_cloth_lag_vel * dt, -0.60, 0.60)

	var open_rad := deg_to_rad(OPEN_FLAP_DEG)
	var open_frac_l := clampf(absf(_left_upper_flap.rotation.y) / open_rad, 0.0, 1.15)
	var open_frac_r := clampf(absf(_right_upper_flap.rotation.y) / open_rad, 0.0, 1.15)
	var walk_trail := clampf(absf(walk_vel) * 0.16, 0.0, 0.28)

	# Update continuous 12x6 thin cloth meshes & all cloth-mounted attachments smoothly every frame!
	_update_cloth_flap(_left_cloth, -1.0, open_frac_l, _left_cloth_lag, walk_trail)
	_update_cloth_flap(_right_cloth, 1.0, open_frac_r, _right_cloth_lag, walk_trail)

	# Two-link swaying cloth belt ties (even while walking or opening!)
	var belt_swing := deg_to_rad(5.5 + _open_swing_energy * 16.0 + walk_trail * 38.0)
	if _left_belt_node != null:
		_left_belt_node.rotation.z = deg_to_rad(-8.0) + sin(_time * 2.5) * belt_swing
		var l_bot: Node3D = _left_cloth.get("belt_lower", null)
		if l_bot != null:
			l_bot.rotation.z = sin(_time * 2.5 - 0.85) * belt_swing * 1.15
	if _right_belt_node != null:
		_right_belt_node.rotation.z = deg_to_rad(8.0) + sin(_time * 2.5 + 1.2) * belt_swing
		var r_bot: Node3D = _right_cloth.get("belt_lower", null)
		if r_bot != null:
			r_bot.rotation.z = sin(_time * 2.5 + 0.35) * belt_swing * 1.15

	if not _is_walking and _coat_open:
		_body_pivot.position.y = sin(_time * 1.55) * 0.006
		_body_pivot.rotation.z = sin(_time * 0.82) * deg_to_rad(1.5)
		_body_pivot.rotation.x = deg_to_rad(5.0) + sin(_time * 1.55 + 0.5) * deg_to_rad(1.0)

		var flap_breath := sin(_time * 1.55 - 0.35) * deg_to_rad(2.8)
		_left_upper_flap.rotation.y = deg_to_rad(-OPEN_FLAP_DEG) - flap_breath
		_right_upper_flap.rotation.y = deg_to_rad(OPEN_FLAP_DEG) + flap_breath

		if _head_pivot != null:
			var look_yaw := 0.0
			if _hovered_idx == 0:
				look_yaw = deg_to_rad(-12.0)
			elif _hovered_idx == 2:
				look_yaw = deg_to_rad(12.0)
			_head_pivot.rotation.y = lerpf(_head_pivot.rotation.y, look_yaw + sin(_time * 0.78) * 0.05, clampf(dt * 5.0, 0.0, 1.0))
			_head_pivot.rotation.x = deg_to_rad(8.0) + sin(_time * 1.3) * 0.025

	if _coat_open:
		for i in range(_item_slots.size()):
			var slot: Dictionary = _item_slots[i]
			if bool(slot["sold"]):
				continue
			var hook_piv: Node3D = slot["hook_pivot"]
			var vis: Node3D = slot["visual"]
			var mat: ShaderMaterial = slot["mat"]
			var plbl: Label3D = slot["price_lbl"]
			var nlbl: Label3D = slot["name_lbl"]
			var hovered := (i == _hovered_idx)
			var swing_amp := deg_to_rad(3.2 + _open_swing_energy * 18.0)
			hook_piv.rotation.z = sin(_time * 3.8 + float(i) * 1.35) * swing_amp
			vis.rotation.y = _time * (2.4 if hovered else 0.95) + float(i) * 1.1
			var target_s := 1.26 if hovered else 1.0
			vis.scale = vis.scale.lerp(Vector3.ONE * target_s, clampf(delta * 12.0, 0.0, 1.0))
			mat.set_shader_parameter("emission_energy", 1.45 if hovered else 0.38)
			plbl.modulate = Color(1.0, 0.92, 0.44, 1.0) if hovered else Color(0.95, 0.84, 0.48, 0.98)
			nlbl.modulate = Color(1.0, 0.96, 0.82, 1.0) if hovered else Color(0.92, 0.88, 0.78, 0.95)
