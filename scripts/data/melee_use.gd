class_name MeleeUse
extends ItemUse
## Swinging the item as a weapon (see SwingAction). Click for a quick swing; hold to wind up and let go for a harder one:
## every number with a `_full` twin goes from the first to the second with the wind-up.

@export var damage: float = 14.0
@export var damage_full: float = 30.0
@export var stance_damage: float = 18.0       ## people stand up to 40 (see Stance)
@export var stance_damage_full: float = 45.0
@export var push: float = 3.0                 ## how hard it throws somebody it floors
@export var push_full: float = 8.0
@export var reach: float = 2.1
@export var cone_degrees: float = 60.0
@export var charge_seconds: float = 0.9       ## holding this long (after the wind-up) is a full swing
@export var energy: float = 2.0
@export var car_damage: float = 4.0
@export var car_damage_full: float = 12.0
@export var smash_limit: float = 4.5          ## breaks the props a car breaks at this speed (m/s) or slower
@export var force: float = 6.0                ## how hard (m/s) it lands on things
@export var force_full: float = 14.0
@export var heft: float = 1.0                 ## the swing takes this many times as long
## Long enough to take everything in its arc along: all the things in it are hit, not just the first straight ahead, and
## people behind a wall are left alone.
@export var sweeps: bool = false
@export var verb: String = "Swing"            ## for the hint
@export var hit_sound: StringName = &"swing_hit"
@export var hit_stat: StringName = &""        ## counted when it hurts somebody


func make_action() -> HeldAction:
	var action := SwingAction.new()
	action.use = self
	return action
