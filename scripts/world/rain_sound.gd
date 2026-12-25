class_name RainSound
extends AudioStreamPlayer
## The sound of the rain (`rain_loop`), made by WeatherView: as loud as it rains (Weather.rain). It plays on the bus of everything
## outside, so under a roof the walls muffle it (OutdoorSounds).

const VOLUME_DB := -9.0


func _ready() -> void:
	stream = Cues.fetch(&"rain_loop")
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	OutdoorSounds.make_bus()
	bus = OutdoorSounds.BUS
	set_process(stream != null)


func _process(_delta: float) -> void:
	var raining := Weather.rain > 0.01
	if raining != playing:
		if raining:
			play()
		else:
			stop()
	if raining:
		volume_db = VOLUME_DB + linear_to_db(Weather.rain)
