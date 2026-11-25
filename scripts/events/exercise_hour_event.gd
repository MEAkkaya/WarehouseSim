extends WarehouseEvent
## Mandatory Exercise Hour: the boss has installed trampolines and treadmills - lots of them, between the
## shelves (in the aisles, lined up with the aisle) and across the corridors. A trampoline throws you into
## the air; a treadmill is a conveyor belt that carries you along while you stand on it - whether you like
## where it goes or not. Loose items on them bounce or ride along too.

@export var trampolines: int = 16
@export var treadmills: int = 16
## Share of them that stand in the shelf aisles (the rest is on the corridor's work floor).
@export var aisle_share: float = 0.7


func _start() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for k in trampolines:
		_place(BounceZone.Kind.TRAMPOLINE, rng)
	for k in treadmills:
		_place(BounceZone.Kind.TREADMILL, rng)


func _place(kind: BounceZone.Kind, rng: RandomNumberGenerator) -> void:
	var zone := BounceZone.new()
	zone.kind = kind
	var treadmill := kind == BounceZone.Kind.TREADMILL
	zone.size = Vector3(1.5, 0.4, 3.4) if treadmill else Vector3(1.9, 0.4, 1.9)
	zone.belt_direction = Vector3(0, 0, -1 if rng.randf() < 0.5 else 1)
	var regions := ground_regions()
	if rng.randf() < aisle_share and not regions.is_empty():
		# In an aisle between two rows of shelves: the zone lies along the aisle.
		var region := regions[rng.randi() % regions.size()]
		var corridor := rng.randi() % region.corridor_count
		var along := rng.randf_range(zone.size.z / 2.0 + 0.6, region.corridor_length - zone.size.z / 2.0 - 0.6)
		zone.position = region.to_global(Vector3(corridor * region.pitch + region.pitch / 2.0, 0.0, -along))
		zone.rotation.y = region.global_rotation.y
	else:
		# On the corridor's work floor, lengthways or crossways.
		zone.position = random_work_floor_point(rng)
		zone.rotation.y = PI / 2.0 if rng.randf() < 0.5 else 0.0
	zone.build()
	add_to_interior(zone)
