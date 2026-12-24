class_name WorldItem
extends RigidBody3D
## ONE physical product lying in the world: on a shelf, on the floor, in a pile.
## Aim at it and it lights up; click to take THAT item (into the open box in your
## hands if it fits, otherwise your hotbar).
##
## On a shelf an item is "frozen" (it stays put and costs almost nothing). The
## moment it is dropped, knocked off by an earthquake, blown by a fan... it is
## unfrozen and becomes a normal falling, bouncing physics body.

## The shelf this item lies on (null for loose items).
var shelf: Shelf = null
var item: ItemData = null

## The collider of an item is at least this thick in every direction, in metres.
const MIN_THICKNESS := 0.05
## What loose things lie on: the world, and the doorsteps of the houses (those only stop things, not people: see `Doorstep` in the house scenes).
const SOLID_MASK := 1 | 128
## A thrown skateboard (an item with a `vehicle_scene`): it tumbles like any object and may land on its wheels, on its back or on
## its side. Lying still wheels down it becomes the rideable vehicle again; any other way up it stays an item: pick it up and place it.
var turns_into_vehicle: bool = false
var _still: float = 0.0
## An item that falls below this height (it got out of the world) is put back.
const KILL_HEIGHT := -5.0

static var _highlight_material: StandardMaterial3D = null
static var _size_cache: Dictionary = {}  # item id -> collision size


## Gives the item its model, collider and weight. Call before adding to the tree.
func setup(p_item: ItemData, p_shelf: Shelf = null, frozen_in_place: bool = true) -> void:
	item = p_item
	shelf = p_shelf
	mass = maxf(0.05, item.weight)
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = frozen_in_place
	collision_mask = SOLID_MASK
	gravity_scale = GameState.gravity_scale
	# Thrown items are fast and small: without continuous collision detection a bar thrown
	# at 15 m/s moves more than a wall is thick in one physics step and slips through it.
	continuous_cd = not frozen_in_place
	var visual := item.create_visual()  # origin at the bottom centre
	add_child(visual)
	var size := _collision_size(item)
	if item.ball_bounce > 0.0:
		_setup_ball(size)
		return
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# (A flat bar is only 3 cm thick: the collider is never thinner than MIN_THICKNESS.)
	box.size = Vector3(maxf(size.x, MIN_THICKNESS), maxf(size.y, MIN_THICKNESS), maxf(size.z, MIN_THICKNESS))
	size = box.size
	shape.shape = box
	shape.position = Vector3(0.0, size.y / 2.0, 0.0)
	add_child(shape)
	add_to_group("world_items")


## A ball: a round collider, so it rolls, and a springy one, so it bounces.
func _setup_ball(size: Vector3) -> void:
	var radius := maxf(size.y, MIN_THICKNESS) / 2.0
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	shape.shape = sphere
	shape.position = Vector3(0.0, radius, 0.0)
	add_child(shape)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = shape.position
	var surface := PhysicsMaterial.new()
	surface.bounce = item.ball_bounce
	surface.friction = 0.7
	physics_material_override = surface
	angular_damp = 0.6
	add_to_group("world_items")


## The item's footprint: the placeholder size, or the measured size of its model.
static func _collision_size(p_item: ItemData) -> Vector3:
	if not _size_cache.has(p_item.id):
		var visual := p_item.create_visual()
		var bounds := p_item.measure_visual(visual)
		visual.free()
		_size_cache[p_item.id] = bounds.size if bounds.size.length() > 0.001 else p_item.placeholder_size
	return _size_cache[p_item.id]


## Creates a loose item (a free physics body) and drops it into `parent`.
static func spawn_loose(p_item: ItemData, parent: Node, at: Vector3, velocity: Vector3 = Vector3.ZERO) -> WorldItem:
	var world_item := WorldItem.new()
	world_item.setup(p_item, null, false)
	world_item.position = at  # parents are at the world origin or the interior at 0,0,0
	parent.add_child(world_item)
	world_item.global_position = at
	world_item.linear_velocity = velocity
	return world_item


