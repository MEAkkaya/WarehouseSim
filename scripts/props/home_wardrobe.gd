class_name HomeWardrobe
extends Interactable
## The wardrobe in your flat: put things from your hotbar away, or take them out (StoragePanel). The same wardrobe model
## stands in other people's flats and in shops; only the one inside the node `HomeApartment` opens.


func can_interact(who: Node) -> bool:
	var player := who as Player
	return not GameState.on_shift and not player.busy and not player.frozen and _is_home()


func get_prompt(_who: Node) -> String:
	return "Open the wardrobe"


func interact(who: Node) -> void:
	super(who)
	(who as Player).hud.storage_panel.open(who as Player)


func _is_home() -> bool:
	var node := get_parent()
	while node != null:
		if node.name == &"HomeApartment":
			return true
		node = node.get_parent()
	return false
