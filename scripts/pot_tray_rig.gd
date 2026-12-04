class_name PotTrayRig
extends Node3D

const SEVERED_FINGER_MODEL := preload("res://assets/models/severed_finger.glb")
const DESK_TEX_PATH := "res://assets/textures/desk_albedo.png"

# Inner felt bed bounds (keeps all severed fingers cleanly inside the wooden rails)
const TRAY_W := 0.168
const TRAY_D := 0.216
const WALL_H := 0.026
const WALL_T := 0.014
const FLOOR_Y := 0.011

var tray_body: Node3D
var fingers_container: Node3D
var player_grab_socket: Marker3D
var enemy_grab_socket: Marker3D
var contact_shadow: MeshInstance3D

var _shadow_mat: StandardMaterial3D
var _pot_fingers: Array[Node3D] = []
var _physical_pot_fingers: Array[RigidBody3D] = []
var _active_tweens: Array[Tween] = []
var _ante_glow_root: Node3D = null
var _ante_glow_mat: StandardMaterial3D = null
var _ante_glow_light: OmniLight3D = null
var _ante_highlight_active: bool = false
var _ante_highlight_strong: bool = false
var _time: float = 0.0


func _ready() -> void:
	_build_tray_visuals()
	_build_tray_colliders()
	_build_ante_glow_frame()


func _process(delta: float) -> void:
	_time += delta
	if contact_shadow != null and tray_body != null and _shadow_mat != null:
		# Keep shadow grounded on desk while tracking horizontal slide & fading out when lifted
		contact_shadow.position.x = tray_body.position.x
		contact_shadow.position.z = tray_body.position.z
		contact_shadow.rotation.y = tray_body.rotation.y
		var lift := clampf(tray_body.position.y / 0.12, 0.0, 1.0)
		_shadow_mat.albedo_color.a = lerpf(0.62, 0.0, lift)

	if _ante_glow_root != null and _ante_glow_mat != null:
		_ante_glow_root.visible = _ante_highlight_active
		if _ante_highlight_active:
			var pulse := 0.5 + 0.5 * sin(_time * (5.2 if _ante_highlight_strong else 2.8))
			var col := Color(1.0, 0.90, 0.48) if _ante_highlight_strong else Color(1.0, 0.76, 0.36)
			var alpha := (0.48 + pulse * 0.18) if _ante_highlight_strong else (0.18 + pulse * 0.12)
			_ante_glow_mat.albedo_color = Color(col.r, col.g, col.b, alpha)
			if _ante_glow_light != null:
				_ante_glow_light.light_color = col
				_ante_glow_light.light_energy = (0.85 + pulse * 0.30) if _ante_highlight_strong else (0.28 + pulse * 0.16)
		elif _ante_glow_light != null:
			_ante_glow_light.light_energy = 0.0


