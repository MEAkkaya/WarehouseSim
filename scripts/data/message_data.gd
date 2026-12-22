class_name MessageData
extends Resource
## A phone message that arrives by itself on a given day and hour (put a .tres of this in data/messages/).
## With a `quest_title` it offers a quest: the message gets an Accept button instead of Seen, and accepting puts the
## quest in the log. The quest is done when the Stats counter `goal_stat` has gone up by `goal_count` since accepting.

@export var id: StringName
@export var sender: String
@export_multiline var text: String
@export var from_day: int = 1                 ## it arrives on this day of the save (or as soon as it can after it)
@export_range(0.0, 23.9) var from_hour: float = 9.0
@export_group("Quest (leave the title empty for a plain message)")
@export var quest_title: String
@export var quest_description: String
@export var goal_stat: StringName             ## a Stats counter, e.g. pizzas_delivered, trash_fished (any catch)
@export var goal_count: int = 1
@export var reward: int = 0
@export_multiline var done_text: String       ## the message that comes when the quest is done (empty = none)
