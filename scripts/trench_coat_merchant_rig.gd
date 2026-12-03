class_name TrenchCoatMerchantRig
extends Node3D

# Mysterious PSX Trench Coat Merchant who visits after every 3 BO3s.
# Walks center frame with both hands holding the closed trench coat from the outside,
# swings both flaps wide open to expose placeholder shop items priced in fingers,
# catches paid fingers in his coat pockets, and closes his coat before walking away.

const MONO_FONT := preload("res://assets/fonts/buckshot_mono.ttf")

const CENTER_POS := Vector3(0.03, -0.04, -0.47)

const SHOP_CATALOG: Array[Dictionary] = [
	{"id": "obsidian_charm", "name": "OBSIDIAN CHARM", "cost": 1, "color": Color(0.76, 0.42, 0.92, 1.0), "shape": 0},
	{"id": "bone_signet", "name": "BONE SIGNET", "cost": 2, "color": Color(0.96, 0.84, 0.44, 1.0), "shape": 1},
	{"id": "gilded_eye", "name": "GILDED EYE", "cost": 3, "color": Color(0.95, 0.34, 0.26, 1.0), "shape": 2},
]

var _body_pivot: Node3D
var _head_pivot: Node3D
var _left_flap_pivot: Node3D
var _right_flap_pivot: Node3D
var _left_pocket_node: Node3D
var _right_pocket_node: Node3D
var _coat_interior_light: OmniLight3D

var _item_slots: Array[Dictionary] = []
var _hovered_idx: int = -1
var _coat_open: bool = false
var _is_walking: bool = false
var _time: float = 0.0
var _next_pocket_side: int = 0


func _ready() -> void:
	_build_merchant()
	visible = false


func _make_psx_mat(albedo: Color, rough: float = 0.88, metal: float = 0.0, em_col: Color = Color.BLACK, em_energy: float = 0.0) -> ShaderMaterial:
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


