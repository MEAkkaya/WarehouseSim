class_name EventData
extends Resource
## A special event the crazy boss can order for a day (data/events/*.tres). At most
## ONE event runs per day and many days have none. The behaviour lives in the effect
## script, a script that extends WarehouseEvent.
##
## To add an event: write scripts/events/my_event.gd (extends WarehouseEvent), then
## right-click data/events -> New Resource -> EventData and point `effect_script` at it.

@export var id: StringName = &""
## Name shown on the announcement and the phone's notice board.
@export var title: String = "Event"
## What the boss tells the employees (and what the player must do).
@export_multiline var description: String = ""
## The script that makes it happen (extends WarehouseEvent).
@export var effect_script: Script

## Only for a COMBINATION (several events on the same day, made by `combo`): the events that run together.
## A combination has no effect script of its own.
var combined: Array[EventData] = []


## A made-up event that runs `parts` all at once (2 or 3 of them): its title and description list them all.
static func combo(parts: Array[EventData]) -> EventData:
	var result := EventData.new()
	var titles: PackedStringArray = []
	var texts: PackedStringArray = []
	for part in parts:
		titles.append(part.title)
		texts.append("%s: %s" % [part.title, part.description])
	result.id = StringName("combo_" + "_".join(PackedStringArray(parts.map(func(p: EventData) -> String: return String(p.id)))))
	result.title = " + ".join(titles)
	result.description = "%d EVENTS AT ONCE!\n%s" % [parts.size(), "\n".join(texts)]
	result.combined = parts
	return result
