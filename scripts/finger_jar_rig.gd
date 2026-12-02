class_name FingerJarRig
extends Node3D

const SEVERED_FINGER_SCENE := preload("res://scenes/severed_finger_body.tscn")

@onready var jar_model: Node3D = $JarModel
@onready var collider_body: StaticBody3D = $JarCollider
@onready var drop_point: Marker3D = $DropPoint
@onready var fingers_container: Node3D = $DroppedFingers

var _jar_fingers: Array[RigidBody3D] = []
var _drop_serial: int = 0


func _ready() -> void:
	PSXMaterialHelper.apply_psx_materials(
		jar_model,
		"finger_jar",
		Color.WHITE,
		0.0,
		"",
		PackedStringArray(["Jar_Glass"])
	)
	_build_grounded_base_visuals()
	_build_hollow_jar_collider()


func _build_grounded_base_visuals() -> void:
	# Soft dark contact shadow disks resting cleanly on the desk plane right below the jar & lid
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

	var lid_shadow := MeshInstance3D.new()
	var lid_cyl := CylinderMesh.new()
	lid_cyl.top_radius = 0.075
	lid_cyl.bottom_radius = 0.075
	lid_cyl.height = 0.0012
	lid_cyl.radial_segments = 16
	lid_shadow.mesh = lid_cyl
	lid_shadow.material_override = shadow_mat
	lid_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lid_shadow.position = Vector3(0.165, -0.0032, 0.035)
	add_child(lid_shadow)

	# Subtle thick glass foot rim at the bottom of the jar so the base never looks sunk into the desk
	var rim_mat := StandardMaterial3D.new()
	rim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	rim_mat.albedo_color = Color(0.58, 0.68, 0.66, 0.52)
	rim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rim_mat.roughness = 0.25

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
	_jar_fingers.append(body)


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
