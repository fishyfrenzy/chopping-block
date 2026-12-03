class_name AudioManager
extends Node

const AMBIENCE_STREAM := preload("res://assets/audio/evil_ambience.ogg")
const CHOP_WINDUP_STREAM := preload("res://assets/audio/chop_wind_up.wav")
const RPS_LOOP_STREAM := preload("res://assets/audio/rps_loop.mp3")
const RPS_FINALE_STREAM := preload("res://assets/audio/rps_finale.mp3")

const SELECT_NAMES: Array[String] = [
	"Impact Meat 01 (Fleshy)",
	"Impact Meat 02 (Fleshy)",
	"Impact Metal",
	"Impact Stone",
	"Impact Wood",
]
const SELECT_STREAMS: Array[AudioStream] = [
	preload("res://assets/audio/select/qubodupImpactMeat01.ogg"),
	preload("res://assets/audio/select/qubodupImpactMeat02.ogg"),
	preload("res://assets/audio/select/qubodupImpactMetal.ogg"),
	preload("res://assets/audio/select/qubodupImpactStone.ogg"),
	preload("res://assets/audio/select/qubodupImpactWood.ogg"),
]
const SELECT_GAINS_DB: Array[float] = [-2.0, -3.0, 4.0, -5.0, -4.0]

const WET_BREAK_STREAMS: Array[AudioStream] = [
	preload("res://assets/audio/wet_break/Wet Break 1.wav"),
	preload("res://assets/audio/wet_break/Wet Break 2.wav"),
	preload("res://assets/audio/wet_break/Wet Break 3.wav"),
	preload("res://assets/audio/wet_break/Wet Break 4.wav"),
	preload("res://assets/audio/wet_break/Wet Break 5.wav"),
	preload("res://assets/audio/wet_break/Wet Break 6.wav"),
	preload("res://assets/audio/wet_break/Wet Break 7.wav"),
	preload("res://assets/audio/wet_break/Wet Break 8.wav"),
	preload("res://assets/audio/wet_break/Wet Break 9.wav"),
	preload("res://assets/audio/wet_break/Wet Break 10.wav"),
]
const WET_BREAK_GAINS_DB: Array[float] = [0.0, -1.5, 4.0, -0.5, 0.5, 2.5, 1.5, 4.0, 4.0, 4.5]

# Default: ONLY the 2 fleshy sounds enabled for finger selection
var select_enabled: Array[bool] = [true, true, false, false, false]
var ambience_volume_db: float = -10.0
var sfx_trim_db: float = -4.5

var _ambience_player: AudioStreamPlayer
var _bulb_hum_player: AudioStreamPlayer
var _windup_player: AudioStreamPlayer
var _rps_beat_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0
var _last_wet_idx: int = -1
var _last_select_idx: int = -1
var _muted: bool = false
var _windup_active: bool = false
var _duck_tween: Tween = null
var _dialogue_blip_stream: AudioStreamWAV = null
var _bulb_hum_stream: AudioStreamWAV = null


func _ready() -> void:
	# Keep audio fades & watchdogs immune to hit-stop time_scale changes
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_dialogue_blip_stream()
	_build_bulb_hum_stream()

	_ambience_player = AudioStreamPlayer.new()
	var amb_stream: AudioStream = AMBIENCE_STREAM
	if amb_stream is AudioStreamOggVorbis:
		(amb_stream as AudioStreamOggVorbis).loop = true
	_ambience_player.stream = amb_stream
	_ambience_player.volume_db = ambience_volume_db
	_ambience_player.finished.connect(_on_ambience_finished)
	add_child(_ambience_player)

	_bulb_hum_player = AudioStreamPlayer.new()
	_bulb_hum_player.stream = _bulb_hum_stream
	_bulb_hum_player.volume_db = -26.5
	add_child(_bulb_hum_player)

	_windup_player = AudioStreamPlayer.new()
	_windup_player.stream = CHOP_WINDUP_STREAM
	_windup_player.volume_db = -7.0
	_windup_player.finished.connect(_on_windup_finished)
	add_child(_windup_player)

	_rps_beat_player = AudioStreamPlayer.new()
	_rps_beat_player.stream = RPS_LOOP_STREAM
	add_child(_rps_beat_player)

	for i in range(12):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_pool.append(p)

	start_ambience()


func _on_ambience_finished() -> void:
	if is_inside_tree():
		_ambience_player.play()


