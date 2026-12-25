class_name Cues
extends RefCounted
## How the game tells you what just happened WITHOUT writing it on the screen: sounds, speech over a character's head, a
## thing that shakes. (The rule: no HUD text that narrates the result of an action - let the place, the people and the
## objects show it. The only banner left is the company's announcement, GameState.announcement.)
##
## SOUNDS: the game ships without any. Every place that should make a noise asks for it by name here; put a file called
## <name>.ogg, .wav or .mp3 into assets/sounds/ or assets/audio/ (or any folder inside them) and it plays (the names:
## docs/SOUNDS.md).
## No file = silence.

const FOLDERS: Array[String] = ["res://assets/sounds/", "res://assets/audio/"]
const EXTENSIONS: Array[String] = ["ogg", "wav", "mp3"]

static var _found: Dictionary = {}
static var _files: Dictionary = {}   # sound name -> path, everything under FOLDERS (listed once)


## The sound of that name, or null while there is no file for it.
static func fetch(sound: StringName) -> AudioStream:
	if not _found.has(sound):
		if _files.is_empty():
			for folder in FOLDERS:
				_list(folder)
		_found[sound] = load(_files[sound]) as AudioStream if _files.has(sound) else null
	return _found[sound]


## Notes every sound file in `folder` and below it. The first one found of a name wins: the folder itself before its
## subfolders. (ResourceLoader, not DirAccess: in an exported game the files themselves are not there to be listed.)
static func _list(folder: String) -> void:
	var folders: Array[String] = []
	for entry in ResourceLoader.list_directory(folder):
		if entry.ends_with("/"):
			folders.append(folder + entry)
		elif EXTENSIONS.has(entry.get_extension()) and not _files.has(StringName(entry.get_basename())):
			_files[StringName(entry.get_basename())] = folder + entry
	for inner in folders:
		_list(inner)


## A sound that belongs to YOU (your pocket, your mouth): the same wherever you look.
static func play(parent: Node, sound: StringName, volume_db: float = -8.0, pitch: float = 1.0) -> void:
	var stream := fetch(sound)
	if stream == null:
		return
	var voice := AudioStreamPlayer.new()
	voice.stream = stream
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	parent.add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()


## A sound that comes from a place in the world.
static func at(source: Node3D, sound: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var stream := fetch(sound)
	if stream == null:
		return
	var voice := AudioStreamPlayer3D.new()
	voice.stream = stream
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
