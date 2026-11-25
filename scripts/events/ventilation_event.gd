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


## Picks a spot in a room, looks at a wall from there and, if it is a real wall, bolts a fan to it.
func _try_fan(rng: RandomNumberGenerator) -> bool:
	var room := WarehouseLayout.LIGHT_ROOMS[rng.randi() % WarehouseLayout.LIGHT_ROOMS.size()]
	if room.position.x < 5.0:
		return false   # (the hall belongs to the always-loaded shell, not to the interior)
	var from := Vector3(rng.randf_range(room.position.x + 1.0, room.end.x - 1.0), rng.randf_range(HEIGHT_RANGE.x, HEIGHT_RANGE.y),
			rng.randf_range(room.position.y + 1.0, room.end.y - 1.0))
	var angle := rng.randf() * TAU
	var direction := Vector3(cos(angle), 0.0, sin(angle))
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * 40.0)
	query.collision_mask = 1
	var hit := interior.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or not hit.collider is CSGBox3D:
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
