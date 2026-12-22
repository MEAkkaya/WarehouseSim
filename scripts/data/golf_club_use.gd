class_name GolfClubUse
extends MeleeUse
## A golf club: swung like any weapon, but going slowly and looking down you take a golf stance and hit balls instead
## (see GolfAction).

@export var ball_id: StringName = &"golf_ball"
## With this in the hotbar the view follows the ball you hit.
@export var drone_id: StringName = &"golf_drone"
@export var ball_speed_min: float = 4.0       ## m/s off the club for a tap (a putt)...
@export var ball_speed_max: float = 34.0      ## ...and for a full swing
@export var ball_charge_seconds: float = 1.3


func make_action() -> HeldAction:
	var action := GolfAction.new()
	action.use = self
	return action
