class_name OutdoorSounds
extends Node3D
## The air outside, made by WeatherView: now and then one of the `ambience_1`, `ambience_2`... recordings, and on its own time a
## `wind_gust` that blows past. Each one plays at a REAL place under the open sky near the camera, so you hear where it comes from.
## In a building that place is still out there: everything on the BUS (the rain too) then goes through the walls, which take
## the high tones and some loudness away (Weather.indoors).
## More recordings: add ambience_5.ogg and so on, they are found by themselves.

const BUS := &"Outside"
## What the walls leave: the filter lets everything below this through (Hz), and the whole bus gets softer (dB).
const OPEN_HZ := 20000.0
const WALLS_HZ := 900.0
const WALLS_DB := -5.0
## How far from the camera a sound is put, and how high above it (m).
const NEAR := 8.0
const FAR := 20.0
const HIGH := 4.0
## Seconds of quiet between two recordings, and between two gusts (half as long when it rains).
const QUIET := Vector2(12.0, 40.0)
const GUST_QUIET := Vector2(25.0, 80.0)
const AMBIENCE_DB := 3.0
const GUST_DB := 5.0
## A gust travels this far while it blows (m).
const GUST_WAY := 14.0

static var _filter: AudioEffectLowPassFilter = null

var _recordings: Array[StringName] = []
var _last: StringName = &""
var _ambience_left: float = randf_range(3.0, 10.0)
var _gust_left: float = randf_range(10.0, 30.0)
var _ambience: AudioStreamPlayer3D
var _gust: AudioStreamPlayer3D


func _ready() -> void:
	make_bus()
	while Cues.fetch(StringName("ambience_%d" % (_recordings.size() + 1))) != null:
		_recordings.append(StringName("ambience_%d" % (_recordings.size() + 1)))
	_ambience = _make_player(AMBIENCE_DB)
	_gust = _make_player(GUST_DB)
	_gust.stream = Cues.fetch(&"wind_gust")


## The sound bus of everything that is outside. (Whoever needs it first makes it.)
static func make_bus() -> void:
	if AudioServer.get_bus_index(BUS) >= 0:
		return
	var index := AudioServer.bus_count
	AudioServer.add_bus(index)
	AudioServer.set_bus_name(index, BUS)
	AudioServer.set_bus_send(index, &"Master")
	_filter = AudioEffectLowPassFilter.new()
	_filter.db = AudioEffectFilter.FILTER_12DB
	AudioServer.add_bus_effect(index, _filter)


func _make_player(volume: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = BUS
	player.volume_db = volume
	player.unit_size = 14.0
	player.max_distance = 80.0
	player.attenuation_filter_cutoff_hz = 20500.0   # (off: only walls muffle, not the distance)
	add_child(player)
	return player


func _process(delta: float) -> void:
	var inside := Weather.indoors
	# (the ear hears frequency in steps of doubling, so the filter slides that way too)
	_filter.cutoff_hz = OPEN_HZ * pow(WALLS_HZ / OPEN_HZ, inside)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(BUS), WALLS_DB * inside)

	if not _ambience.playing and not _recordings.is_empty():
		_ambience_left -= delta
		if _ambience_left <= 0.0:
			_ambience_left = randf_range(QUIET.x, QUIET.y) if _play_ambience() else 3.0
	if not _gust.playing and _gust.stream != null:
		_gust_left -= delta * (1.0 + Weather.rain)
		if _gust_left <= 0.0:
			_gust_left = randf_range(GUST_QUIET.x, GUST_QUIET.y) if _play_gust() else 3.0


func _play_ambience() -> bool:
	var place := _find_place()
	if place == Vector3.INF:
		return false
	var choices := _recordings.filter(func(sound: StringName) -> bool: return sound != _last or _recordings.size() == 1)
	_last = choices.pick_random()
	_ambience.stream = Cues.fetch(_last)
	_ambience.global_position = place
	_ambience.play()
	return true


func _play_gust() -> bool:
	var place := _find_place()
	if place == Vector3.INF:
		return false
	var way := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * GUST_WAY
	_gust.global_position = place - way / 2.0
	_gust.pitch_scale = randf_range(0.9, 1.1)
	_gust.play()
	create_tween().tween_property(_gust, "global_position", place + way / 2.0, _gust.stream.get_length())
	return true


## A point round the camera with nothing but sky over it. INF = none found (deep inside a big building: you hear nothing there).
func _find_place() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return Vector3.INF
	var space := get_world_3d().direct_space_state
	for attempt in 12:
		var place := camera.global_position + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(NEAR, FAR)
		place.y += randf_range(0.0, HIGH)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(place, place + Vector3.UP * 40.0, 1)).is_empty():
			return place
	return Vector3.INF