func _build_tray_visuals() -> void:
	# Grounded contact shadow on the desk plane (sibling of tray_body so it never floats)
	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.albedo_color = Color(0.015, 0.01, 0.008, 0.62)
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	contact_shadow = MeshInstance3D.new()
	var sh_mesh := BoxMesh.new()
	sh_mesh.size = Vector3(TRAY_W + 0.014, 0.0012, TRAY_D + 0.014)
	contact_shadow.mesh = sh_mesh
	contact_shadow.material_override = _shadow_mat
	contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact_shadow.position = Vector3(0.0, -0.0028, 0.0)
	add_child(contact_shadow)

	# Movable tray assembly
	tray_body = Node3D.new()
	tray_body.name = "TrayBody"
	add_child(tray_body)

	var pot_atlas := PSXMaterialHelper.try_load_user_texture("pot_tray")
	var desk_tex: Texture2D = null
	if pot_atlas == null and ResourceLoader.exists(DESK_TEX_PATH):
		desk_tex = load(DESK_TEX_PATH) as Texture2D

	var wood_mat: Material
	var trim_mat: Material
	var felt_mat: Material
	var stain_mat: Material
	var brass_mat: Material

	if pot_atlas != null:
		wood_mat = _make_pot_atlas_mat(pot_atlas, Vector4(0.60, 0.03, 0.97, 0.62), Color.WHITE, 0.86, 0.04)
		trim_mat = _make_pot_atlas_mat(pot_atlas, Vector4(0.60, 0.03, 0.97, 0.62), Color(1.08, 1.04, 0.98, 1.0), 0.80, 0.04)
		felt_mat = _make_pot_atlas_mat(pot_atlas, Vector4(0.03, 0.03, 0.56, 0.62), Color.WHITE, 0.96, 0.0)
		stain_mat = _make_pot_atlas_mat(pot_atlas, Vector4(0.03, 0.03, 0.56, 0.62), Color(0.75, 0.72, 0.72, 1.0), 0.92, 0.0)
		brass_mat = _make_pot_atlas_mat(pot_atlas, Vector4(0.03, 0.66, 0.97, 0.97), Color.WHITE, 0.44, 0.62)
	else:
		var w_std := StandardMaterial3D.new()
		w_std.albedo_color = Color(0.56, 0.40, 0.30, 1.0)
		if desk_tex != null:
			w_std.albedo_texture = desk_tex
			w_std.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		w_std.roughness = 0.86
		w_std.metallic = 0.04
		wood_mat = w_std

		var t_std := StandardMaterial3D.new()
		t_std.albedo_color = Color(0.68, 0.50, 0.37, 1.0)
		if desk_tex != null:
			t_std.albedo_texture = desk_tex
			t_std.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		t_std.roughness = 0.80
		trim_mat = t_std

		var f_std := StandardMaterial3D.new()
		f_std.albedo_color = Color(0.27, 0.052, 0.058, 1.0)
		f_std.roughness = 0.96
		f_std.metallic = 0.0
		felt_mat = f_std

		var s_std := StandardMaterial3D.new()
		s_std.albedo_color = Color(0.16, 0.028, 0.032, 1.0)
		s_std.roughness = 0.92
		stain_mat = s_std

		var b_std := StandardMaterial3D.new()
		b_std.albedo_color = Color(0.66, 0.53, 0.28, 1.0)
		b_std.metallic = 0.62
		b_std.roughness = 0.44
		brass_mat = b_std

	# Solid wood bottom slab
	_add_box(tray_body, Vector3(TRAY_W, 0.009, TRAY_D), Vector3(0.0, 0.0045, 0.0), wood_mat)

	# 4 raised wooden perimeter rails
	var rail_y := 0.005 + WALL_H * 0.5
	var inner_d := TRAY_D - WALL_T * 2.0
	_add_box(tray_body, Vector3(TRAY_W, WALL_H, WALL_T), Vector3(0.0, rail_y, (TRAY_D - WALL_T) * 0.5), wood_mat)
	_add_box(tray_body, Vector3(TRAY_W, WALL_H, WALL_T), Vector3(0.0, rail_y, -(TRAY_D - WALL_T) * 0.5), wood_mat)
	_add_box(tray_body, Vector3(WALL_T, WALL_H, inner_d), Vector3((TRAY_W - WALL_T) * 0.5, rail_y, 0.0), wood_mat)
	_add_box(tray_body, Vector3(WALL_T, WALL_H, inner_d), Vector3(-(TRAY_W - WALL_T) * 0.5, rail_y, 0.0), wood_mat)

	# Subtle beveled lighter top lip highlights so the tray catches the overhead spotlight cleanly
	var lip_y := 0.005 + WALL_H + 0.0012
	_add_box(tray_body, Vector3(TRAY_W - 0.004, 0.0024, WALL_T - 0.004), Vector3(0.0, lip_y, (TRAY_D - WALL_T) * 0.5), trim_mat)
	_add_box(tray_body, Vector3(TRAY_W - 0.004, 0.0024, WALL_T - 0.004), Vector3(0.0, lip_y, -(TRAY_D - WALL_T) * 0.5), trim_mat)
	_add_box(tray_body, Vector3(WALL_T - 0.004, 0.0024, inner_d + 0.004), Vector3((TRAY_W - WALL_T) * 0.5, lip_y, 0.0), trim_mat)
	_add_box(tray_body, Vector3(WALL_T - 0.004, 0.0024, inner_d + 0.004), Vector3(-(TRAY_W - WALL_T) * 0.5, lip_y, 0.0), trim_mat)

	# Oxblood felt liner bed + darker worn center patch (high contrast for pale severed fingers!)
	var felt_w := TRAY_W - WALL_T * 2.0 + 0.002
	var felt_d := TRAY_D - WALL_T * 2.0 + 0.002
	_add_box(tray_body, Vector3(felt_w, 0.003, felt_d), Vector3(0.0, 0.0095, 0.0), felt_mat)
	_add_box(tray_body, Vector3(felt_w * 0.78, 0.0012, felt_d * 0.78), Vector3(0.004, 0.0112, -0.005), stain_mat)

	# 4 antique brass corner brackets
	var cx := TRAY_W * 0.5 - 0.006
	var cz := TRAY_D * 0.5 - 0.006
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_add_box(
				tray_body,
				Vector3(0.020, WALL_H + 0.004, 0.020),
				Vector3(sx * cx, rail_y + 0.0005, sz * cz),
				brass_mat
			)

	# Container for all severed fingers currently in the pot
	fingers_container = Node3D.new()
	fingers_container.name = "PotFingers"
	tray_body.add_child(fingers_container)

	# Grab sockets for Player Right Hand (dump into Jar) & Enemy Right Hand (steal & dump)
	player_grab_socket = Marker3D.new()
	player_grab_socket.name = "PlayerGrabSocket"
	player_grab_socket.position = Vector3(0.142, 0.042, 0.058)
	player_grab_socket.rotation = Vector3(deg_to_rad(-8.0), deg_to_rad(56.0), deg_to_rad(-14.0))
	tray_body.add_child(player_grab_socket)

	enemy_grab_socket = Marker3D.new()
	enemy_grab_socket.name = "EnemyGrabSocket"
	enemy_grab_socket.position = Vector3(0.0, 0.040, -0.182)
	enemy_grab_socket.rotation = Vector3(deg_to_rad(-6.0), PI, 0.0)
	tray_body.add_child(enemy_grab_socket)


