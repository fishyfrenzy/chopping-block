class_name ScoreBoardRig
extends Node3D

# Physical diegetic BO3 / BO5 brass & charred-wood tally bar resting flush behind the Chopping Block.
# Left pegs = YOU (warm brass/amber glow when raised); Right pegs = FOE (blood-crimson glow when raised).

var _wins_needed: int = 2
var _player_score: int = 0
var _enemy_score: int = 0

var _player_pegs: Array[Node3D] = []
var _enemy_pegs: Array[Node3D] = []
var _player_tip_mats: Array[ShaderMaterial] = []
var _enemy_tip_mats: Array[ShaderMaterial] = []
var _player_sockets: Array[Node3D] = []
var _enemy_sockets: Array[Node3D] = []
var _peg_target_y: Dictionary = {}
var _peg_current_y: Dictionary = {}

const PEG_DOWN_Y := 0.005
const PEG_UP_Y := 0.034


func _ready() -> void:
	_build_board()
	set_score(0, 0, 2, true)


func _make_psx_mat(albedo: Color, rough: float = 0.85, metal: float = 0.0, em_col: Color = Color.BLACK, em_energy: float = 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/psx_surface.gdshader")
	mat.set_shader_parameter("albedo_color", albedo)
	mat.set_shader_parameter("use_texture", false)
	mat.set_shader_parameter("roughness_value", rough)
	mat.set_shader_parameter("metallic_value", metal)
	mat.set_shader_parameter("emission_color", em_col)
	mat.set_shader_parameter("emission_energy", em_energy)
	mat.set_shader_parameter("jitter_strength", 0.0)
	return mat


func _build_board() -> void:
	# Base slab: charred oak / cast iron rail (narrow enough to clear Dealer fingers)
	var base := MeshInstance3D.new()
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(0.192, 0.014, 0.042)
	base.mesh = base_mesh
	base.position = Vector3(0.0, 0.007, 0.0)
	base.material_override = _make_psx_mat(Color(0.10, 0.075, 0.06, 1.0), 0.92, 0.05)
	add_child(base)

	# Tarnished brass side end-caps + center divider ridge
	var brass_mat := _make_psx_mat(Color(0.62, 0.48, 0.24, 1.0), 0.55, 0.65)
	for sx in [-1.0, 1.0]:
		var cap := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.010, 0.017, 0.046)
		cap.mesh = cm
		cap.position = Vector3(sx * 0.097, 0.0085, 0.0)
		cap.material_override = brass_mat
		add_child(cap)

	var divider := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(0.008, 0.018, 0.045)
	divider.mesh = dm
	divider.position = Vector3(0.0, 0.009, 0.0)
	divider.material_override = brass_mat
	add_child(divider)

	# Create 3 sockets + pegs per side (3rd hidden during BO3, visible during BO5)
	var socket_rim_mat := _make_psx_mat(Color(0.46, 0.35, 0.18, 1.0), 0.62, 0.55)
	var socket_hole_mat := _make_psx_mat(Color(0.03, 0.025, 0.02, 1.0), 0.95, 0.05)
	var player_shaft_mat := _make_psx_mat(Color(0.62, 0.48, 0.24, 1.0), 0.5, 0.6)
	var enemy_shaft_mat := _make_psx_mat(Color(0.36, 0.16, 0.14, 1.0), 0.6, 0.4)

	for side in range(2):
		var is_enemy_side := (side == 1)
		for i in range(3):
			var socket_root := Node3D.new()
			add_child(socket_root)

			var rim := MeshInstance3D.new()
			var rm := CylinderMesh.new()
			rm.top_radius = 0.0108
			rm.bottom_radius = 0.0115
			rm.height = 0.004
			rm.radial_segments = 8
			rim.mesh = rm
			rim.material_override = socket_rim_mat
			socket_root.add_child(rim)

			var hole := MeshInstance3D.new()
			var hm := CylinderMesh.new()
			hm.top_radius = 0.0082
			hm.bottom_radius = 0.0082
			hm.height = 0.0046
			hm.radial_segments = 8
			hole.mesh = hm
			hole.position = Vector3(0.0, 0.0005, 0.0)
			hole.material_override = socket_hole_mat
			socket_root.add_child(hole)

			var peg_root := Node3D.new()
			add_child(peg_root)

			var shaft := MeshInstance3D.new()
			var sh_m := CylinderMesh.new()
			sh_m.top_radius = 0.0068
			sh_m.bottom_radius = 0.0076
			sh_m.height = 0.030
			sh_m.radial_segments = 8
			shaft.mesh = sh_m
			shaft.position = Vector3(0.0, -0.010, 0.0)
			shaft.material_override = enemy_shaft_mat if is_enemy_side else player_shaft_mat
			peg_root.add_child(shaft)

			var tip := MeshInstance3D.new()
			var tm := CylinderMesh.new()
			tm.top_radius = 0.0078
			tm.bottom_radius = 0.0072
			tm.height = 0.011
			tm.radial_segments = 8
			tip.mesh = tm
			tip.position = Vector3(0.0, 0.009, 0.0)
			var tip_mat := _make_psx_mat(
				Color(0.45, 0.14, 0.12, 1.0) if is_enemy_side else Color(0.52, 0.42, 0.22, 1.0),
				0.42,
				0.35
			)
			tip.material_override = tip_mat
			peg_root.add_child(tip)

			_peg_target_y[peg_root] = PEG_DOWN_Y
			_peg_current_y[peg_root] = PEG_DOWN_Y

			if is_enemy_side:
				_enemy_sockets.append(socket_root)
				_enemy_pegs.append(peg_root)
				_enemy_tip_mats.append(tip_mat)
			else:
				_player_sockets.append(socket_root)
				_player_pegs.append(peg_root)
				_player_tip_mats.append(tip_mat)