func _on_windup_finished() -> void:
	if is_inside_tree() and _windup_active:
		_windup_player.play()


func start_ambience() -> void:
	if not _ambience_player.playing:
		_ambience_player.play()
	if _bulb_hum_player != null and not _bulb_hum_player.playing:
		_bulb_hum_player.play()


func set_ambience_volume(db: float) -> void:
	ambience_volume_db = db
	if _ambience_player != null and not _windup_active:
		_ambience_player.volume_db = db


func set_sfx_trim(db: float) -> void:
	sfx_trim_db = db


func set_select_enabled(index: int, enabled: bool) -> void:
	if index >= 0 and index < select_enabled.size():
		select_enabled[index] = enabled


func get_enabled_select_names() -> Array[String]:
	var names: Array[String] = []
	for i in range(SELECT_NAMES.size()):
		if select_enabled[i]:
			names.append(SELECT_NAMES[i])
	return names


func preview_select_sound(index: int) -> void:
	if index < 0 or index >= SELECT_STREAMS.size():
		return
	var gain := SELECT_GAINS_DB[index] - 2.5 + sfx_trim_db
	_play_one_shot(SELECT_STREAMS[index], gain, 1.0, 0.0)


func toggle_mute() -> void:
	_muted = not _muted
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, _muted)


func _play_one_shot(stream: AudioStream, volume_db: float = 0.0, pitch: float = 1.0, start_sec: float = 0.0) -> void:
	# Ensure ambience never silently drops out
	if _ambience_player != null and not _ambience_player.playing:
		_ambience_player.play()
	var p := _sfx_pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _sfx_pool.size()
	p.stop()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play(start_sec)


func _duck_ambience_to(target_db: float, duration: float) -> void:
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.set_ignore_time_scale(true)
	_duck_tween.tween_property(_ambience_player, "volume_db", target_db, duration)


func play_rps_beat(beat_index: int) -> void:
	_rps_beat_player.stop()
	_rps_beat_player.volume_db = -3.0 + float(beat_index) * 1.2 + sfx_trim_db
	_rps_beat_player.pitch_scale = 0.96 + float(beat_index) * 0.08
	_rps_beat_player.play(0.05)


func play_rps_finale(outcome: int) -> void:
	_rps_beat_player.stop()
	var pitch := 1.04 if outcome == 1 else (0.86 if outcome == -1 else 0.96)
	var vol := (-1.0 if outcome != 0 else -4.0) + sfx_trim_db
	_play_one_shot(RPS_FINALE_STREAM, vol, pitch, 0.14)


func start_chop_windup() -> void:
	_windup_active = true
	_duck_ambience_to(ambience_volume_db - 5.0, 0.25)
	_windup_player.stop()
	_windup_player.volume_db = -7.0 + sfx_trim_db
	_windup_player.pitch_scale = randf_range(0.96, 1.04)
	_windup_player.play(0.0)


func stop_chop_windup() -> void:
	_windup_active = false
	if _windup_player != null and _windup_player.playing:
		_windup_player.stop()
	_duck_ambience_to(ambience_volume_db, 0.45)


func play_finger_select_tick() -> void:
	var pool: Array[int] = []
	for i in range(SELECT_STREAMS.size()):
		if select_enabled[i]:
			pool.append(i)
	if pool.is_empty():
		pool = [0, 1]

	var idx := pool[randi() % pool.size()]
	if pool.size() > 1 and idx == _last_select_idx:
		idx = pool[(pool.find(idx) + 1) % pool.size()]
	_last_select_idx = idx
	var gain := SELECT_GAINS_DB[idx] - 3.0 + sfx_trim_db
	_play_one_shot(SELECT_STREAMS[idx], gain, randf_range(0.94, 1.12), 0.0)


func play_finger_chop() -> void:
	stop_chop_windup()
	var idx := randi() % WET_BREAK_STREAMS.size()
	if idx == _last_wet_idx:
		idx = (idx + 1) % WET_BREAK_STREAMS.size()
	_last_wet_idx = idx
	_play_one_shot(WET_BREAK_STREAMS[idx], WET_BREAK_GAINS_DB[idx] + 1.5 + sfx_trim_db, randf_range(0.84, 0.98), 0.0)
	_play_one_shot(SELECT_STREAMS[4], -4.5 + sfx_trim_db, randf_range(0.75, 0.88), 0.0)


