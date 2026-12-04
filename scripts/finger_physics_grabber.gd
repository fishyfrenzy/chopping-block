class_name FingerPhysicsGrabber
extends Node3D

# 100% Physical Mouse Grab-and-Drag + Real Roll-Off Physics + Modular Magnetic Snap Sockets.
# Supports:
#   - Spring-damper carry with velocity-driven pendulum tilt/swing
#   - Preserved clamped release momentum -> real bounce & roll off desk edges into abyss kill-zone!
#   - Modular socket snapping for: Missing Hand Stumps, Ante Pot Tray (stays physically present!),
#     Mason Jar return, and Thumb Ring equipping (reusable for any future Rings/items).
# Purely visual/physical feel (no SFX). All feel parameters exposed as @export for Inspector tuning.

signal prop_picked_up(prop: GrabbableProp)
signal finger_plucked_from_jar(prop: GrabbableProp)
signal ring_plucked_from_box(prop: GrabbableProp)
signal finger_snapped_to_stump(prop: GrabbableProp, finger_name: String)
signal finger_anted_physically(prop: GrabbableProp)
signal finger_returned_to_jar(prop: GrabbableProp)
signal ring_snapped_to_thumb(prop: GrabbableProp)
signal finger_lost_off_desk(prop: GrabbableProp)
signal ring_lost_off_desk(prop: GrabbableProp)

const SEVERED_FINGER_SCENE := preload("res://scenes/severed_finger_body.tscn")
const LUCKY_RING_MODEL := preload("res://assets/models/lucky_ring.glb")

@export_group("Spring-Damper Carry")
@export var grab_hover_height: float = 0.105
@export var grab_spring_stiffness: float = 210.0
@export var grab_spring_damping: float = 22.0
@export var carry_tilt_strength: float = 0.55
@export var max_carry_tilt_deg: float = 34.0

@export_group("Release Momentum & Roll-Off")
@export var release_velocity_scale: float = 0.88
@export var max_release_speed: float = 2.6
@export var kill_zone_y: float = -0.45

@export_group("Magnetic Snap Radii & Picking")
@export var stump_snap_radius: float = 0.095
@export var ante_snap_radius: float = 0.155
@export var ring_snap_radius: float = 0.108
@export var jar_snap_radius: float = 0.105
@export var prop_pick_radius_px: float = 52.0

var _camera: Camera3D = null
var _subviewport_container: SubViewportContainer = null
var _player_left_hand: HandController = null
var _pot_tray: PotTrayRig = null
var _finger_jar: FingerJarRig = null
var _jewelry_box: JewelryBoxRig = null
var _jar_count_fn: Callable = Callable()

var enabled: bool = false
var ante_drop_enabled: bool = false
var jar_pluck_enabled: bool = false
var ring_pluck_enabled: bool = false
var stump_snap_enabled: bool = false

var _active_props: Array[GrabbableProp] = []
var _grabbed_prop: GrabbableProp = null
var _hovered_prop: GrabbableProp = null
var _carry_target_world: Vector3 = Vector3.ZERO
var _prev_carry_target: Vector3 = Vector3.ZERO
var _carry_vel_smooth: Vector3 = Vector3.ZERO
var _carry_base_yaw: float = 0.0
var _last_window_mouse: Vector2 = Vector2.ZERO
var _time: float = 0.0

# Subtle soft radial socket glows + grounded carry drop shadow
var _socket_halos: Array[Dictionary] = []
var _carry_shadow: MeshInstance3D = null
var _carry_shadow_mat: StandardMaterial3D = null
var _ring_thumb_glowing: bool = false


func _ready() -> void:
	_build_socket_halo_pool()
	_build_carry_shadow()


func setup(
	cam: Camera3D,
	svc: SubViewportContainer,
	left_hand: HandController,
	pot: PotTrayRig,
	jar: FingerJarRig,
	jbox: JewelryBoxRig,
	jar_count_getter: Callable
) -> void:
	_camera = cam
	_subviewport_container = svc
	_player_left_hand = left_hand
	_pot_tray = pot
	_finger_jar = jar
	_jewelry_box = jbox
	_jar_count_fn = jar_count_getter


