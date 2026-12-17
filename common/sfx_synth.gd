class_name SfxSynthNode
extends Node

## Procedural electromechanical SFX generator for SHAFT-90.
## Produces crisp AudioStreamWAV clips in memory so desktop and Web HTML5
## Sample playback work identically with zero external asset files.

const SAMPLE_RATE := 22050

var _streams: Dictionary = {}
var _player: AudioStreamPlayer
var _muted: bool = false


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.name = "SfxPlayer"
	_player.bus = &"SFX"
	_player.max_polyphony = 6
	add_child(_player)

	_streams[&"switch"] = _build_click(0.035, 920.0, 260.0)
	_streams[&"button"] = _build_click(0.025, 1320.0, 520.0)
	_streams[&"chime"] = _build_chime()
	_streams[&"door"] = _build_door_slide()
	_streams[&"alarm"] = _build_alarm()
	_streams[&"pass"] = _build_fanfare()
	_streams[&"error"] = _build_error_buzz()

	if has_node("/root/GlobalEventBus"):
		var bus := get_node("/root/GlobalEventBus")
		if bus.has_signal("sfx_requested"):
			bus.sfx_requested.connect(play_sfx)


func play_sfx(sfx_name: StringName) -> void:
	if _muted or not _streams.has(sfx_name):
		return
	if not is_instance_valid(_player):
		return
	_player.stream = _streams[sfx_name]
	_player.pitch_scale = randf_range(0.97, 1.03)
	_player.play()


func set_muted(muted: bool) -> void:
	_muted = muted
	var bus_idx := AudioServer.get_bus_index(&"SFX")
	if bus_idx != -1:
		AudioServer.set_bus_mute(bus_idx, muted)


func is_muted() -> bool:
	return _muted


func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav


func _build_click(duration: float, freq_hi: float, freq_lo: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var p := float(i) / float(maxi(1, count))
		var env := pow(1.0 - p, 2.4)
		var freq := lerpf(freq_hi, freq_lo, p)
		var sig := sin(TAU * freq * t) * 0.5 + sin(TAU * freq * 2.1 * t) * 0.25
		samples[i] = sig * env * 0.45
	return _make_wav(samples)


func _build_chime() -> AudioStreamWAV:
	var duration := 0.28
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env1 := exp(-t * 14.0)
		var env2 := exp(-maxf(0.0, t - 0.08) * 11.0) if t >= 0.08 else 0.0
		var note1 := sin(TAU * 880.0 * t) * env1 * 0.32
		var note2 := sin(TAU * 1108.73 * t) * env2 * 0.28
		samples[i] = note1 + note2
	return _make_wav(samples)


func _build_door_slide() -> AudioStreamWAV:
	var duration := 0.14
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9090
	for i in range(count):
		var p := float(i) / float(maxi(1, count))
		var env := sin(PI * p) * 0.18
		var t := float(i) / float(SAMPLE_RATE)
		samples[i] = (rng.randf_range(-1.0, 1.0) * 0.4 + sin(TAU * 165.0 * t) * 0.6) * env
	return _make_wav(samples)


func _build_alarm() -> AudioStreamWAV:
	var duration := 0.22
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var gate := 1.0 if int(t * 20.0) % 2 == 0 else 0.2
		var sig := 0.5 if sin(TAU * 620.0 * t) > 0.0 else -0.5
		samples[i] = sig * gate * 0.26 * (1.0 - t / duration)
	return _make_wav(samples)


func _build_error_buzz() -> AudioStreamWAV:
	var duration := 0.18
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var env := 1.0 - t / duration
		samples[i] = (sin(TAU * 140.0 * t) * 0.6 + sin(TAU * 212.0 * t) * 0.4) * env * 0.35
	return _make_wav(samples)


func _build_fanfare() -> AudioStreamWAV:
	var duration := 0.48
	var count := int(SAMPLE_RATE * duration)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.5]
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var idx := mini(notes.size() - 1, int(t / 0.11))
		var local_t := t - float(idx) * 0.11
		var env := exp(-local_t * 9.0)
		samples[i] = (sin(TAU * notes[idx] * t) * 0.7 + sin(TAU * notes[idx] * 2.0 * t) * 0.2) * env * 0.3
	return _make_wav(samples)
