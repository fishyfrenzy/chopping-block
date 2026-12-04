class_name BloodFX
extends RefCounted

static var _drop_mesh: BoxMesh = null
static var _drop_mat: StandardMaterial3D = null
static var _splatter_mat: StandardMaterial3D = null


static func _ensure_resources() -> void:
	if _drop_mesh == null:
		_drop_mesh = BoxMesh.new()
		_drop_mesh.size = Vector3(0.0075, 0.0075, 0.012)

	if _drop_mat == null:
		_drop_mat = StandardMaterial3D.new()
		_drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_drop_mat.vertex_color_use_as_albedo = true
		_drop_mat.albedo_color = Color.WHITE

	if _splatter_mat == null:
		_splatter_mat = StandardMaterial3D.new()
		_splatter_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_splatter_mat.albedo_color = Color(0.36, 0.015, 0.018, 0.94)
		_splatter_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_splatter_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_splatter_mat.render_priority = -1
		_splatter_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


static func _make_color_ramp() -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([
		Color(0.88, 0.045, 0.04, 1.0),
		Color(0.56, 0.018, 0.02, 1.0),
		Color(0.22, 0.008, 0.01, 1.0),
	])
	return g


static func _make_scale_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.85))
	c.add_point(Vector2(0.25, 1.15))
	c.add_point(Vector2(1.0, 0.25))
	return c


## Spawns an immediate PSX arterial blood spurt at the chop location + 2 heartbeat
## follow-up spurts attached to the severed stump + a fresh blood splatter on the block.
static func spawn_chop_spurt(
	world_parent: Node3D,
	world_pos: Vector3,
	spurt_dir_world: Vector3,
	stump_node: Node3D = null,
	splatter_parent: Node3D = null
) -> void:
	_ensure_resources()
	if world_parent == null or not is_instance_valid(world_parent):
		return

	# 1) Immediate big arterial burst right at the cut site
	var burst := CPUParticles3D.new()
	burst.mesh = _drop_mesh
	burst.material_override = _drop_mat
	burst.one_shot = true
	burst.emitting = true
	burst.amount = 26
	burst.lifetime = 0.62
	burst.explosiveness = 0.86
	burst.randomness = 0.35
	burst.direction = (spurt_dir_world.normalized() + Vector3(0.0, 0.65, 0.0)).normalized()
	burst.spread = 28.0
	burst.gravity = Vector3(0.0, -6.8, 0.0)
	burst.initial_velocity_min = 0.65
	burst.initial_velocity_max = 1.65
	burst.angular_velocity_min = -360.0
	burst.angular_velocity_max = 360.0
	burst.scale_amount_min = 0.65
	burst.scale_amount_max = 1.35
	burst.scale_amount_curve = _make_scale_curve()
	burst.color_ramp = _make_color_ramp()
	world_parent.add_child(burst)
	burst.global_position = world_pos + Vector3(0.0, 0.008, 0.0)

	# Auto-cleanup burst after particles finish
	var cleanup_timer := world_parent.get_tree().create_timer(1.25)
	cleanup_timer.timeout.connect(func():
		if is_instance_valid(burst):
			burst.queue_free()
	)

	# 2) Two rhythmic little heartbeat spurts directly out of the severed stump!
	if stump_node != null and is_instance_valid(stump_node):
		_schedule_stump_pulse(stump_node, 0.24, 9, 0.95)
		_schedule_stump_pulse(stump_node, 0.62, 6, 0.68)

	# 3) Fresh blood splatter soak onto the Chopping Block surface
	if splatter_parent != null and is_instance_valid(splatter_parent):
		_spawn_block_splatter(splatter_parent, world_pos)


