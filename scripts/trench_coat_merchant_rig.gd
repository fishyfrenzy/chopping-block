class_name TrenchCoatMerchantRig
extends Node3D

# Mysterious PSX Trench Coat Merchant who visits after every 3 BO3s.
# Walks center frame with fluid stride & body sway while both hands hold the closed coat
# from the outside, leans in and snaps the coat wide open (triggering a ~50% camera zoom)
# with gritty PSX cloth textures, pendulum-swinging items, crisp readable titles, and
# stitched coat pockets that catch paid fingers.

const MONO_FONT := preload("res://assets/fonts/buckshot_mono.ttf")

const CENTER_POS := Vector3(0.03, -0.05, -0.46)
const OPEN_FLAP_DEG := 102.0

const SHOP_CATALOG: Array[Dictionary] = [
	{"id": "obsidian_charm", "name": "OBSIDIAN CHARM", "title_3d": "OBSIDIAN\nCHARM", "cost": 1, "color": Color(0.80, 0.46, 0.96, 1.0), "shape": 0},
	{"id": "bone_signet", "name": "BONE SIGNET", "title_3d": "BONE\nSIGNET", "cost": 2, "color": Color(0.98, 0.86, 0.46, 1.0), "shape": 1},
	{"id": "gilded_eye", "name": "GILDED EYE", "title_3d": "GILDED\nEYE", "cost": 3, "color": Color(0.96, 0.36, 0.28, 1.0), "shape": 2},
]

var _body_pivot: Node3D
var _head_pivot: Node3D
var _left_flap_pivot: Node3D
var _right_flap_pivot: Node3D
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


func _ready() -> void:
	_build_merchant()
	visible = false


