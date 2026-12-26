class_name Thunder
extends Node
## Lightning and thunder while it rains, made by WeatherView. A strike makes `Weather.flash` jump two or three times and die away:
## DayNightCycle lights up the sky and the town with it, HomeFlat the flat (through its windows, so closed curtains keep it out).
## The thunder comes with the flash (`thunder_clap`; add `thunder_clap_2`, `thunder_clap_3`... for more, they are found by
## themselves), near strikes are louder. It plays on the bus of everything outside, so walls muffle it.

const FLASH_COLOUR := Color(0.78, 0.86, 1.0)
## Seconds between two strikes.
const PAUSE := Vector2(15.0, 55.0)
## How far away they are (m).
const DISTANCE := Vector2(200.0, 2200.0)
## It only strikes when it rains properly.
const LEAST_RAIN := 0.6
## How fast a flash dies away.
const FADE := 9.0
## How loud the thunder is, near and far.
const NEAR_DB := 10.0
const FAR_DB := 0.0

var _left: float = randf_range(6.0, 20.0)
var _pulses: Array[Vector2] = []     ## what is left of this strike: (seconds from now, strength)
var _recordings: Array[Dictionary] = []   ## the thunder sounds, measured: {stream, from (s of silence at the start), gain}
var _last: int = -1


func _ready() -> void:
	add_to_group("thunder")
	OutdoorSounds.make_bus()
	var stream := Cues.fetch(&"thunder_clap")
	while stream != null:
		_recordings.append(SpeechVoice.measure(stream))
		stream = Cues.fetch(StringName("thunder_clap_%d" % (_recordings.size() + 1)))


func _exit_tree() -> void:
	Weather.flash = 0.0


func _process(delta: float) -> void:
	Weather.flash = Weather.flash * exp(-FADE * delta) if Weather.flash > 0.01 else 0.0
	for i in range(_pulses.size() - 1, -1, -1):
		_pulses[i].x -= delta
		if _pulses[i].x <= 0.0:
			Weather.flash = maxf(Weather.flash, _pulses[i].y)
			_pulses.remove_at(i)
	if Weather.rain < LEAST_RAIN:
		return
	_left -= delta
	if _left <= 0.0:
		_left = randf_range(PAUSE.x, PAUSE.y)
		strike(randf_range(DISTANCE.x, DISTANCE.y))


## One strike, `distance` metres away.
func strike(distance: float = 400.0) -> void:
	var strength := lerpf(1.0, 0.5, _farness(distance))
	Weather.flash_yaw = randf() * 360.0
	_pulses = [Vector2(0.0, strength * 0.75), Vector2(randf_range(0.12, 0.2), strength)]
	if randf() < 0.5:
		_pulses.append(Vector2(randf_range(0.38, 0.5), strength * 0.5))
	_clap(distance)


func _farness(distance: float) -> float:
	return clampf(inverse_lerp(DISTANCE.x, DISTANCE.y, distance), 0.0, 1.0)


func _clap(distance: float) -> void:
	if _recordings.is_empty():
		return
	# (not the same one twice in a row, once there are more)
	_last = 0 if _recordings.size() == 1 else (_last + randi_range(1, _recordings.size() - 1)) % _recordings.size()
	var voice := AudioStreamPlayer.new()
	voice.stream = _recordings[_last].stream
	voice.bus = OutdoorSounds.BUS
	voice.volume_db = lerpf(NEAR_DB, FAR_DB, _farness(distance))
	voice.pitch_scale = randf_range(0.9, 1.05)
	voice.finished.connect(voice.queue_free)
	add_child(voice)
	voice.play(_recordings[_last].from)
