class_name FingerJarRig
extends Node3D

const SEVERED_FINGER_SCENE := preload("res://scenes/severed_finger_body.tscn")

@onready var jar_model: Node3D = $JarModel
@onready var collider_body: StaticBody3D = $JarCollider
@onready var drop_point: Marker3D = $DropPoint
@onready var fingers_container: Node3D = $DroppedFingers

var _jar_fingers: Array[RigidBody3D] = []
var _drop_serial: int = 0
var _mouth_glow: MeshInstance3D = null
var _mouth_glow_mat: StandardMaterial3D = null
var _mouth_light: OmniLight3D = null
var _jar_hl_active: bool = false
var _jar_hl_strong: bool = false
var _time: float = 0.0


func _ready() -> void:
	PSXMaterialHelper.apply_psx_materials(
		jar_model,
		"finger_jar",
		Color.WHITE,
		0.0,
		"",
		PackedStringArray(["Jar_Glass"])
	)
	# Hide the detached metal lid — the Ante Pot Tray now sits in the space beside the Chopping Block
	var lid_node := jar_model.find_child("Jar_Lid", true, false) as Node3D
	if lid_node != null:
		lid_node.visible = false
	_build_grounded_base_visuals()
	_build_hollow_jar_collider()
	_build_mouth_highlight_glow()


func _process(delta: float) -> void:
	_time += delta
	if _mouth_glow != null and _mouth_glow_mat != null:
		_mouth_glow.visible = _jar_hl_active
		if _jar_hl_active:
			var pulse := 0.5 + 0.5 * sin(_time * (5.2 if _jar_hl_strong else 2.8))
			var col := Color(1.0, 0.90, 0.50) if _jar_hl_strong else Color(0.98, 0.80, 0.42)
			var alpha := (0.48 + pulse * 0.16) if _jar_hl_strong else (0.20 + pulse * 0.12)
			var sc := (1.18 + pulse * 0.10) if _jar_hl_strong else (0.94 + pulse * 0.08)
			_mouth_glow.scale = Vector3.ONE * sc
			_mouth_glow_mat.albedo_color = Color(col.r, col.g, col.b, alpha)
			if _mouth_light != null:
				_mouth_light.light_color = col
				_mouth_light.light_energy = (0.75 + pulse * 0.25) if _jar_hl_strong else (0.25 + pulse * 0.14)
		elif _mouth_light != null:
			_mouth_light.light_energy = 0.0


func _build_mouth_highlight_glow() -> void:
	_mouth_glow_mat = StandardMaterial3D.new()
	_mouth_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mouth_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mouth_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mouth_glow_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mouth_glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mouth_glow_mat.albedo_texture = GrabbableProp.get_shared_soft_glow_texture()
	_mouth_glow_mat.albedo_color = Color(1.0, 0.84, 0.44, 0.0)

	_mouth_glow = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.18, 0.18)
	_mouth_glow.mesh = qm
	_mouth_glow.material_override = _mouth_glow_mat
	_mouth_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mouth_glow.position = Vector3(0.0, 0.165, 0.0)
	_mouth_glow.visible = false
	add_child(_mouth_glow)

	_mouth_light = OmniLight3D.new()
	_mouth_light.position = Vector3(0.0, 0.18, 0.0)
	_mouth_light.light_color = Color(1.0, 0.84, 0.44)
	_mouth_light.light_energy = 0.0
	_mouth_light.omni_range = 0.28
	_mouth_light.shadow_enabled = false
	add_child(_mouth_light)


func set_grab_highlight(active: bool, strong: bool = false) -> void:
	_jar_hl_active = active
	_jar_hl_strong = strong


func get_mouth_world_pos() -> Vector3:
	if drop_point != null:
		return drop_point.global_position
	return global_position + Vector3(0.0, 0.23, 0.0)


