class_name SmokeCalloutRig
extends Node3D

# Unobtrusive rising smoke / dust typography for RPS clash outcomes (WIN / LOSE / TIE).
# Renders inside the PSX SubViewport so it naturally picks up Bayer dithering & low-res crunch
# without blocking fingers, hands, or the Chopping Block.

const MONO_FONT := preload("res://assets/fonts/buckshot_mono.ttf")

var _active_instances: Array[Dictionary] = []
var _smoke_tex: ImageTexture = null


func _ready() -> void:
	_smoke_tex = _build_soft_smoke_texture()


func _build_soft_smoke_texture() -> ImageTexture:
	var size := 48
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size * 0.5, size * 0.5)
	var radius := size * 0.48
	for y in range(size):
		for x in range(size):
			var p := Vector2(x + 0.5, y + 0.5) - center
			# Subtle wispy lobe distortion so puffs feel organic, not geometric circles
			var ang := atan2(p.y, p.x)
			var wobble := 1.0 + 0.14 * sin(ang * 3.0 + 0.7) + 0.08 * cos(ang * 5.0 - 0.4)
			var dist := p.length() / (radius * wobble)
			var a := clampf(1.0 - dist, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func show_outcome(word: String, tint: Color = Color(0.92, 0.86, 0.74, 1.0)) -> void:
	var root := Node3D.new()
	root.position = Vector3(randf_range(-0.015, 0.015), 0.0, randf_range(-0.01, 0.01))
	add_child(root)

	# Main airy smoke word
	var main_lbl := Label3D.new()
	main_lbl.text = word
	main_lbl.font = MONO_FONT
	main_lbl.font_size = 76
	main_lbl.outline_size = 8
	main_lbl.pixel_size = 0.00115
	main_lbl.shaded = false
	main_lbl.no_depth_test = true
	main_lbl.render_priority = 4
	main_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	main_lbl.modulate = Color(tint.r, tint.g, tint.b, 0.0)
	main_lbl.outline_modulate = Color(0.05, 0.04, 0.035, 0.0)
	root.add_child(main_lbl)

	# Secondary ghostly trailing smoke echo slightly offset behind it
	var ghost_lbl := Label3D.new()
	ghost_lbl.text = word
	ghost_lbl.font = MONO_FONT
	ghost_lbl.font_size = 78
	ghost_lbl.outline_size = 0
	ghost_lbl.pixel_size = 0.00120
	ghost_lbl.shaded = false
	ghost_lbl.no_depth_test = true
	ghost_lbl.render_priority = 3
	ghost_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	ghost_lbl.position = Vector3(0.008, 0.004, -0.01)
	ghost_lbl.modulate = Color(tint.r * 0.85, tint.g * 0.85, tint.b * 0.85, 0.0)
	root.add_child(ghost_lbl)

	# Rising wispy dust / smoke puffs curling around the word
	var puffs: Array[Dictionary] = []
	var puff_count := 9
	for i in range(puff_count):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_texture = _smoke_tex
		mat.albedo_color = Color(tint.r * 0.78, tint.g * 0.76, tint.b * 0.74, 0.0)

		var mesh_inst := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.085, 0.085)
		mesh_inst.mesh = quad
		mesh_inst.material_override = mat
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var frac := (float(i) / float(puff_count - 1)) - 0.5
		var start_p := Vector3(frac * 0.19 + randf_range(-0.02, 0.02), randf_range(-0.018, 0.015), randf_range(-0.02, 0.02))
		mesh_inst.position = start_p
		root.add_child(mesh_inst)

		puffs.append({
			"node": mesh_inst,
			"mat": mat,
			"start": start_p,
			"vel": Vector3(randf_range(-0.032, 0.032), randf_range(0.055, 0.115), randf_range(-0.015, 0.015)),
			"sway_phase": randf() * TAU,
			"base_scale": randf_range(0.75, 1.35),
			"peak_alpha": randf_range(0.14, 0.24),
		})

	_active_instances.append({
		"root": root,
		"main": main_lbl,
		"ghost": ghost_lbl,
		"tint": tint,
		"puffs": puffs,
		"age": 0.0,
		"lifetime": 1.35,
		"sway_dir": 1.0 if randf() > 0.5 else -1.0,
	})


func clear_all() -> void:
	for item in _active_instances:
		var r: Node3D = item["root"]
		if is_instance_valid(r):
			r.queue_free()
	_active_instances.clear()


func _process(delta: float) -> void:
	if _active_instances.is_empty():
		return

	var keep: Array[Dictionary] = []
	for item in _active_instances:
		var age: float = float(item["age"]) + delta
		var life: float = float(item["lifetime"])
		var root: Node3D = item["root"]
		if age >= life or not is_instance_valid(root):
			if is_instance_valid(root):
				root.queue_free()
			continue

		item["age"] = age
		var t := clampf(age / life, 0.0, 1.0)
		var tint: Color = item["tint"]
		var sway_dir: float = float(item["sway_dir"])

		# Soft fade-in over first 14%, hold subtly, then dissolve like smoke over last 60%
		var alpha := 0.0
		if t < 0.14:
			alpha = smoothstep(0.0, 0.14, t)
		else:
			alpha = 1.0 - smoothstep(0.32, 1.0, t)

		# Gentle upward drift + wispy curl
		root.position.y = lerpf(0.0, 0.11, pow(t, 0.85))
		root.position.x = sin(t * 4.2) * 0.014 * sway_dir

		var main_lbl: Label3D = item["main"]
		var ghost_lbl: Label3D = item["ghost"]
		# Keep opacity airy (~0.68 max) so you can always see right through it to the table/hands
		main_lbl.modulate = Color(tint.r, tint.g, tint.b, alpha * 0.68)
		main_lbl.outline_modulate = Color(0.04, 0.03, 0.025, alpha * 0.34)
		main_lbl.scale = Vector3.ONE * lerpf(0.92, 1.12, t)

		ghost_lbl.modulate = Color(tint.r * 0.82, tint.g * 0.82, tint.b * 0.82, alpha * 0.24)
		ghost_lbl.position = Vector3(0.008 + t * 0.024 * sway_dir, 0.004 + t * 0.018, -0.01)
		ghost_lbl.scale = Vector3.ONE * lerpf(0.98, 1.24, t)

		var puffs: Array = item["puffs"]
		for p in puffs:
			var pnode: MeshInstance3D = p["node"]
			var pmat: StandardMaterial3D = p["mat"]
			var start_p: Vector3 = p["start"]
			var vel: Vector3 = p["vel"]
			var phase: float = float(p["sway_phase"])
			var bscale: float = float(p["base_scale"])
			var palpha: float = float(p["peak_alpha"])

			pnode.position = start_p + vel * age + Vector3(sin(age * 3.1 + phase) * 0.016, 0.0, 0.0)
			pnode.scale = Vector3.ONE * (bscale * lerpf(0.70, 1.85, t))
			var pa := alpha * palpha
			pmat.albedo_color = Color(tint.r * 0.78, tint.g * 0.76, tint.b * 0.74, pa)

		keep.append(item)

	_active_instances = keep
