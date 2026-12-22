class_name HeldAction
extends Node
## The function of the item in the player's hand, while it is selected (made by its ItemUse, a child of the Player). The
## player passes on the left button and asks how the hand should move; a subclass does the rest in _process.

var player: Player = null
var item: ItemData = null


## Whether this left click is for the item (false = it goes on to whatever you aim at).
func wants_click() -> bool:
	if player.carried != null or player.inventory.showing_equipment:
		return false
	var focus := player.interactor.focused
	return not (is_instance_valid(focus) and focus.can_interact(player) and Interactor.action_for(focus) == &"interact")


## The left button went down.
func press() -> void:
	pass


## Stop whatever is going on (the phone came out, you got into something...).
func cancel() -> void:
	pass


## Where the hand holds the item, in the hand's own space: what a swing turns about.
func grip_point() -> Vector3:
	if item != null and item.hand_grip > 0.0:
		return player.get_hand_rest().affine_inverse() * item.hand_offset
	return Vector3(0.0, -0.2, 0.0)


## Added to the hand's resting place while it moves.
func hand_pose() -> Transform3D:
	return Transform3D.IDENTITY


## True when the action draws the item itself, somewhere else.
func hides_hand() -> bool:
	return false


func speed_factor() -> float:
	return 1.0


## The line for the hints on the left ("" = none).
func get_hint() -> String:
	return ""


## May the player be doing things with their hands right now?
func can_act() -> bool:
	return not player.frozen and not player.busy and not player.hud.phone.is_open and player.carried == null \
			and player.vehicle == null and player.seat == null and player.hands_in_view() \
			and not player.hud.dialogue.is_open
