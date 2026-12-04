class_name GrabbableProp
extends RigidBody3D

# Modular physical prop driven by FingerPhysicsGrabber (used for loose severed fingers
# and reusable for Rings or future tabletop items). Enforces continuous_cd so fast tosses
# never tunnel through the desk, while allowing real bounce/roll off desk edges.

@export var item_type: String = "finger"
@export var item_id: String = "severed_finger"
@export var desk_linear_damp: float = 0.42
@export var desk_angular_damp: float = 0.62
@export var carry_linear_damp: float = 0.0
@export var carry_angular_damp: float = 2.4

var is_grabbed: bool = false
var in_jar: bool = false
var registered_ante: bool = false
var origin_source: String = "desk"
var spawn_time: float = 0.0

var _materials: Array[ShaderMaterial] = []
var _hover_active: bool = false
var _hover_color: Color = Color(1.0, 0.88, 0.50)
var _next_step_active: bool = false
var _next_step_color: Color = Color(1.0, 0.82, 0.42)
var _glow_time: float = 0.0
var _glow_aura: MeshInstance3D = null
var _glow_aura_mat: StandardMaterial3D = null

static var _shared_soft_glow_tex: ImageTexture = null


func _ready() -> void:
	continuous_cd = true
	spawn_time = Time.get_ticks_msec() * 0.001
	_build_soft_glow_aura()


static func get_shared_soft_glow_texture() -> ImageTexture:
	if _shared_soft_glow_tex == null:
		var sz := 64
		var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		var half := float(sz - 1) * 0.5
		for y in range(sz):
			for x in range(sz):
				var dx := (float(x) - half) / half
				var dy := (float(y) - half) / half
				var r := sqrt(dx * dx + dy * dy)
				var falloff := pow(clampf(1.0 - r, 0.0, 1.0), 2.4)
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, falloff))
		_shared_soft_glow_tex = ImageTexture.create_from_image(img)
	return _shared_soft_glow_tex


func _build_soft_glow_aura() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.115, 0.115)
	_glow_aura_mat = StandardMaterial3D.new()
	_glow_aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_aura_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_glow_aura_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_glow_aura_mat.no_depth_test = false
	_glow_aura_mat.albedo_texture = get_shared_soft_glow_texture()
	_glow_aura_mat.albedo_color = Color(1.0, 0.84, 0.44, 0.0)

	_glow_aura = MeshInstance3D.new()
	_glow_aura.name = "SoftGlowAura"
	_glow_aura.mesh = quad
	_glow_aura.material_override = _glow_aura_mat
	_glow_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow_aura.visible = false
	add_child(_glow_aura)


func _process(delta: float) -> void:
	_glow_time += delta
	var want_next := _next_step_active and not registered_ante and not in_jar and not is_grabbed
	var pulse := 0.5 + 0.5 * sin(_glow_time * 3.8)

	if not _materials.is_empty():
		if _hover_active:
			PSXMaterialHelper.set_flash(_materials, _hover_color, 0.34 + pulse * 0.08)
		elif want_next:
			PSXMaterialHelper.set_flash(_materials, _next_step_color, 0.14 + pulse * 0.14)
		else:
			PSXMaterialHelper.set_flash(_materials, Color.WHITE, 0.0)

	if _glow_aura != null and _glow_aura_mat != null:
		var show_aura := (_hover_active and not is_grabbed) or want_next
		_glow_aura.visible = show_aura
		if show_aura:
			var col := _hover_color if _hover_active else _next_step_color
			var alpha := (0.44 + pulse * 0.12) if _hover_active else (0.24 + pulse * 0.14)
			var sc := (1.14 + pulse * 0.08) if _hover_active else (0.94 + pulse * 0.10)
			_glow_aura.scale = Vector3.ONE * sc
			_glow_aura_mat.albedo_color = Color(col.r, col.g, col.b, alpha)


func configure_desk_physics(bounce_val: float = 0.16, friction_val: float = 0.64) -> void:
	in_jar = false
	continuous_cd = true
	can_sleep = true
	freeze = false
	gravity_scale = 1.0
	linear_damp = desk_linear_damp
	angular_damp = desk_angular_damp
	var pmat := PhysicsMaterial.new()
	pmat.bounce = bounce_val
	pmat.friction = friction_val
	physics_material_override = pmat


func set_grabbed_mode(grabbed: bool) -> void:
	is_grabbed = grabbed
	continuous_cd = true
	if grabbed:
		in_jar = false
		freeze = false
		sleeping = false
		can_sleep = false
		gravity_scale = 0.0
		linear_damp = carry_linear_damp
		angular_damp = carry_angular_damp
	else:
		can_sleep = true
		gravity_scale = 1.0
		linear_damp = desk_linear_damp
		angular_damp = desk_angular_damp


func cache_psx_materials(mats: Array[ShaderMaterial]) -> void:
	_materials = mats


func set_hover_highlight(active: bool, col: Color = Color(1.0, 0.86, 0.46)) -> void:
	_hover_active = active
	_hover_color = col
	if not active and not _next_step_active and not _materials.is_empty():
		PSXMaterialHelper.set_flash(_materials, Color.WHITE, 0.0)


func set_next_step_glow(active: bool, col: Color = Color(1.0, 0.82, 0.42)) -> void:
	_next_step_active = active
	_next_step_color = col
	if not active and not _hover_active and not _materials.is_empty():
		PSXMaterialHelper.set_flash(_materials, Color.WHITE, 0.0)
