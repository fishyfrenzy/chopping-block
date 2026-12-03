class_name OpponentRig
extends Node3D

# Shadowy PSX low-poly opponent seated across the table behind the Enemy hands.
# Supports distinct silhouette variants (hat/collar/hood/apron) plus stand-up & walk-away
# and walk-in & sit-down choreography between BO3 matches.

var _body_pivot: Node3D
var _head_pivot: Node3D
var _coat_mesh: MeshInstance3D
var _head_mesh: MeshInstance3D
var _hat_nodes: Array[Node3D] = []
var _variant_idx: int = 0
var _time: float = 0.0
var _is_walking: bool = false
var _is_present: bool = true

const SEATED_POS := Vector3(0.0, 0.0, -0.60)
const STAND_Y_OFFSET := 0.16

const VARIANT_PALETTES: Array[Dictionary] = [
	{"name": "THE CROUPIER", "coat": Color(0.09, 0.08, 0.075, 1.0), "accent": Color(0.20, 0.15, 0.11, 1.0), "skin": Color(0.19, 0.15, 0.125, 1.0), "hat": 0},
	{"name": "THE DEBTOR", "coat": Color(0.08, 0.095, 0.105, 1.0), "accent": Color(0.24, 0.18, 0.13, 1.0), "skin": Color(0.18, 0.145, 0.12, 1.0), "hat": 1},
	{"name": "THE BUTCHER", "coat": Color(0.12, 0.07, 0.065, 1.0), "accent": Color(0.28, 0.24, 0.19, 1.0), "skin": Color(0.20, 0.155, 0.13, 1.0), "hat": 2},
	{"name": "THE COLLECTOR", "coat": Color(0.07, 0.07, 0.08, 1.0), "accent": Color(0.19, 0.12, 0.10, 1.0), "skin": Color(0.17, 0.14, 0.12, 1.0), "hat": 3},
]


func _ready() -> void:
	_build_silhouette()
	position = SEATED_POS
	set_variant(0)


func _make_psx_mat(albedo: Color, rough: float = 0.90, metal: float = 0.0, em_col: Color = Color.BLACK, em_energy: float = 0.0) -> ShaderMaterial:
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


