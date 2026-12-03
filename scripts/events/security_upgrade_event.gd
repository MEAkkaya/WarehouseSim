extends WarehouseEvent
## Security Upgrade: lasers are installed. Every beam runs from a wall (or a shelf, or the roof) to the
## surface on the other side, however far that is: west-east, north-south, and some standing upright from
## the floor to the roof. Low beams must be jumped, high beams crawled under (crouch), the upright ones
## walked round (they cross aisles and corridors), or climb over the shelves instead. Touching a beam -
## with your body or with the box you carry - sets off the alarm: your multiplier is lost and the
## supervisors come running.

const BEAM_HEIGHTS: Array[float] = [0.35, 0.8, 1.55, 1.7]
const COOLDOWN := 4.0
## How many beams of each kind, and the shortest beam worth putting up (metres).
const COUNT_WEST_EAST := 6
const COUNT_NORTH_SOUTH := 6
const COUNT_UPRIGHT := 5
const MIN_LENGTH := 5.0
const MIN_UPRIGHT_LENGTH := 5.0
const REACH := 80.0
## How close (metres) the body's axis may come to a beam, and the carried box's middle.
const BEAM_THICKNESS := 0.03
const BOX_REACH := 0.35

# Each beam: {from: Vector3, to: Vector3} in world coordinates (any direction).
var _beams: Array[Dictionary] = []
var _cooldown: float = 0.0
var _material: StandardMaterial3D


func _start() -> void:
	_material = StandardMaterial3D.new()
	_material.albedo_color = Color(1.0, 0.1, 0.1)
	_material.emission_enabled = true
	_material.emission = Color(1.0, 0.1, 0.1)
	_material.emission_energy_multiplier = 3.0
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_place_beams(rng, COUNT_WEST_EAST, Vector3.RIGHT)
	_place_beams(rng, COUNT_NORTH_SOUTH, Vector3.BACK)
	_place_beams(rng, COUNT_UPRIGHT, Vector3.UP)


## Puts up `count` beams along `axis`: pick a free spot (on the work floor or in an aisle), shoot a ray
## both ways to the first solid surface, and stretch the beam between the two hits.
func _place_beams(rng: RandomNumberGenerator, count: int, axis: Vector3) -> void:
	var placed := 0
	var attempts := 0
	while placed < count and attempts < count * 40:
		attempts += 1
		var spot := random_work_floor_point(rng) if rng.randf() < 0.4 else random_aisle_point(rng)
		var origin := spot
		if axis == Vector3.UP:
			origin.y = 0.6   # (the beam stands on the floor: the way down is short, so it is not tested for length)
		else:
			origin.y = BEAM_HEIGHTS[rng.randi() % BEAM_HEIGHTS.size()] + 0.1
		var first := _surface(origin, axis)
		var second := _surface(origin, -axis, axis == Vector3.UP)
		if first == Vector3.INF or second == Vector3.INF:
			continue
		var length := first.distance_to(second)
		if length < (MIN_UPRIGHT_LENGTH if axis == Vector3.UP else MIN_LENGTH):
			continue
		_make_beam(first, second)
		placed += 1


## The first solid surface from `origin` along `direction` (Vector3.INF if the way is free or the spot
## itself is inside something). Loose items are ignored.
func _surface(origin: Vector3, direction: Vector3, allow_close: bool = false) -> Vector3:
	var space := interior.get_world_3d().direct_space_state
	var skip: Array[RID] = []
	if player != null:
		skip.append(player.get_rid())
	for _try in 8:
		var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * REACH)
		query.exclude = skip
		query.collision_mask = 1
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return Vector3.INF
		var collider := hit.collider as Object
		if collider is WorldItem:
			skip.append((collider as CollisionObject3D).get_rid())
			continue
		var point: Vector3 = hit.position
		return Vector3.INF if (point.distance_to(origin) < 0.2 and not allow_close) else point
	return Vector3.INF


func _make_beam(from: Vector3, to: Vector3) -> void:
	_beams.append({"from": from, "to": to})
	var beam := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.025, 0.025, from.distance_to(to))
	mesh.material = _material
	beam.mesh = mesh
	var direction := (to - from).normalized()
	var up := Vector3.UP if absf(direction.y) < 0.9 else Vector3.RIGHT
	beam.transform = Transform3D(Basis.looking_at(direction, up), (from + to) / 2.0)
	add_to_interior(beam)


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if _cooldown > 0.0 or player == null or not GameState.on_shift:
		return
	var shape := player.get_node("CollisionShape3D") as CollisionShape3D
	var capsule := shape.shape as CapsuleShape3D
	# The body: the capsule's axis (a vertical segment).
	var feet := player.global_position + Vector3.UP * capsule.radius
	var head := player.global_position + Vector3.UP * (capsule.height - capsule.radius)
	var has_box := player.carried != null
	var box_point := Vector3.ZERO
	if has_box:
		box_point = player.carried.global_position + Vector3.UP * player.carried.stack_height * 0.5
	for beam in _beams:
		var from: Vector3 = beam.from
		var to: Vector3 = beam.to
		if _segment_distance(feet, head, from, to) < capsule.radius + BEAM_THICKNESS:
			_alarm(feet.lerp(head, 0.5))
			return
		if has_box and _point_distance(box_point, from, to) < BOX_REACH:
			_alarm(box_point)
			return


## Shortest distance between the segments p1-q1 and p2-q2.
static func _segment_distance(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s := 0.0
	var t := 0.0
	if a <= 0.00001 and e <= 0.00001:
		return p1.distance_to(p2)
	if a <= 0.00001:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= 0.00001:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b := d1.dot(d2)
			var denominator := a * e - b * b
			s = clampf((b * f - c * e) / denominator, 0.0, 1.0) if denominator > 0.00001 else 0.0
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	return (p1 + d1 * s).distance_to(p2 + d2 * t)


static func _point_distance(point: Vector3, from: Vector3, to: Vector3) -> float:
	var ab := to - from
	var t := clampf((point - from).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return point.distance_to(from + ab * t)


## A beam was touched: the siren, red light flashing where it happened, the beams flaring - and the supervisors come.
func _alarm(at: Vector3) -> void:
	_cooldown = COOLDOWN
	GameState.multiplier = 1.0
	GameState.multiplier_changed.emit(GameState.multiplier, GameState.shift_earnings)
	Cues.play(self, &"siren", -7.0)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.08, 0.05)
	lamp.omni_range = 9.0
	lamp.light_energy = 0.0
	add_to_interior(lamp)
	lamp.global_position = at + Vector3.UP * 0.6
	var flash := lamp.create_tween().set_loops(5)
	flash.tween_property(lamp, "light_energy", 5.0, 0.12)
	flash.parallel().tween_property(_material, "emission_energy_multiplier", 11.0, 0.12)
	flash.tween_property(lamp, "light_energy", 0.0, 0.36)
	flash.parallel().tween_property(_material, "emission_energy_multiplier", 3.0, 0.36)
	get_tree().create_timer(2.5).timeout.connect(lamp.queue_free)
	var manager := interior.get_node_or_null("SupervisorManager") as SupervisorManager
	if manager != null:
		manager.alert_all()
