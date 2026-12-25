class_name ContactData
extends Resource
## Somebody who can end up in the phone's Contacts app (a .tres of this in data/contacts/). They are not in it until
## code says so, at a chosen moment in a conversation: `Contacts.add(&"mario")`.
## With a `reminder_stat` they text you when that Stats counter has not gone up for a while.

@export var id: StringName
@export var person_name: String
@export var role: String = ""                       ## a few words under the name
## You can call them: a node in the group "phone_lines" with `phone_id` = this id answers (`take_call(player)`, see PizzaCook).
@export var can_call: bool = false
@export_group("Gets in touch (leave the stat empty for never)")
@export var reminder_stat: StringName               ## doing this counts as having helped them, e.g. pizzas_delivered
@export var reminder_min_days: int = 5              ## they write after this many to...
@export var reminder_max_days: int = 7              ## ...this many days without it
@export_range(0.0, 23.9) var reminder_hour: float = 10.0
@export_multiline var reminder_text: String
