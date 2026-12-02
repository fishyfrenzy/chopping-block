class_name PSXMaterialHelper
extends RefCounted

const SURFACE_SHADER_PATH := "res://shaders/psx_surface.gdshader"
const GLASS_SHADER_PATH := "res://shaders/psx_glass.gdshader"
const TEXTURE_DIR := "res://assets/textures/"

static var _surface_shader: Shader = null
static var _glass_shader: Shader = null


static func _get_surface_shader() -> Shader:
	if _surface_shader == null:
		_surface_shader = load(SURFACE_SHADER_PATH)
	return _surface_shader


static func _get_glass_shader() -> Shader:
	if _glass_shader == null:
		_glass_shader = load(GLASS_SHADER_PATH)
	return _glass_shader


static func try_load_user_texture(texture_key: String, fallback_key: String = "") -> Texture2D:
	var primary_path := "%s%s_albedo.png" % [TEXTURE_DIR, texture_key]
	if ResourceLoader.exists(primary_path):
		var tex := load(primary_path)
		if tex is Texture2D:
			return tex
	if fallback_key != "":
		var fb_path := "%s%s_albedo.png" % [TEXTURE_DIR, fallback_key]
		if ResourceLoader.exists(fb_path):
			var tex2 := load(fb_path)
			if tex2 is Texture2D:
				return tex2
	return null


static func apply_psx_materials(
	root: Node,
	texture_key: String,
	tint: Color = Color.WHITE,
	jitter_strength: float = 0.55,
	fallback_texture_key: String = "",
	glass_node_names: PackedStringArray = PackedStringArray()
) -> Array[ShaderMaterial]:
	var created: Array[ShaderMaterial] = []
	var user_tex := try_load_user_texture(texture_key, fallback_texture_key)
	_apply_recursive(root, user_tex, tint, jitter_strength, glass_node_names, created)
	return created


static func _apply_recursive(
	node: Node,
	user_tex: Texture2D,
	tint: Color,
	jitter_strength: float,
	glass_node_names: PackedStringArray,
	created: Array[ShaderMaterial]
) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var is_glass := glass_node_names.has(mi.name)
			var surf_count := mi.mesh.get_surface_count()
			for s in range(surf_count):
				var orig_mat := mi.get_active_material(s)
				var smat := ShaderMaterial.new()

				if is_glass:
					smat.shader = _get_glass_shader()
					smat.set_shader_parameter("jitter_strength", jitter_strength * 0.8)
					if user_tex != null:
						smat.set_shader_parameter("albedo_texture", user_tex)
						smat.set_shader_parameter("use_texture", true)
				else:
					smat.shader = _get_surface_shader()
					var base_col := Color(0.8, 0.8, 0.8, 1.0)
					var rough := 0.85
					var metal := 0.0
					var em_col := Color.BLACK
					var em_energy := 0.0

					if orig_mat is BaseMaterial3D:
						var bm := orig_mat as BaseMaterial3D
						base_col = bm.albedo_color
						rough = bm.roughness
						metal = bm.metallic
						if bm.emission_enabled:
							em_col = bm.emission
							em_energy = bm.emission_energy_multiplier

					# If user supplied a ChatGPT texture, keep albedo near white * tint so texture colors shine!
					if user_tex != null:
						smat.set_shader_parameter("albedo_texture", user_tex)
						smat.set_shader_parameter("use_texture", true)
						smat.set_shader_parameter("albedo_color", tint)
					else:
						smat.set_shader_parameter("albedo_color", base_col * tint)

					smat.set_shader_parameter("roughness_value", rough)
					smat.set_shader_parameter("metallic_value", metal)
					smat.set_shader_parameter("emission_color", Vector3(em_col.r, em_col.g, em_col.b))
					smat.set_shader_parameter("emission_energy", em_energy)
					smat.set_shader_parameter("jitter_strength", jitter_strength)

				mi.set_surface_override_material(s, smat)
				created.append(smat)

	for child in node.get_children():
		_apply_recursive(child, user_tex, tint, jitter_strength, glass_node_names, created)


static func set_flash(materials: Array[ShaderMaterial], color: Color, amount: float) -> void:
	for smat in materials:
		if smat != null:
			smat.set_shader_parameter("flash_color", Vector3(color.r, color.g, color.b))
			smat.set_shader_parameter("flash_amount", clampf(amount, 0.0, 1.0))


static func set_jitter_recursive(node: Node, strength: float) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var sm := mi.get_surface_override_material(s) as ShaderMaterial
				if sm != null:
					sm.set_shader_parameter("jitter_strength", strength)
	for ch in node.get_children():
		set_jitter_recursive(ch, strength)
