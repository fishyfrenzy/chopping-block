class_name HostNarratorRig
extends Node3D

# Barely-visible ghostly Butcher / Reaper Host silhouette who occasionally materializes
# out of the darkness over the seated opponent's shoulder to narrate key beats, drop rare
# wry hints about an enemy's habit, or reclaim borrowed favors — then fades back into black.

const SHADOW_FADE_SHADER := preload("res://shaders/psx_shadow_fade.gdshader")

# Stands tall just behind and off-shoulder of the seated opponent (OpponentRig sits at z = -0.56)
# Tucked cleanly between the opponent and the HOME/AWAY flap scoreboards
const RIGHT_SHOULDER_POS := Vector3(0.185, -0.055, -0.77)
const LEFT_SHOULDER_POS := Vector3(-0.185, -0.055, -0.77)
const CENTER_BEHIND_POS := Vector3(0.02, -0.02, -0.80)

var _body_pivot: Node3D
var _head_pivot: Node3D
var _fade_mats: Array[ShaderMaterial] = []
var _eye_mats: Array[ShaderMaterial] = []

var _presence: float = 0.0
var _target_presence: float = 0.0
var _fade_speed: float = 1.4
var _target_pos: Vector3 = RIGHT_SHOULDER_POS
var _lean_active: bool = false
var _time: float = 0.0


func _ready() -> void:
	_build_host_silhouette()
	position = RIGHT_SHOULDER_POS
	_apply_presence(0.0)
	visible = false


func _make_fade_mat(albedo: Color, rim_col: Color, rim_str: float, em_col: Color = Color.BLACK, em_energy: float = 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADOW_FADE_SHADER
	mat.set_shader_parameter("albedo_color", albedo)
	mat.set_shader_parameter("rim_color", rim_col)
	mat.set_shader_parameter("rim_strength", rim_str)
	mat.set_shader_parameter("rim_power", 2.5)
	mat.set_shader_parameter("emission_color", em_col)
	mat.set_shader_parameter("emission_energy", em_energy)
	mat.set_shader_parameter("fade_amount", 0.0)
	return mat


func _build_host_silhouette() -> void:
	_body_pivot = Node3D.new()
	add_child(_body_pivot)

	# Barely-visible smoky butcher/reaper silhouette: pitch-dark shadow with faint pale-ochre contour
	var cloak_mat := _make_fade_mat(Color(0.014, 0.012, 0.014, 1.0), Color(0.52, 0.40, 0.30), 0.36, Color(0.032, 0.025, 0.023), 0.22)
	var apron_mat := _make_fade_mat(Color(0.024, 0.013, 0.013, 1.0), Color(0.52, 0.22, 0.18), 0.26, Color(0.050, 0.018, 0.016), 0.20)
	var hood_mat := _make_fade_mat(Color(0.011, 0.009, 0.011, 1.0), Color(0.58, 0.46, 0.34), 0.46, Color(0.028, 0.022, 0.020), 0.18)
	var void_mat := _make_fade_mat(Color(0.004, 0.003, 0.004, 1.0), Color.BLACK, 0.0, Color.BLACK, 0.0)
	var eye_mat := _make_fade_mat(Color(0.92, 0.70, 0.36, 1.0), Color.BLACK, 0.0, Color(0.92, 0.68, 0.32), 1.05)

	_fade_mats = [cloak_mat, apron_mat, hood_mat, void_mat]
	_eye_mats = [eye_mat]

	# Tall gaunt draped reaper-butcher cloak (narrow enough to never block the AWAY/HOME scoreboards)
	var torso := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.115
	tm.bottom_radius = 0.195
	tm.height = 0.48
	tm.radial_segments = 9
	torso.mesh = tm
	torso.scale = Vector3(1.08, 1.0, 0.56)
	torso.position = Vector3(0.0, 0.14, 0.0)
	torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	torso.material_override = cloak_mat
	_body_pivot.add_child(torso)

	# Heavy butcher's apron front bib contour (barely visible dried-blood charcoal)
	var apron := MeshInstance3D.new()
	var apm := BoxMesh.new()
	apm.size = Vector3(0.16, 0.36, 0.025)
	apron.mesh = apm
	apron.position = Vector3(0.0, 0.16, 0.078)
	apron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	apron.material_override = apron_mat
	_body_pivot.add_child(apron)

	# Draped hunched reaper mantle / cowl collar over narrow gaunt shoulders
	var mantle := MeshInstance3D.new()
	var mm := CylinderMesh.new()
	mm.top_radius = 0.088
	mm.bottom_radius = 0.21
	mm.height = 0.165
	mm.radial_segments = 9
	mantle.mesh = mm
	mantle.scale = Vector3(1.10, 1.0, 0.64)
	mantle.position = Vector3(0.0, 0.36, -0.01)
	mantle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mantle.material_override = cloak_mat
	_body_pivot.add_child(mantle)

	# Angular draped Reaper/Butcher Hood leaning forward over the opponent's shoulder
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 0.415, 0.022)
	_body_pivot.add_child(_head_pivot)

	# Outer peaked draped cowl (tapered cone-like silhouette instead of a round ball)
	var hood_cowl := MeshInstance3D.new()
	var hcm := CylinderMesh.new()
	hcm.top_radius = 0.032
	hcm.bottom_radius = 0.118
	hcm.height = 0.23
	hcm.radial_segments = 7
	hood_cowl.mesh = hcm
	hood_cowl.scale = Vector3(0.92, 1.0, 1.18)
	hood_cowl.position = Vector3(0.0, 0.10, -0.01)
	hood_cowl.rotation = Vector3(deg_to_rad(10.0), 0.0, 0.0)
	hood_cowl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hood_cowl.material_override = hood_mat
	_head_pivot.add_child(hood_cowl)

	# Trailing pointed back-peak of the hood
	var hood_peak := MeshInstance3D.new()
	var hpm := CylinderMesh.new()
	hpm.top_radius = 0.008
	hpm.bottom_radius = 0.068
	hpm.height = 0.15
	hpm.radial_segments = 6
	hood_peak.mesh = hpm
	hood_peak.position = Vector3(0.0, 0.165, -0.072)
	hood_peak.rotation = Vector3(deg_to_rad(-52.0), 0.0, 0.0)
	hood_peak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hood_peak.material_override = hood_mat
	_head_pivot.add_child(hood_peak)

	# Pitch-black shadowed face void recessed inside the cowl
	var face_void := MeshInstance3D.new()
	var fvm := SphereMesh.new()
	fvm.radius = 0.064
	fvm.height = 0.135
	fvm.radial_segments = 8
	fvm.rings = 5
	face_void.mesh = fvm
	face_void.position = Vector3(0.0, 0.078, 0.048)
	face_void.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	face_void.material_override = void_mat
	_head_pivot.add_child(face_void)

	# Whisper-faint ember pinpricks deep inside the dark hood (barely perceptible)
	for sx in [-1.0, 1.0]:
		var glint := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(0.008, 0.003, 0.004)
		glint.mesh = gm
		glint.position = Vector3(sx * 0.020, 0.082, 0.106)
		glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glint.material_override = eye_mat
		_head_pivot.add_child(glint)


