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


func _ready() -> void:
	continuous_cd = true
	spawn_time = Time.get_ticks_msec() * 0.001


func _process(delta: float) -> void:
	_glow_time += delta
	if _materials.is_empty():
		return
	var want_next := _next_step_active and not registered_ante and not in_jar and not is_grabbed
	var pulse := 0.5 + 0.5 * sin(_glow_time * 3.8)
	if _hover_active:
		PSXMaterialHelper.set_flash(_materials, _hover_color, 0.34 + pulse * 0.08)
	elif want_next:
		PSXMaterialHelper.set_flash(_materials, _next_step_color, 0.14 + pulse * 0.14)
	else:
		PSXMaterialHelper.set_flash(_materials, Color.WHITE, 0.0)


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
