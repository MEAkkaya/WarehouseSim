class_name FishingSounds
extends RefCounted
## Little arcade sounds made in code (no audio files yet): get("bite"), get("reel")... Replace a case with a loaded file
## when there are real recordings.

const RATE := 22050

static var _made: Dictionary = {}


static func fetch(sound: StringName) -> AudioStreamWAV:
	if not _made.has(sound):
		_made[sound] = _make(sound)
	return _made[sound]


static func _make(sound: StringName) -> AudioStreamWAV:
	match sound:
		&"cast":    # a whoosh
			return _render(0.32, func(t: float, u: float, noise: float) -> float:
				return noise * sin(PI * u) * 0.35 * (0.5 + 0.5 * sin(TAU * (300.0 + 900.0 * u) * t)))
		&"plop":
			return _render(0.18, func(t: float, u: float, noise: float) -> float:
				return (sin(TAU * (520.0 - 1500.0 * t) * t) * 0.6 + noise * 0.2) * exp(-u * 4.0))
		&"nibble":
			return _render(0.07, func(t: float, u: float, _noise: float) -> float:
				return sin(TAU * 420.0 * t) * exp(-u * 6.0) * 0.35)
		&"bite":    # ding-DING
			return _render(0.34, func(t: float, u: float, _noise: float) -> float:
				var pitch := 880.0 if u < 0.35 else 1320.0
				var fade := exp(-fmod(u, 0.35) * 7.0)
				return (sin(TAU * pitch * t) + 0.3 * sin(TAU * pitch * 2.0 * t)) * fade * 0.4)
		&"reel":    # one ratchet click
			return _render(0.03, func(t: float, u: float, noise: float) -> float:
				return (noise * 0.5 + sin(TAU * 1800.0 * t) * 0.5) * exp(-u * 7.0) * 0.28)
		&"ready":   # the yank is charged: a rising chirp
			return _render(0.22, func(t: float, u: float, _noise: float) -> float:
				var pitch := 740.0 if u < 0.45 else 1110.0
				return signf(sin(TAU * pitch * t)) * 0.12 * (1.0 - u * 0.6))
		&"yank":    # a heave: thump and rising rush
			return _render(0.35, func(t: float, u: float, noise: float) -> float:
				return sin(TAU * (70.0 + 40.0 * u) * t) * exp(-u * 5.0) * 0.7 + noise * sin(PI * u) * 0.3 + sin(TAU * (300.0 + 700.0 * u) * t) * (1.0 - u) * 0.15)
		&"surge":
			return _render(0.4, func(t: float, u: float, noise: float) -> float:
				return (noise * 0.45 + sin(TAU * 90.0 * t) * 0.5) * sin(PI * sqrt(u)) * 0.45)
		&"warn":
			return _render(0.16, func(t: float, u: float, _noise: float) -> float:
				return signf(sin(TAU * 300.0 * t)) * 0.18 * (1.0 - u))
		&"snap":
			return _render(0.4, func(t: float, u: float, noise: float) -> float:
				return noise * exp(-u * 18.0) * 0.8 + sin(TAU * (400.0 - 500.0 * t) * t) * exp(-u * 5.0) * 0.3)
		&"lost":    # wah-wah
			return _render(0.45, func(t: float, u: float, _noise: float) -> float:
				var pitch := 330.0 if u < 0.45 else 247.0
				return sin(TAU * pitch * t) * 0.3 * (1.0 - u))
		&"catch":   # C E G C
			return _render(0.55, func(t: float, u: float, _noise: float) -> float:
				var notes: Array[float] = [523.0, 659.0, 784.0, 1047.0]
				var step := mini(int(u * 6.0), 3)
				var pitch := notes[step]
				return (sin(TAU * pitch * t) + 0.25 * sin(TAU * pitch * 2.0 * t)) * 0.33 * (1.0 - u * u))
		&"coin":
			return _render(0.3, func(t: float, u: float, _noise: float) -> float:
				var pitch := 988.0 if u < 0.28 else 1319.0
				return signf(sin(TAU * pitch * t)) * 0.14 * (1.0 - u))
	return _render(0.05, func(_t: float, _u: float, _noise: float) -> float: return 0.0)


## `wave(t seconds, u 0..1 through the sound, noise -1..1)` gives one sample.
static func _render(seconds: float, wave: Callable) -> AudioStreamWAV:
	var count := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for i in count:
		var sample: float = wave.call(float(i) / RATE, float(i) / count, random.randf_range(-1.0, 1.0))
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream


## Plays a sound once under `parent` (not placed in the world: it is your own rod).
static func play(parent: Node, sound: StringName, volume_db: float = -8.0, pitch: float = 1.0) -> void:
	var voice := AudioStreamPlayer.new()
	voice.stream = fetch(sound)
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	parent.add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()
