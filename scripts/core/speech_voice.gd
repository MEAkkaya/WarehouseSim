class_name SpeechVoice
extends Node
## The sound of somebody talking, letter by letter: give it every letter as it appears on the screen (`letter`) and it plays the
## sound of that vowel. Words with few vowels get one in between, so there are no holes; every sound has a slightly different
## pitch, and every person a pitch of their own (made from the name, so it is always the same).
##
## The sounds: assets/audio/voice/<voice>/<anything>_a.ogg, _e, _i, _o, _u. One voice per body: male1, female1 (VOICES). Files may
## start with silence and differ in loudness: both are measured when a voice is first used and evened out.

const FOLDER := "res://assets/audio/voice/"
const VOICES := {&"male": "male1", &"female": "female1"}
const VOWELS := "aeiou"
## No two sounds closer together than this (s).
const GAP := 0.095
## After this many letters without a sound one is played anyway.
const LETTERS := 4
const VOLUME_DB := -9.0

## voice folder -> {vowel: {stream, from (s of silence at the start), gain (dB to even it out)}}
static var _voices: Dictionary = {}

var _voice: Dictionary = {}
var _pitch: float = 1.0
var _wobble: float = 0.09
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _quiet_letters: int = 0
var _last_sound: float = -1.0
var _clock: float = 0.0


func _ready() -> void:
	for i in 3:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)


func _process(delta: float) -> void:
	_clock += delta


## Who speaks from now on. `strange` = a voice that jumps up and down (the glitch bubble).
func start(person_name: String, strange: bool = false) -> void:
	_voice = _load(VOICES.get(CharacterLibrary.body_for_name(person_name), "male1"))
	_pitch = lerpf(0.88, 1.16, float(absi(hash(person_name)) % 1000) / 1000.0)
	_wobble = 0.3 if strange else 0.09
	_quiet_letters = LETTERS
	_last_sound = -1.0


## `at` = the letter of `words` that has just appeared.
func letter(words: String, at: int) -> void:
	if _voice.is_empty() or at < 0 or at >= words.length():
		return
	var character := words[at].to_lower()
	if character.strip_edges().is_empty():
		return
	if character == "y":
		character = "i"
	var vowel := VOWELS.contains(character)
	_quiet_letters += 1
	if (not vowel and _quiet_letters < LETTERS) or _clock - _last_sound < GAP:
		return
	if not vowel:
		if character == character.to_upper() and not character.is_valid_int():
			return   # (a dot, a dash: nothing to say)
		character = VOWELS[randi() % VOWELS.length()]
	_last_sound = _clock
	_quiet_letters = 0
	# the voice goes down towards the end of a line, and up when it is a question
	var way := float(at) / maxf(1.0, words.length())
	var tune := (0.14 if words.strip_edges().ends_with("?") else -0.07) * smoothstep(0.55, 1.0, way)
	_play(character, _pitch * (1.0 + randf_range(-_wobble, _wobble) + tune))


## Stops at once (the whole line is shown, or the talk is over).
func hush() -> void:
	for player in _players:
		player.stop()


func _play(vowel: String, pitch: float) -> void:
	var sound: Dictionary = _voice.get(vowel, _voice.values()[0])
	var player := _players[_next]
	_next = (_next + 1) % _players.size()
	player.stream = sound.stream
	player.pitch_scale = pitch
	player.volume_db = VOLUME_DB + (sound.gain as float) + randf_range(-1.5, 0.5)
	player.play(sound.from)


static func _load(voice: String) -> Dictionary:
	if not _voices.has(voice):
		var sounds := {}
		for file in ResourceLoader.list_directory(FOLDER + voice + "/"):
			var vowel := file.get_basename().get_slice("_", file.get_basename().get_slice_count("_") - 1)
			if vowel.length() == 1 and VOWELS.contains(vowel):
				var stream := load(FOLDER + voice + "/" + file) as AudioStream
				if stream != null:
					sounds[vowel] = _measure(stream)
		_voices[voice] = sounds
	return _voices[voice]


## Listens through a file once: where the sound begins, and how much louder it has to be to match the others.
static func _measure(stream: AudioStream) -> Dictionary:
	var found := {"stream": stream, "from": 0.0, "gain": 0.0}
	var playback := stream.instantiate_playback()
	if playback == null:
		return found
	const BLOCK := 512
	var rate := AudioServer.get_mix_rate()
	var levels: PackedFloat32Array = []
	playback.start(0.0)
	for block in int(minf(stream.get_length(), 3.0) * rate / BLOCK):
		var peak := 0.0
		for frame in playback.mix_audio(1.0, BLOCK):
			peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
		levels.append(peak)
	playback.stop()
	var loudest := 0.0
	for level in levels:
		loudest = maxf(loudest, level)
	if loudest < 0.001:
		return found
	for i in levels.size():
		if levels[i] > loudest * 0.12:
			found.from = maxf(0.0, (i - 1) * BLOCK / rate)
			break
	found.gain = clampf(linear_to_db(0.5 / loudest), -12.0, 24.0)
	return found
