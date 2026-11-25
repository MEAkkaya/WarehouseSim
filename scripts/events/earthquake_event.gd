extends WarehouseEvent
## Earthquake Aftershock: the building shakes for about one second (a hard camera shake) and the
## shelves throw their goods: every item on a shelf near you is shaken loose and thrown up and sideways,
## so for a moment the air is full of flying products that then rain down and pile up on the floor. A few
## whole stacks of shelving collapse as well. Aftershocks come back every 30 seconds.
##
## (Items on shelves are frozen in place - fixed, costing nothing. The quake un-freezes them, which is what
## the player never does by walking or jumping on the shelves.)

## How long the shaking lasts, in seconds.
const SHAKE_SECONDS := 1.0
## Items within this distance of the player are thrown (the rest stays: nobody sees it, and thousands of
## free bodies would cost too much), at most MAX_ITEMS of them (the nearest ones).
const RANGE := 32.0
const MAX_ITEMS := 650
## How many items are released per frame (so the quake never freezes the game).
const PER_FRAME := 90
## Launch speeds: up, and sideways (m/s).
const THROW_UP := Vector2(1.5, 5.0)
const THROW_SIDE := 3.5

@export var stacks_per_quake: int = 6

var _timer: Timer = null


func _start() -> void:
	_quake()
	_timer = Timer.new()
	_timer.wait_time = 30.0
	_timer.timeout.connect(_quake)
	add_child(_timer)
	_timer.start()


func _quake() -> void:
	if player == null:
		return
	player.add_shake(2.6, SHAKE_SECONDS)
	GameState.notice.emit("AFTERSHOCK! Shelves are collapsing!")
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var regions := ground_regions()
	for k in stacks_per_quake:
		var region := regions[rng.randi() % regions.size()]
		var corridor := rng.randi() % region.corridor_count
		var column := rng.randi_range(1, region.columns_per_side * 2)
		_collapse(region, corridor, column)
	_throw_shelf_items(rng)


## Shakes loose the items lying on the shelves round the player and throws them.
func _throw_shelf_items(rng: RandomNumberGenerator) -> void:
	var nearby: Array[WorldItem] = []
	for node in get_tree().get_nodes_in_group("world_items"):
		var world_item := node as WorldItem
		if world_item.shelf != null and world_item.global_position.distance_to(player.global_position) < RANGE:
			nearby.append(world_item)
	nearby.sort_custom(func(a: WorldItem, b: WorldItem) -> bool:
		return a.global_position.distance_squared_to(player.global_position) < b.global_position.distance_squared_to(player.global_position))
	if nearby.size() > MAX_ITEMS:
		nearby.resize(MAX_ITEMS)
	var count := 0
	for world_item in nearby:
		if not is_instance_valid(world_item) or world_item.shelf == null:
			continue
		_throw(world_item, rng)
		count += 1
		if count % PER_FRAME == 0:
			await get_tree().process_frame
			if not is_inside_tree():
				return


## Releases one item and sends it up and sideways, spinning.
func _throw(world_item: WorldItem, rng: RandomNumberGenerator) -> void:
	var at := world_item.global_position
	world_item.release()
	world_item.global_position = at
	var velocity := Vector3(rng.randf_range(-THROW_SIDE, THROW_SIDE), rng.randf_range(THROW_UP.x, THROW_UP.y),
			rng.randf_range(-THROW_SIDE, THROW_SIDE))
	world_item.linear_velocity = velocity
	world_item.angular_velocity = Vector3(rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0))


## Removes every layer of one stack and drops its items onto the floor.
func _collapse(region: StorageRegion, corridor: int, column: int) -> void:
	for level in range(1, region.levels + 1):
		var id := region.make_shelf_id(corridor, column, level)
		var shelf := region.get_shelf(id)
		if shelf == null:
			continue
		for world_item in shelf.get_items().duplicate():
			var item := world_item as WorldItem
			var at := item.global_position
			item.reparent(interior)
			item.release()
			item.global_position = at
			item.apply_central_impulse(Vector3(randf_range(-1, 1), randf_range(0.5, 2), randf_range(-1, 1)) * item.mass)
		region.shelves.erase(id)
		shelf.queue_free()
