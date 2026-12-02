class_name LampSway
extends Node3D

const VOLUMETRIC_SHADER := preload("res://shaders/psx_volumetric_beam.gdshader")

@export var ambient_sway_deg: float = 1.4
@export var sway_speed: float = 0.8

var _time: float = 0.0
var _vel_x: float = 0.0
var _vel_z: float = 0.0
var _ang_x: float = 0.0
var _ang_z: float = 0.0


func _ready() -> void:
	PSXMaterialHelper.apply_psx_materials(self, "overhead_lamp", Color.WHITE, 0.42)
	_disable_self_shadows(self)
	_build_volumetric_light_cone()


func _disable_self_shadows(node: Node) -> void:
	# Prevent Bulb / WireCage / Shade from casting a floating self-shadow artifact onto the desk
	if node is GeometryInstance3D:
		var gi := node as GeometryInstance3D
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in node.get_children():
		_disable_self_shadows(ch)


var _beam_mat: ShaderMaterial = null


func set_beam_alpha(alpha: float) -> void:
	if _beam_mat != null:
		_beam_mat.set_shader_parameter("beam_color", Color(1.0, 0.84, 0.54, clampf(alpha, 0.0, 0.8)))


func _build_volumetric_light_cone() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var sides := 24
	var y_top := -0.785
	var y_bot := -1.62
	var r_top := 0.205
	var r_bot := 0.92

	for i in range(sides):
		var a0 := (TAU * float(i)) / float(sides)
		var a1 := (TAU * float(i + 1)) / float(sides)
		var u0 := float(i) / float(sides)
		var u1 := float(i + 1) / float(sides)

		var t0 := Vector3(cos(a0) * r_top, y_top, sin(a0) * r_top)
		var t1 := Vector3(cos(a1) * r_top, y_top, sin(a1) * r_top)
		var b0 := Vector3(cos(a0) * r_bot, y_bot, sin(a0) * r_bot)
		var b1 := Vector3(cos(a1) * r_bot, y_bot, sin(a1) * r_bot)

		var n0 := Vector3(cos(a0), 0.35, sin(a0)).normalized()
		var n1 := Vector3(cos(a1), 0.35, sin(a1)).normalized()

		st.set_normal(n0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(t0)
		st.set_normal(n0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(b0)
		st.set_normal(n1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)

		st.set_normal(n0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(t0)
		st.set_normal(n1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
		st.set_normal(n1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(t1)

	var beam_mi := MeshInstance3D.new()
	beam_mi.name = "VolumetricLightCone"
	beam_mi.mesh = st.commit()
	beam_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = VOLUMETRIC_SHADER
	_beam_mat.set_shader_parameter("beam_color", Color(1.0, 0.84, 0.54, 0.28))
	_beam_mat.set_shader_parameter("edge_softness", 1.35)
	_beam_mat.set_shader_parameter("dust_strength", 0.30)
	beam_mi.material_override = _beam_mat

	add_child(beam_mi)


func add_impulse(strength: float) -> void:
	_vel_z += randf_range(-1.0, 1.0) * strength * 0.32
	_vel_x += randf_range(-1.0, 1.0) * strength * 0.25


func _process(delta: float) -> void:
	_time += delta
	var stiffness := 11.0
	var damping := 2.4
	_vel_x += (-stiffness * _ang_x - damping * _vel_x) * delta
	_vel_z += (-stiffness * _ang_z - damping * _vel_z) * delta
	_ang_x += _vel_x * delta
	_ang_z += _vel_z * delta

	var base_z := sin(_time * sway_speed) * deg_to_rad(ambient_sway_deg)
	var base_x := cos(_time * sway_speed * 0.72) * deg_to_rad(ambient_sway_deg * 0.55)
	rotation = Vector3(base_x + _ang_x, 0.0, base_z + _ang_z)