func _build_merchant() -> void:
	var coat_outer_mat := _make_psx_mat(Color(0.15, 0.125, 0.095, 1.0), 0.92, 0.04)
	var coat_lapel_mat := _make_psx_mat(Color(0.19, 0.155, 0.115, 1.0), 0.90, 0.04)
	var coat_lining_mat := _make_psx_mat(Color(0.24, 0.095, 0.085, 1.0), 0.88, 0.02)
	var pocket_mat := _make_psx_mat(Color(0.11, 0.085, 0.065, 1.0), 0.94, 0.02)
	var shirt_mat := _make_psx_mat(Color(0.065, 0.06, 0.055, 1.0), 0.95, 0.02)
	var skin_mat := _make_psx_mat(Color(0.46, 0.37, 0.30, 1.0), 0.85, 0.0)
	var hat_mat := _make_psx_mat(Color(0.085, 0.075, 0.07, 1.0), 0.90, 0.05)
	var brass_mat := _make_psx_mat(Color(0.68, 0.54, 0.26, 1.0), 0.45, 0.70)

	_body_pivot = Node3D.new()
	add_child(_body_pivot)

	# Inner dark torso / shirt (revealed when trench coat opens)
	var inner_torso := MeshInstance3D.new()
	var itm := CylinderMesh.new()
	itm.top_radius = 0.165
	itm.bottom_radius = 0.185
	itm.height = 0.50
	itm.radial_segments = 8
	inner_torso.mesh = itm
	inner_torso.scale = Vector3(1.18, 1.0, 0.58)
	inner_torso.position = Vector3(0.0, 0.16, -0.05)
	inner_torso.material_override = shirt_mat
	_body_pivot.add_child(inner_torso)

	# Sloped organic trench coat shoulders + high dramatic upturned collar
	var shoulders := MeshInstance3D.new()
	var shm := CylinderMesh.new()
	shm.top_radius = 0.12
	shm.bottom_radius = 0.22
	shm.height = 0.12
	shm.radial_segments = 8
	shoulders.mesh = shm
	shoulders.scale = Vector3(1.18, 1.0, 0.68)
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

	# Head + wide-brimmed trench coat detective hat
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 0.44, 0.0)
	_body_pivot.add_child(_head_pivot)

	var head := MeshInstance3D.new()
	var hdm := SphereMesh.new()
	hdm.radius = 0.082
	hdm.height = 0.18
	hdm.radial_segments = 8
	hdm.rings = 6
	head.mesh = hdm
	head.position = Vector3(0.0, 0.072, 0.01)
	head.material_override = _make_psx_mat(Color(0.15, 0.12, 0.10, 1.0))
	_head_pivot.add_child(head)

	# Subtle glowing pale amber eyes under the dark brim
	var eye_mat := _make_psx_mat(Color(0.95, 0.80, 0.42, 1.0), 0.3, 0.0, Color(1.0, 0.80, 0.36), 1.5)
	for sx in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(0.018, 0.007, 0.010)
		eye.mesh = em
		eye.position = Vector3(sx * 0.026, 0.078, 0.084)
		eye.material_override = eye_mat
		_head_pivot.add_child(eye)

	var brim := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.175
	bm.bottom_radius = 0.185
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
	# Pivoted slightly sloped inward at the shoulders so the coat drapes organically rather than looking like doors
	_left_flap_pivot = Node3D.new()
	_left_flap_pivot.position = Vector3(-0.195, 0.19, 0.042)
	_left_flap_pivot.rotation = Vector3(0.0, 0.0, deg_to_rad(-4.0))
	_body_pivot.add_child(_left_flap_pivot)
	_build_coat_flap(_left_flap_pivot, -1.0, coat_outer_mat, coat_lapel_mat, coat_lining_mat, pocket_mat, skin_mat, brass_mat)

	_right_flap_pivot = Node3D.new()
	_right_flap_pivot.position = Vector3(0.195, 0.19, 0.042)
	_right_flap_pivot.rotation = Vector3(0.0, 0.0, deg_to_rad(4.0))
	_body_pivot.add_child(_right_flap_pivot)
	_build_coat_flap(_right_flap_pivot, 1.0, coat_outer_mat, coat_lapel_mat, coat_lining_mat, pocket_mat, skin_mat, brass_mat)

	# Warm lantern-like interior light (ramps up when coat swings open)
	_coat_interior_light = OmniLight3D.new()
	_coat_interior_light.position = Vector3(0.0, 0.20, 0.16)
	_coat_interior_light.light_color = Color(1.0, 0.82, 0.48)
	_coat_interior_light.light_energy = 0.0
	_coat_interior_light.omni_range = 0.90
	_body_pivot.add_child(_coat_interior_light)

	# --- 3 Placeholder Hanging Shop Items Inside the Trench Coat ---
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

	# Main draped lower-to-mid coat panel (shorter at top so notched lapels slope down naturally)
	var outer_panel := MeshInstance3D.new()
	var opm := BoxMesh.new()
	opm.size = Vector3(0.198, 0.37, 0.016)
	outer_panel.mesh = opm
	outer_panel.position = Vector3(inward * 0.098, -0.025, 0.008)
	outer_panel.material_override = outer_mat
	pivot.add_child(outer_panel)

	# Angled notched trench-coat lapel at the chest (removes boxy top corners!)
	var lapel := MeshInstance3D.new()
	var lpm := BoxMesh.new()
	lpm.size = Vector3(0.14, 0.11, 0.020)
	lapel.mesh = lpm
	lapel.position = Vector3(inward * 0.068, 0.155, 0.012)
	lapel.rotation.z = side * deg_to_rad(26.0)
	lapel.material_override = lapel_mat
	pivot.add_child(lapel)

	# Burgundy inner lining face
	var inner_panel := MeshInstance3D.new()
	var ipm := BoxMesh.new()
	ipm.size = Vector3(0.188, 0.35, 0.006)
	inner_panel.mesh = ipm
	inner_panel.position = Vector3(inward * 0.098, -0.025, -0.003)
	inner_panel.material_override = lining_mat
	pivot.add_child(inner_panel)

	# Dangling trench coat belt tie on the outer waist
	var belt := MeshInstance3D.new()
	var blm := BoxMesh.new()
	blm.size = Vector3(0.032, 0.14, 0.014)
	belt.mesh = blm
	belt.position = Vector3(inward * 0.025, -0.08, 0.022)
	belt.rotation.z = side * deg_to_rad(-12.0)
	belt.material_override = lapel_mat
	pivot.add_child(belt)

	# Brass coat buttons along inner edge
	for by in [-0.08, 0.01, 0.10]:
		var btn := MeshInstance3D.new()
		var btm := CylinderMesh.new()
		btm.top_radius = 0.007
		btm.bottom_radius = 0.007
		btm.height = 0.006
		btm.radial_segments = 6
		btn.mesh = btm
		btn.rotation.x = PI * 0.5
		btn.position = Vector3(inward * 0.172, by, 0.018)
		btn.material_override = brass_mat
		pivot.add_child(btn)

	# Prominent stitched coat pocket mounted low on the inner flap so fingers clearly drop into it!
	var pocket_root := Node3D.new()
	pocket_root.position = Vector3(inward * 0.105, -0.115, -0.016)
	pivot.add_child(pocket_root)

	var pocket_pouch := MeshInstance3D.new()
	var ppm := BoxMesh.new()
	ppm.size = Vector3(0.115, 0.092, 0.026)
	pocket_pouch.mesh = ppm
	pocket_pouch.material_override = pocket_mat
	pocket_root.add_child(pocket_pouch)

	var pocket_rim := MeshInstance3D.new()
	var prm := BoxMesh.new()
	prm.size = Vector3(0.122, 0.014, 0.030)
	pocket_rim.mesh = prm
	pocket_rim.position = Vector3(0.0, 0.043, -0.002)
	pocket_rim.material_override = lapel_mat
	pocket_root.add_child(pocket_rim)

	if side < 0.0:
		_left_pocket_node = pocket_root
	else:
		_right_pocket_node = pocket_root

	# Merchant's sleeved forearm + pale hand visibly gripping the coat edge from the OUTSIDE!
	var forearm := MeshInstance3D.new()
	var fam := CylinderMesh.new()
	fam.top_radius = 0.034
	fam.bottom_radius = 0.042
	fam.height = 0.22
	fam.radial_segments = 7
	forearm.mesh = fam
	forearm.position = Vector3(inward * 0.09, 0.03, 0.044)
	forearm.rotation = Vector3(deg_to_rad(14.0), 0.0, side * deg_to_rad(-66.0))
	forearm.material_override = outer_mat
	pivot.add_child(forearm)

	var hand_palm := MeshInstance3D.new()
	var hpm := BoxMesh.new()
	hpm.size = Vector3(0.056, 0.072, 0.024)
	hand_palm.mesh = hpm
	hand_palm.position = Vector3(inward * 0.182, 0.045, 0.026)
	hand_palm.rotation = Vector3(0.0, side * deg_to_rad(-18.0), side * deg_to_rad(6.0))
	hand_palm.material_override = skin_mat
	pivot.add_child(hand_palm)

	# 4 pale fingers curling right over the outer coat edge (clearly visible when holding coat open!)
	for f in range(4):
		var dig := MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(0.034, 0.012, 0.016)
		dig.mesh = dm
		dig.position = Vector3(inward * 0.198, 0.066 - float(f) * 0.016, 0.010)
		dig.material_override = skin_mat
		pivot.add_child(dig)