func fade_in(shoulder_side: int = 1, lean_in: bool = true, speed: float = 1.15) -> void:
	# shoulder_side: +1 = right shoulder, -1 = left shoulder, 0 = dead center behind opponent
	if shoulder_side > 0:
		_target_pos = RIGHT_SHOULDER_POS
	elif shoulder_side < 0:
		_target_pos = LEFT_SHOULDER_POS
	else:
		_target_pos = CENTER_BEHIND_POS
	if _presence <= 0.02:
		position = _target_pos + Vector3(0.0, -0.025, -0.07)
	_lean_active = lean_in
	_fade_speed = speed
	# Barely-visible smoky shadow (~0.62 Bayer dither density so he always feels half-mist/shadow)
	_target_presence = 0.62
	visible = true


func fade_out(speed: float = 1.35) -> void:
	_lean_active = false
	_fade_speed = speed
	_target_presence = 0.0


func snap_hidden() -> void:
	_target_presence = 0.0
	_presence = 0.0
	_lean_active = false
	_apply_presence(0.0)
	visible = false


func is_present() -> bool:
	return _presence > 0.05 or _target_presence > 0.05


func _apply_presence(val: float) -> void:
	for m in _fade_mats:
		m.set_shader_parameter("fade_amount", val)
	# Eyes fade in slightly later than the cloak silhouette so he feels deeply eerie
	var eye_val := clampf((val - 0.25) / 0.55, 0.0, 0.85)
	for em in _eye_mats:
		em.set_shader_parameter("fade_amount", eye_val)


func _process(delta: float) -> void:
	if not visible and _target_presence <= 0.001:
		return
	_time += delta

	if absf(_presence - _target_presence) > 0.002:
		_presence = move_toward(_presence, _target_presence, delta * _fade_speed)
		_apply_presence(_presence)
		if _presence <= 0.002 and _target_presence <= 0.001:
			_presence = 0.0
			_apply_presence(0.0)
			visible = false
			return

	# Drift smoothly toward shoulder anchor + slow, unsettling ghostly sway
	var drift_offset := Vector3(0.0, sin(_time * 0.95) * 0.012, 0.035 if _lean_active else 0.0)
	var desired_pos := _target_pos + drift_offset
	position = position.lerp(desired_pos, clampf(delta * 2.6, 0.0, 1.0))

	if _body_pivot != null:
		var lean_pitch := deg_to_rad(9.5) if _lean_active else deg_to_rad(3.5)
		var look_yaw := deg_to_rad(-11.0) if _target_pos.x > 0.08 else (deg_to_rad(11.0) if _target_pos.x < -0.08 else 0.0)
		var desired_rot := Vector3(
			lean_pitch + sin(_time * 1.15) * deg_to_rad(1.6),
			look_yaw + sin(_time * 0.55) * deg_to_rad(2.2),
			sin(_time * 0.72) * deg_to_rad(1.4)
		)
		_body_pivot.rotation = _body_pivot.rotation.lerp(desired_rot, clampf(delta * 3.0, 0.0, 1.0))

	if _head_pivot != null:
		var head_pitch := deg_to_rad(12.0) if _lean_active else deg_to_rad(5.0)
		var head_rot := Vector3(
			head_pitch + sin(_time * 1.4 + 0.6) * deg_to_rad(2.0),
			sin(_time * 0.65) * deg_to_rad(3.5),
			deg_to_rad(-4.5 if _target_pos.x > 0.08 else (4.5 if _target_pos.x < -0.08 else 0.0))
		)
		_head_pivot.rotation = _head_pivot.rotation.lerp(head_rot, clampf(delta * 3.5, 0.0, 1.0))
