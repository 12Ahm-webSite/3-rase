class_name RaceSFX
extends Node

## Lightweight procedural racing SFX following author-game-foley:
## - Continuous speed-linked engine hum (pitch rises cleanly with KM/H -> huge speed feel!)
## - Crisp one-shot cues for countdown, boost, mini-turbo, lap chime, and respawn

var _players: Array[AudioStreamPlayer] = []
var _next_idx: int = 0
var _engine_player: AudioStreamPlayer
var _sfx_countdown: AudioStreamWAV
var _sfx_go: AudioStreamWAV
var _sfx_boost: AudioStreamWAV
var _sfx_lap: AudioStreamWAV
var _sfx_respawn: AudioStreamWAV


func _ready() -> void:
	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.volume_db = -8.0
		add_child(p)
		_players.append(p)

	_sfx_countdown = _make_tone(440.0, 440.0, 0.14, 0.45, false)
	_sfx_go = _make_tone(660.0, 880.0, 0.30, 0.55, false)
	_sfx_boost = _make_tone(240.0, 680.0, 0.42, 0.52, true)
	_sfx_lap = _make_tone(523.0, 784.0, 0.28, 0.48, false)
	_sfx_respawn = _make_tone(320.0, 190.0, 0.22, 0.35, false)

	# Seamless looping engine hum
	_engine_player = AudioStreamPlayer.new()
	_engine_player.stream = _make_engine_loop()
	_engine_player.volume_db = -18.0
	_engine_player.pitch_scale = 0.65
	add_child(_engine_player)
	_engine_player.play()


func update_engine(speed_ratio: float, boosting: bool, drifting: bool) -> void:
	if _engine_player == null:
		return
	var target_pitch := lerpf(0.65, 1.82, clampf(speed_ratio, 0.0, 1.35))
	if boosting:
		target_pitch += 0.25
	elif drifting:
		target_pitch += 0.12
	_engine_player.pitch_scale = lerpf(_engine_player.pitch_scale, target_pitch, 0.18)
	var target_vol := lerpf(-22.0, -11.5, clampf(speed_ratio, 0.0, 1.2))
	_engine_player.volume_db = lerpf(_engine_player.volume_db, target_vol, 0.15)


func play_countdown(is_go: bool) -> void:
	_play(_sfx_go if is_go else _sfx_countdown, 1.0)


func play_boost(pitch: float = 1.0) -> void:
	_play(_sfx_boost, pitch)


func play_lap() -> void:
	_play(_sfx_lap, 1.0)


func play_respawn() -> void:
	_play(_sfx_respawn, 1.0)


func _play(stream: AudioStreamWAV, pitch: float) -> void:
	if stream == null or _players.is_empty():
		return
	var p := _players[_next_idx]
	_next_idx = (_next_idx + 1) % _players.size()
	p.stream = stream
	p.pitch_scale = pitch
	p.play()


static func _make_engine_loop() -> AudioStreamWAV:
	var rate := 22050
	var count := 2205  # Exact 0.1s loop of 90 Hz fundamental -> click-free wrap!
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(count)
		var ph := t * 9.0 * TAU  # 90 Hz fundamental
		var s := sin(ph) * 0.55 + sin(ph * 2.0) * 0.28 + sin(ph * 3.0) * 0.17
		var s16 := int(clampf(s * 0.45, -1.0, 1.0) * 32767.0)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	wav.data = data
	return wav


static func _make_tone(f0: float, f1: float, duration: float, amp: float, add_noise: bool) -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	for i in range(count):
		var t := float(i) / float(maxi(1, count - 1))
		var freq := lerpf(f0, f1, t)
		phase += TAU * freq / float(rate)
		var env := sin(minf(t * 14.0, PI * 0.5)) * pow(1.0 - t, 1.4)
		var sample := sin(phase) * 0.75 + sin(phase * 2.0) * 0.25
		if add_noise:
			sample = sample * 0.65 + rng.randf_range(-1.0, 1.0) * 0.35
		var s16 := int(clampf(sample * env * amp, -1.0, 1.0) * 32767.0)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