func _build_shop_items(brass_mat: ShaderMaterial) -> void:
	_item_slots.clear()
	# 3 hanging item positions centered cleanly inside the open trench coat BELOW the hanging lamp cage!
	var slot_positions: Array[Vector3] = [
		Vector3(-0.142, 0.215, 0.052),
		Vector3(0.0, 0.228, 0.052),
		Vector3(0.142, 0.215, 0.052),
	]

	for i in range(SHOP_CATALOG.size()):
		var entry: Dictionary = SHOP_CATALOG[i]
		var slot_root := Node3D.new()
		slot_root.position = slot_positions[i]
		slot_root.visible = false
		_body_pivot.add_child(slot_root)

		# Small brass hook
		var hook := MeshInstance3D.new()
		var hkm := CylinderMesh.new()
		hkm.top_radius = 0.004
		hkm.bottom_radius = 0.004
		hkm.height = 0.032
		hkm.radial_segments = 6
		hook.mesh = hkm
		hook.position = Vector3(0.0, 0.036, -0.008)
		hook.material_override = brass_mat
		slot_root.add_child(hook)

		# Placeholder trinket mesh
		var visual_root := Node3D.new()
		slot_root.add_child(visual_root)
		var col: Color = entry["color"]
		var item_mat := _make_psx_mat(col, 0.36, 0.55, col, 0.35)
		var trinket := _create_placeholder_trinket_mesh(int(entry["shape"]), item_mat)
		visual_root.add_child(trinket)

		# Diegetic price tag below the hanging item
		var cost: int = int(entry["cost"])
		var price_lbl := Label3D.new()
		price_lbl.text = "%d FINGER%s" % [cost, "" if cost == 1 else "S"]
		price_lbl.font = MONO_FONT
		price_lbl.font_size = 32
		price_lbl.outline_size = 8
		price_lbl.pixel_size = 0.00056
		price_lbl.shaded = false
		price_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		price_lbl.position = Vector3(0.0, -0.054, 0.025)
		price_lbl.modulate = Color(0.95, 0.88, 0.72, 1.0)
		price_lbl.outline_modulate = Color(0.04, 0.03, 0.025, 0.95)
		slot_root.add_child(price_lbl)

		var name_lbl := Label3D.new()
		name_lbl.text = String(entry["name"])
		name_lbl.font = MONO_FONT
		name_lbl.font_size = 22
		name_lbl.outline_size = 6
		name_lbl.pixel_size = 0.00050
		name_lbl.shaded = false
		name_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		name_lbl.position = Vector3(0.0, 0.056, 0.025)
		name_lbl.modulate = Color(0.86, 0.80, 0.68, 0.92)
		name_lbl.outline_modulate = Color(0.04, 0.03, 0.025, 0.95)
		slot_root.add_child(name_lbl)

		_item_slots.append({
			"id": String(entry["id"]),
			"name": String(entry["name"]),
			"cost": cost,
			"color": col,
			"shape": int(entry["shape"]),
			"root": slot_root,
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
		# Obsidian Charm (faceted prism amulet)
		var m := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.044, 0.056, 0.024)
		m.mesh = pm
		m.material_override = mat
		root.add_child(m)
	elif shape_idx == 1:
		# Bone Signet (thick torus ring)
		var m := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.015
		tm.outer_radius = 0.028
		tm.rings = 10
		tm.ring_segments = 7
		m.mesh = tm
		m.rotation.x = PI * 0.5
		m.material_override = mat
		root.add_child(m)
	else:
		# Gilded Eye (faceted gemstone medallion)
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.026
		sm.height = 0.048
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
		(slot["price_lbl"] as Label3D).modulate = Color(0.95, 0.88, 0.72, 1.0)
		(slot["name_lbl"] as Label3D).visible = true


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
		return CENTER_POS + Vector3(0.0, 0.28, 0.05)
	return (_item_slots[idx]["root"] as Node3D).global_position


func get_next_pocket_world_pos() -> Dictionary:
	var side := _next_pocket_side % 2
	_next_pocket_side += 1
	var pnode := _left_pocket_node if side == 0 else _right_pocket_node
	var wpos := pnode.global_position + Vector3(0.0, 0.032, 0.0) if pnode != null else (CENTER_POS + Vector3(-0.14 if side == 0 else 0.14, 0.08, 0.04))
	return {"side": side, "pos": wpos}


func pulse_pocket(side: int) -> void:
	var pnode := _left_pocket_node if side == 0 else _right_pocket_node
	if pnode == null:
		return
	var tw := create_tween()
	tw.tween_property(pnode, "scale", Vector3(1.18, 0.88, 1.25), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(pnode, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func mark_item_sold(idx: int) -> void:
	if idx < 0 or idx >= _item_slots.size():
		return
	_item_slots[idx]["sold"] = true
	(_item_slots[idx]["visual"] as Node3D).visible = false
	var plbl: Label3D = _item_slots[idx]["price_lbl"]
	plbl.text = "SOLD"
	plbl.modulate = Color(0.55, 0.48, 0.42, 0.70)
	if _hovered_idx == idx:
		_hovered_idx = -1


func set_hovered_item(idx: int) -> void:
	_hovered_idx = idx


func is_coat_open() -> bool:
	return _coat_open


func play_enter_and_open(audio: AudioManager) -> void:
	restock_shop()
	_coat_open = false
	_is_walking = true
	visible = true

	# Start closed with both hands holding coat from outside, off-screen left
	_left_flap_pivot.rotation = Vector3(0.0, 0.0, deg_to_rad(-4.0))
	_right_flap_pivot.rotation = Vector3(0.0, 0.0, deg_to_rad(4.0))
	_coat_interior_light.light_energy = 0.0
	for slot in _item_slots:
		(slot["root"] as Node3D).visible = false

	var start_x := -1.45
	position = Vector3(start_x, CENTER_POS.y, CENTER_POS.z)
	rotation = Vector3(0.0, deg_to_rad(78.0), 0.0)
	_body_pivot.position = Vector3.ZERO

	# 1. Walk slowly into center frame
	var steps := 5
	var step_dur := 0.24
	for s in range(steps):
		var frac := float(s + 1) / float(steps)
		var next_x := lerpf(start_x, CENTER_POS.x, frac)
		if audio != null:
			audio.play_footstep(lerpf(-9.0, -1.5, frac))
		var tw := create_tween()
		tw.tween_property(self, "position:x", next_x, step_dur).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "position:y", 0.026, step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		tw.tween_property(_body_pivot, "position:y", 0.0, step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		await tw.finished

	# 2. Turn to face center frame, holding trench coat shut with both hands from outside
	var turn_tw := create_tween()
	turn_tw.tween_property(self, "rotation:y", 0.0, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await turn_tw.finished
	await get_tree().create_timer(0.32).timeout

	# 3. Swing both hands & coat flaps wide open to reveal wares & pockets!
	if audio != null:
		audio.play_coat_rustle()
	for slot in _item_slots:
		(slot["root"] as Node3D).visible = true

	var open_tw := create_tween()
	open_tw.set_parallel(true)
	open_tw.tween_property(_left_flap_pivot, "rotation:y", deg_to_rad(-98.0), 0.44).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	open_tw.tween_property(_right_flap_pivot, "rotation:y", deg_to_rad(98.0), 0.44).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	open_tw.tween_property(_coat_interior_light, "light_energy", 0.92, 0.40)
	await open_tw.finished

	_coat_open = true
	_is_walking = false


func play_close_and_exit(audio: AudioManager) -> void:
	_coat_open = false
	_hovered_idx = -1
	_is_walking = true

	# 1. Pull both trench coat flaps back shut
	if audio != null:
		audio.play_coat_rustle()
	var close_tw := create_tween()
	close_tw.set_parallel(true)
	close_tw.tween_property(_left_flap_pivot, "rotation:y", 0.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	close_tw.tween_property(_right_flap_pivot, "rotation:y", 0.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	close_tw.tween_property(_coat_interior_light, "light_energy", 0.0, 0.28)
	await close_tw.finished

	for slot in _item_slots:
		(slot["root"] as Node3D).visible = false

	# 2. Turn and walk off to the right into the dark
	var turn_tw := create_tween()
	turn_tw.tween_property(self, "rotation:y", deg_to_rad(82.0), 0.24).set_trans(Tween.TRANS_SINE)
	await turn_tw.finished

	var steps := 5
	var start_x := position.x
	var end_x := 1.50
	var step_dur := 0.22
	for s in range(steps):
		var frac := float(s + 1) / float(steps)
		var next_x := lerpf(start_x, end_x, frac)
		if audio != null:
			audio.play_footstep(lerpf(-1.5, -10.0, frac))
		var tw := create_tween()
		tw.tween_property(self, "position:x", next_x, step_dur).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "position:y", 0.026, step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		tw.tween_property(_body_pivot, "position:y", 0.0, step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		await tw.finished

	_is_walking = false
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if not _is_walking:
		_body_pivot.position.y = sin(_time * 1.35) * 0.005
		if _head_pivot != null:
			_head_pivot.rotation.y = sin(_time * 0.72) * 0.06
			_head_pivot.rotation.x = deg_to_rad(6.0) + sin(_time * 1.1) * 0.02

	if _coat_open:
		for i in range(_item_slots.size()):
			var slot: Dictionary = _item_slots[i]
			if bool(slot["sold"]):
				continue
			var vis: Node3D = slot["visual"]
			var mat: ShaderMaterial = slot["mat"]
			var plbl: Label3D = slot["price_lbl"]
			var hovered := (i == _hovered_idx)
			vis.rotation.y = _time * (2.2 if hovered else 0.9) + float(i) * 1.1
			vis.position.y = sin(_time * 2.8 + float(i)) * 0.004 + (0.010 if hovered else 0.0)
			var target_s := 1.28 if hovered else 1.0
			vis.scale = vis.scale.lerp(Vector3.ONE * target_s, clampf(delta * 12.0, 0.0, 1.0))
			mat.set_shader_parameter("emission_energy", 1.35 if hovered else 0.35)
			plbl.modulate = Color(1.0, 0.90, 0.44, 1.0) if hovered else Color(0.92, 0.85, 0.70, 0.95)