func play_finger_reattach() -> void:
	var idx := randi() % WET_BREAK_STREAMS.size()
	if idx == _last_wet_idx:
		idx = (idx + 1) % WET_BREAK_STREAMS.size()
	_last_wet_idx = idx
	_play_one_shot(WET_BREAK_STREAMS[idx], WET_BREAK_GAINS_DB[idx] - 2.0 + sfx_trim_db, randf_range(1.16, 1.32), 0.0)


func play_jar_drop() -> void:
	_play_one_shot(SELECT_STREAMS[2], -5.0 + sfx_trim_db, randf_range(1.35, 1.65), 0.0)
	_play_one_shot(SELECT_STREAMS[0], -10.0 + sfx_trim_db, randf_range(1.15, 1.35), 0.0)


func _build_dialogue_blip_stream() -> void:
	# Short 22ms gritty low-mid muffled click for Buckshot-style typewriter dialogue
	var sample_rate := 22050
	var count := int(sample_rate * 0.022)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := sin(minf(t * 8.0, 1.0) * PI * 0.5) * pow(1.0 - t, 2.2)
		var freq := lerpf(210.0, 115.0, t)
		phase += (TAU * freq) / float(sample_rate)
		var raw := (sin(phase) * 0.65 + sin(phase * 2.3) * 0.25 + randf_range(-0.18, 0.18)) * env
		var s16 := clampi(int(raw * 24000.0), -32767, 32767)
		bytes[i * 2] = s16 & 0xFF
		bytes[i * 2 + 1] = (s16 >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = bytes
	_dialogue_blip_stream = wav


func play_dialogue_blip() -> void:
	if _dialogue_blip_stream == null:
		return
	_play_one_shot(_dialogue_blip_stream, -12.5 + sfx_trim_db, randf_range(0.88, 1.08), 0.0)


func play_peg_click() -> void:
	_play_one_shot(SELECT_STREAMS[2], -6.5 + sfx_trim_db, randf_range(1.18, 1.34), 0.0)
	_play_one_shot(SELECT_STREAMS[4], -7.5 + sfx_trim_db, randf_range(0.95, 1.08), 0.0)


func play_flap_flip() -> void:
	# Crisp cardboard / enamel flip-card clack on the HOME / AWAY scoreboard
	_play_one_shot(SELECT_STREAMS[4], -5.5 + sfx_trim_db, randf_range(1.22, 1.42), 0.0)
	_play_one_shot(SELECT_STREAMS[2], -11.5 + sfx_trim_db, randf_range(1.45, 1.65), 0.0)


func play_chair_scrape() -> void:
	# Low gritty wooden stool scrape when an opponent stands up or sits down
	_play_one_shot(SELECT_STREAMS[4], -5.0 + sfx_trim_db, randf_range(0.46, 0.58), 0.0)
	_play_one_shot(SELECT_STREAMS[3], -9.5 + sfx_trim_db, randf_range(0.55, 0.68), 0.0)


func play_footstep(extra_db: float = 0.0) -> void:
	# Hollow basement floorboard footstep
	_play_one_shot(SELECT_STREAMS[4], -6.0 + extra_db + sfx_trim_db, randf_range(0.60, 0.76), 0.0)


func play_coat_rustle() -> void:
	# Soft muffled fabric whoosh / pocket drop sound
	_play_one_shot(SELECT_STREAMS[0], -8.5 + sfx_trim_db, randf_range(0.68, 0.84), 0.0)
	_play_one_shot(SELECT_STREAMS[4], -12.0 + sfx_trim_db, randf_range(0.82, 0.96), 0.0)


func _build_bulb_hum_stream() -> void:
	# 1.0 second exact-integer-cycle 60Hz + 120Hz + subtle filament buzz seamless loop
	var sample_rate := 22050
	var count := sample_rate
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(sample_rate)
		var hum := sin(TAU * 60.0 * t) * 0.42 + sin(TAU * 120.0 * t) * 0.28 + sin(TAU * 180.0 * t) * 0.10
		var air := sin(TAU * 2.0 * t) * 0.06
		var raw := (hum + air + randf_range(-0.04, 0.04)) * 0.55
		var s16 := clampi(int(raw * 24000.0), -32767, 32767)
		bytes[i * 2] = s16 & 0xFF
		bytes[i * 2 + 1] = (s16 >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	wav.data = bytes
	_bulb_hum_stream = wav
