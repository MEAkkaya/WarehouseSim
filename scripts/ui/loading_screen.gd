class_name LoadingScreen
extends CanvasLayer
## The screen shown between the main menu and the world: an opaque cover with a progress bar, on the root window so it
## survives the scene change. It loads the world scene on a background thread (the bar moves), changes the scene, and then
## keeps the cover until the world STANDS: the town is generated, the warehouse warm-up behind the black screen has finished
## (`WarehouseSite.warm_up_done`) and, for a new game, the character creator is open at the mirror. Only then it fades out, so
## nobody ever sees the world being built.
##
## Usage: `LoadingScreen.start(get_tree(), "res://scenes/levels/world.tscn", wait_for_creator)`.

const COVER := Color(0.05, 0.06, 0.09)
const FADE_OUT := 0.5
## Never show the screen for less than this (s): a flash of loading screen looks worse than a short wait.
const MIN_SECONDS := 0.8
## Give up waiting for the world after this many seconds (the cover goes anyway).
const TIMEOUT := 90.0
## Frames kept after everything is ready, so the first frames behind the cover are drawn and the pipelines are warm.
const SETTLE_FRAMES := 4

## The cover is up (AutoPause waits for it).
static var is_showing: bool = false

var _scene_path: String = ""
var _wait_for_creator: bool = false
var _shown: float = 0.0
var _bar: ProgressBar = null
var _cover: Control = null
var _progress: float = 0.0
var _target: float = 0.0


## Starts loading `scene_path` behind the cover. Returns at once.
static func start(tree: SceneTree, scene_path: String, wait_for_creator: bool) -> void:
	var screen := LoadingScreen.new()
	screen._scene_path = scene_path
	screen._wait_for_creator = wait_for_creator
	screen.layer = 128
	screen.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(screen)
	screen._run()


func _enter_tree() -> void:
	is_showing = true


func _exit_tree() -> void:
	is_showing = false


func _ready() -> void:
	_cover = Control.new()
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_STOP   # (no clicks reach the menu under it)
	add_child(_cover)
	var background := ColorRect.new()
	background.color = COVER
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.add_child(background)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)
	var label := Label.new()
	label.text = "Loading"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 30)
	column.add_child(label)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(360, 8)
	_bar.show_percentage = false
	_bar.max_value = 1.0
	column.add_child(_bar)


func _process(delta: float) -> void:
	_shown += delta
	_progress = move_toward(_progress, _target, delta * 0.6)
	_bar.value = _progress


func _run() -> void:
	var tree := get_tree()
	await tree.process_frame
	ResourceLoader.load_threaded_request(_scene_path)
	var progress: Array = []
	while true:
		var status := ResourceLoader.load_threaded_get_status(_scene_path, progress)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_target = 0.4 * float(progress[0]) if not progress.is_empty() else 0.0
			await tree.process_frame
		else:
			break
	var packed := ResourceLoader.load_threaded_get(_scene_path) as PackedScene
	if packed == null:
		push_error("LoadingScreen: could not load %s" % _scene_path)
		queue_free()
		return
	_target = 0.45
	_progress = 0.45   # (it cannot move while the town is being built: show where it will stand)
	_bar.value = _progress
	# (let the bar be drawn once: building the town keeps the main thread busy for a while)
	await tree.process_frame
	await tree.process_frame
	tree.change_scene_to_packed(packed)
	var waited := 0.0
	while waited < TIMEOUT and not _world_stands():
		waited += get_process_delta_time()
		await tree.process_frame
	for i in SETTLE_FRAMES:
		await tree.process_frame
	_target = 1.0
	_progress = 1.0
	_bar.value = 1.0
	while _shown < MIN_SECONDS:
		await tree.process_frame
	var tween := create_tween()
	tween.tween_property(_cover, "modulate:a", 0.0, FADE_OUT)
	await tween.finished
	queue_free()


## Is the world there and finished? (also moves the bar on: scene built, warm-up done, creator open)
func _world_stands() -> bool:
	var tree := get_tree()
	var scene := tree.current_scene
	if scene == null or scene.scene_file_path != _scene_path:
		return false
	_target = maxf(_target, 0.6)
	if tree.get_first_node_in_group("players") == null:
		return false
	var site := tree.get_first_node_in_group("warehouse_site")
	if site != null:
		_target = maxf(_target, 0.75)
		if not site.warm_up_done:
			return false
	_target = maxf(_target, 0.92)
	return not (_wait_for_creator and CharacterCreator.active == null and IntroCinematic.active == null)
