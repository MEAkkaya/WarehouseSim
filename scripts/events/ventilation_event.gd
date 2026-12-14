extends WarehouseEvent
## Ventilation Inspection: industrial fans bolted to the WALLS blow through the building, each one at an
## odd angle (turned sideways and tilted up or down, never square to the wall). The air pushes you (and
## light items) along; a fan that points upwards can lift you off the floor.

const FAN_COUNT := 9
## Metres from the floor: the fans hang on the walls between these heights.
const HEIGHT_RANGE := Vector2(2.6, 6.5)
## The wind speed of a fan (m/s), the length and width of its air column.
const STRENGTH := Vector2(6.0, 9.0)
const COLUMN_LENGTH := Vector2(11.0, 16.0)
const COLUMN_WIDTH := 2.6


func _start() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var placed := 0
	var attempts := 0
	while placed < FAN_COUNT and attempts < 300:
		attempts += 1
		if _try_fan(rng):
			placed += 1


## Picks a spot in the hall, looks north, south, east or west from there and, if the first thing that way is a wall
## (group "fan_walls": the outer walls and the reserve stock's walls), bolts a fan to it.
func _try_fan(rng: RandomNumberGenerator) -> bool:
	var area := WarehouseLayout.BUILDING.grow(-1.0)
	var from := Vector3(rng.randf_range(area.position.x, area.end.x), rng.randf_range(HEIGHT_RANGE.x, HEIGHT_RANGE.y),
			rng.randf_range(area.position.y, area.end.y))
	var direction: Vector3 = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT][rng.randi() % 4]
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * 80.0)
	query.collision_mask = 1
	var hit := interior.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or not (hit.collider as Node).is_in_group("fan_walls"):
		return false
	var normal: Vector3 = hit.normal
	if absf(normal.y) > 0.3 or (hit.position as Vector3).distance_to(from) < 3.0:
		return false
	# An odd angle: turned 20-45 degrees to either side and 10-35 degrees up or down.
	var yaw := deg_to_rad(rng.randf_range(20.0, 45.0)) * (1.0 if rng.randf() < 0.5 else -1.0)
	var pitch := deg_to_rad(rng.randf_range(10.0, 35.0)) * (1.0 if rng.randf() < 0.5 else -1.0)
	var axis := (Basis(Vector3.UP, yaw) * normal).normalized()
	axis = (Basis(axis.cross(Vector3.UP).normalized(), pitch) * axis).normalized()
	var fan := FanZone.new()
	add_to_interior(fan)
	fan.build(hit.position, normal, axis, rng.randf_range(STRENGTH.x, STRENGTH.y), rng.randf_range(COLUMN_LENGTH.x, COLUMN_LENGTH.y), COLUMN_WIDTH)
	return true