func _make_psx_mat(albedo: Color, rough: float = 0.88, metal: float = 0.0, em_col: Color = Color.BLACK, em_energy: float = 0.0, tex: Texture2D = null) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/psx_surface.gdshader")
	mat.set_shader_parameter("albedo_color", albedo)
	mat.set_shader_parameter("use_texture", tex != null)
	if tex != null:
		mat.set_shader_parameter("albedo_texture", tex)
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
			var fold := sin(float(x) * 0.24 + sin(float(y) * 0.08) * 1.4) * 0.07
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
	var outer_tex := _build_cloth_texture(1337, 0.045, false)
	var lining_tex := _build_cloth_texture(2401, 0.030, true)
	var pocket_tex := _build_cloth_texture(9102, 0.055, false)

	var coat_outer_mat := _make_psx_mat(Color(0.20, 0.165, 0.125, 1.0), 0.92, 0.04, Color.BLACK, 0.0, outer_tex)
	var coat_lapel_mat := _make_psx_mat(Color(0.24, 0.195, 0.145, 1.0), 0.90, 0.04, Color.BLACK, 0.0, outer_tex)
	var coat_lining_mat := _make_psx_mat(Color(0.32, 0.11, 0.095, 1.0), 0.88, 0.02, Color.BLACK, 0.0, lining_tex)
	var pocket_mat := _make_psx_mat(Color(0.14, 0.105, 0.078, 1.0), 0.94, 0.02, Color.BLACK, 0.0, pocket_tex)
	var shirt_mat := _make_psx_mat(Color(0.065, 0.058, 0.054, 1.0), 0.95, 0.02, Color.BLACK, 0.0, outer_tex)
	var skin_mat := _make_psx_mat(Color(0.46, 0.36, 0.29, 1.0), 0.85, 0.0)
	var hat_mat := _make_psx_mat(Color(0.10, 0.088, 0.078, 1.0), 0.90, 0.05, Color.BLACK, 0.0, outer_tex)
	var brass_mat := _make_psx_mat(Color(0.72, 0.56, 0.26, 1.0), 0.45, 0.72)

	_body_pivot = Node3D.new()
	add_child(_body_pivot)

	# Inner dark shirt/vest backing (revealed when trench coat swings wide open)
	var inner_torso := MeshInstance3D.new()
	var itm := CylinderMesh.new()
	itm.top_radius = 0.165
	itm.bottom_radius = 0.185
	itm.height = 0.50
	itm.radial_segments = 10
	inner_torso.mesh = itm
	inner_torso.scale = Vector3(1.22, 1.0, 0.56)
	inner_torso.position = Vector3(0.0, 0.16, -0.055)
	inner_torso.material_override = shirt_mat
	_body_pivot.add_child(inner_torso)

	# Sloped trench coat shoulders + high upturned collar
	var shoulders := MeshInstance3D.new()
	var shm := CylinderMesh.new()
	shm.top_radius = 0.12
	shm.bottom_radius = 0.23
	shm.height = 0.12
	shm.radial_segments = 10
	shoulders.mesh = shm
	shoulders.scale = Vector3(1.20, 1.0, 0.68)
	shoulders.position = Vector3(0.0, 0.37, -0.02)
	shoulders.material_override = coat_outer_mat
	_body_pivot.add_child(shoulders)

	var collar := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.115
	cm.bottom_radius = 0.102
	cm.height = 0.085
	cm.radial_segments = 8
	collar.mesh = cm
	collar.position = Vector3(0.0, 0.43, -0.02)
	collar.material_override = coat_lapel_mat
	_body_pivot.add_child(collar)

	# Head + wide-brimmed hat (tilts down toward hovered items for organic life!)
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 0.44, 0.0)
	_body_pivot.add_child(_head_pivot)

	var head := MeshInstance3D.new()
	var hdm := SphereMesh.new()
	hdm.radius = 0.080
	hdm.height = 0.175
	hdm.radial_segments = 8
	hdm.rings = 6
	head.mesh = hdm
	head.position = Vector3(0.0, 0.072, 0.01)
	head.material_override = _make_psx_mat(Color(0.11, 0.09, 0.08, 1.0))
	_head_pivot.add_child(head)

	var eye_mat := _make_psx_mat(Color(0.95, 0.80, 0.42, 1.0), 0.3, 0.0, Color(1.0, 0.80, 0.36), 1.4)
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

	# --- Left & Right Hinged Trench Coat Front Flaps ---
	_left_flap_pivot = Node3D.new()
	_left_flap_pivot.position = Vector3(-0.205, 0.19, 0.042)
	_left_flap_pivot.rotation = Vector3(0.0, 0.0, deg_to_rad(-4.0))
	_body_pivot.add_child(_left_flap_pivot)
	_build_coat_flap(_left_flap_pivot, -1.0, coat_outer_mat, coat_lapel_mat, coat_lining_mat, pocket_mat, skin_mat, brass_mat)

	_right_flap_pivot = Node3D.new()
	_right_flap_pivot.position = Vector3(0.205, 0.19, 0.042)
	_right_flap_pivot.rotation = Vector3(0.0, 0.0, deg_to_rad(4.0))
	_body_pivot.add_child(_right_flap_pivot)
	_build_coat_flap(_right_flap_pivot, 1.0, coat_outer_mat, coat_lapel_mat, coat_lining_mat, pocket_mat, skin_mat, brass_mat)

	# Warm lantern-like interior light (ramps up when coat opens)
	_coat_interior_light = OmniLight3D.new()
	_coat_interior_light.position = Vector3(0.0, 0.21, 0.18)
	_coat_interior_light.light_color = Color(1.0, 0.84, 0.52)
	_coat_interior_light.light_energy = 0.0
	_coat_interior_light.omni_range = 0.95
	_body_pivot.add_child(_coat_interior_light)

	_build_shop_items(brass_mat)


