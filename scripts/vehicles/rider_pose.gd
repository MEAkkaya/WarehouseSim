class_name RiderPose
extends RefCounted
## Where a seated person's body goes. Every vehicle fills one in (Vehicle.get_rider_pose) and RiderIK bends the human
## skeleton to match. Positions are metres in the space of the vehicle's `visual` node (-z forward, x right).

## The pelvis.
var hips: Vector3 = Vector3(0.0, 1.0, 0.2)
## How far the pelvis, the upper body and the head are tipped forward from upright (radians).
var pelvis_lean: float = 0.3
var spine_lean: float = 0.7
var head_lean: float = 0.15
## The upper body tipped sideways from the vehicle (radians, positive = to the left).
var torso_roll: float = 0.0
## Wrists (on the grips / the wheel) and ankles (on the pedals / the floor).
var left_hand: Vector3 = Vector3.ZERO
var right_hand: Vector3 = Vector3.ZERO
var left_foot: Vector3 = Vector3.ZERO
var right_foot: Vector3 = Vector3.ZERO
## Moves the shoulders (x = away from the middle): the player's own view pushes them low and back, so the (headless)
## body does not fill the screen. Zero when seen from outside.
var shoulder_shift: Vector3 = Vector3.ZERO
## The way the body faces, turned from the vehicle's nose (radians, positive = to the left): sideways on a board.
var facing: float = 0.0
## The head turned from the way the body faces (radians, positive = to the left).
var head_turn: float = 0.0
## True: the hands just hang off the arms (balancing) instead of closing round grips.
var loose_hands: bool = false
## Loose hands: how much the back of the hand faces up rather than out (small = palms in, big = palms down).
var hand_top_up: float = 0.3
## Toes pointing down (radians).
var left_foot_pitch: float = 0.0
var right_foot_pitch: float = 0.0
