class_name SwingAction
extends HeldAction
## A weapon in the hand: the left button winds it up (hold for harder), letting go swings it across. Everybody in the arc
## is hit; cars get dented and light street props go over.

enum State { READY, WINDUP, STRIKE, RECOVER }

const WINDUP_SECONDS := 0.14     ## the least there is before the swing comes
const STRIKE_SECONDS := 0.16
const IMPACT_AT := 0.55          ## of the strike
const RECOVER_SECONDS := 0.26
## The hand at the top of the wind-up and at the end of the swing: rotation (degrees) and shift.
const BACK_TURN := Vector3(35.0, -20.0, -50.0)
const BACK_SHIFT := Vector3(0.08, 0.1, 0.04)
const THROUGH_TURN := Vector3(-80.0, 30.0, 75.0)
const THROUGH_SHIFT := Vector3(-0.3, -0.02, -0.12)

var use: MeleeUse = null

var _state: State = State.READY
var _time: float = 0.0
var _charge: float = 0.0
var _released: bool = false
var _landed: bool = false


func press() -> void:
	if _state != State.READY or not GameState.can_exert():
		return
	_state = State.WINDUP
	_time = 0.0
	_charge = 0.0
	_released = false


func cancel() -> void:
	if _state == State.WINDUP:
		player.hud.set_throw_power(-1.0)
	_state = State.READY


## True while the swing or the wind-up is on.
func is_swinging() -> bool:
	return _state != State.READY


func get_hint() -> String:
	return "[Left click] " + use.verb


func speed_factor() -> float:
	return 0.7 if _state == State.WINDUP else 1.0


func _process(delta: float) -> void:
	if _state == State.READY:
		return
	if not can_act():
		cancel()
		return
	_time += delta / use.heft
	match _state:
		State.WINDUP:
			_charge = clampf((_time - WINDUP_SECONDS) * use.heft / use.charge_seconds, 0.0, 1.0)
			_released = _released or not Input.is_action_pressed("interact")
			if _time > WINDUP_SECONDS + 0.1:
				player.hud.set_throw_power(_charge)
			if _released and _time >= WINDUP_SECONDS:
				_strike()
		State.STRIKE:
			if not _landed and _time >= STRIKE_SECONDS * IMPACT_AT:
				_landed = true
				_land()
			if _time >= STRIKE_SECONDS:
				_state = State.RECOVER
				_time = 0.0
		State.RECOVER:
			if _time >= RECOVER_SECONDS:
				_state = State.READY


func _strike() -> void:
	player.hud.set_throw_power(-1.0)
	_state = State.STRIKE
	_time = 0.0
	_landed = false
	GameState.exert(use.energy * (1.0 + _charge))
	player.body.play_upper_action(&"jab_right", 1.1 / use.heft)   # (what others and the mirrors see)
	Cues.play(player, &"swing", -10.0, 1.0 / sqrt(use.heft))


## The moment it connects.
func _land() -> void:
	var forward := -Basis(Vector3.UP, player.get_look_yaw()).z
	var damage := lerpf(use.damage, use.damage_full, _charge)
	var stance := lerpf(use.stance_damage, use.stance_damage_full, _charge)
	var push := lerpf(use.push, use.push_full, _charge)
	var connected := false
	for person in Strike.people_in_arc(get_tree(), player.global_position, forward, use.reach, use.cone_degrees, maxf(1.6, use.reach * 0.3)):
		if use.sweeps and not _in_the_open(person):
			continue
		person.take_hit(player.global_position, damage, false, stance, push)
		if use.hit_stat != &"":
			Stats.add(use.hit_stat)
		connected = true
	if use.sweeps:
		connected = _sweep_things(forward) or connected
	# things (a short weapon): what is straight ahead of the eyes, or else at waist height
	var eye := player.camera.global_position
	var waist := player.global_position + Vector3.UP * 0.7
	var space := player.get_world_3d().direct_space_state
	for ray: Array in [] if use.sweeps else [[eye, -player.camera.global_transform.basis.z], [waist, forward], [player.global_position + Vector3.UP * 0.3, forward]]:
		var query := PhysicsRayQueryParameters3D.create(ray[0], ray[0] + ray[1] * use.reach, 0xFFFFFFFF, [player.get_rid()])
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and Strike.object(hit, forward, lerpf(use.force, use.force_full, _charge),
				lerpf(use.car_damage, use.car_damage_full, _charge), use.smash_limit):
			connected = true
			break
	if connected:
		Cues.play(player, use.hit_sound if Cues.fetch(use.hit_sound) != null else &"swing_hit", -6.0)
		player.add_shake(0.25 + 0.35 * _charge, 0.2)


## No wall between you and them?
func _in_the_open(person: Node3D) -> bool:
	var from := player.global_position + Vector3.UP * 1.2
	var query := PhysicsRayQueryParameters3D.create(from, person.global_position + Vector3.UP * 1.0, 1, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.collider == person.get_parent() or hit.collider is WorldItem


## A long thing comes round: every car and prop in the arc, each once.
func _sweep_things(forward: Vector3) -> bool:
	var space := player.get_world_3d().direct_space_state
	var seen := {}
	var any := false
	for height: float in [0.35, 1.1]:
		var from := player.global_position + Vector3.UP * height
		for step in range(-5, 6):
			var way := forward.rotated(Vector3.UP, deg_to_rad(use.cone_degrees) * step / 5.0)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * use.reach, 0xFFFFFFFF, [player.get_rid()]))
			if hit.is_empty():
				continue
			var key := "%d:%d" % [hit.collider_id, 0 if hit.collider is Car else int(hit.shape)]
			if seen.has(key):
				continue
			seen[key] = true
			any = Strike.object(hit, way, lerpf(use.force, use.force_full, _charge),
					lerpf(use.car_damage, use.car_damage_full, _charge), use.smash_limit) or any
	return any


func hand_pose() -> Transform3D:
	var back := _pose(BACK_TURN, BACK_SHIFT)
	var through := _pose(THROUGH_TURN, THROUGH_SHIFT)
	match _state:
		State.WINDUP:
			var k := smoothstep(0.0, 1.0, clampf(_time / WINDUP_SECONDS, 0.0, 1.0))
			var pose := Transform3D.IDENTITY.interpolate_with(back, k * (0.7 + 0.3 * _charge))
			pose.origin += Vector3(sin(_time * 47.0), sin(_time * 53.0), 0.0) * 0.006 * _charge
			return pose
		State.STRIKE:
			var k := clampf(_time / STRIKE_SECONDS, 0.0, 1.0)
			return back.interpolate_with(through, k * k * (3.0 - 2.0 * k))
		State.RECOVER:
			return through.interpolate_with(Transform3D.IDENTITY, smoothstep(0.0, 1.0, _time / RECOVER_SECONDS))
	return Transform3D.IDENTITY


## The hand turned about the grip.
func _pose(turn: Vector3, shift: Vector3) -> Transform3D:
	var basis := Basis.from_euler(turn * (PI / 180.0))
	var grip := grip_point()
	return Transform3D(basis, grip - basis * grip + shift)