func _build_grounded_base_visuals() -> void:
	# Soft dark contact shadow disk resting cleanly on the desk plane right below the jar
	var shadow_mat := StandardMaterial3D.new()
	shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mat.albedo_color = Color(0.015, 0.01, 0.008, 0.62)
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var jar_shadow := MeshInstance3D.new()
	var jar_cyl := CylinderMesh.new()
	jar_cyl.top_radius = 0.088
	jar_cyl.bottom_radius = 0.088
	jar_cyl.height = 0.0012
	jar_cyl.radial_segments = 16
	jar_shadow.mesh = jar_cyl
	jar_shadow.material_override = shadow_mat
	jar_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jar_shadow.position = Vector3(0.0, -0.0032, 0.0)
	add_child(jar_shadow)

	# Subtle thick dirty antique Mason jar foot rim at the bottom so the base sits grounded on the desk
	var rim_mat := StandardMaterial3D.new()
	rim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	rim_mat.albedo_color = Color(0.40, 0.44, 0.30, 0.62)
	rim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rim_mat.roughness = 0.46

	var base_ring := MeshInstance3D.new()
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 0.079
	ring_mesh.bottom_radius = 0.074
	ring_mesh.height = 0.009
	ring_mesh.radial_segments = 12
	base_ring.mesh = ring_mesh
	base_ring.material_override = rim_mat
	base_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	base_ring.position = Vector3(0.0, 0.0045, 0.0)
	add_child(base_ring)


func _build_hollow_jar_collider() -> void:
	# Thick solid floor slab at the bottom of the jar
	var floor_shape := CollisionShape3D.new()
	var floor_cyl := CylinderShape3D.new()
	floor_cyl.radius = 0.092
	floor_cyl.height = 0.04
	floor_shape.shape = floor_cyl
	floor_shape.position = Vector3(0.0, -0.004, 0.0)
	collider_body.add_child(floor_shape)

	# 12 thick outward wall slabs forming a watertight interior radius of ~0.064m
	var sides := 12
	var inner_r := 0.064
	var wall_thickness := 0.048
	var wall_center_r := inner_r + wall_thickness * 0.5
	var wall_height := 0.23
	var wall_width := 0.056

	for i in range(sides):
		var ang := (TAU * float(i)) / float(sides)
		var wall := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(wall_thickness, wall_height, wall_width)
		wall.shape = box
		wall.position = Vector3(cos(ang) * wall_center_r, wall_height * 0.5 + 0.008, sin(ang) * wall_center_r)
		wall.rotation = Vector3(0.0, -ang, 0.0)
		collider_body.add_child(wall)

	# Upper funnel guide at mouth so falling fingers drop cleanly into the center
	for i in range(sides):
		var ang := (TAU * float(i)) / float(sides)
		var rim := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.026, 0.08, 0.052)
		rim.shape = box
		rim.position = Vector3(cos(ang) * 0.072, 0.255, sin(ang) * 0.072)
		rim.rotation = Vector3(0.0, -ang, deg_to_rad(-16.0))
		collider_body.add_child(rim)


func _physics_process(_delta: float) -> void:
	# Endpoint-aware containment clamp: guarantees NEITHER tip NOR severed base of any finger
	# can EVER poke through the glass walls or floor!
	var half_len := 0.036
	var inner_glass_r := 0.062
	var min_floor_y := 0.017

	for i in range(_jar_fingers.size() - 1, -1, -1):
		var b := _jar_fingers[i]
		if not is_instance_valid(b):
			_jar_fingers.remove_at(i)
			continue
		if b.freeze:
			continue

		if b.linear_velocity.length() > 1.75:
			b.linear_velocity = b.linear_velocity.normalized() * 1.75
		if b.angular_velocity.length() > 10.0:
			b.angular_velocity = b.angular_velocity.normalized() * 10.0

		var local_p := to_local(b.global_position)
		var local_z_axis := (global_basis.inverse() * b.global_basis.z).normalized()
		var clamped := false

		if local_p.y < 0.175:
			b.set_meta("entered_jar", true)

		# Check BOTH ends of the finger capsule so tips never poke through the glass wall or floor
		var allowed_r := inner_glass_r if local_p.y < 0.205 else 0.056
		for end_sign: float in [-1.0, 1.0]:
			var ep: Vector3 = local_p + local_z_axis * (half_len * end_sign)
			var h := Vector2(ep.x, ep.z)
			if h.length() > allowed_r:
				var push := h.normalized() * (h.length() - allowed_r)
				local_p.x -= push.x
				local_p.z -= push.y
				clamped = true
				# Damp outward horizontal velocity
				var lv := global_basis.inverse() * b.linear_velocity
				var rdir := h.normalized()
				var outward := lv.x * rdir.x + lv.z * rdir.y
				if outward > 0.0:
					lv.x -= rdir.x * outward * 1.15
					lv.z -= rdir.y * outward * 1.15
					b.linear_velocity = global_basis * lv

			ep = local_p + local_z_axis * (half_len * end_sign)
			if ep.y < min_floor_y:
				local_p.y += (min_floor_y - ep.y)
				clamped = true
				if b.linear_velocity.y < 0.0:
					b.linear_velocity.y *= -0.1

		if b.has_meta("entered_jar") and local_p.y > 0.175:
			local_p.y = 0.175
			clamped = true
			if b.linear_velocity.y > 0.0:
				b.linear_velocity.y = -0.05

		if clamped:
			b.global_position = to_global(local_p)


