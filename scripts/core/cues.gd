class_name Cues
extends RefCounted
## How the game tells you what just happened WITHOUT writing it on the screen: little sounds made in code, speech over a
## character's head, a thing that shakes. (The rule: no HUD text that narrates the result of an action - let the place,
## the people and the objects show it. The only banner left is the company's announcement, GameState.announcement.)
## Sounds are placeholders: replace a case in `_make` with a loaded file when there are real recordings.

static var _made: Dictionary = {}


static func fetch(sound: StringName) -> AudioStreamWAV:
	if not _made.has(sound):
		_made[sound] = _make(sound)
	return _made[sound]


static func _make(sound: StringName) -> AudioStreamWAV:
	match sound:
		&"deny":     # two low buzzes: "no"
			return FishingSounds.render(0.22, func(t: float, u: float, _noise: float) -> float:
				return signf(sin(TAU * 140.0 * t)) * 0.16 * float(u < 0.4 or u > 0.55) * (1.0 - u * 0.5))
		&"coin":
			return FishingSounds.fetch(&"coin")
		&"good":     # a bright two-note ding
			return FishingSounds.render(0.45, func(t: float, u: float, _noise: float) -> float:
				var pitch := 784.0 if u < 0.3 else 1175.0
				return (sin(TAU * pitch * t) + 0.2 * sin(TAU * pitch * 2.0 * t)) * 0.3 * (1.0 - u))
		&"bad":      # a falling buzzer
			return FishingSounds.render(0.5, func(t: float, u: float, _noise: float) -> float:
				return signf(sin(TAU * (170.0 - 70.0 * u) * t)) * 0.17 * (1.0 - u * u))
		&"munch":    # three crunches
			return FishingSounds.render(0.6, func(_t: float, u: float, noise: float) -> float:
				return noise * pow(absf(sin(u * PI * 3.0)), 6.0) * 0.35 * (1.0 - u * 0.4))
		&"gulp":     # two swallows
			return FishingSounds.render(0.5, func(t: float, u: float, _noise: float) -> float:
				var part := fmod(u, 0.5)
				return sin(TAU * (180.0 + 520.0 * part) * t) * sin(PI * minf(part * 3.0, 1.0)) * 0.35)
		&"rattle":   # a handle that does not give
			return FishingSounds.render(0.3, func(t: float, u: float, noise: float) -> float:
				return (noise * 0.6 + sin(TAU * 120.0 * t) * 0.4) * pow(absf(sin(u * PI * 4.0)), 8.0) * 0.5)
		&"siren":    # the alarm, up and down
			return FishingSounds.render(2.4, func(t: float, u: float, _noise: float) -> float:
				var phase := TAU * (720.0 * t - 220.0 / (TAU * 1.7) * cos(TAU * 1.7 * t))
				return signf(sin(phase)) * 0.13 * minf(1.0, (1.0 - u) * 6.0))
		&"rumble":   # the ground
			return FishingSounds.render(2.0, func(t: float, u: float, noise: float) -> float:
				return (sin(TAU * 38.0 * t) * 0.5 + sin(TAU * 57.0 * t + noise) * 0.25 + noise * 0.12) * sin(PI * sqrt(u)))
		&"squeak":
			return FishingSounds.render(0.28, func(t: float, u: float, _noise: float) -> float:
				return sin(TAU * (2100.0 + 500.0 * sin(TAU * 17.0 * t)) * t) * 0.16 * absf(sin(u * PI * 2.0)))
		&"spin":     # reels ticking, slowing down
			return FishingSounds.render(2.4, func(_t: float, u: float, noise: float) -> float:
				return noise * pow(absf(sin(TAU * (14.0 * u - 6.0 * u * u))), 24.0) * 0.3)
		&"punch":    # the time clock stamping a card
			return FishingSounds.render(0.2, func(t: float, u: float, noise: float) -> float:
				return noise * exp(-u * 30.0) * 0.5 + sin(TAU * 90.0 * t) * exp(-u * 9.0) * 0.5 + sin(TAU * 1500.0 * t) * float(u > 0.5) * 0.1)
	return FishingSounds.fetch(sound)


## A sound that belongs to YOU (your pocket, your mouth): the same wherever you look.
static func play(parent: Node, sound: StringName, volume_db: float = -8.0, pitch: float = 1.0) -> void:
	var voice := AudioStreamPlayer.new()
	voice.stream = fetch(sound)
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	parent.add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()


## A sound that comes from a place in the world.
static func at(source: Node3D, sound: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var voice := AudioStreamPlayer3D.new()
	voice.stream = fetch(sound)
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	voice.unit_size = 6.0
	source.add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()


## Somebody speaks: the words stand over `speaker` for a moment (one line at a time per speaker).
static func say(speaker: Node3D, words: String, height: float = 2.15, seconds: float = 3.2,
		colour: Color = Color.WHITE) -> Label3D:
	var old := speaker.get_node_or_null("Speech")
	if old != null:
		old.name = "SpeechOld"
		old.queue_free()
	var label := Label3D.new()
	label.name = "Speech"
	label.text = words
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 10
	label.outline_render_priority = 9
	label.pixel_size = 0.002
	label.font_size = 56
	label.outline_size = 18
	label.width = 520.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.modulate = colour
	speaker.add_child(label)
	label.position = Vector3(0.0, height, 0.0)
	var fade := label.create_tween()
	fade.tween_interval(seconds)
	fade.tween_property(label, "modulate:a", 0.0, 0.35)
	fade.parallel().tween_property(label, "outline_modulate:a", 0.0, 0.35)
	fade.tween_callback(label.queue_free)
	return label


## A quick side-to-side shake of something that refuses you (a sign, a lid...).
static func shake(thing: Node3D, amount: float = 0.04) -> void:
	if thing == null or thing.has_meta(&"shaking"):
		return
	thing.set_meta(&"shaking", true)
	var home := thing.position
	var side := thing.transform.basis.x.normalized() * amount
	var tween := thing.create_tween()
	for step: float in [1.0, -0.8, 0.55, -0.3, 0.0]:
		tween.tween_property(thing, "position", home + side * step, 0.05)
	tween.tween_callback(func() -> void: thing.remove_meta(&"shaking"))
