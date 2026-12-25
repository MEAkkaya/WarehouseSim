class_name Campfire
extends Interactable
## A campfire you can cook on (scenes/props/campfire.tscn). E opens CampfirePanel: one thing on the grate, Cook, one thing
## done. What can be cooked is data: an ItemData with `cooks_into` (only raw fish for now), and a big fish comes off as big.
## Flames, smoke, sparks and the flickering light run only while the player is within `near` metres.
##
## What lies on each fire is kept by its `fire_id` in a static table, so it is still there after a trip to the warehouse, and it
## is saved with the game.

signal changed

@export var fire_id: StringName = &"lake"
@export var near: float = 45.0
@export var cook_seconds: float = 6.0

## Longest (m) a fish is drawn on the grate.
const SHOWN_LENGTH := 0.75
const GRATE_Y := 0.52

static var _table: Dictionary = {}   # fire_id -> {"raw": id, "done": id, "left": seconds still to cook (0 = not cooking)}

var _effects: Array[CPUParticles3D] = []
var _light: OmniLight3D = null
var _burning: bool = false
var _look_in: float = 0.0
var _clock: float = 0.0
var _food: Node3D = null
var _sizzle: CPUParticles3D = null
var _voice: AudioStreamPlayer3D = null


static func reset() -> void:
	_table.clear()


static func get_save_data() -> Dictionary:
	return _table.duplicate(true)


static func load_save_data(data: Dictionary) -> void:
	_table.clear()
	for id: String in data:
		var saved: Dictionary = data[id]
		_table[id] = {"raw": str(saved.get("raw", "")), "done": str(saved.get("done", "")), "left": float(saved.get("left", 0.0))}


func _ready() -> void:
	_effects = [
		Fx.make({"one_shot": false, "amount": 44, "lifetime": 0.7, "direction": Vector3.UP, "spread": 11.0, "speed": [0.55, 1.35],
				"gravity": Vector3(0.0, 0.8, 0.0), "size": 0.3, "radius": 0.17, "glow": true,
				"color": Color(1.0, 0.42, 0.06, 1.0), "to_color": Color(0.75, 0.08, 0.0, 0.0)}),
		Fx.make({"one_shot": false, "amount": 18, "lifetime": 4.2, "direction": Vector3.UP, "spread": 9.0, "speed": [0.5, 0.9],
				"gravity": Vector3(0.12, 0.12, 0.05), "size": 0.75, "radius": 0.1, "grow": true,
				"color": Color(0.55, 0.55, 0.57, 0.17), "to_color": Color(0.75, 0.75, 0.78, 0.0)}),
		Fx.make({"one_shot": false, "amount": 7, "lifetime": 1.6, "direction": Vector3.UP, "spread": 28.0, "speed": [0.8, 1.9],
				"gravity": Vector3(0.1, 0.3, 0.0), "size": 0.022, "radius": 0.12, "glow": true,
				"color": Color(1.0, 0.75, 0.3, 1.0), "to_color": Color(1.0, 0.3, 0.05, 0.0)}),
	]
	for i in _effects.size():
		add_child(_effects[i])
		_effects[i].position = Vector3(0.0, [0.14, 0.95, 0.3][i], 0.0)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.58, 0.24)
	_light.omni_range = 7.5
	_light.visible = false
	_light.position = Vector3(0.0, 0.55, 0.0)
	add_child(_light)
	_show_food()


func _process(delta: float) -> void:
	_cook(delta)
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.5
		var camera := get_viewport().get_camera_3d()
		_burn(camera != null and camera.global_position.distance_to(global_position) < near)
	if _burning:
		_clock += delta
		_light.light_energy = 1.5 + 0.25 * sin(_clock * 11.0) + 0.18 * sin(_clock * 23.7 + 1.0) + 0.12 * sin(_clock * 5.3)


func _burn(on: bool) -> void:
	if on == _burning:
		return
	_burning = on
	_light.visible = on
	for effect in _effects:
		effect.emitting = on
	var stream := Cues.fetch(&"campfire_loop")
	if on and stream != null:
		if _voice == null:
			_voice = AudioStreamPlayer3D.new()
			_voice.stream = stream
			_voice.unit_size = 3.0
			_voice.max_distance = near
			_voice.volume_db = -6.0
			_voice.finished.connect(func() -> void:
				if _burning:
					_voice.play())
			add_child(_voice)
		_voice.play()
	elif _voice != null:
		_voice.stop()