static func _schedule_stump_pulse(stump_node: Node3D, delay_sec: float, amount: int, speed: float) -> void:
	var tree := stump_node.get_tree()
	if tree == null:
		return
	var t := tree.create_timer(delay_sec)
	t.timeout.connect(func():
		if not is_instance_valid(stump_node) or not stump_node.is_inside_tree() or not stump_node.visible:
			return
		var pulse := CPUParticles3D.new()
		pulse.mesh = _drop_mesh
		pulse.material_override = _drop_mat
		pulse.one_shot = true
		pulse.emitting = true
		pulse.amount = amount
		pulse.lifetime = 0.48
		pulse.explosiveness = 0.78
		pulse.randomness = 0.3
		# Local -Z points outward along the finger stump; slight +Y arc
		pulse.direction = Vector3(0.0, 0.45, -1.0).normalized()
		pulse.spread = 20.0
		pulse.gravity = Vector3(0.0, -6.5, 0.0)
		pulse.initial_velocity_min = speed * 0.55
		pulse.initial_velocity_max = speed
		pulse.scale_amount_min = 0.45
		pulse.scale_amount_max = 0.95
		pulse.scale_amount_curve = _make_scale_curve()
		pulse.color_ramp = _make_color_ramp()
		stump_node.add_child(pulse)
		pulse.position = Vector3(0.0, 0.002, -0.004)

		var clean := stump_node.get_tree().create_timer(1.0)
		clean.timeout.connect(func():
			if is_instance_valid(pulse):
				pulse.queue_free()
		)
	)


## Spawns a quick random arterial squirt directly from an already-severed finger stump.
static func spawn_ambient_stump_spurt(stump_node: Node3D) -> void:
	_ensure_resources()
	if stump_node == null or not is_instance_valid(stump_node) or not stump_node.is_inside_tree() or not stump_node.visible:
		return
	var pulse := CPUParticles3D.new()
	pulse.mesh = _drop_mesh
	pulse.material_override = _drop_mat
	pulse.one_shot = true
	pulse.emitting = true
	pulse.amount = randi_range(8, 13)
	pulse.lifetime = 0.52
	pulse.explosiveness = 0.82
	pulse.randomness = 0.35
	pulse.direction = Vector3(randf_range(-0.18, 0.18), 0.55, -1.0).normalized()
	pulse.spread = 22.0
	pulse.gravity = Vector3(0.0, -6.5, 0.0)
	pulse.initial_velocity_min = 0.48
	pulse.initial_velocity_max = 1.05
	pulse.scale_amount_min = 0.45
	pulse.scale_amount_max = 0.95
	pulse.scale_amount_curve = _make_scale_curve()
	pulse.color_ramp = _make_color_ramp()
	stump_node.add_child(pulse)
	pulse.position = Vector3(0.0, 0.002, -0.004)

	var clean := stump_node.get_tree().create_timer(1.1)
	clean.timeout.connect(func():
		if is_instance_valid(pulse):
			pulse.queue_free()
	)


static func _spawn_block_splatter(parent: Node3D, world_pos: Vector3) -> void:
	# Keep splatter cleanly within the wooden chopping block top face
	var bx := clampf(world_pos.x + randf_range(-0.012, 0.012), -0.10, 0.18)
	var bz := clampf(world_pos.z + randf_range(-0.012, 0.012), -0.09, 0.13)
	var by := 0.0366 + randf_range(0.0, 0.0004)

	var cluster := Node3D.new()
	parent.add_child(cluster)
	cluster.global_position = Vector3(bx, by, bz)
	cluster.rotation.y = randf_range(0.0, TAU)
	cluster.scale = Vector3(0.15, 1.0, 0.15)

	# Main jagged low-poly blood pool + 5 satellite droplets
	var blobs := [
		{"pos": Vector3.ZERO, "r": randf_range(0.018, 0.026), "sides": 7},
	]
	for i in range(5):
		var ang := randf_range(0.0, TAU)
		var dist := randf_range(0.022, 0.056)
		blobs.append({
			"pos": Vector3(cos(ang) * dist, 0.0, sin(ang) * dist),
			"r": randf_range(0.005, 0.012),
			"sides": 5,
		})

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in blobs:
		var center: Vector3 = b["pos"]
		var r: float = b["r"]
		var sides: int = b["sides"]
		var ring: Array[Vector3] = []
		for s in range(sides):
			var a := (TAU * float(s)) / float(sides)
			var jitter_r := r * randf_range(0.74, 1.24)
			ring.append(center + Vector3(cos(a) * jitter_r, 0.0, sin(a) * jitter_r))
		for s in range(sides):
			st.set_normal(Vector3.UP)
			st.add_vertex(center)
			st.set_normal(Vector3.UP)
			st.add_vertex(ring[s])
			st.set_normal(Vector3.UP)
			st.add_vertex(ring[(s + 1) % sides])

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _splatter_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cluster.add_child(mi)

	var tw := parent.create_tween()
	tw.tween_property(cluster, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
