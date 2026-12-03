class_name JewelryBoxRig
extends Node3D

const BOX_MODEL := preload("res://assets/models/jewelry_box.glb")
const RING_MODEL := preload("res://assets/models/lucky_ring.glb")

var box_root: Node3D
var lid_node: Node3D
var ring_holder: Node3D
var ring_visual: Node3D
var ring_glow: OmniLight3D

var _ring_materials: Array[ShaderMaterial] = []
var _has_lucky_ring: bool = true
var _is_open: bool = false
var _is_hovered: bool = false
var _time: float = 0.0
var _lid_tween: Tween
var _stored_item_nodes: Array[Node3D] = []
var _stored_item_ids: Array[String] = []

const RING_SLOT_LOCAL := Vector3(0.0, 0.044, -0.014)
const SHOP_SLOT_OFFSETS: Array[Vector3] = [
	Vector3(-0.042, 0.042, 0.008),
	Vector3(0.042, 0.042, 0.008),
	Vector3(-0.042, 0.042, -0.024),
	Vector3(0.042, 0.042, -0.024),
	Vector3(0.0, 0.042, 0.024),
]


func _ready() -> void:
	_build_visuals()


func _build_visuals() -> void:
	# Soft dark contact shadow resting cleanly on the desk plane
	var shadow_mat := StandardMaterial3D.new()
	shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mat.albedo_color = Color(0.015, 0.01, 0.008, 0.64)
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var shadow := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(0.188, 0.0012, 0.144)
	shadow.mesh = sbox
	shadow.material_override = shadow_mat
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.position = Vector3(0.0, -0.0028, 0.0)
	add_child(shadow)

	# Heirloom Jewelry Box mesh (supports drop-in ChatGPT texture: assets/textures/jewelry_box_albedo.png)
	box_root = BOX_MODEL.instantiate() as Node3D
	add_child(box_root)
	PSXMaterialHelper.apply_psx_materials(box_root, "jewelry_box", Color.WHITE, 0.0)

	lid_node = box_root.find_child("Box_Lid", true, false) as Node3D

	# Ring seated cleanly inside the center velvet cushion slot
	ring_holder = Node3D.new()
	ring_holder.name = "RingSlot"
	ring_holder.position = RING_SLOT_LOCAL
	add_child(ring_holder)

	ring_visual = RING_MODEL.instantiate() as Node3D
	ring_holder.add_child(ring_visual)
	_ring_materials = PSXMaterialHelper.apply_psx_materials(ring_visual, "lucky_ring", Color.WHITE, 0.0)
	# Stand the ring upright in the velvet groove with the gleaming fortune gem facing upward & slightly toward player
	ring_visual.scale = Vector3.ONE * 1.24
	ring_visual.rotation = Vector3(deg_to_rad(14.0), deg_to_rad(18.0), 0.0)

	# Warm golden inner box glow when opened
	ring_glow = OmniLight3D.new()
	ring_glow.position = Vector3(0.0, 0.085, 0.0)
	ring_glow.light_color = Color(1.0, 0.84, 0.42)
	ring_glow.light_energy = 0.0
	ring_glow.omni_range = 0.36
	add_child(ring_glow)


func _process(delta: float) -> void:
	_time += delta
	if ring_visual != null and ring_visual.visible:
		var hover_lift := 0.008 if _is_hovered else 0.0
		var bob := sin(_time * (5.2 if _is_hovered else 2.2)) * (0.0025 if _is_hovered else 0.0008)
		ring_holder.position.y = lerpf(ring_holder.position.y, RING_SLOT_LOCAL.y + hover_lift + bob, clampf(delta * 10.0, 0.0, 1.0))
		var target_rot_y := deg_to_rad(18.0) + (sin(_time * 3.8) * 0.22 if _is_hovered else 0.0)
		ring_visual.rotation.y = lerpf(ring_visual.rotation.y, target_rot_y, clampf(delta * 8.0, 0.0, 1.0))
		var pulse := (0.34 + 0.24 * (0.5 + 0.5 * sin(_time * 8.5))) if _is_hovered else (0.08 + 0.06 * (0.5 + 0.5 * sin(_time * 2.8)))
		PSXMaterialHelper.set_flash(_ring_materials, Color(1.0, 0.86, 0.38), pulse if _is_open else 0.0)

	if ring_glow != null:
		var target_energy := 0.0
		if _is_open:
			target_energy = (0.58 if _is_hovered else 0.34) if _has_lucky_ring else 0.14
		ring_glow.light_energy = lerpf(ring_glow.light_energy, target_energy, clampf(delta * 8.0, 0.0, 1.0))