func is_carrying() -> bool:
	return _grabbed_prop != null and is_instance_valid(_grabbed_prop)


func get_grabbed_prop() -> GrabbableProp:
	return _grabbed_prop if is_carrying() else null


func get_loose_finger_count() -> int:
	var count := 0
	for p in _active_props:
		if is_instance_valid(p) and p.item_type == "finger" and not p.registered_ante:
			count += 1
	return count


func get_loose_ring_count() -> int:
	var count := 0
	for p in _active_props:
		if is_instance_valid(p) and p.item_type == "ring":
			count += 1
	return count


func clear_all_loose_props(keep_registered_ante: bool = false) -> void:
	release_without_throw()
	for i in range(_active_props.size() - 1, -1, -1):
		var p := _active_props[i]
		if not is_instance_valid(p):
			_active_props.remove_at(i)
			continue
		if keep_registered_ante and p.registered_ante:
			continue
		p.queue_free()
		_active_props.remove_at(i)


func release_without_throw() -> void:
	if is_carrying():
		_grabbed_prop.set_grabbed_mode(false)
		_grabbed_prop.set_hover_highlight(false)
	_grabbed_prop = null
	_hide_all_socket_halos()
	_clear_ring_thumb_glow()
	if _carry_shadow != null:
		_carry_shadow.visible = false
	if _player_left_hand != null:
		_player_left_hand.set_ambient_hand_glow(false)
	for p in _active_props:
		if is_instance_valid(p):
			p.set_next_step_glow(false)


func spawn_loose_finger(
	world_pos: Vector3,
	initial_vel: Vector3 = Vector3.ZERO,
	initial_ang_vel: Vector3 = Vector3.ZERO,
	origin_source: String = "chop"
) -> GrabbableProp:
	var prop := SEVERED_FINGER_SCENE.instantiate() as GrabbableProp
	add_child(prop)
	var mats := PSXMaterialHelper.apply_psx_materials(prop, "severed_finger", Color(0.96, 0.90, 0.86, 1.0), 0.0)
	prop.cache_psx_materials(mats)
	prop.item_type = "finger"
	prop.item_id = "severed_finger"
	prop.origin_source = origin_source
	prop.configure_desk_physics(0.16, 0.64)
	prop.global_position = world_pos
	prop.rotation = Vector3(randf_range(-0.25, 0.25), randf_range(0.0, TAU), randf_range(-0.25, 0.25))
	prop.linear_velocity = initial_vel
	prop.angular_velocity = initial_ang_vel
	_active_props.append(prop)
	return prop


func spawn_loose_ring(world_pos: Vector3, ring_id: String = "lucky_ring") -> GrabbableProp:
	var prop := GrabbableProp.new()
	prop.name = "GrabbableRing_" + ring_id
	prop.item_type = "ring"
	prop.item_id = ring_id
	prop.origin_source = "jewelry_box"
	prop.mass = 0.08
	prop.desk_linear_damp = 0.55
	prop.desk_angular_damp = 0.85

	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.019
	cyl.height = 0.016
	cs.shape = cyl
	prop.add_child(cs)

	var vis := LUCKY_RING_MODEL.instantiate() as Node3D
	vis.scale = Vector3.ONE * 1.18
	prop.add_child(vis)

	add_child(prop)
	var mats := PSXMaterialHelper.apply_psx_materials(vis, "lucky_ring", Color.WHITE, 0.0)
	prop.cache_psx_materials(mats)
	prop.configure_desk_physics(0.20, 0.58)
	prop.global_position = world_pos
	_active_props.append(prop)
	return prop


func handle_mouse_motion(window_pos: Vector2) -> void:
	_last_window_mouse = window_pos
	if is_carrying():
		_carry_target_world = _project_mouse_to_carry_plane(window_pos)
		return
	if not enabled:
		_clear_hover_visuals()
		return
	_update_idle_hover(window_pos)


