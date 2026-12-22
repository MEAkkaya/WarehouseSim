class_name BmxRace
extends Node
## The BMX run: from the arena out over the town, through every gate of the course (data/courses/bmx_course.json) in any
## order. The clock stops at the last one; the fastest wins. Hold G to give up.

const COUNTDOWN := 3.0
const BIKE := "res://scenes/props/bike.tscn"
const GATE := "res://assets/models/event/checkpoint.glb"
const REACH := 1.9           ## how near (m) the middle of a gate the rider has to pass
const GIVE_UP_SECONDS := 1.0
const PACE := 7.2            ## m/s the best of the field averages over the straight lines between the gates
const RIVALS: Array[String] = ["Kit Sprocket", "Mags Haller", "Ollie Finch", "Ruby Chain", "Tam Wheeler"]

static var active: BmxRace = null

var time: float = 0.0
var taken: int = 0
var total: int = 0
var _player: Player = null
var _site: CoolKidsSite = null
var _ui: TourneyUI = null
var _bike: Vehicle = null
var _gates: Array[Node3D] = []
var _best_time: float = 0.0
var _countdown: float = COUNTDOWN
var _give_up: float = 0.0
var _over: bool = false


static func start(site: CoolKidsSite, player: Player) -> BmxRace:
	if active != null or site == null or site.arena == null or site.course == null or site.course.checkpoints.is_empty():
		return active
	var race := BmxRace.new()
	race._site = site
	race._player = player
	site.add_child(race)
	return race


func _ready() -> void:
	active = self
	_player.exit_vehicle(true)
	var at := _site.spot("BmxStart")
	_bike = _site.make_board(BIKE, at)
	_player.teleport_to(at.origin, at.basis.get_euler().y)
	_player.enter_vehicle(_bike)
	_player.frozen = true
	_ui = TourneyUI.new()
	add_child(_ui)
	total = _site.course.checkpoints.size()
	for point in _site.course.checkpoints:
		_gates.append(_make_gate(point))
	_best_time = par_time(at.origin, _site.course.checkpoints) if _site.course.best_seconds <= 0.0 else _site.course.best_seconds


## A gate: the ring, and a thin light over it that shows from far away.
func _make_gate(point: Vector3) -> Node3D:
	var gate := Node3D.new()
	add_child(gate)
	gate.global_position = point
	gate.add_child((load(GATE) as PackedScene).instantiate())
	var beam := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.12
	mesh.bottom_radius = 0.12
	mesh.height = 40.0
	mesh.radial_segments = 6
	beam.mesh = mesh
	beam.position.y = 21.5
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.8, 0.25, 0.3)
	beam.material_override = material
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate.add_child(beam)
	return gate


## What the best rider needs: the gates taken nearest-next, at PACE, with every metre of climbing costing extra.
static func par_time(from: Vector3, points: Array) -> float:
	var left := points.duplicate()
	var here := from
	var metres := 0.0
	while not left.is_empty():
		var best := 0
		for i in left.size():
			if here.distance_squared_to(left[i]) < here.distance_squared_to(left[best]):
				best = i
		var next: Vector3 = left[best]
		metres += here.distance_to(next) + maxf(0.0, next.y - here.y) * 4.0
		here = next
		left.remove_at(best)
	return metres / PACE + points.size() * 0.8


func _process(delta: float) -> void:
	if _over:
		return
	if _countdown > 0.0:
		_countdown -= delta
		_ui.show_clock(str(ceili(_countdown)), "0 / %d" % total)
		if _countdown <= 0.0:
			_player.frozen = false
		return
	time += delta
	for gate in _gates:
		if gate.visible and (_player.global_position + Vector3(0.0, 0.9, 0.0)).distance_to(gate.global_position) < REACH:
			gate.visible = false
			taken += 1
			Cues.play(self, &"checkpoint", -6.0)
		elif gate.visible:
			gate.rotation.y += delta * 1.5
	_ui.show_clock(TourneyUI.clock_text(time, true), "%d / %d" % [taken, total], "[G] Give up" if _give_up <= 0.0 else "Giving up...")
	_give_up = _give_up + delta if Input.is_physical_key_pressed(KEY_G) else 0.0
	if _give_up >= GIVE_UP_SECONDS:
		_end()
	elif taken >= total:
		_finish()


func _finish() -> void:
	_over = true
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var names := RIVALS.duplicate()
	names.shuffle()
	var table: Array = [["You", time]]
	for i in names.size():
		var factor := rng.randf_range(0.98, 1.02) if i == 0 else rng.randf_range(1.06 + i * 0.07, 1.14 + i * 0.1)
		table.append([names[i], _best_time * factor])
	table.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	var rows: Array = []
	for entry in table:
		rows.append([entry[0], TourneyUI.clock_text(entry[1], true), entry[0] == "You"])
	var prize := TourneyPrize.give("bmx", _player, _site) if table[0][0] == "You" else ""
	_player.frozen = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_ui.show_table("BMX RUN", rows, prize)
	await _ui.closed
	_end()


func _end() -> void:
	_over = true
	if is_instance_valid(_player):
		_player.frozen = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	active = null
	queue_free()


func _exit_tree() -> void:
	if active == self:
		active = null