func open_lid(duration: float = 0.36) -> void:
	_is_open = true
	if lid_node == null:
		return
	if _lid_tween != null and _lid_tween.is_valid():
		_lid_tween.kill()
	_lid_tween = create_tween()
	_lid_tween.tween_property(lid_node, "rotation:x", deg_to_rad(-106.0), duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close_lid(duration: float = 0.30) -> void:
	_is_open = false
	_is_hovered = false
	if lid_node == null:
		return
	if _lid_tween != null and _lid_tween.is_valid():
		_lid_tween.kill()
	_lid_tween = create_tween()
	_lid_tween.tween_property(lid_node, "rotation:x", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)


func snap_lid(open_state: bool) -> void:
	_is_open = open_state
	if _lid_tween != null and _lid_tween.is_valid():
		_lid_tween.kill()
	if lid_node != null:
		lid_node.rotation.x = deg_to_rad(-106.0) if open_state else 0.0


func has_lucky_ring() -> bool:
	return _has_lucky_ring


func is_open() -> bool:
	return _is_open


func set_ring_in_box(present: bool) -> void:
	_has_lucky_ring = present
	if ring_visual != null:
		ring_visual.visible = present
	if not present:
		_is_hovered = false


func set_ring_hovered(hovered: bool) -> void:
	_is_hovered = hovered and _has_lucky_ring and _is_open


func get_ring_world_pos() -> Vector3:
	if ring_holder != null:
		return ring_holder.global_position
	return to_global(RING_SLOT_LOCAL)


func reset_with_lucky_ring(open_now: bool = false) -> void:
	clear_shop_items()
	set_ring_in_box(true)
	_is_hovered = false
	snap_lid(open_now)


func clear_shop_items() -> void:
	for n in _stored_item_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_stored_item_nodes.clear()
	_stored_item_ids.clear()


func get_stored_item_ids() -> Array[String]:
	return _stored_item_ids.duplicate()


func add_shop_item_instant(item_id: String, shape_idx: int, col: Color) -> void:
	var slot_idx := _stored_item_nodes.size() % SHOP_SLOT_OFFSETS.size()
	var item := TrenchCoatMerchantRig.create_trinket_visual(shape_idx, col)
	item.scale = Vector3.ONE * 0.62
	item.position = SHOP_SLOT_OFFSETS[slot_idx] + Vector3(0.0, float(_stored_item_nodes.size() / SHOP_SLOT_OFFSETS.size()) * 0.012, 0.0)
	add_child(item)
	_stored_item_nodes.append(item)
	_stored_item_ids.append(item_id)


func add_shop_item_from_world(item_id: String, shape_idx: int, col: Color, from_world: Vector3) -> void:
	open_lid(0.24)
	var slot_idx := _stored_item_nodes.size() % SHOP_SLOT_OFFSETS.size()
	var local_target := SHOP_SLOT_OFFSETS[slot_idx] + Vector3(0.0, float(_stored_item_nodes.size() / SHOP_SLOT_OFFSETS.size()) * 0.012, 0.0)
	var target_w := to_global(local_target)

	var fly := TrenchCoatMerchantRig.create_trinket_visual(shape_idx, col)
	get_parent().add_child(fly)
	fly.global_position = from_world
	fly.scale = Vector3.ONE * 0.95

	var apex := from_world.lerp(target_w, 0.5) + Vector3(0.0, 0.24, 0.0)
	var tw := create_tween()
	tw.tween_property(fly, "global_position", apex, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(fly, "rotation", Vector3(2.4, 5.2, 1.4), 0.52)
	tw.parallel().tween_property(fly, "scale", Vector3.ONE * 0.62, 0.52)
	tw.tween_property(fly, "global_position", target_w, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished

	if is_instance_valid(fly):
		fly.queue_free()
	add_shop_item_instant(item_id, shape_idx, col)


func return_ring_from_world(from_world: Vector3) -> void:
	# Pop the chest open, arc the severed Thumb's Lucky Ring back into the velvet cushion, and close!
	open_lid(0.24)
	var fly := RING_MODEL.instantiate() as Node3D
	get_parent().add_child(fly)
	PSXMaterialHelper.apply_psx_materials(fly, "lucky_ring", Color.WHITE, 0.0)
	fly.scale = Vector3.ONE * 1.18
	fly.global_position = from_world

	var target_w := to_global(RING_SLOT_LOCAL + Vector3(0.0, 0.012, 0.0))
	var apex := from_world.lerp(target_w, 0.5) + Vector3(0.0, 0.22, 0.0)
	var tw := create_tween()
	tw.tween_property(fly, "global_position", apex, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(fly, "rotation", Vector3(3.2, 5.4, 2.2), 0.44)
	tw.tween_property(fly, "global_position", target_w, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		if is_instance_valid(fly):
			fly.queue_free()
		set_ring_in_box(true)
		_close_after_return_delay()
	)


func _close_after_return_delay() -> void:
	await get_tree().create_timer(0.85).timeout
	if is_inside_tree() and _has_lucky_ring:
		close_lid(0.32)
