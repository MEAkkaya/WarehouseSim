class_name Interactor
extends RayCast3D
## Lives under a player's camera and looks at whatever the player is aiming at.
## One instance per player, so there is no global "current target" - local co-op
## later just means a second Player scene with its own Interactor.
##
## It extends RayCast3D directly: set `target_position` in the inspector for the
## reach distance (default 2.5 m straight ahead along -Z).
##
## A target is ANY physics body that has the three interaction methods
## (can_interact, get_prompt, interact) - an Interactable (StaticBody3D) or a
## WorldItem (RigidBody3D). If it also has `set_highlighted(bool)`, it is lit up
## while you can interact with it.
##
## Which button: E (action `activate`) for things you USE (doors, vehicles, people, counters, machines, the bed...).
## Left click (action `interact`) for what you HANDLE over and over (items, boxes, bills, pallets, the belt,
## shop products): those say so with `get_use_action()`.

## Fired when the aimed-at thing changes (null = looking at nothing).
signal focus_changed(target: Node3D)
## Fired when the text to show changes. Empty string = hide the prompt.
signal prompt_changed(text: String)

## Who is doing the interacting (set by the Player in its _ready). Passed to
## targets so they know which player acted.
var user: Node = null
var focused: Node3D = null
var _highlighted: Node3D = null
var _last_prompt: String = ""
var _learned: Array[Node] = []
var _forget_wait: float = 0.0

## Walk further than this from something you found out about (a locked door) and you forget: it shows its standard text again.
const FORGET_DISTANCE := 5.0


## A door, a car... tells the Interactor what the player has just found out ("it is locked"). The prompt then shows what
## they know; once they walk away (`FORGET_DISTANCE`) the thing is asked to `forget()` and shows its standard text again.
## Nothing is saved: it is only what the player knows right now.
func remember(node: Node) -> void:
	if not _learned.has(node):
		_learned.append(node)


func _forget_far(delta: float) -> void:
	_forget_wait -= delta
	if _forget_wait > 0.0 or _learned.is_empty():
		return
	_forget_wait = 0.4
	var here := (user as Node3D).global_position
	for node in _learned.duplicate():
		var spot := node as Node3D
		if not is_instance_valid(spot):
			_learned.erase(node)
		elif spot.global_position.distance_to(here) > FORGET_DISTANCE:
			_learned.erase(node)
			spot.call(&"forget")


func _physics_process(delta: float) -> void:
	if user != null:
		_forget_far(delta)
	# RayCast3D updates itself every physics frame; we just read the result.
	var target: Node3D = null
	if is_colliding():
		var collider := get_collider() as Node3D
		# Walls and the floor have no get_prompt method, so they are never targets.
		if collider != null and collider.has_method("get_prompt"):
			target = collider

	if target != focused:
		focused = target
		focus_changed.emit(focused)

	# Light up the focused thing, but only while it can actually be used.
	var wanted: Node3D = null
	if is_instance_valid(focused) and focused.can_interact(user):
		wanted = focused
	if wanted != _highlighted:
		if is_instance_valid(_highlighted) and _highlighted.has_method("set_highlighted"):
			_highlighted.set_highlighted(false)
		_highlighted = wanted
		if _highlighted != null and _highlighted.has_method("set_highlighted"):
			_highlighted.set_highlighted(true)

	_update_prompt()


## Called by the Player when the interact key is pressed. Carrying state lives
## on the player, so targets receive `user` to read/modify it.
func try_interact() -> void:
	if is_instance_valid(focused) and focused.can_interact(user):
		focused.interact(user)


## The input action that uses `target`.
static func action_for(target: Node) -> StringName:
	return target.get_use_action() if target.has_method("get_use_action") else &"activate"


## True if this press is the button for what you are aiming at, and it can be used now.
func wants(event: InputEvent) -> bool:
	return is_instance_valid(focused) and focused.can_interact(user) and event.is_action_pressed(action_for(focused))


func _update_prompt() -> void:
	var text := ""
	if is_instance_valid(focused) and focused.can_interact(user):
		text = "[%s] %s" % ["E" if action_for(focused) == &"activate" else "Click", focused.get_prompt(user)]
		# (some things you USE with E can also be handled with a click: the skateboard can be pocketed)
		if focused.has_method("get_click_prompt") and not focused.get_click_prompt(user).is_empty():
			text += "\n[Click] %s" % focused.get_click_prompt(user)
	# Only emit on change so the HUD isn't spammed every physics tick.
	if text != _last_prompt:
		_last_prompt = text
		prompt_changed.emit(text)