func _build_coat_flap(
	pivot: Node3D,
	side: float,
	outer_mat: ShaderMaterial,
	lapel_mat: ShaderMaterial,
	lining_mat: ShaderMaterial,
	pocket_mat: ShaderMaterial,
	skin_mat: ShaderMaterial,
	brass_mat: ShaderMaterial
) -> void:
	var inward := -side

	var outer_panel := MeshInstance3D.new()
	var opm := BoxMesh.new()
	opm.size = Vector3(0.206, 0.37, 0.016)
	outer_panel.mesh = opm
	outer_panel.position = Vector3(inward * 0.102, -0.025, 0.008)
	outer_panel.material_override = outer_mat
	pivot.add_child(outer_panel)

	var lapel := MeshInstance3D.new()
	var lpm := BoxMesh.new()
	lpm.size = Vector3(0.145, 0.11, 0.020)
	lapel.mesh = lpm
	lapel.position = Vector3(inward * 0.070, 0.155, 0.012)
	lapel.rotation.z = side * deg_to_rad(26.0)
	lapel.material_override = lapel_mat
	pivot.add_child(lapel)

	var inner_panel := MeshInstance3D.new()
	var ipm := BoxMesh.new()
	ipm.size = Vector3(0.196, 0.35, 0.006)
	inner_panel.mesh = ipm
	inner_panel.position = Vector3(inward * 0.102, -0.025, -0.003)
	inner_panel.material_override = lining_mat
	pivot.add_child(inner_panel)

	# Dangling trench coat belt tie that sways organically as he moves!
	var belt_pivot := Node3D.new()
	belt_pivot.position = Vector3(inward * 0.026, -0.02, 0.022)
	pivot.add_child(belt_pivot)
	var belt := MeshInstance3D.new()
	var blm := BoxMesh.new()
	blm.size = Vector3(0.032, 0.14, 0.012)
	belt.mesh = blm
	belt.position = Vector3(0.0, -0.07, 0.0)
	belt.material_override = lapel_mat
	belt_pivot.add_child(belt)
	if side < 0.0:
		_left_belt_node = belt_pivot
	else:
		_right_belt_node = belt_pivot

	for by in [-0.08, 0.01, 0.10]:
		var btn := MeshInstance3D.new()
		var btm := CylinderMesh.new()
		btm.top_radius = 0.007
		btm.bottom_radius = 0.007
		btm.height = 0.006
		btm.radial_segments = 6
		btn.mesh = btm
		btn.rotation.x = PI * 0.5
		btn.position = Vector3(inward * 0.178, by, 0.018)
		btn.material_override = brass_mat
		pivot.add_child(btn)

	# Prominent stitched coat pocket mounted low on the inner flap so fingers clearly drop in!
	var pocket_root := Node3D.new()
	pocket_root.position = Vector3(inward * 0.112, -0.112, -0.016)
	pivot.add_child(pocket_root)

	var pocket_pouch := MeshInstance3D.new()
	var ppm := BoxMesh.new()
	ppm.size = Vector3(0.118, 0.094, 0.028)
	pocket_pouch.mesh = ppm
	pocket_pouch.material_override = pocket_mat
	pocket_root.add_child(pocket_pouch)

	var pocket_rim := MeshInstance3D.new()
	var prm := BoxMesh.new()
	prm.size = Vector3(0.125, 0.015, 0.032)
	pocket_rim.mesh = prm
	pocket_rim.position = Vector3(0.0, 0.044, -0.002)
	pocket_rim.material_override = lapel_mat
	pocket_root.add_child(pocket_rim)

	if side < 0.0:
		_left_pocket_node = pocket_root
	else:
		_right_pocket_node = pocket_root

	# Merchant's sleeved forearm + pale hand visibly gripping the coat from the OUTSIDE!
	var forearm := MeshInstance3D.new()
	var fam := CylinderMesh.new()
	fam.top_radius = 0.034
	fam.bottom_radius = 0.042
	fam.height = 0.22
	fam.radial_segments = 7
	forearm.mesh = fam
	forearm.position = Vector3(inward * 0.092, 0.03, 0.044)
	forearm.rotation = Vector3(deg_to_rad(14.0), 0.0, side * deg_to_rad(-66.0))
	forearm.material_override = outer_mat
	pivot.add_child(forearm)

	var hand_palm := MeshInstance3D.new()
	var hpm := BoxMesh.new()
	hpm.size = Vector3(0.056, 0.072, 0.024)
	hand_palm.mesh = hpm
	hand_palm.position = Vector3(inward * 0.186, 0.045, 0.026)
	hand_palm.rotation = Vector3(0.0, side * deg_to_rad(-18.0), side * deg_to_rad(6.0))
	hand_palm.material_override = skin_mat
	pivot.add_child(hand_palm)

	for f in range(4):
		var dig := MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(0.034, 0.012, 0.016)
		dig.mesh = dm
		dig.position = Vector3(inward * 0.204, 0.066 - float(f) * 0.016, 0.010)
		dig.material_override = skin_mat
		pivot.add_child(dig)


