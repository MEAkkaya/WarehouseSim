class_name ChaseCamera
extends RefCounted
## What makes the outside camera (riding in third person, watching yourself fly) feel like a real thing: it has weight,
## and it is solid.
##
## WEIGHT: the camera hangs on what it follows by a spring. When that changes speed, the camera first carries on the
## way it was going and then comes back: barely at all when you pedal, brake or steer, and clearly when you hit
## something. The Player reports every change of speed (`feel`) and adds `offset` to where the camera should be.
##
## SOLID: `keep_out` pulls the camera in towards what it watches, so it never ends up inside or behind a wall.

const STIFFNESS := 6.0      ## how fast it comes back (higher = shorter, smaller jolt)
const DAMPING := 0.72       ## 1 = comes back without a little swing past
const GENTLE_SHARE := 0.3   ## how much of an ordinary change of speed it feels (pedalling, braking, turning)
const HARD_FROM := 0.7      ## m/s lost or gained within one physics tick: from here it counts as a knock...
const HARD_FULL := 2.5      ## ...and from here the camera carries all of it on
const UPWARD_SHARE := 0.5   ## jumps and landings move it less than running into things
const LONGEST := 1.4        ## the furthest it gets from its place (m)
const ABSURD := 40.0        ## a change this big is a teleport, not a knock (m/s)
const RADIUS := 0.24        ## how far the camera stays away from surfaces
const LET_OUT := 6.0        ## how fast it moves back out once the way is clear again

## How far the camera is from its place right now (world, m).
var offset: Vector3 = Vector3.ZERO

var _velocity: Vector3 = Vector3.ZERO
var _reach: float = 1.0     # the share of the way out to its place that it dares to be


func reset() -> void:
	offset = Vector3.ZERO
	_velocity = Vector3.ZERO
	_reach = 1.0


## What the camera follows changed speed by `change` (m/s) since the last physics tick.
func feel(change: Vector3) -> void:
	var size := change.length()
	if size > ABSURD:
		return
	var felt := change * lerpf(GENTLE_SHARE, 1.0, smoothstep(HARD_FROM, HARD_FULL, size))
	felt.y *= UPWARD_SHARE
	_velocity -= felt


## Once per rendered frame: the spring.
func update(delta: float) -> void:
	var left := minf(delta, 0.1)
	while left > 0.0:
		var step := minf(left, 1.0 / 120.0)   # (small steps: the same swing at 30 and at 200 frames a second)
		_velocity += (-offset * STIFFNESS * STIFFNESS - _velocity * 2.0 * DAMPING * STIFFNESS) * step
		offset += _velocity * step
		left -= step
	if offset.length() > LONGEST:
		offset = offset.limit_length(LONGEST)
		_velocity = _velocity.slide(offset.normalized())


## Where the camera may be when it wants to be at `wanted`. `anchor` is the thing it watches (surely in the open),
## `pivot` the point above it that the camera swings round. Coming closer is instant, going back out is smooth.
func keep_out(space: PhysicsDirectSpaceState3D, anchor: Vector3, pivot: Vector3, wanted: Vector3, skip: Array[RID], delta: float) -> Vector3:
	var centre := clear_point(space, anchor, pivot, skip)
	var arm := wanted - centre
	var length := arm.length()
	if length < 0.01:
		return wanted
	var share := clampf(room(space, centre, arm, skip) / length, 0.0, 1.0)
	if share < _reach:
		_reach = share
	else:
		_reach = lerpf(_reach, share, 1.0 - exp(-LET_OUT * delta))
	return centre + arm * _reach


## `to`, or as close to it as a straight line from `from` gets without meeting the world.
static func clear_point(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, skip: Array[RID]) -> Vector3:
	var way := to - from
	if way.length() < 0.01:
		return to
	return from + way.normalized() * minf(way.length(), room(space, from, way, skip))


## How far a camera can go from `from` along `arm` before it bumps into the world (metres).
static func room(space: PhysicsDirectSpaceState3D, from: Vector3, arm: Vector3, skip: Array[RID]) -> float:
	var ball := SphereShape3D.new()
	ball.radius = RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis(), from)
	query.motion = arm
	query.collision_mask = 1
	query.exclude = skip
	var free: float = arm.length() * space.cast_motion(query)[0]
	# (the sweep ignores what it already touches at the start, such as the wall you lie against: a ray does not)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + arm, 1, skip))
	if not hit.is_empty():
		free = minf(free, maxf(0.0, from.distance_to(hit.position) - RADIUS - 0.01))
	return free