func set_score(player_pts: int, enemy_pts: int, wins_needed: int, instant: bool = false) -> void:
	_wins_needed = clampi(wins_needed, 2, 3)
	_player_score = clampi(player_pts, 0, _wins_needed)
	_enemy_score = clampi(enemy_pts, 0, _wins_needed)

	var offsets: Array[float] = [0.030, 0.066]
	if _wins_needed == 3:
		offsets = [0.024, 0.050, 0.076]

	for i in range(3):
		var active_slot := (i < _wins_needed)
		# Player side (left, -X)
		_player_sockets[i].visible = active_slot
		_player_pegs[i].visible = active_slot
		if active_slot:
			var px := -offsets[_wins_needed - 1 - i]
			_player_sockets[i].position = Vector3(px, 0.014, 0.0)
			var lit := (i < _player_score)
			var target_y := PEG_UP_Y if lit else PEG_DOWN_Y
			_peg_target_y[_player_pegs[i]] = target_y
			if instant:
				_peg_current_y[_player_pegs[i]] = target_y
			_player_pegs[i].position = Vector3(px, _peg_current_y[_player_pegs[i]], 0.0)
			_player_tip_mats[i].set_shader_parameter("albedo_color", Color(1.0, 0.84, 0.38, 1.0) if lit else Color(0.28, 0.22, 0.13, 1.0))
			_player_tip_mats[i].set_shader_parameter("emission_color", Color(1.0, 0.78, 0.30) if lit else Color.BLACK)
			_player_tip_mats[i].set_shader_parameter("emission_energy", 2.8 if lit else 0.0)

		# Enemy side (right, +X)
		_enemy_sockets[i].visible = active_slot
		_enemy_pegs[i].visible = active_slot
		if active_slot:
			var ex := offsets[i]
			_enemy_sockets[i].position = Vector3(ex, 0.014, 0.0)
			var elit := (i < _enemy_score)
			var etarget_y := PEG_UP_Y if elit else PEG_DOWN_Y
			_peg_target_y[_enemy_pegs[i]] = etarget_y
			if instant:
				_peg_current_y[_enemy_pegs[i]] = etarget_y
			_enemy_pegs[i].position = Vector3(ex, _peg_current_y[_enemy_pegs[i]], 0.0)
			_enemy_tip_mats[i].set_shader_parameter("albedo_color", Color(0.98, 0.22, 0.16, 1.0) if elit else Color(0.24, 0.10, 0.10, 1.0))
			_enemy_tip_mats[i].set_shader_parameter("emission_color", Color(1.0, 0.18, 0.14) if elit else Color.BLACK)
			_enemy_tip_mats[i].set_shader_parameter("emission_energy", 3.0 if elit else 0.0)


func _process(delta: float) -> void:
	var k := clampf(delta * 14.0, 0.0, 1.0)
	for peg in _peg_target_y.keys():
		var cur: float = _peg_current_y[peg]
		var tgt: float = _peg_target_y[peg]
		if absf(cur - tgt) > 0.0002:
			cur = lerpf(cur, tgt, k)
			_peg_current_y[peg] = cur
			var p: Vector3 = (peg as Node3D).position
			(peg as Node3D).position = Vector3(p.x, cur, p.z)