func _build_silhouette() -> void:
	_body_pivot = Node3D.new()
	add_child(_body_pivot)

	# Shoulders & Coat Torso (slightly hunched forward toward the tabletop)
	_coat_mesh = MeshInstance3D.new()
	var torso_m := CylinderMesh.new()
	torso_m.top_radius = 0.175
	torso_m.bottom_radius = 0.155
	torso_m.height = 0.44
	torso_m.radial_segments = 8
	_coat_mesh.mesh = torso_m
	_coat_mesh.scale = Vector3(1.18, 1.0, 0.68)
	_coat_mesh.position = Vector3(0.0, 0.06, 0.0)
	_coat_mesh.material_override = _make_psx_mat(Color(0.11, 0.095, 0.09, 1.0))
	_body_pivot.add_child(_coat_mesh)

	# Upper shoulders ridge
	var shoulders := MeshInstance3D.new()
	var sh_m := BoxMesh.new()
	sh_m.size = Vector3(0.42, 0.11, 0.17)
	shoulders.mesh = sh_m
	shoulders.position = Vector3(0.0, 0.22, 0.0)
	shoulders.material_override = _make_psx_mat(Color(0.10, 0.085, 0.08, 1.0))
	_body_pivot.add_child(shoulders)

	# Subtle collar lapels
	for sx in [-1.0, 1.0]:
		var lapel := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.06, 0.11, 0.04)
		lapel.mesh = lm
		lapel.position = Vector3(sx * 0.068, 0.255, 0.082)
		lapel.rotation = Vector3(0.12, 0.0, sx * -0.22)
		lapel.material_override = _make_psx_mat(Color(0.18, 0.14, 0.12, 1.0))
		_body_pivot.add_child(lapel)

	# Neck + Head pivot
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 0.30, 0.02)
	_body_pivot.add_child(_head_pivot)

	var neck := MeshInstance3D.new()
	var nm := CylinderMesh.new()
	nm.top_radius = 0.048
	nm.bottom_radius = 0.056
	nm.height = 0.08
	nm.radial_segments = 7
	neck.mesh = nm
	neck.position = Vector3(0.0, 0.0, 0.0)
	neck.material_override = _make_psx_mat(Color(0.24, 0.18, 0.15, 1.0))
	_head_pivot.add_child(neck)

	_head_mesh = MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.092
	hm.height = 0.21
	hm.radial_segments = 8
	hm.rings = 6
	_head_mesh.mesh = hm
	_head_mesh.scale = Vector3(0.92, 1.04, 0.96)
	_head_mesh.position = Vector3(0.0, 0.09, 0.01)
	_head_mesh.material_override = _make_psx_mat(Color(0.30, 0.24, 0.20, 1.0))
	_head_pivot.add_child(_head_mesh)

	# Faint shadowed eye hollows (subtle eerie read under the brim)
	var eye_mat := _make_psx_mat(Color(0.03, 0.025, 0.02, 1.0), 0.95, 0.0, Color(0.85, 0.65, 0.36), 0.22)
	for sx in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(0.020, 0.008, 0.012)
		eye.mesh = em
		eye.position = Vector3(sx * 0.030, 0.095, 0.092)
		eye.material_override = eye_mat
		_head_pivot.add_child(eye)

	# --- 4 Distinct Headgear / Silhouette Variants ---
	# Variant 0: Low flat cap
	var hat0 := Node3D.new()
	var cap_crown := MeshInstance3D.new()
	var ccm := CylinderMesh.new()
	ccm.top_radius = 0.098
	ccm.bottom_radius = 0.105
	ccm.height = 0.055
	ccm.radial_segments = 8
	cap_crown.mesh = ccm
	cap_crown.position = Vector3(0.0, 0.175, 0.01)
	cap_crown.material_override = _make_psx_mat(Color(0.14, 0.11, 0.09, 1.0))
	hat0.add_child(cap_crown)
	var cap_visor := MeshInstance3D.new()
	var cvm := BoxMesh.new()
	cvm.size = Vector3(0.15, 0.012, 0.09)
	cap_visor.mesh = cvm
	cap_visor.position = Vector3(0.0, 0.148, 0.095)
	cap_visor.rotation.x = deg_to_rad(10.0)
	cap_visor.material_override = _make_psx_mat(Color(0.10, 0.08, 0.07, 1.0))
	hat0.add_child(cap_visor)
	_head_pivot.add_child(hat0)
	_hat_nodes.append(hat0)

	# Variant 1: Tilted wide-brim Fedora
	var hat1 := Node3D.new()
	var fed_brim := MeshInstance3D.new()
	var fbm := CylinderMesh.new()
	fbm.top_radius = 0.165
	fbm.bottom_radius = 0.172
	fbm.height = 0.012
	fbm.radial_segments = 10
	fed_brim.mesh = fbm
	fed_brim.position = Vector3(0.0, 0.152, 0.01)
	fed_brim.rotation = Vector3(deg_to_rad(8.0), 0.0, deg_to_rad(-6.0))
	fed_brim.material_override = _make_psx_mat(Color(0.11, 0.10, 0.10, 1.0))
	hat1.add_child(fed_brim)
	var fed_top := MeshInstance3D.new()
	var ftm := CylinderMesh.new()
	ftm.top_radius = 0.076
	ftm.bottom_radius = 0.098
	ftm.height = 0.095
	ftm.radial_segments = 8
	fed_top.mesh = ftm
	fed_top.position = Vector3(0.0, 0.20, 0.01)
	fed_top.rotation = Vector3(deg_to_rad(6.0), 0.0, deg_to_rad(-6.0))
	fed_top.material_override = _make_psx_mat(Color(0.13, 0.11, 0.10, 1.0))
	hat1.add_child(fed_top)
	_head_pivot.add_child(hat1)
	_hat_nodes.append(hat1)

	# Variant 2: Gauze head-wrap + Butcher leather apron bib
	var hat2 := Node3D.new()
	var wrap := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.096
	wm.bottom_radius = 0.098
	wm.height = 0.062
	wm.radial_segments = 8
	wrap.mesh = wm
	wrap.position = Vector3(0.0, 0.145, 0.012)
	wrap.rotation.z = deg_to_rad(8.0)
	wrap.material_override = _make_psx_mat(Color(0.56, 0.50, 0.40, 1.0))
	hat2.add_child(wrap)
	var bib := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.24, 0.24, 0.025)
	bib.mesh = bm
	bib.position = Vector3(0.0, -0.17, 0.105)
	bib.material_override = _make_psx_mat(Color(0.28, 0.22, 0.17, 1.0))
	hat2.add_child(bib)
	_head_pivot.add_child(hat2)
	_hat_nodes.append(hat2)

	# Variant 3: Hooded dark cowl
	var hat3 := Node3D.new()
	var hood := MeshInstance3D.new()
	var hdm := SphereMesh.new()
	hdm.radius = 0.132
	hdm.height = 0.27
	hdm.radial_segments = 8
	hdm.rings = 6
	hood.mesh = hdm
	hood.position = Vector3(0.0, 0.11, -0.025)
	hood.scale = Vector3(1.02, 1.06, 1.12)
	hood.material_override = _make_psx_mat(Color(0.08, 0.075, 0.085, 1.0))
	hat3.add_child(hood)
	_head_pivot.add_child(hat3)
	_hat_nodes.append(hat3)


