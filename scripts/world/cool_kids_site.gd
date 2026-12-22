class_name CoolKidsSite
extends Node3D
## Where the Cool Kids set up (the node `Town/CoolKids` on the farm field). On the three days of the event the arena
## (scenes/events/cool_kids_arena.tscn: the platform, the guest, the stall) is put here, afterwards it is taken away. That
## happens only when you cannot see it: when the level loads and on GameState.world_refreshed (going home, to work, sleep).

const ARENA := "res://scenes/events/cool_kids_arena.tscn"
const BOARD := "res://scenes/props/skateboard.tscn"
const EAGLE_BIKE := "res://scenes/props/eagle_bike.tscn"
## Where the prize bike waits: beside the first bay of the car park (world x, y, z, yaw).
const EAGLE_SPOT := Vector4(70.7, 0.12, 166.6, -PI * 0.5)
## Half the size of the fenced ground (x, z), the same as the arena's pad.
const HALF := Vector2(23.0, 17.0)

var arena: Node3D = null
## The BMX course, built with the arena.
var course: BmxCourse = null
var _eagle: Vehicle = null
var _loaners: Array[Vehicle] = []
var _walls: StaticBody3D = null


func _ready() -> void:
	add_to_group("cool_kids")
	GameState.world_refreshed.connect(refresh)
	refresh.call_deferred()


func refresh() -> void:
	bring_eagle_bike()
	if CoolKids.is_on():
		if arena == null:
			arena = (load(ARENA) as PackedScene).instantiate() as Node3D
			add_child(arena)
			course = BmxCourse.new()
			arena.add_child(course)
			course.global_transform = Transform3D.IDENTITY
			course.load_file()
		_lay_boards()
	elif arena != null:
		arena.queue_free()
		arena = null
		course = null
		for board in _loaners:
			if is_instance_valid(board) and board.rider == null:
				board.queue_free()
		_loaners.clear()
		Messages.dismiss(&"coolkids")


## The prize bike, once won: it comes back to its place by the car park whenever the town is put straight.
func bring_eagle_bike() -> void:
	if not CoolKids.eagle_bike:
		return
	var at := Transform3D(Basis(Vector3.UP, EAGLE_SPOT.w), Vector3(EAGLE_SPOT.x, EAGLE_SPOT.y, EAGLE_SPOT.z))
	if not is_instance_valid(_eagle):
		_eagle = (load(EAGLE_BIKE) as PackedScene).instantiate() as Vehicle
		_eagle.transform = at   # (before _ready: where the save left it wins over this)
		get_tree().current_scene.add_child(_eagle)
	elif _eagle.rider == null:
		_eagle.global_transform = at


## A marker of the arena (BmxStart, SkateStart...), or the site itself while there is no arena.
func spot(marker: String) -> Transform3D:
	var node := arena.get_node_or_null(marker) as Node3D if arena != null else null
	return node.global_transform if node != null else global_transform


## The boards anybody may borrow, back on their places.
func _lay_boards() -> void:
	for board in _loaners:
		if is_instance_valid(board) and board.rider == null:
			board.queue_free()
	_loaners = _loaners.filter(func(b: Vehicle) -> bool: return is_instance_valid(b) and b.rider != null)
	for i in [1, 2]:
		_loaners.append(make_board(BOARD, spot("LoanBoard%d" % i)))


## A board that belongs to the event: it cannot be pocketed and is not saved.
func make_board(scene: String, at: Transform3D) -> Vehicle:
	var board := (load(scene) as PackedScene).instantiate() as Vehicle
	board.from_item = true
	board.transient = true
	board.pocketable = false
	add_child(board)
	board.global_transform = at
	return board


## An invisible fence round the ground while a tournament is on.
func set_fenced(on: bool) -> void:
	if _walls != null:
		_walls.queue_free()
		_walls = null
	if not on:
		return
	_walls = StaticBody3D.new()
	for side: Array in [[Vector3(HALF.x + 0.5, 6, 0), Vector3(1, 12, HALF.y * 2 + 2)], [Vector3(-HALF.x - 0.5, 6, 0), Vector3(1, 12, HALF.y * 2 + 2)],
			[Vector3(0, 6, HALF.y + 0.5), Vector3(HALF.x * 2 + 2, 12, 1)], [Vector3(0, 6, -HALF.y - 0.5), Vector3(HALF.x * 2 + 2, 12, 1)]]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = side[1]
		shape.shape = box
		shape.position = side[0]
		_walls.add_child(shape)
	add_child(_walls)
