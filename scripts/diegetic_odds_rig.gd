class_name DiegeticOddsRig
extends Node3D

const ROCK_MODEL := preload("res://assets/models/rps_icon_rock.glb")
const PAPER_MODEL := preload("res://assets/models/rps_icon_paper.glb")
const SCISSORS_MODEL := preload("res://assets/models/rps_icon_scissors.glb")

const COLUMN_X: Array[float] = [-0.145, 0.0, 0.145]
const COLUMN_NAMES: Array[String] = ["ROCK", "PAPER", "SCISSORS"]
const TEX_KEYS: Array[String] = ["rps_icon_rock", "rps_icon_paper", "rps_icon_scissors"]

var _col_roots: Array[Node3D] = []
var _totem_pivots: Array[Node3D] = []
var _totem_mats: Array[Array] = []
var _pct_labels: Array[Label3D] = []
var _sub_labels: Array[Label3D] = []
var _halo_rings: Array[MeshInstance3D] = []
var _halo_mats: Array[StandardMaterial3D] = []
var _ambient_glow: OmniLight3D

var _probs: Array[int] = [34, 33, 33]
var _dominant_idx: int = 0
var _active: bool = false
var _vis_alpha: float = 0.0
var _time: float = 0.0
var _flicker_timer: float = 0.0


func _ready() -> void:
	_build_columns()
	visible = false
	scale = Vector3.ONE * 0.01


func _build_columns() -> void:
	var models: Array[PackedScene] = [ROCK_MODEL, PAPER_MODEL, SCISSORS_MODEL]

	_ambient_glow = OmniLight3D.new()
	_ambient_glow.position = Vector3(0.0, 0.02, 0.08)
	_ambient_glow.light_color = Color(1.0, 0.85, 0.44)
	_ambient_glow.light_energy = 0.0
	_ambient_glow.omni_range = 0.55
	add_child(_ambient_glow)

	for i in range(3):
		var col := Node3D.new()
		col.name = "OddsCol_%s" % COLUMN_NAMES[i]
		col.position = Vector3(COLUMN_X[i], 0.0, 0.0)
		add_child(col)
		_col_roots.append(col)

		# Subtle thin golden ring halo underneath each floating 3D icon
		var halo_mat := StandardMaterial3D.new()
		halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		halo_mat.albedo_color = Color(0.98, 0.80, 0.36, 0.45)
		halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

		var halo := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.024
		torus.outer_radius = 0.028
		torus.rings = 14
		torus.ring_segments = 6
		halo.mesh = torus
		halo.material_override = halo_mat
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.position = Vector3(0.0, -0.024, 0.0)
		col.add_child(halo)
		_halo_rings.append(halo)
		_halo_mats.append(halo_mat)

		# Rotating 3D RPS totem model (supports ChatGPT textures: rps_icon_rock/paper/scissors_albedo.png)
		var pivot := Node3D.new()
		pivot.name = "TotemPivot"
		pivot.position = Vector3(0.0, 0.012, 0.0)
		col.add_child(pivot)
		_totem_pivots.append(pivot)

		var totem := models[i].instantiate() as Node3D
		pivot.add_child(totem)
		var mats := PSXMaterialHelper.apply_psx_materials(totem, TEX_KEYS[i], Color(1.0, 0.96, 0.86, 1.0), 0.0)
		_totem_mats.append(mats)

		# Diegetic 3D percentage readout directly below the 3D model
		var pct := Label3D.new()
		pct.name = "PctLabel"
		pct.text = "33%"
		pct.font_size = 58
		pct.outline_size = 14
		pct.pixel_size = 0.00078
		pct.modulate = Color(0.98, 0.89, 0.66, 1.0)
		pct.outline_modulate = Color(0.05, 0.025, 0.015, 0.96)
		pct.shaded = false
		pct.no_depth_test = false
		pct.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		pct.position = Vector3(0.0, -0.058, 0.008)
		col.add_child(pct)
		_pct_labels.append(pct)


func set_probabilities(probs: Array[int]) -> void:
	if probs.size() < 3:
		return
	_probs = [probs[0], probs[1], probs[2]]
	_dominant_idx = 0
	for i in range(1, 3):
		if _probs[i] > _probs[_dominant_idx]:
			_dominant_idx = i

	for i in range(3):
		if i < _pct_labels.size():
			_pct_labels[i].text = "%d%%" % _probs[i]
			var is_dom := (i == _dominant_idx)
			_pct_labels[i].modulate = Color(1.0, 0.90, 0.44, 1.0) if is_dom else Color(0.90, 0.84, 0.72, 0.92)
			_pct_labels[i].scale = Vector3.ONE * (1.14 if is_dom else 0.96)


func set_active(active: bool, flicker_loss: bool = false) -> void:
	if active:
		_active = true
		_flicker_timer = 0.0
		visible = true
	else:
		_active = false
		if flicker_loss and visible:
			_flicker_timer = 0.55
		else:
			_flicker_timer = 0.0
			_vis_alpha = 0.0
			visible = false


func is_active() -> bool:
	return _active


func _process(delta: float) -> void:
	_time += delta

	if _flicker_timer > 0.0:
		_flicker_timer = maxf(_flicker_timer - delta, 0.0)
		var blink := sin(_flicker_timer * 48.0) > 0.0
		visible = blink and (_flicker_timer > 0.02)
		if _flicker_timer <= 0.0:
			visible = false
			_vis_alpha = 0.0
			return

	var target_vis := 1.0 if _active else 0.0
	_vis_alpha = lerpf(_vis_alpha, target_vis, clampf(delta * 7.5, 0.0, 1.0))
	if not _active and _flicker_timer <= 0.0 and _vis_alpha < 0.02:
		visible = false
		return

	scale = Vector3.ONE * lerpf(0.01, 1.0, _vis_alpha)
	if _ambient_glow != null:
		_ambient_glow.light_energy = 0.55 * _vis_alpha

	for i in range(3):
		var is_dom := (i == _dominant_idx)
		var phase := float(i) * 1.85
		var bob := sin(_time * (2.6 if is_dom else 1.9) + phase) * (0.0065 if is_dom else 0.004)
		var pivot := _totem_pivots[i]
		pivot.position.y = 0.012 + bob
		# Gentle showcase rotation (rock spins full 360, paper & scissors sway gracefully so silhouettes stay razor-clear!)
		if i == 0:
			pivot.rotation.y = _time * 0.85
			pivot.rotation.x = sin(_time * 1.1) * 0.16
		else:
			pivot.rotation.y = sin(_time * 1.35 + phase) * 0.42
			pivot.rotation.x = sin(_time * 1.1 + phase) * 0.08
		var s := 1.18 if is_dom else 0.98
		pivot.scale = Vector3.ONE * s

		var halo_mat := _halo_mats[i]
		halo_mat.albedo_color = Color(1.0, 0.84, 0.34, (0.62 if is_dom else 0.28) * _vis_alpha)
		_halo_rings[i].scale = Vector3.ONE * (1.15 if is_dom else 0.92)

		var fmats: Array = _totem_mats[i]
		var gleam := (0.20 + 0.14 * (0.5 + 0.5 * sin(_time * 4.5))) if is_dom else 0.04
		var typed_mats: Array[ShaderMaterial] = []
		for m in fmats:
			if m is ShaderMaterial:
				typed_mats.append(m)
		PSXMaterialHelper.set_flash(typed_mats, Color(1.0, 0.86, 0.42), gleam)
