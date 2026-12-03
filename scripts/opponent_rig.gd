class_name OpponentRig
extends Node3D

# Barely-visible shadowy body silhouette seated across the table (NO head — keeps visual
# focus squarely on the hands while still conveying an ominous human presence that stands up
# and walks into the dark between BO3 matches).

var _body_pivot: Node3D
var _shadow_mats: Array[ShaderMaterial] = []
var _variant_idx: int = 0
var _time: float = 0.0
var _is_walking: bool = false
var _is_present: bool = true

const SEATED_POS := Vector3(0.0, -0.02, -0.62)
const STAND_Y_OFFSET := 0.16

# Subtle width/posture variation between shadowy opponents (no visible faces or hats)
const VARIANT_SCALES: Array[Vector3] = [
	Vector3(1.00, 1.00, 1.00),
	Vector3(1.12, 1.04, 1.02),
	Vector3(0.92, 0.96, 0.98),
	Vector3(1.06, 1.02, 1.00),
]


func _ready() -> void:
	_build_shadow_body()
	position = SEATED_POS
	set_variant(0)


func _make_shadow_mat(albedo: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/psx_surface.gdshader")
	mat.set_shader_parameter("albedo_color", albedo)
	mat.set_shader_parameter("use_texture", false)
	mat.set_shader_parameter("roughness_value", 0.99)
	mat.set_shader_parameter("metallic_value", 0.0)
	mat.set_shader_parameter("jitter_strength", 0.0)
	return mat


func _build_shadow_body() -> void:
	_body_pivot = Node3D.new()
	add_child(_body_pivot)

	# Ultra-dark matte silhouette so it reads purely as a barely-visible shadow behind the hands
	var core_mat := _make_shadow_mat(Color(0.022, 0.020, 0.020, 1.0))
	var shoulder_mat := _make_shadow_mat(Color(0.018, 0.016, 0.016, 1.0))
	_shadow_mats = [core_mat, shoulder_mat]

	# Torso mass receding into darkness
	var torso := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.165
	tm.bottom_radius = 0.195
	tm.height = 0.44
	tm.radial_segments = 10
	torso.mesh = tm
	torso.scale = Vector3(1.18, 1.0, 0.62)
	torso.position = Vector3(0.0, 0.04, 0.0)
	torso.material_override = core_mat
	_body_pivot.add_child(torso)

	# Softly rounded shadowy shoulders (stops cleanly at the collar — NO head!)
	var shoulders := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.21
	sm.height = 0.17
	sm.radial_segments = 10
	sm.rings = 6
	shoulders.mesh = sm
	shoulders.scale = Vector3(1.14, 0.85, 0.65)
	shoulders.position = Vector3(0.0, 0.21, 0.0)
	shoulders.material_override = shoulder_mat
	_body_pivot.add_child(shoulders)

	# Faint dark upper-arm shadows connecting the shadowy body toward where the hands rest
	for sx in [-1.0, 1.0]:
		var arm := MeshInstance3D.new()
		var am := CylinderMesh.new()
		am.top_radius = 0.048
		am.bottom_radius = 0.042
		am.height = 0.26
		am.radial_segments = 7
		arm.mesh = am
		arm.position = Vector3(sx * 0.19, 0.11, 0.08)
		arm.rotation = Vector3(deg_to_rad(52.0), sx * deg_to_rad(-12.0), sx * deg_to_rad(14.0))
		arm.material_override = core_mat
		_body_pivot.add_child(arm)


func set_variant(idx: int) -> void:
	_variant_idx = idx % VARIANT_SCALES.size()
	if _body_pivot != null:
		_body_pivot.scale = VARIANT_SCALES[_variant_idx]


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

	# 1. Chair scrapes back as the shadowy torso rises smoothly
	if audio != null:
		audio.play_chair_scrape()
	var stand_tw := create_tween()
	stand_tw.set_parallel(true)
	stand_tw.tween_property(self, "position", SEATED_POS + Vector3(0.0, STAND_Y_OFFSET, -0.10), 0.44).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	stand_tw.tween_property(_body_pivot, "rotation:x", deg_to_rad(6.0), 0.22).set_trans(Tween.TRANS_SINE)
	stand_tw.chain().tween_property(_body_pivot, "rotation:x", 0.0, 0.22)
	await stand_tw.finished

	# 2. Turn toward the darkness
	var turn_yaw := deg_to_rad(82.0 * exit_side)
	var turn_tw := create_tween()
	turn_tw.tween_property(self, "rotation:y", turn_yaw, 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await turn_tw.finished

	# 3. Walk off into the dark with natural stride sway & echoing footsteps
	var steps := 5
	var start_x := position.x
	var end_x := exit_side * 1.48
	var step_dur := 0.23
	for s in range(steps):
		var frac := float(s + 1) / float(steps)
		var next_x := lerpf(start_x, end_x, frac)
		var sway_sign := 1.0 if (s % 2 == 0) else -1.0
		if audio != null:
			audio.play_footstep(lerpf(-2.0, -10.5, frac))
		var tw := create_tween()
		tw.tween_property(self, "position:x", next_x, step_dur).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "position:y", 0.026, step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "rotation:z", deg_to_rad(3.2 * sway_sign), step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		tw.tween_property(_body_pivot, "position:y", 0.0, step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "rotation:z", 0.0, step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		await tw.finished

	_is_walking = false
	_is_present = false
	visible = false


func play_walk_in_and_sit(variant_idx: int, audio: AudioManager, enter_side: float = -1.0) -> void:
	set_variant(variant_idx)
	_is_walking = true
	_is_present = true
	visible = true

	var start_x := enter_side * 1.48
	position = Vector3(start_x, STAND_Y_OFFSET, SEATED_POS.z - 0.10)
	rotation = Vector3(0.0, deg_to_rad(-82.0 * enter_side), 0.0)
	_body_pivot.position = Vector3.ZERO
	_body_pivot.rotation = Vector3.ZERO

	# 1. Walk in from the dark to center behind the desk
	var steps := 5
	var step_dur := 0.23
	for s in range(steps):
		var frac := float(s + 1) / float(steps)
		var next_x := lerpf(start_x, SEATED_POS.x, frac)
		var sway_sign := 1.0 if (s % 2 == 0) else -1.0
		if audio != null:
			audio.play_footstep(lerpf(-10.5, -2.0, frac))
		var tw := create_tween()
		tw.tween_property(self, "position:x", next_x, step_dur).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "position:y", 0.026, step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "rotation:z", deg_to_rad(3.2 * sway_sign), step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		tw.tween_property(_body_pivot, "position:y", 0.0, step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(_body_pivot, "rotation:z", 0.0, step_dur * 0.5).set_trans(Tween.TRANS_SINE)
		await tw.finished

	# 2. Turn forward toward the table
	var turn_tw := create_tween()
	turn_tw.tween_property(self, "rotation:y", 0.0, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await turn_tw.finished

	# 3. Sit down smoothly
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
	_body_pivot.position.y = sin(_time * 1.35) * 0.005
	_body_pivot.rotation.z = sin(_time * 0.62) * 0.012