func try_begin_grab(window_pos: Vector2) -> bool:
	_last_window_mouse = window_pos
	if not enabled or is_carrying():
		return false

	# 1. Pick any loose grabbable prop resting on the desk (finger or ring)
	var picked := _pick_loose_prop_under_mouse(window_pos)
	if picked != null:
		_start_carrying_prop(picked, window_pos)
		prop_picked_up.emit(picked)
		return true

	# 2. Pluck a real RigidBody3D finger straight out of the Mason Jar!
	if jar_pluck_enabled and _finger_jar != null and _jar_count_fn.is_valid() and int(_jar_count_fn.call()) > 0:
		if _is_mouse_over_jar(window_pos):
			var spawn_pt := _finger_jar.get_mouth_world_pos() + Vector3(0.0, 0.015, 0.0)
			var prop := spawn_loose_finger(spawn_pt, Vector3.ZERO, Vector3.ZERO, "jar")
			_start_carrying_prop(prop, window_pos)
			finger_plucked_from_jar.emit(prop)
			return true

	# 3. Pluck the Golden Lucky Ring straight out of the open Jewelry Box!
	if ring_pluck_enabled and _jewelry_box != null and _jewelry_box.visible and _jewelry_box.has_lucky_ring() and _jewelry_box.is_open():
		if _is_mouse_over_jewelry_ring(window_pos):
			var ring_pt := _jewelry_box.get_ring_world_pos() + Vector3(0.0, 0.02, 0.0)
			_jewelry_box.set_ring_in_box(false)
			var prop := spawn_loose_ring(ring_pt, "lucky_ring")
			_start_carrying_prop(prop, window_pos)
			ring_plucked_from_box.emit(prop)
			return true

	return false


func try_release_grab(window_pos: Vector2) -> bool:
	_last_window_mouse = window_pos
	if not is_carrying():
		return false

	var prop := _grabbed_prop
	_grabbed_prop = null
	prop.set_grabbed_mode(false)
	prop.set_hover_highlight(false)
	_hide_all_socket_halos()
	_clear_ring_thumb_glow()
	if _carry_shadow != null:
		_carry_shadow.visible = false

	# Check modular magnetic snap sockets ONLY when close!
	var best_socket := _find_closest_matching_socket(prop)
	if not best_socket.is_empty():
		var stype := String(best_socket["type"])
		if stype == "stump":
			_animate_snap_into_stump(prop, String(best_socket["finger_name"]), best_socket["pos"])
			return true
		elif stype == "ring_thumb":
			_animate_snap_into_thumb_ring(prop, best_socket["pos"])
			return true
		elif stype == "jar":
			_animate_return_to_jar(prop, best_socket["pos"])
			return true
		elif stype == "ante_plate":
			_drop_physically_into_ante_tray(prop)
			return true

	# Otherwise: preserve clamped mouse momentum so the finger physically flies, bounces & can roll off the desk!
	var launch_vel := _carry_vel_smooth * release_velocity_scale
	# Keep a mild horizontal + slight downward drop feel, never launching straight into the ceiling
	launch_vel.y = clampf(launch_vel.y, -1.2, 0.65)
	if launch_vel.length() > max_release_speed:
		launch_vel = launch_vel.normalized() * max_release_speed
	prop.linear_velocity = launch_vel
	prop.angular_velocity = Vector3(
		clampf(launch_vel.z * 3.8, -8.0, 8.0),
		randf_range(-2.5, 2.5),
		clampf(-launch_vel.x * 3.8, -8.0, 8.0)
	)
	return true


func _start_carrying_prop(prop: GrabbableProp, window_pos: Vector2) -> void:
	_clear_hover_visuals()
	_grabbed_prop = prop
	prop.set_grabbed_mode(true)
	prop.set_next_step_glow(false)
	prop.set_hover_highlight(true, Color(1.0, 0.90, 0.54))
	_carry_target_world = _project_mouse_to_carry_plane(window_pos)
	_prev_carry_target = _carry_target_world
	_carry_vel_smooth = Vector3.ZERO
	_carry_base_yaw = prop.rotation.y


