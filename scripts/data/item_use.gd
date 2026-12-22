class_name ItemUse
extends Resource
## What a LEFT CLICK does with an item in your hand, instead of putting it down: give an ItemData one of these in its
## `use` field (a MeleeUse to swing it, a GolfClubUse...). For a new kind of function, extend this and return your own
## HeldAction from make_action().


func make_action() -> HeldAction:
	return null
