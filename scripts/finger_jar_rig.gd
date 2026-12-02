class_name FingerJarRig
extends Node3D

const SEVERED_FINGER_SCENE := preload("res://scenes/severed_finger_body.tscn")

@onready var jar_model: Node3D = $JarModel
@onready var collider_body: StaticBody3D = $JarCollider
@onready var drop_point: Marker3D = $DropPoint
@onready var fingers_container: Node3D = $DroppedFingers

var _jar_fingers: Array[RigidBody3D] = []


func _ready() -> void:
	PSXMaterialHelper.apply_psx_materials(
		jar_model,
		"finger_jar",
		Color.WHITE,
		0.45,
		"",
		PackedStringArray(["Jar_Glass"])
	)
	_build_hollow_jar_collider()


func _build_hollow_jar_collider() -> void:
	# Floor disc so dropped fingers rest solidly inside the jar bottom
	var floor_shape := CollisionShape3D.new()
	var floor_cyl := CylinderShape3D.new()
	floor_cyl.radius = 0.082
	floor_cyl.height = 0.022
	floor_shape.shape = floor_cyl
	floor_shape.position = Vector3(0.0, 0.008, 0.0)
	collider_body.add_child(floor_shape)

	# 12-sided thick invisible wall ring around the jar interior (radius ~0.072m)
	var sides := 12
	var wall_radius := 0.078
	var wall_height := 0.215
	var wall_thickness := 0.024
	var wall_width := 0.048

	for i in range(sides):
		var ang := (TAU * float(i)) / float(sides)
		var wall := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(wall_thickness, wall_height, wall_width)
		wall.shape = box
		wall.position = Vector3(cos(ang) * wall_radius, wall_height * 0.5 + 0.01, sin(ang) * wall_radius)
		wall.rotation = Vector3(0.0, -ang, 0.0)
		collider_body.add_child(wall)

	# Subtle angled guide funnel at mouth rim so fast fingers never bounce out sideways
	var mouth_radius := 0.072
	for i in range(sides):
		var ang := (TAU * float(i)) / float(sides)
		var rim := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.016, 0.055, 0.044)
		rim.shape = box
		rim.position = Vector3(cos(ang) * mouth_radius, 0.228, sin(ang) * mouth_radius)
		rim.rotation = Vector3(0.0, -ang, deg_to_rad(-18.0))
		collider_body.add_child(rim)


func drop_finger(delay_sec: float = 0.0) -> void:
	if delay_sec > 0.0:
		await get_tree().create_timer(delay_sec).timeout
	if not is_inside_tree():
		return

	var body := SEVERED_FINGER_SCENE.instantiate() as RigidBody3D
	fingers_container.add_child(body)

	# Apply PSX surface material + optional ChatGPT texture
	PSXMaterialHelper.apply_psx_materials(body, "severed_finger", Color(0.95, 0.90, 0.86, 1.0), 0.5)

	# Spawn just above the open jar mouth with lively random tumble
	var jitter_x := randf_range(-0.022, 0.022)
	var jitter_z := randf_range(-0.022, 0.022)
	body.global_position = drop_point.global_position + Vector3(jitter_x, randf_range(0.0, 0.04), jitter_z)
	body.rotation = Vector3(
		randf_range(0.0, TAU),
		randf_range(0.0, TAU),
		randf_range(0.0, TAU)
	)

	# Give a crisp downward drop + spin so it clatters into the glass
	body.linear_velocity = Vector3(randf_range(-0.06, 0.06), -0.55, randf_range(-0.06, 0.06))
	body.angular_velocity = Vector3(
		randf_range(-9.0, 9.0),
		randf_range(-9.0, 9.0),
		randf_range(-9.0, 9.0)
	)
	_jar_fingers.append(body)


func pop_one_finger() -> bool:
	# Clean any freed refs first
	_jar_fingers = _jar_fingers.filter(func(b): return is_instance_valid(b))
	if _jar_fingers.is_empty():
		return false

	# Pop the topmost finger out of the jar cleanly
	var top_idx := 0
	var best_y := -999.0
	for i in range(_jar_fingers.size()):
		if _jar_fingers[i].global_position.y > best_y:
			best_y = _jar_fingers[i].global_position.y
			top_idx = i

	var body := _jar_fingers[top_idx]
	_jar_fingers.remove_at(top_idx)

	# Brief crisp pop-out upward animation before freeing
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