func _physics_process(delta: float) -> void:
	_time += delta

	# 1. Spring-damper carry on the currently grabbed RigidBody3D prop
	if is_carrying():
		_carry_target_world = _project_mouse_to_carry_plane(_last_window_mouse)
		var raw_vel := (_carry_target_world - _prev_carry_target) / maxf(delta, 0.001)
		_prev_carry_target = _carry_target_world
		_carry_vel_smooth = _carry_vel_smooth.lerp(raw_vel, clampf(delta * 16.0, 0.0, 1.0))

		var disp := _carry_target_world - _grabbed_prop.global_position
		var accel := disp * grab_spring_stiffness - _grabbed_prop.linear_velocity * grab_spring_damping
		_grabbed_prop.linear_velocity += accel * delta
		if _grabbed_prop.linear_velocity.length() > 4.5:
			_grabbed_prop.linear_velocity = _grabbed_prop.linear_velocity.normalized() * 4.5

		# Subtle weighty tilt/swing from horizontal carry velocity
		var lv := _grabbed_prop.linear_velocity
		var max_tilt := deg_to_rad(max_carry_tilt_deg)
		var target_pitch := clampf(lv.z * carry_tilt_strength, -max_tilt, max_tilt)
		var target_roll := clampf(-lv.x * carry_tilt_strength, -max_tilt, max_tilt)
		var target_basis := Basis.from_euler(Vector3(target_pitch, _carry_base_yaw, target_roll))
		var cur_q := _grabbed_prop.global_transform.basis.get_rotation_quaternion()
		var dst_q := target_basis.get_rotation_quaternion()
		var diff_q := dst_q * cur_q.inverse()
		if diff_q.w < 0.0:
			diff_q = -diff_q
		var axis := diff_q.get_axis()
		var angle := diff_q.get_angle()
		if angle > 0.002 and axis.length_squared() > 0.0001:
			_grabbed_prop.angular_velocity = axis.normalized() * clampf(angle * 14.0, 0.0, 12.0)
		else:
			_grabbed_prop.angular_velocity *= 0.7

		_update_carry_shadow_and_sockets()
	else:
		_update_idle_next_step_glows()

	# 2. Monitor all loose RigidBody3D props: kill-zone roll-off + physical Ante Pot Tray landing!
	for i in range(_active_props.size() - 1, -1, -1):
		var p := _active_props[i]
		if not is_instance_valid(p):
			_active_props.remove_at(i)
			continue
		if p == _grabbed_prop:
			continue

		# Real roll-off comedy: fell off the desk edge into the abyss kill-zone!
		if p.global_position.y < kill_zone_y:
			_active_props.remove_at(i)
			if p.item_type == "finger":
				finger_lost_off_desk.emit(p)
			elif p.item_type == "ring":
				ring_lost_off_desk.emit(p)
			p.queue_free()
			continue

		# Did a tossed/bounced finger physically land & settle inside the Ante Pot Tray?
		if ante_drop_enabled and p.item_type == "finger" and not p.registered_ante and _pot_tray != null:
			if _pot_tray.is_point_in_tray_bounds(p.global_position, -0.004):
				if p.global_position.y < 0.068 and p.linear_velocity.length() < 0.55:
					_register_finger_physically_in_tray(p)


func _drop_physically_into_ante_tray(prop: GrabbableProp) -> void:
	# Gently nudge toward the felt interior so releasing right over the rim cradles cleanly inside the tray
	if _pot_tray != null:
		var center := _pot_tray.get_tray_center_world_pos()
		var to_center := center - prop.global_position
		to_center.y = 0.0
		prop.linear_velocity = to_center * 3.2 + Vector3(0.0, -0.45, 0.0)
		prop.angular_velocity = Vector3(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0), randf_range(-2.0, 2.0))
		_register_finger_physically_in_tray(prop)


func _register_finger_physically_in_tray(prop: GrabbableProp) -> void:
	if prop.registered_ante:
		return
	prop.registered_ante = true
	prop.set_hover_highlight(false)
	# Keep slightly higher damping inside the felt bed so it settles naturally without bouncing out
	prop.linear_damp = 2.2
	prop.angular_damp = 2.8
	if _pot_tray != null:
		_pot_tray.register_physical_finger(prop)
	_active_props.erase(prop)
	finger_anted_physically.emit(prop)


