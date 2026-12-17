class_name FurnitureData
extends Resource
## A piece of furniture you can buy for your home (the furniture store's clerk sells them: see Talker). It shows in your
## flat once bought (HomeFurniture) and may give a permanent perk. Buy them in any order.
##
## To add one: right-click data/furniture -> New Resource -> FurnitureData, give it a `scene` and a `slot`.

@export var id: StringName = &""
@export var display_name: String = "Furniture"
@export var price: int = 100
@export_multiline var description: String = ""
## Energy gained from a full night's sleep. The best owned item counts.
@export var sleep_restore: float = 0.0
## Off-shift energy regeneration is multiplied by the product of these.
@export var regen_multiplier: float = 1.0
## Added to the maximum energy.
@export var max_energy_bonus: float = 0.0
@export_group("In the flat")
## What is put in the flat (a scene or a model).
@export var scene: PackedScene
## Where in the flat it goes: &"bed" replaces your bed (the dearest bed you own is the one shown), any other name is a
## marker under `HomeFurniture` (&"living", &"rug_a", &"rug_b", &"corner", &"kitchen", &"reading").
@export var slot: StringName = &""
## Multiplies the colours of the model (tints the bed of the dearer tiers).
@export var tint: Color = Color.WHITE


## What it does, for the shop: the perk and then the description.
func get_description() -> String:
	var parts: PackedStringArray = []
	if sleep_restore > 0.0:
		parts.append("a night takes away %d%% tiredness" % roundi(sleep_restore))
	if regen_multiplier != 1.0:
		parts.append("resting x%.2f" % regen_multiplier)
	if max_energy_bonus > 0.0:
		parts.append("max energy +%d" % roundi(max_energy_bonus))
	var perk := ", ".join(parts)
	if description == "":
		return perk if perk != "" else "Just looks nice."
	return description if perk == "" else "%s (%s)" % [description, perk]