func set_variant(idx: int) -> void:
	_variant_idx = idx % VARIANT_PALETTES.size()
	var pal: Dictionary = VARIANT_PALETTES[_variant_idx]
	if _coat_mesh != null and _coat_mesh.material_override is ShaderMaterial:
		(_coat_mesh.material_override as ShaderMaterial).set_shader_parameter("albedo_color", pal["coat"])
	if _head_mesh != null and _head_mesh.material_override is ShaderMaterial:
		(_head_mesh.material_override as ShaderMaterial).set_shader_parameter("albedo_color", pal["skin"])
	var active_hat: int = int(pal["hat"])
	for i in range(_hat_nodes.size()):
		_hat_nodes[i].visible = (i == active_hat)


func get_variant_name() -> String:
	return String(VARIANT_PALETTES[_variant_idx % VARIANT_PALETTES.size()]["name"])


func snap_seated(variant_idx: int) -> void:
	set_variant(variant_idx)
	_is_walking = false
	_is_present = true
	visible = true
	position = SEATED_POS
	rotation = Vector3.ZERO
	_body_pivot.position = Vector3.ZERO
	_body_pivot.rotation = Vector3.ZERO


func snap_hidden() -> void:
	_is_walking = false
	_is_present = false
	visible = false


func play_stand_and_walk_away(audio: AudioManager, exit_side: float = 1.0) -> void:
	if not _is_present:
		visible = false
		return
	_is_walking = true
	visible = true

	# 1. Push chair back & stand up
	if audio != null:
		audio.play_chair_scrape()
	var stand_tw := create_tween()
	stand_tw.tween_property(self, "position", SEATED_POS + Vector3(0.0, STAND_Y_OFFSET, -0.10), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await stand_tw.finished

	# 2. Turn toward the shadows
	var turn_yaw := deg_to_rad(82.0 * exit_side)
	var turn_tw := create_tween()
	turn_tw.tween_property(self, "rotation:y", turn_yaw, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await turn_tw.finished

	# 3. Walk off into the dark with footsteps + stride bob
	var steps := 5
	var start_x := position.x
	var end_x := exit_side * 1.45
	var step_dur := 0.22
	for s in range(steps):
		var frac := float(s + 1) / float(steps)
		var next_x := lerpf(start_x, end_x, frac)
		if audio != null:
			audio.play_footstep(lerpf(-2.0, -10.0, frac))
		var tw := create_tween()
		tw.tween_property(self, "position:x", next_x, step_dur).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "position:y", 0.028, step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		tw.tween_property(_body_pivot, "position:y", 0.0, step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		await tw.finished

	_is_walking = false
	_is_present = false
	visible = false


func play_walk_in_and_sit(variant_idx: int, audio: AudioManager, enter_side: float = -1.0) -> void:
	set_variant(variant_idx)
	_is_walking = true
	_is_present = true
	visible = true

	var start_x := enter_side * 1.45
	position = Vector3(start_x, STAND_Y_OFFSET, SEATED_POS.z - 0.10)
	rotation = Vector3(0.0, deg_to_rad(-82.0 * enter_side), 0.0)
	_body_pivot.position = Vector3.ZERO

	# 1. Walk in from the darkness to center behind the desk
	var steps := 5
	var step_dur := 0.22
	for s in range(steps):
		var frac := float(s + 1) / float(steps)
		var next_x := lerpf(start_x, SEATED_POS.x, frac)
		if audio != null:
			audio.play_footstep(lerpf(-10.0, -2.0, frac))
		var tw := create_tween()
		tw.tween_property(self, "position:x", next_x, step_dur).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "position:y", 0.028, step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		tw.tween_property(_body_pivot, "position:y", 0.0, step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		await tw.finished

	# 2. Turn toward the player
	var turn_tw := create_tween()
	turn_tw.tween_property(self, "rotation:y", 0.0, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await turn_tw.finished

	# 3. Sit down at the table
	if audio != null:
		audio.play_chair_scrape()
	var sit_tw := create_tween()
	sit_tw.tween_property(self, "position", SEATED_POS, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await sit_tw.finished

	_is_walking = false


func _process(delta: float) -> void:
	if not visible or _is_walking:
		return
	_time += delta
	# Subtle ominous breathing & slight head tilt while watching the table
	_body_pivot.position.y = sin(_time * 1.45) * 0.006
	if _head_pivot != null:
		_head_pivot.rotation.x = deg_to_rad(9.0) + sin(_time * 1.1) * 0.025
		_head_pivot.rotation.y = sin(_time * 0.65) * 0.055
