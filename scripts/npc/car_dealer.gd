class_name CarDealer
extends Talker
## Vic at the car park: sells the cars of `Garage.MODELS`. A bought car appears in a free bay of the car park. Test drives are
## free (the cars in the shop window... are the cars in the lot: any car you buy is yours, the rest are the town's).


func _has_shop() -> bool:
	return true


func _shop_rows(player: Player) -> Array:
	var rows: Array = []
	for model in Garage.MODELS:
		var scene := load(model.scene) as PackedScene
		var id: StringName = model.id
		rows.append({"name": model.name, "text": "yours the moment you pay; it waits in the car park", "price": model.price,
				"picture": player.hud.scene_picture(scene, model.paint),
				"buy": func() -> bool: return _buy_car(id)})
	return rows


func _buy_car(id: StringName) -> bool:
	if not Garage.buy(id):
		return false
	Stats.add(&"shop_purchases")
	Cues.play(self, &"coin", -8.0)
	return true


func _open_shop(player: Player, dialogue: DialogueBox) -> void:
	if not Garage.has_free_bay():
		await dialogue.say(person_name, "The car park is full. Move one of yours and come back.")
		return
	await super(player, dialogue)