func drop_finger(delay_sec: float = 0.0) -> void:
	if delay_sec > 0.0:
		await get_tree().create_timer(delay_sec).timeout
	if not is_inside_tree():
		return

	var body := SEVERED_FINGER_SCENE.instantiate() as RigidBody3D
	fingers_container.add_child(body)
	PSXMaterialHelper.apply_psx_materials(body, "severed_finger", Color(0.96, 0.92, 0.88, 1.0), 0.0)

	_drop_serial += 1
	var ang := float(_drop_serial) * 2.39996
	var rad := 0.012
	body.global_position = drop_point.global_position + Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
	body.rotation = Vector3(
		randf_range(0.15, 0.9),
		randf_range(0.0, TAU),
		randf_range(-0.4, 0.4)
	)
	body.linear_velocity = Vector3(randf_range(-0.02, 0.02), -0.45, randf_range(-0.02, 0.02))
	body.angular_velocity = Vector3(
		randf_range(-4.5, 4.5),
		randf_range(-4.5, 4.5),
		randf_range(-4.5, 4.5)
	)
	if body is GrabbableProp:
		(body as GrabbableProp).in_jar = true
	_jar_fingers.append(body)


func pop_one_finger_instant() -> bool:
	_jar_fingers = _jar_fingers.filter(func(b): return is_instance_valid(b))
	if _jar_fingers.is_empty():
		return false
	var top_idx := 0
	var best_y := -999.0
	for i in range(_jar_fingers.size()):
		if _jar_fingers[i].global_position.y > best_y:
			best_y = _jar_fingers[i].global_position.y
			top_idx = i
	var body := _jar_fingers[top_idx]
	_jar_fingers.remove_at(top_idx)
	body.queue_free()
	return true


func pop_one_finger() -> bool:
	_jar_fingers = _jar_fingers.filter(func(b): return is_instance_valid(b))
	if _jar_fingers.is_empty():
		return false

	var top_idx := 0
	var best_y := -999.0
	for i in range(_jar_fingers.size()):
		if _jar_fingers[i].global_position.y > best_y:
			best_y = _jar_fingers[i].global_position.y
			top_idx = i

	var body := _jar_fingers[top_idx]
	_jar_fingers.remove_at(top_idx)

	body.freeze = true
	body.collision_layer = 0
	body.collision_mask = 0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(body, "global_position", drop_point.global_position + Vector3(0.06, 0.14, 0.08), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(body, "scale", Vector3.ONE * 0.05, 0.18)
	tw.chain().tween_callback(body.queue_free)
	return true


func get_visual_finger_count() -> int:
	_jar_fingers = _jar_fingers.filter(func(b): return is_instance_valid(b))
	return _jar_fingers.size()


func clear_jar() -> void:
	for b in _jar_fingers:
		if is_instance_valid(b):
			b.queue_free()
	_jar_fingers.clear()