# ---- cooking -------------------------------------------------------------------------------------------------------------

func _state() -> Dictionary:
	var key := String(fire_id)
	if not _table.has(key):
		_table[key] = {"raw": "", "done": "", "left": 0.0}
	return _table[key]


## What is on the grate / what is done (null = nothing).
func raw() -> ItemData:
	return ItemCatalog.find(_state().raw) if _state().raw != "" else null


func done() -> ItemData:
	return ItemCatalog.find(_state().done) if _state().done != "" else null


func is_cooking() -> bool:
	return _state().left > 0.0


## 0..1 of the thing that is cooking.
func progress() -> float:
	return 1.0 - _state().left / cook_seconds if is_cooking() else 0.0


func can_cook() -> bool:
	return raw() != null and done() == null and not is_cooking()


## What `item` turns into here, as big as it is itself (null = it cannot be cooked).
static func cooked_from(item: ItemData) -> ItemData:
	if item == null or item.cooks_into == &"":
		return null
	var plain := ItemCatalog.find(String(item.cooks_into))
	return ItemCatalog.sized(plain, item.size_factor) if plain != null and plain.sized else plain


## False = there is something on it already, or it cannot be cooked.
func put_on(item: ItemData) -> bool:
	if raw() != null or cooked_from(item) == null:
		return false
	_state().raw = String(item.id)
	_update()
	return true


## Takes it back off (half cooked is raw).
func take_raw() -> ItemData:
	var item := raw()
	_state().raw = ""
	_state().left = 0.0
	_update()
	return item


func take_done() -> ItemData:
	var item := done()
	_state().done = ""
	_update()
	return item


func start_cooking() -> void:
	if not can_cook():
		return
	_state().left = cook_seconds
	Cues.at(self, &"fish_sizzle", -4.0)
	_update()


func _cook(delta: float) -> void:
	if not is_cooking():
		return
	var state := _state()
	state.left = maxf(0.0, state.left - delta)
	if state.left > 0.0:
		return
	var cooked := cooked_from(raw())
	state.raw = ""
	state.done = String(cooked.id) if cooked != null else ""
	Stats.add(&"fish_cooked")
	Cues.at(self, &"fish_cooked", -4.0)
	_update()


func _update() -> void:
	_show_food()
	changed.emit()


## The fish on the grate, with steam while it cooks.
func _show_food() -> void:
	if _food != null:
		_food.queue_free()
		_food = null
	var item := done() if done() != null else raw()
	if item != null:
		_food = Node3D.new()
		var visual := item.create_visual()
		var bounds := item.measure_visual(visual)
		var shown := minf(1.0, SHOWN_LENGTH / maxf(bounds.size.z, 0.01))
		visual.scale = Vector3.ONE * shown
		visual.position = -bounds.get_center() * shown
		_food.add_child(visual)
		_food.basis = Basis(Vector3.UP, PI / 2.0) * Basis(Vector3.BACK, PI / 2.0)   # (on its side, along the grate)
		_food.position = Vector3(0.0, GRATE_Y + bounds.size.x * shown * 0.4, 0.0)
		add_child(_food)
	if _sizzle == null:
		_sizzle = Fx.make({"one_shot": false, "amount": 14, "lifetime": 1.1, "direction": Vector3.UP, "spread": 16.0, "speed": [0.4, 0.9],
				"gravity": Vector3(0.0, 0.3, 0.0), "size": 0.2, "radius": 0.18, "grow": true, "color": Color(0.95, 0.95, 0.95, 0.35)})
		add_child(_sizzle)
		_sizzle.position = Vector3(0.0, GRATE_Y + 0.08, 0.0)
	_sizzle.emitting = is_cooking()


# ---- using it ---------------------------------------------------------------------------------------------------------------

func can_interact(who: Node) -> bool:
	var player := who as Player
	return player.carried == null and not player.busy and not player.frozen


func get_prompt(_who: Node) -> String:
	return "Use the campfire"


func interact(who: Node) -> void:
	super(who)
	(who as Player).hud.campfire_panel.open_fire(self, who as Player)