func _animate_snap_into_stump(prop: GrabbableProp, fname: String, stump_world: Vector3) -> void:
	_active_props.erase(prop)
	prop.freeze = true
	prop.collision_layer = 0
	prop.collision_mask = 0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(prop, "global_position", stump_world, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(prop, "scale", Vector3.ONE * 0.72, 0.11)
	tw.chain().tween_callback(func():
		finger_snapped_to_stump.emit(prop, fname)
		if is_instance_valid(prop):
			prop.queue_free()
	)


func _animate_snap_into_thumb_ring(prop: GrabbableProp, thumb_world: Vector3) -> void:
	_active_props.erase(prop)
	prop.freeze = true
	prop.collision_layer = 0
	prop.collision_mask = 0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(prop, "global_position", thumb_world, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(prop, "scale", Vector3.ONE * 0.85, 0.12)
	tw.chain().tween_callback(func():
		ring_snapped_to_thumb.emit(prop)
		if is_instance_valid(prop):
			prop.queue_free()
	)


func _animate_return_to_jar(prop: GrabbableProp, mouth_world: Vector3) -> void:
	_active_props.erase(prop)
	prop.freeze = true
	prop.collision_layer = 0
	prop.collision_mask = 0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(prop, "global_position", mouth_world + Vector3(0.0, -0.02, 0.0), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(prop, "scale", Vector3.ONE * 0.65, 0.14)
	tw.chain().tween_callback(func():
		finger_returned_to_jar.emit(prop)
		if is_instance_valid(prop):
			prop.queue_free()
	)


func _collect_active_sockets_for_item(item_type: String) -> Array[Dictionary]:
	var sockets: Array[Dictionary] = []
	if item_type == "finger":
		# 1. Missing Stumps on Player's Left Hand
		if stump_snap_enabled and _player_left_hand != null:
			for fname in _player_left_hand.get_missing_fingers():
				sockets.append({
					"type": "stump",
					"finger_name": fname,
					"pos": _player_left_hand.get_finger_stump_world_pos(fname),
					"radius": stump_snap_radius,
					"halo_scale": 0.026,
					"color": Color(1.0, 0.50, 0.34),
				})
		# 2. Ante Pot Tray Plate
		if ante_drop_enabled and _pot_tray != null:
			sockets.append({
				"type": "ante_plate",
				"pos": _pot_tray.get_tray_center_world_pos() + Vector3(0.0, 0.025, 0.0),
				"radius": ante_snap_radius,
				"halo_scale": 0.072,
				"color": Color(1.0, 0.84, 0.38),
			})
		# 3. Mason Jar Mouth (return unused finger cleanly)
		if _finger_jar != null and _finger_jar.visible:
			sockets.append({
				"type": "jar",
				"pos": _finger_jar.get_mouth_world_pos(),
				"radius": jar_snap_radius,
				"halo_scale": 0.056,
				"color": Color(0.86, 0.90, 0.62),
			})
	elif item_type == "ring":
		# Modular Ring Socket on Player's Left Hand Thumb!
		if _player_left_hand != null and _player_left_hand.is_finger_attached("Thumb") and not _player_left_hand.has_lucky_ring():
			sockets.append({
				"type": "ring_thumb",
				"pos": _player_left_hand.get_thumb_ring_world_pos(),
				"radius": ring_snap_radius,
				"halo_scale": 0.030,
				"color": Color(1.0, 0.88, 0.38),
			})
	return sockets


func _find_closest_matching_socket(prop: GrabbableProp) -> Dictionary:
	var sockets := _collect_active_sockets_for_item(prop.item_type)
	var ppos := prop.global_position
	var best: Dictionary = {}
	var best_dist := 999.0
	for s in sockets:
		var spos: Vector3 = s["pos"]
		var rad: float = float(s["radius"])
		# Use horizontal-weighted 3D distance so hovering right above a socket snaps effortlessly!
		var diff := ppos - spos
		var dist := Vector3(diff.x, diff.y * 0.55, diff.z).length()
		if dist <= rad and dist < best_dist:
			best_dist = dist
			best = s
	return best


func _update_carry_shadow_and_sockets() -> void:
	if not is_carrying():
		return

	# Grounded drop shadow straight under the carried item for crisp depth perception
	if _carry_shadow != null and _carry_shadow_mat != null:
		var p := _grabbed_prop.global_position
		var over_desk := absf(p.x) <= 0.80 and absf(p.z) <= 0.48
		_carry_shadow.visible = over_desk
		if over_desk:
			var over_block := (p.x >= -0.133 and p.x <= 0.213 and p.z >= -0.108 and p.z <= 0.148)
			var floor_y := 0.038 if over_block else 0.004
			_carry_shadow.global_position = Vector3(p.x, floor_y, p.z)
			var h := clampf((p.y - floor_y) / 0.20, 0.0, 1.0)
			var sc := lerpf(1.0, 0.58, h)
			_carry_shadow.scale = Vector3(sc, 1.0, sc)
			_carry_shadow_mat.albedo_color.a = lerpf(0.62, 0.28, h)

	# Show soft warm glows on compatible sockets (NO hard torus rings!)
	var sockets := _collect_active_sockets_for_item(_grabbed_prop.item_type)
	var closest := _find_closest_matching_socket(_grabbed_prop)
	var pulse := 0.5 + 0.5 * sin(_time * 4.6)

	var ante_hot := (not closest.is_empty() and String(closest["type"]) == "ante_plate")
	var jar_hot := (not closest.is_empty() and String(closest["type"]) == "jar")
	var ring_thumb_hot := (not closest.is_empty() and String(closest["type"]) == "ring_thumb")
	if _pot_tray != null:
		_pot_tray.set_ante_highlight(ante_drop_enabled and _grabbed_prop.item_type == "finger", ante_hot)
	if _finger_jar != null:
		_finger_jar.set_grab_highlight(_grabbed_prop.item_type == "finger", jar_hot)

	# Direct soft golden glow right on the Thumb when carrying a Ring!
	if _grabbed_prop.item_type == "ring" and _player_left_hand != null and _player_left_hand.is_finger_attached("Thumb") and not _player_left_hand.has_lucky_ring():
		var thumb_col := Color(1.0, 0.94, 0.58) if ring_thumb_hot else Color(1.0, 0.84, 0.40)
		_player_left_hand.highlight_finger("Thumb", thumb_col, true)
		_ring_thumb_glowing = true
	else:
		_clear_ring_thumb_glow()

	if _player_left_hand != null:
		_player_left_hand.set_ambient_hand_glow(false)

	for idx in range(_socket_halos.size()):
		var hnode: MeshInstance3D = _socket_halos[idx]["mesh"]
		var hmat: StandardMaterial3D = _socket_halos[idx]["mat"]
		if idx < sockets.size():
			var s := sockets[idx]
			var stype := String(s["type"])
			# Pot Tray & Jar already have dedicated soft radial glow pools; show soft glows on stumps & thumb!
			if stype == "ante_plate" or stype == "jar":
				hnode.visible = false
				continue
			var s_pos: Vector3 = s["pos"]
			var is_hot: bool = (not closest.is_empty() and s_pos.is_equal_approx(closest["pos"] as Vector3))
			var base_diam := 0.115 if stype == "ring_thumb" else 0.088
			var sc := base_diam * ((1.22 + pulse * 0.12) if is_hot else (0.92 + pulse * 0.10))
			hnode.visible = true
			hnode.global_position = s_pos + Vector3(0.0, 0.008, 0.0)
			hnode.scale = Vector3.ONE * sc
			var col: Color = Color(1.0, 0.94, 0.56) if is_hot else (s["color"] as Color)
			var alpha := (0.58 + pulse * 0.14) if is_hot else (0.28 + pulse * 0.12)
			hmat.albedo_color = Color(col.r, col.g, col.b, alpha)
		else:
			hnode.visible = false


func _update_idle_next_step_glows() -> void:
	if not enabled:
		for p in _active_props:
			if is_instance_valid(p):
				p.set_next_step_glow(false)
		if _player_left_hand != null:
			_player_left_hand.set_ambient_hand_glow(false)
		return

	var loose_fingers := get_loose_finger_count()
	var has_jar := _jar_count_fn.is_valid() and int(_jar_count_fn.call()) > 0
	var need_reattach := stump_snap_enabled and not ante_drop_enabled and _player_left_hand != null and _player_left_hand.get_missing_count() > 0

	# Soft warm glow on any loose un-anted finger sitting on the chopping block or desk!
	for p in _active_props:
		if not is_instance_valid(p):
			continue
		if p.item_type == "finger" and not p.registered_ante and not p.in_jar:
			p.set_next_step_glow(ante_drop_enabled or need_reattach, Color(1.0, 0.84, 0.44))
		elif p.item_type == "ring":
			p.set_next_step_glow(true, Color(1.0, 0.88, 0.44))
		else:
			p.set_next_step_glow(false)

	# During ANTE with no loose fingers yet: gently glow Left Hand (click to chop!) & Jar (if it has fingers)
	if _player_left_hand != null:
		var glow_hand_to_chop := ante_drop_enabled and loose_fingers == 0 and _player_left_hand.get_attached_count() > 0
		_player_left_hand.set_ambient_hand_glow(glow_hand_to_chop, Color(1.0, 0.74, 0.36))

	# Gently glow Pot Tray whenever a loose finger or jar finger is ready to be dropped into Ante
	if _pot_tray != null:
		_pot_tray.set_ante_highlight(ante_drop_enabled and (loose_fingers > 0 or has_jar), false)

	# Gently glow Mason Jar when you can pluck a finger for Ante or Reattach
	if _finger_jar != null:
		var want_jar_cue := jar_pluck_enabled and has_jar and ((ante_drop_enabled and loose_fingers == 0) or need_reattach)
		var jar_hover := jar_pluck_enabled and has_jar and _is_mouse_over_jar(_last_window_mouse)
		_finger_jar.set_grab_highlight(want_jar_cue or jar_hover, jar_hover)


func _clear_ring_thumb_glow() -> void:
	if _ring_thumb_glowing and _player_left_hand != null:
		_player_left_hand.clear_finger_highlight()
	_ring_thumb_glowing = false


func _update_idle_hover(window_pos: Vector2) -> void:
	var picked := _pick_loose_prop_under_mouse(window_pos)
	if picked != _hovered_prop:
		if _hovered_prop != null and is_instance_valid(_hovered_prop):
			_hovered_prop.set_hover_highlight(false)
		_hovered_prop = picked
		if _hovered_prop != null:
			_hovered_prop.set_hover_highlight(true, Color(1.0, 0.90, 0.54))

	if _jewelry_box != null and ring_pluck_enabled and _jewelry_box.has_lucky_ring() and _jewelry_box.is_open():
		_jewelry_box.set_ring_hovered(_is_mouse_over_jewelry_ring(window_pos))


func _clear_hover_visuals() -> void:
	if _hovered_prop != null and is_instance_valid(_hovered_prop):
		_hovered_prop.set_hover_highlight(false)
	_hovered_prop = null
	if _finger_jar != null:
		_finger_jar.set_grab_highlight(false, false)
	if _pot_tray != null:
		_pot_tray.set_ante_highlight(false, false)


func _window_to_sv(window_pos: Vector2) -> Dictionary:
	if _subviewport_container == null or _camera == null:
		return {"valid": false}
	var sv := _subviewport_container.get_child(0) as SubViewport
	if sv == null or _subviewport_container.size.x <= 0.0 or _subviewport_container.size.y <= 0.0:
		return {"valid": false}
	var lp := window_pos - _subviewport_container.global_position
	var sv_pos := Vector2(
		lp.x * (float(sv.size.x) / _subviewport_container.size.x),
		lp.y * (float(sv.size.y) / _subviewport_container.size.y)
	)
	return {"valid": true, "pos": sv_pos, "size": Vector2(sv.size)}


func _project_mouse_to_carry_plane(window_pos: Vector2) -> Vector3:
	var sv_info := _window_to_sv(window_pos)
	if not sv_info["valid"]:
		return Vector3(0.0, grab_hover_height, 0.05)
	var sv_pos: Vector2 = sv_info["pos"]
	var ray_origin := _camera.project_ray_origin(sv_pos)
	var ray_dir := _camera.project_ray_normal(sv_pos)
	# Project onto tabletop height (y = 0.025) so the carried prop's drop shadow & snap footprint
	# land 1:1 where the player points (Pot Tray, Thumb, Stumps, Jar), then lift straight to grab_hover_height!
	var desk_plane := Plane(Vector3.UP, 0.025)
	var hit: Variant = desk_plane.intersects_ray(ray_origin, ray_dir)
	if hit is Vector3:
		var pt := hit as Vector3
		# Allow dragging freely PAST the desk edges (no invisible walls!) with generous room to fumble/toss!
		pt.x = clampf(pt.x, -1.15, 1.15)
		pt.y = grab_hover_height
		pt.z = clampf(pt.z, -0.68, 0.78)
		return pt
	return Vector3(0.0, grab_hover_height, 0.05)


func _pick_loose_prop_under_mouse(window_pos: Vector2) -> GrabbableProp:
	var sv_info := _window_to_sv(window_pos)
	if not sv_info["valid"]:
		return null
	var sv_pos: Vector2 = sv_info["pos"]
	var sv_size: Vector2 = sv_info["size"]
	# Scale pick radius cleanly from 1280px reference to SubViewport size
	var pick_r := prop_pick_radius_px * (sv_size.x / 1280.0)
	var best: GrabbableProp = null
	var best_d := pick_r
	for p in _active_props:
		if not is_instance_valid(p) or p.registered_ante or p.in_jar:
			continue
		if _camera.is_position_behind(p.global_position):
			continue
		var sp := _camera.unproject_position(p.global_position)
		var d := sv_pos.distance_to(sp)
		if d < best_d:
			best_d = d
			best = p
	return best


func _is_mouse_over_jar(window_pos: Vector2) -> bool:
	if _finger_jar == null or not _finger_jar.visible:
		return false
	var sv_info := _window_to_sv(window_pos)
	if not sv_info["valid"]:
		return false
	var sv_pos: Vector2 = sv_info["pos"]
	var sv_size: Vector2 = sv_info["size"]
	var center_w := _finger_jar.global_position + Vector3(0.0, 0.11, 0.0)
	if _camera.is_position_behind(center_w):
		return false
	return sv_pos.distance_to(_camera.unproject_position(center_w)) <= sv_size.y * 0.21


func _is_mouse_over_jewelry_ring(window_pos: Vector2) -> bool:
	if _jewelry_box == null or not _jewelry_box.visible or not _jewelry_box.has_lucky_ring() or not _jewelry_box.is_open():
		return false
	var sv_info := _window_to_sv(window_pos)
	if not sv_info["valid"]:
		return false
	var sv_pos: Vector2 = sv_info["pos"]
	var sv_size: Vector2 = sv_info["size"]
	var rw := _jewelry_box.get_ring_world_pos()
	if _camera.is_position_behind(rw):
		return false
	return sv_pos.distance_to(_camera.unproject_position(rw)) <= sv_size.y * 0.16


func _build_socket_halo_pool() -> void:
	var soft_tex := GrabbableProp.get_shared_soft_glow_texture()
	for i in range(6):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.no_depth_test = false
		mat.albedo_texture = soft_tex
		mat.albedo_color = Color(1.0, 0.85, 0.42, 0.0)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED

		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1.0, 1.0)
		mi.mesh = qm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_socket_halos.append({"mesh": mi, "mat": mat})


func _hide_all_socket_halos() -> void:
	for h in _socket_halos:
		(h["mesh"] as MeshInstance3D).visible = false


func _build_carry_shadow() -> void:
	_carry_shadow_mat = StandardMaterial3D.new()
	_carry_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_carry_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_carry_shadow_mat.albedo_color = Color(0.01, 0.008, 0.006, 0.50)
	_carry_shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_carry_shadow = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.026
	cm.bottom_radius = 0.026
	cm.height = 0.0012
	cm.radial_segments = 12
	_carry_shadow.mesh = cm
	_carry_shadow.material_override = _carry_shadow_mat
	_carry_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_carry_shadow.visible = false
	add_child(_carry_shadow)
