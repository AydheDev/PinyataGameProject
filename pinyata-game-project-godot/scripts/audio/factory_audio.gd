extends Node

const RATE := 22050
const NOTES := [48, 55, 51, 58]
const NAMES := [&"kick", &"hat", &"early", &"late", &"hit", &"boost", &"pop", &"theft", &"start", &"end"]
@export_range(0.0, 1.0) var music_gain := 0.32
@export_range(0.0, 1.0) var effect_gain := 0.58
var bank := {}
var voices := {}
var last_swing := -1
var last_step := -1
var overdrive := false

func _ready() -> void:
	for name in NAMES:
		bank[name] = synthesize(name)
	for i in NOTES.size():
		bank[i] = synthesize(&"bass", NOTES[i])
	for lane in [&"kick", &"bass", &"hat", &"transition", &"timing", &"impact", &"pop", &"theft"]:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voices[lane] = voice

func synthesize(kind: StringName, note := 48) -> AudioStreamWAV:
	var duration: float = {&"kick":0.16, &"hat":0.045, &"early":0.055, &"late":0.065,
		&"hit":0.10, &"boost":0.17, &"pop":0.09, &"theft":0.34,
		&"start":0.40, &"end":0.27, &"bass":0.23}[kind]
	var count := roundi(RATE * duration)
	var bytes := PackedByteArray()
	bytes.resize(2 * count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 36970
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		var p := t / duration
		var hz := 440.0 * pow(2.0, (note - 69.0) / 12.0)
		var noise := 0.0
		match kind:
			&"kick": hz = 48 + 112 * exp(-t * 27)
			&"hat":
				hz = 3600
				noise = 0.60
			&"early": hz = 960
			&"late": hz = 650
			&"hit", &"boost":
				hz = (420 if kind == &"boost" else 185) * (1 - 0.70 * p)
				noise = 0.23
			&"pop": hz = 175 + 350 * p
			&"theft": hz = [830.0, 580.0, 290.0][mini(2, int(p * 3))]
			&"start": hz = [262.0, 392.0, 523.0, 784.0][mini(3, int(p * 4))]
			&"end": hz = [523.0, 349.0, 262.0][mini(2, int(p * 3))]
		phase += TAU * hz / RATE
		var tone := 0.75 * sin(phase) + 0.19 * sin(phase * 2) + noise * rng.randf_range(-1, 1)
		var envelope := minf(t / 0.004, 1) * pow(maxf(0, 1 - p), 1.45)
		bytes.encode_s16(i * 2, roundi(clampf(tone * envelope, -1, 1) * 16000))
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = RATE
	sample.data = bytes
	return sample

func play_cue(name: StringName, lane: StringName) -> void:
	_play(name, lane, clampf(effect_gain, 0, 1) * 0.20)

func _play(key: Variant, lane: StringName, gain: float, limit := 1.0) -> void:
	if gain <= 0 or get_tree().paused or AudioServer.get_driver_name() == "Dummy":
		return
	var voice: AudioStreamPlayer = voices[lane]
	var sample: AudioStreamWAV = bank[key]
	if voice.stream != sample:
		voice.stream = sample
	voice.volume_db = linear_to_db(gain)
	voice.pitch_scale = limit
	voice.play()

# The caller supplies the live beat. No independent beat timer advances here.
func sync_beat(state: Dictionary, active: bool) -> void:
	if get_tree().paused:
		return
	if active != overdrive:
		overdrive = active
		play_cue(&"start" if active else &"end", &"transition")
		if not active:
			for lane in [&"kick", &"bass", &"hat"]:
				voices[lane].stop()
	var swing: int = state.swing_id
	var interval: float = state.interval_s
	var phase: float = state.get("phase", 1 - state.next_impact_s / maxf(0.001, interval))
	var step := 1 if phase >= 0.5 else 0
	var gain := clampf(music_gain, 0, 1)
	if swing != last_swing:
		if active and swing > 0:
			_play(&"kick", &"kick", gain * 0.32, clampf(0.42 / interval, 1, 2.25))
			_play(swing % NOTES.size(), &"bass", gain * 0.28, clampf(0.42 / interval, 1, 2.25))
		last_swing = swing
		last_step = 0
	if active and step > last_step and interval >= 0.24:
		_play(&"hat", &"hat", gain * 0.19)
	last_step = maxi(step, last_step)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_silence()

func _exit_tree() -> void:
	_silence()

func _silence() -> void:
	for voice in voices.values():
		voice.stop()

func reset() -> void:
	_silence()
	last_swing = -1
	last_step = -1
	overdrive = false