## Somebody of the town takes it in (a delivered pizza): it cannot be picked up any more and is gone a moment later.
func take_in(after: float = 1.5) -> void:
	remove_from_group("world_items")
	freeze = true
	collision_layer = 0
	set_physics_process(false)
	var tween := create_tween()
	tween.tween_interval(after)
	tween.tween_callback(queue_free)


## Makes the item a free physics body (it falls from where it is).
func release() -> void:
	if shelf != null:
		shelf.item_removed(self)
		shelf = null
	freeze = false
	continuous_cd = true
	sleeping = false
	set_physics_process(true)


func _ready() -> void:
	_last_safe = global_position
	set_physics_process(not freeze)  # frozen shelf items need no per-frame check


## Safety net: an item that somehow ends up far below the ground is dropped back at the
## last place it was safely above it (never lost for good).
func _physics_process(delta: float) -> void:
	_float_in_water(delta)
	if turns_into_vehicle:
		_check_landed(delta)
	if global_position.y > KILL_HEIGHT:
		if is_on_floor_estimate():
			_last_safe = global_position
		return
	global_position = _last_safe
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false


var _last_safe: Vector3 = Vector3.ZERO


## Still for a moment: wheels down it is a vehicle again, otherwise it stays as it fell.
func _check_landed(delta: float) -> void:
	if linear_velocity.length() > 0.15 or angular_velocity.length() > 0.4:
		_still = 0.0
		return
	_still += delta
	if _still < 0.4:
		return
	turns_into_vehicle = false
	if global_transform.basis.y.y < 0.85 or item == null or item.vehicle_scene == "" or Water.is_water(Vector2(global_position.x, global_position.z), -0.15):
		return
	var along := -global_transform.basis.z
	var yaw := atan2(-along.x, -along.z) if Vector2(along.x, along.z).length() > 0.05 else rotation.y
	Vehicle.spawn_from_item(item, get_parent(), global_position, yaw)
	queue_free()


## Loose things float in the lakes, so nothing dropped in the water (the rod...) is out of reach.
func _float_in_water(delta: float) -> void:
	var under := Water.level() - global_position.y
	if under <= 0.0 or not Water.is_water(Vector2(global_position.x, global_position.z)):
		return
	linear_velocity.y = move_toward(linear_velocity.y, clampf(under * 4.0, 0.0, 1.2), 25.0 * delta)
	linear_velocity.x *= 1.0 - minf(1.0, 2.0 * delta)
	linear_velocity.z *= 1.0 - minf(1.0, 2.0 * delta)
	angular_velocity *= 1.0 - minf(1.0, 2.0 * delta)


func is_on_floor_estimate() -> bool:
	return linear_velocity.length() < 0.5 and global_position.y > 0.0


# ---- Interaction -------------------------------------------------------------------

## Handled over and over, so it stays on the left mouse button (see Interactor).
func get_use_action() -> StringName:
	return &"interact"


func can_interact(who: Node) -> bool:
	var player := who as Player
	var box := player.carried
	if box != null and box.is_open and box.has_room(item.size):
		return true
	return player.inventory.has_room()


func get_prompt(who: Node) -> String:
	var player := who as Player
	var box := player.carried
	if box != null and box.is_open and box.has_room(item.size):
		return "Pack %s into the box (%d spaces, %.1f kg)" % [item.display_name, item.size, item.weight]
	return "Take %s (%.1f kg)" % [item.display_name, item.weight]


func interact(who: Node) -> void:
	var player := who as Player
	var box := player.carried
	if box != null and box.is_open and box.has_room(item.size):
		box.add_item(item)
	elif player.inventory.has_room():
		player.inventory.add(InventoryEntry.make_item(item, null))
	else:
		return
	if shelf != null:
		shelf.item_removed(self)
	queue_free()


## Lights the item up while the player looks at it.
func set_highlighted(on: bool) -> void:
	if _highlight_material == null:
		_highlight_material = StandardMaterial3D.new()
		_highlight_material.albedo_color = Color(1, 1, 1, 0.35)
		_highlight_material.emission_enabled = true
		_highlight_material.emission = Color(1, 0.95, 0.6)
		_highlight_material.emission_energy_multiplier = 1.4
		_highlight_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for node in find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_overlay = _highlight_material if on else null