func _build_shop_items(brass_mat: ShaderMaterial) -> void:
	_item_slots.clear()
	# Generously spaced hanging hooks sized for crisp 100% readability at zoomed FOV ~33 deg!
	var slot_positions: Array[Vector3] = [
		Vector3(-0.145, 0.218, 0.056),
		Vector3(0.0, 0.228, 0.056),
		Vector3(0.145, 0.218, 0.056),
	]

	for i in range(SHOP_CATALOG.size()):
		var entry: Dictionary = SHOP_CATALOG[i]
		var slot_root := Node3D.new()
		slot_root.position = slot_positions[i]
		slot_root.visible = false
		_body_pivot.add_child(slot_root)

		# Pendulum swing pivot anchored at the brass hook so items sway naturally when coat snaps open!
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

		# Crisp, high-contrast 2-line stacked item title clearly readable when zoomed in!
		var name_lbl := Label3D.new()
		name_lbl.text = String(entry["title_3d"])
		name_lbl.font = MONO_FONT
		name_lbl.font_size = 44
		name_lbl.outline_size = 11
		name_lbl.line_spacing = -4.0
		name_lbl.pixel_size = 0.00046
		name_lbl.shaded = false
		name_lbl.no_depth_test = true
		name_lbl.render_priority = 4
		name_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		name_lbl.position = Vector3(0.0, 0.068, 0.030)
		name_lbl.modulate = Color(0.96, 0.91, 0.80, 1.0)
		name_lbl.outline_modulate = Color(0.02, 0.015, 0.012, 0.98)
		slot_root.add_child(name_lbl)

		# Bold finger price tag cleanly underneath the trinket
		var cost: int = int(entry["cost"])
		var price_lbl := Label3D.new()
		price_lbl.text = "%d FINGER%s" % [cost, "" if cost == 1 else "S"]
		price_lbl.font = MONO_FONT
		price_lbl.font_size = 38
		price_lbl.outline_size = 10
		price_lbl.pixel_size = 0.00046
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
	var wpos := pnode.global_position + Vector3(0.0, 0.032, 0.0) if pnode != null else (CENTER_POS + Vector3(-0.16 if side == 0 else 0.16, 0.07, 0.05))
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

	_left_flap_pivot.rotation = Vector3(0.0, 0.0, deg_to_rad(-4.0))
	_right_flap_pivot.rotation = Vector3(0.0, 0.0, deg_to_rad(4.0))
	_coat_interior_light.light_energy = 0.0
	for slot in _item_slots:
		(slot["root"] as Node3D).visible = false

	var start_x := -1.45
	position = Vector3(start_x, CENTER_POS.y, CENTER_POS.z)
	rotation = Vector3(0.0, deg_to_rad(78.0), 0.0)
	_body_pivot.position = Vector3.ZERO
	_body_pivot.rotation = Vector3.ZERO

	# 1. Fluid swaggering walk into center frame (hip sway + shoulder counter-twist + head bob)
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

	# 2. Turn toward camera and lean conspiratorially slightly forward, holding coat shut from outside
	var turn_tw := create_tween()
	turn_tw.set_parallel(true)
	turn_tw.tween_property(self, "rotation:y", 0.0, 0.30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	turn_tw.tween_property(_body_pivot, "rotation:x", deg_to_rad(5.5), 0.34).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await turn_tw.finished
	await get_tree().create_timer(0.24).timeout


func play_open_coat(audio: AudioManager) -> void:
	# 1. Subtle inward anticipation tug before flinging both trench coat flaps open!
	var prep_tw := create_tween()
	prep_tw.set_parallel(true)
	prep_tw.tween_property(_left_flap_pivot, "rotation:y", deg_to_rad(7.0), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	prep_tw.tween_property(_right_flap_pivot, "rotation:y", deg_to_rad(-7.0), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	prep_tw.tween_property(_body_pivot, "rotation:x", deg_to_rad(2.0), 0.12)
	await prep_tw.finished

	if audio != null:
		audio.play_coat_rustle()
	for slot in _item_slots:
		(slot["root"] as Node3D).visible = true

	# 2. Snap coat wide open with lively chest lift & pendulum impulse on the hanging trinkets!
	_open_swing_energy = 1.0
	var open_tw := create_tween()
	open_tw.set_parallel(true)
	open_tw.tween_property(_left_flap_pivot, "rotation:y", deg_to_rad(-OPEN_FLAP_DEG), 0.46).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	open_tw.tween_property(_right_flap_pivot, "rotation:y", deg_to_rad(OPEN_FLAP_DEG), 0.46).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	open_tw.tween_property(_body_pivot, "rotation:x", deg_to_rad(6.5), 0.40).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	open_tw.tween_property(_coat_interior_light, "light_energy", 1.05, 0.38)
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
	close_tw.tween_property(_left_flap_pivot, "rotation:y", 0.0, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT)
	close_tw.tween_property(_right_flap_pivot, "rotation:y", 0.0, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT)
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
	var end_x := 1.50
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
	if not visible:
		return
	_time += delta
	_open_swing_energy = maxf(_open_swing_energy - delta * 1.4, 0.0)

	if not _is_walking and _coat_open:
		# Alive breathing, subtle weight shift, organic coat-flap breathing & head tracking hovered ware
		_body_pivot.position.y = sin(_time * 1.55) * 0.0065
		_body_pivot.rotation.z = sin(_time * 0.82) * deg_to_rad(1.6)
		_body_pivot.rotation.x = deg_to_rad(6.5) + sin(_time * 1.55 + 0.5) * deg_to_rad(1.1)

		var flap_breath := sin(_time * 1.55 - 0.35) * deg_to_rad(2.6)
		_left_flap_pivot.rotation.y = deg_to_rad(-OPEN_FLAP_DEG) - flap_breath
		_right_flap_pivot.rotation.y = deg_to_rad(OPEN_FLAP_DEG) + flap_breath

		if _left_belt_node != null:
			_left_belt_node.rotation.z = deg_to_rad(-10.0) + sin(_time * 2.4) * deg_to_rad(5.5 + _open_swing_energy * 14.0)
		if _right_belt_node != null:
			_right_belt_node.rotation.z = deg_to_rad(10.0) + sin(_time * 2.4 + 1.2) * deg_to_rad(5.5 + _open_swing_energy * 14.0)

		if _head_pivot != null:
			var look_yaw := 0.0
			if _hovered_idx == 0:
				look_yaw = deg_to_rad(-12.0)
			elif _hovered_idx == 2:
				look_yaw = deg_to_rad(12.0)
			_head_pivot.rotation.y = lerpf(_head_pivot.rotation.y, look_yaw + sin(_time * 0.78) * 0.05, clampf(delta * 5.0, 0.0, 1.0))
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
