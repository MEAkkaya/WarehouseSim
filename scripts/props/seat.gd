class_name Seat
extends Interactable
## Somewhere to sit: a bench. Aim at it and press E; E, Space or a move key gets you up again.
## Put this on the bench's own StaticBody3D. The bench runs along its local x and its front (where your knees go) is +z.

## Where the floor is, relative to the node's origin (metres).
@export var floor_y: float = 0.0
## Height of the seat's top above that floor.
@export var seat_height: float = 0.45
## How far along +z from the origin you rest your weight.
@export var seat_depth: float = 0.0
## How far to each side of the middle you can sit: you sit where you aim, within this.
@export var half_length: float = 0.55
## A bench without a back can be sat on from either side: you face the side you came from.
@export var both_sides: bool = false


func can_interact(who: Node) -> bool:
	var player := who as Player
	return player != null and player.seat == null and not player.busy and not player.frozen


func get_prompt(_who: Node) -> String:
	return "Sit down"


func interact(who: Node) -> void:
	(who as Player).sit_down(self)
	super(who)


## The floor under you when you sit (-z = the way you face), for someone aiming at `aimed` and standing at `from`.
func get_place(aimed: Vector3, from: Vector3) -> Transform3D:
	var frame := global_transform.orthonormalized()
	var front := -1.0 if both_sides and (frame.affine_inverse() * from).z < 0.0 else 1.0
	var along := clampf((frame.affine_inverse() * aimed).x, -half_length, half_length)
	var turn := Basis(Vector3.UP, PI if front > 0.0 else 0.0)
	return frame * Transform3D(turn, Vector3(along, floor_y, seat_depth * front))