func _make_pot_atlas_mat(tex: Texture2D, uv_rect: Vector4, tint: Color, rough: float, metal: float) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/psx_surface.gdshader")
	sm.set_shader_parameter("albedo_color", tint)
	sm.set_shader_parameter("use_texture", true)
	sm.set_shader_parameter("albedo_texture", tex)
	sm.set_shader_parameter("uv_rect", uv_rect)
	sm.set_shader_parameter("roughness_value", rough)
	sm.set_shader_parameter("metallic_value", metal)
	sm.set_shader_parameter("jitter_strength", 0.0)
	return sm


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_tray_colliders() -> void:
	if tray_body == null:
		return
	var sb := StaticBody3D.new()
	sb.name = "TrayCollider"
	tray_body.add_child(sb)

	# Thick felt floor slab (top at y = 0.011) so dropped RigidBody3D fingers never tunnel!
	_add_collider_box(sb, Vector3(TRAY_W, 0.060, TRAY_D), Vector3(0.0, -0.019, 0.0))

	# 4 perimeter rails (slightly beveled inward wall thickness so dropped fingers stay cleanly cradled)
	var rail_y := 0.005 + WALL_H * 0.5
	var inner_d := TRAY_D - WALL_T * 2.0
	_add_collider_box(sb, Vector3(TRAY_W, WALL_H + 0.004, WALL_T), Vector3(0.0, rail_y, (TRAY_D - WALL_T) * 0.5))
	_add_collider_box(sb, Vector3(TRAY_W, WALL_H + 0.004, WALL_T), Vector3(0.0, rail_y, -(TRAY_D - WALL_T) * 0.5))
	_add_collider_box(sb, Vector3(WALL_T, WALL_H + 0.004, inner_d), Vector3((TRAY_W - WALL_T) * 0.5, rail_y, 0.0))
	_add_collider_box(sb, Vector3(WALL_T, WALL_H + 0.004, inner_d), Vector3(-(TRAY_W - WALL_T) * 0.5, rail_y, 0.0))


