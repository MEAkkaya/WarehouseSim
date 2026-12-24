class_name HomeDoor
extends SwingDoor
## The door of YOUR flat. From the corridor it is an ordinary door. A new game starts with it locked: from the inside it will not
## open without the apartment key in your hotbar. The first time you use it with the key, the key is used up and the door is unlocked
## for good (`Tutorial.door_unlocked`): from then on it is a plain door. Old saves and anyone who never had the key
## (`Tutorial.needs_key` false) get a plain door too.

## A spot inside the flat (the bed): which side of the door counts as the inside.
@export var inside_path: NodePath = ^"../../Flat3/Furniture/Bed"


func _ready() -> void:
	super()
	var inside := get_node_or_null(inside_path) as Node3D
	if inside != null:
		inside_point = inside.global_position


## (The same block stands all over town: only the one called HomeApartment is yours.)
func _is_home() -> bool:
	var node := get_parent()
	while node != null:
		if node.name == &"HomeApartment":
			return true
		node = node.get_parent()
	return false


func _shut_in(who: Node) -> bool:
	return _is_home() and Tutorial.needs_key and not Tutorial.door_unlocked and is_inside((who as Node3D).global_position) and not Tutorial.has_key(who as Player)


func get_prompt(who: Node) -> String:
	if _known_locked and not _is_open and _shut_in(who):
		return "%s (%s)" % [locked_text, door_name]
	return super(who)


func interact(who: Node) -> void:
	if _is_home() and not _is_open and is_inside((who as Node3D).global_position) and Tutorial.needs_key and not Tutorial.door_unlocked:
		if _shut_in(who):
			_rattle()
			Cues.at(self, &"rattle", 2.0)
			_known_locked = true
			(who as Player).interactor.remember(self)
			(who as Player).hud.deny()
			return
		Tutorial.use_key(who as Player)      # the lock takes the key
		Tutorial.unlock_door()
		Cues.at(self, &"door_unlock", 2.0)
	super(who)