func _add_collider_box(parent: StaticBody3D, sz: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	cs.position = pos
	parent.add_child(cs)


func _build_ante_glow_frame() -> void:
	if tray_body == null:
		return
	_ante_glow_root = Node3D.new()
	_ante_glow_root.name = "AnteSoftGlow"
	_ante_glow_root.visible = false
	tray_body.add_child(_ante_glow_root)

	_ante_glow_mat = StandardMaterial3D.new()
	_ante_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ante_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ante_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ante_glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_ante_glow_mat.albedo_texture = GrabbableProp.get_shared_soft_glow_texture()
	_ante_glow_mat.albedo_color = Color(1.0, 0.80, 0.38, 0.30)
	_ante_glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var pool := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(TRAY_W * 1.15, TRAY_D * 1.15)
	pool.mesh = qm
	pool.material_override = _ante_glow_mat
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.rotation.x = -PI * 0.5
	pool.position = Vector3(0.0, FLOOR_Y + 0.004, 0.0)
	_ante_glow_root.add_child(pool)

	_ante_glow_light = OmniLight3D.new()
	_ante_glow_light.position = Vector3(0.0, 0.068, 0.0)
	_ante_glow_light.light_color = Color(1.0, 0.82, 0.40)
	_ante_glow_light.light_energy = 0.0
	_ante_glow_light.omni_range = 0.32
	_ante_glow_light.shadow_enabled = false
	_ante_glow_root.add_child(_ante_glow_light)


func set_ante_highlight(active: bool, strong: bool = false) -> void:
	_ante_highlight_active = active
	_ante_highlight_strong = strong


func is_point_in_tray_bounds(world_pos: Vector3, margin: float = 0.012) -> bool:
	if tray_body == null:
		return false
	var lp := tray_body.to_local(world_pos)
	var half_w := (TRAY_W - WALL_T) * 0.5 + margin
	var half_d := (TRAY_D - WALL_T) * 0.5 + margin
	return absf(lp.x) <= half_w and absf(lp.z) <= half_d and lp.y >= -0.015 and lp.y <= 0.14


func register_physical_finger(body: RigidBody3D) -> bool:
	if body == null or not is_instance_valid(body):
		return false
	if _physical_pot_fingers.has(body):
		return false
	_physical_pot_fingers.append(body)
	return true


func get_finger_count() -> int:
	var alive := 0
	for n in _pot_fingers:
		if is_instance_valid(n):
			alive += 1
	for b in _physical_pot_fingers:
		if is_instance_valid(b):
			alive += 1
	return alive


func get_tray_center_world_pos() -> Vector3:
	if tray_body != null:
		return tray_body.to_global(Vector3(0.0, 0.022, 0.0))
	return global_position + Vector3(0.0, 0.022, 0.0)


func add_finger_from_world(from_world: Vector3) -> void:
	var inst := SEVERED_FINGER_MODEL.instantiate() as Node3D
	fingers_container.add_child(inst)
	PSXMaterialHelper.apply_psx_materials(inst, "severed_finger", Color(0.95, 0.89, 0.85, 1.0), 0.0)
	inst.scale = Vector3.ONE * 0.94

	var start_local := fingers_container.to_local(from_world)
	inst.position = start_local
	inst.rotation = Vector3(randf_range(-0.4, 0.4), randf_range(0.0, TAU), randf_range(-0.3, 0.3))

	var idx := get_finger_count()
	_pot_fingers.append(inst)

	# Neat natural scatter safely inside the felt bed (stacks slightly if > 5 fingers in the pot)
	var slots: Array[Vector2] = [
		Vector2(-0.024, -0.044),
		Vector2(0.022, -0.012),
		Vector2(-0.018, 0.036),
		Vector2(0.024, 0.048),
		Vector2(0.002, -0.056),
		Vector2(-0.020, 0.004),
	]
	var base_xy: Vector2 = slots[idx % slots.size()]
	var stack_layer: int = idx / slots.size()
	var target_local := Vector3(
		clampf(base_xy.x + randf_range(-0.010, 0.010), -0.040, 0.040),
		FLOOR_Y + 0.011 + float(stack_layer) * 0.016,
		clampf(base_xy.y + randf_range(-0.010, 0.010), -0.058, 0.058)
	)
	var target_rot := Vector3(
		randf_range(-0.08, 0.08),
		randf_range(-0.65, 0.65) + (PI * 0.5 if (idx % 2 == 0) else 0.25),
		randf_range(-0.08, 0.08)
	)

	var mid_local := start_local.lerp(target_local, 0.5) + Vector3(0.0, 0.135, 0.0)
	var tw := create_tween()
	tw.tween_property(inst, "position", mid_local, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(inst, "rotation", target_rot, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(inst, "position", target_local, 0.14).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_active_tweens.append(tw)


func clear_fingers() -> void:
	for tw in _active_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_active_tweens.clear()
	for n in _pot_fingers:
		if is_instance_valid(n):
			n.queue_free()
	_pot_fingers.clear()
	for b in _physical_pot_fingers:
		if is_instance_valid(b):
			b.queue_free()
	_physical_pot_fingers.clear()
	if fingers_container != null:
		for ch in fingers_container.get_children():
			if is_instance_valid(ch):
				ch.queue_free()


func reset_instant() -> void:
	clear_fingers()
	set_ante_highlight(false, false)
	if tray_body != null:
		tray_body.position = Vector3.ZERO
		tray_body.rotation = Vector3.ZERO


func _collect_all_fingers_for_dump() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n in _pot_fingers:
		if is_instance_valid(n):
			out.append(n)
	_pot_fingers.clear()

	# Freeze & reparent physical RigidBody3D ante fingers cleanly into the moving tray for pouring!
	for b in _physical_pot_fingers:
		if is_instance_valid(b):
			b.freeze = true
			b.collision_layer = 0
			b.collision_mask = 0
			var wxf := b.global_transform
			if b.get_parent() != null:
				b.get_parent().remove_child(b)
			fingers_container.add_child(b)
			b.global_transform = wxf
			out.append(b)
	_physical_pot_fingers.clear()
	return out


func play_dump_into_jar(jar: FingerJarRig, carrier_hand: HandController, on_finger_dropped: Callable) -> void:
	var fingers_to_dump := _collect_all_fingers_for_dump()
	if fingers_to_dump.is_empty():
		return

	# 1. Player Right Hand reaches over and grips the right wooden rim of the Pot Tray
	carrier_hand.set_pose(HandController.Pose.GRAB_PIN)
	carrier_hand.attach_to_socket(player_grab_socket)
	await get_tree().create_timer(0.24).timeout

	# 2. Lift the Pot Tray up right beside the physical glass mouth of the Finger Jar
	var jar_rim := jar.global_position + Vector3(0.0, 0.235, 0.0)
	var lift_local := to_local(jar_rim + Vector3(0.112, 0.066, 0.0))
	var lift_tw := create_tween()
	lift_tw.set_parallel(true)
	lift_tw.tween_property(tray_body, "position", lift_local, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	lift_tw.tween_property(tray_body, "rotation", Vector3(0.0, -rotation.y, deg_to_rad(14.0)), 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await lift_tw.finished

	# 3. Tilt the tray sharply toward the Jar (+Z roll pours toward -X!)
	var tilt_tw := create_tween()
	tilt_tw.tween_property(tray_body, "rotation:z", deg_to_rad(68.0), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await tilt_tw.finished

	# 4. Pour every severed finger straight down out of the tilted tray into the Finger Jar!
	var world_root := get_parent()
	for i in range(fingers_to_dump.size()):
		var f := fingers_to_dump[i]
		if not is_instance_valid(f):
			continue
		var start_w := f.global_transform
		f.get_parent().remove_child(f)
		world_root.add_child(f)
		f.global_transform = start_w

		var pour_target := jar_rim + Vector3(randf_range(-0.014, 0.014), -0.02, randf_range(-0.014, 0.014))
		var ptw := create_tween()
		ptw.tween_property(f, "global_position", pour_target, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		ptw.parallel().tween_property(f, "rotation", f.rotation + Vector3(1.8, 2.4, 2.8), 0.16)
		ptw.parallel().tween_property(f, "scale", Vector3.ONE * 0.72, 0.16)
		ptw.tween_callback(func():
			if is_instance_valid(f):
				f.queue_free()
			jar.drop_finger(0.0)
			if on_finger_dropped.is_valid():
				on_finger_dropped.call()
		)
		await get_tree().create_timer(0.13).timeout

	await get_tree().create_timer(0.24).timeout

	# 5. Level the empty tray and set it cleanly back on the desk
	var return_tw := create_tween()
	return_tw.set_parallel(true)
	return_tw.tween_property(tray_body, "position", Vector3.ZERO, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	return_tw.tween_property(tray_body, "rotation", Vector3.ZERO, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await return_tw.finished

	carrier_hand.detach_from_socket()
	carrier_hand.return_to_home()
	carrier_hand.set_pose(HandController.Pose.IDLE)
	await get_tree().create_timer(0.18).timeout


func play_enemy_steal_and_dump(enemy_hand: HandController, on_dump_start: Callable) -> void:
	var fingers_to_dump := _collect_all_fingers_for_dump()

	# 1. Enemy reaches across and grips the back rim of the Pot Tray
	enemy_hand.set_pose(HandController.Pose.GRAB_PIN)
	enemy_hand.attach_to_socket(enemy_grab_socket)
	await get_tree().create_timer(0.26).timeout

	# 2. Drag the loaded Pot Tray across the desk toward the Enemy's dark side
	var drag_tw := create_tween()
	drag_tw.set_parallel(true)
	drag_tw.tween_property(tray_body, "position", Vector3(-0.02, 0.010, -0.35), 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	drag_tw.tween_property(tray_body, "rotation", Vector3(0.0, deg_to_rad(-10.0), 0.0), 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await drag_tw.finished

	# 3. Lift and tilt the tray backward (-X pitch tilts +Y toward -Z / Enemy!) to dump all fingers
	var dump_tw := create_tween()
	dump_tw.set_parallel(true)
	dump_tw.tween_property(tray_body, "position", Vector3(-0.02, 0.095, -0.38), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	dump_tw.tween_property(tray_body, "rotation", Vector3(deg_to_rad(-66.0), deg_to_rad(-10.0), 0.0), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await dump_tw.finished

	if on_dump_start.is_valid():
		on_dump_start.call(fingers_to_dump.size())

	var world_root := get_parent()
	for i in range(fingers_to_dump.size()):
		var f := fingers_to_dump[i]
		if not is_instance_valid(f):
			continue
		var start_w := f.global_transform
		f.get_parent().remove_child(f)
		world_root.add_child(f)
		f.global_transform = start_w

		var fall_target := start_w.origin + Vector3(randf_range(-0.08, 0.08), -0.18, -0.28 + randf_range(-0.06, 0.04))
		var ftw := create_tween()
		ftw.tween_property(f, "global_position", fall_target, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		ftw.parallel().tween_property(f, "rotation", f.rotation + Vector3(-2.6, randf_range(-3.0, 3.0), 1.8), 0.26)
		ftw.tween_callback(f.queue_free)
		await get_tree().create_timer(0.08).timeout

	await get_tree().create_timer(0.24).timeout

	# 4. Lower and shove the empty Pot Tray back into its spot next to the Chopping Block
	var lower_tw := create_tween()
	lower_tw.set_parallel(true)
	lower_tw.tween_property(tray_body, "position", Vector3(-0.01, 0.004, -0.34), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	lower_tw.tween_property(tray_body, "rotation", Vector3.ZERO, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await lower_tw.finished

	var slide_tw := create_tween()
	slide_tw.tween_property(tray_body, "position", Vector3.ZERO, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await slide_tw.finished

	enemy_hand.detach_from_socket()
	enemy_hand.return_to_home()
	enemy_hand.set_pose(HandController.Pose.IDLE)
	await get_tree().create_timer(0.16).timeout
