class_name GolfAction
extends SwingAction
## The golf club. Running, or looking ahead, it is swung like any weapon (SwingAction). Going slowly and LOOKING DOWN you
## take a golf stance, side on as a golfer stands: the club rests on the ground before you, holding the left button draws it
## back to your right and letting go swings it through to your LEFT. A ball lying there is hit that way; with none there,
## one from your pocket is set down first. With a golf drone in your hotbar the view follows the ball (BallCam).

enum Golf { AWAY, ADDRESS, BACKSWING, DOWNSWING, FOLLOW }

const ENTER_PITCH := -0.66       ## radians: look this far down to take the stance...
const LEAVE_PITCH := -0.52       ## ...and above this it is over
const SLOW_SPEED := 2.2          ## m/s: walking counts as slow, running does not
const ADDRESS_DISTANCE := 0.68   ## where the ball lies in front of your feet
const PIVOT := Vector3(-0.1, 0.9, -0.18)   ## the hands' turning point, from the feet (-z = forward, -x = left)
const CLUB_LENGTH := 0.95
const TOE_REACH := 0.06          ## the middle of the face, out along the blade from the shaft...
const BEHIND_BALL := 0.05        ## ...and how far the shaft stands back from the ball
const DOWN_SECONDS := 0.2
const FOLLOW_SECONDS := 0.55
const BACK_LEAST := 25.0         ## degrees of backswing for a tap...
const BACK_MOST := 115.0         ## ...and for everything you have
## How high the ball goes follows your eyes: barely past the stance angle lofts it, far down drives it low.
const STEEP_PITCH := -1.15
const LOFT_LOW := 3.0            ## degrees, looking at your feet...
const LOFT_HIGH := 24.0          ## ...and looking just far enough down

var _golf: Golf = Golf.AWAY
var _golf_time: float = 0.0
var _power: float = 0.0
var _angle: float = 0.0          ## the club's swing, degrees (negative = drawn back, 0 = at the ball)
var _ball: WorldItem = null
var _club: Node3D = null
var _released_ball: bool = false


func _exit_tree() -> void:
	_leave_stance()
	if _club != null and is_instance_valid(_club):
		_club.queue_free()


func press() -> void:
	if _golf == Golf.AWAY:
		super.press()
		return
	if _golf != Golf.ADDRESS or not GameState.can_exert():
		return
	if not is_instance_valid(_ball):
		_ball = _tee_up()
	_golf = Golf.BACKSWING
	_golf_time = 0.0
	_power = 0.0
	_released_ball = false


func cancel() -> void:
	super.cancel()
	_leave_stance()


## In the stance the button is for the ball, even with one (or something else loose) under the crosshair. Something you
## click to use - a shop's stand - still comes first.
func wants_click() -> bool:
	if _golf == Golf.AWAY:
		return super.wants_click()
	var focus := player.interactor.focused
	return focus is WorldItem or not (is_instance_valid(focus) and focus.can_interact(player)
			and Interactor.action_for(focus) == &"interact")


func in_stance() -> bool:
	return _golf != Golf.AWAY


func hides_hand() -> bool:
	return _golf != Golf.AWAY


func speed_factor() -> float:
	if _golf == Golf.ADDRESS:
		return 0.45
	if _golf != Golf.AWAY:
		return 0.0
	return super.speed_factor()


func get_hint() -> String:
	return "[Hold left click] Hit the ball" if _golf != Golf.AWAY else super.get_hint()


func _process(delta: float) -> void:
	var golf := use as GolfClubUse
	if not can_act():
		cancel()
		return
	var pitch := player.get_look_pitch()
	if _golf == Golf.AWAY:
		super._process(delta)
		if not is_swinging() and pitch < ENTER_PITCH and player.is_on_floor() and player.get_ground_speed() < SLOW_SPEED:
			_enter_stance()
		return
	_golf_time += delta
	match _golf:
		Golf.ADDRESS:
			if pitch > LEAVE_PITCH or player.get_ground_speed() > SLOW_SPEED or not player.is_on_floor():
				_leave_stance()
				return
			_angle = move_toward(_angle, 0.0, 200.0 * delta)
			_watch_ball()
		Golf.BACKSWING:
			_power = clampf(_golf_time / golf.ball_charge_seconds, 0.0, 1.0)
			_angle = -lerpf(BACK_LEAST, BACK_MOST, _power)
			player.hud.set_throw_power(_power)
			_released_ball = _released_ball or not Input.is_action_pressed("interact")
			if _released_ball and _golf_time > 0.12:
				player.hud.set_throw_power(-1.0)
				_golf = Golf.DOWNSWING
				_golf_time = 0.0
				GameState.exert(use.energy * (1.0 + _power))
				Cues.play(player, &"swing", -10.0)
		Golf.DOWNSWING:
			var k := clampf(_golf_time / DOWN_SECONDS, 0.0, 1.0)
			_angle = lerpf(-lerpf(BACK_LEAST, BACK_MOST, _power), 0.0, k * k)
			if k >= 1.0:
				_hit_ball()
				_golf = Golf.FOLLOW
				_golf_time = 0.0
		Golf.FOLLOW:
			var k := clampf(_golf_time / FOLLOW_SECONDS, 0.0, 1.0)
			_angle = lerpf(0.0, lerpf(20.0, 100.0, _power), 1.0 - (1.0 - k) * (1.0 - k))
			if k >= 1.0:
				_golf = Golf.ADDRESS
				_golf_time = 0.0
				_ball = null
	_place_club()


func _enter_stance() -> void:
	_golf = Golf.ADDRESS
	_golf_time = 0.0
	_angle = 0.0
	_ball = null
	if _club == null:
		_club = item.create_visual()      # (its head is at the bottom: the origin)
		_club.top_level = true
		_club.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_club)
	_club.visible = true
	_watch_ball()
	_place_club()


func _leave_stance() -> void:
	if _golf == Golf.AWAY:
		return
	if _golf == Golf.BACKSWING and player.hud != null:
		player.hud.set_throw_power(-1.0)
	_golf = Golf.AWAY
	_light_ball(null)
	if _club != null:
		_club.visible = false


func _forward() -> Vector3:
	return -Basis(Vector3.UP, player.get_look_yaw()).z


## Where the ball goes: to your left.
func _target() -> Vector3:
	return -Basis(Vector3.UP, player.get_look_yaw()).x


## While the drone's view follows the ball you stay as you are.
func can_act() -> bool:
	return is_instance_valid(player.ball_cam) or super.can_act()


func _has_drone() -> bool:
	var golf := use as GolfClubUse
	for entry in player.inventory.slots:
		if entry != null and entry.kind == InventoryEntry.Kind.ITEM and entry.item.id == golf.drone_id:
			return true
	return false


## Where the club head rests: at the ball, or on the ground straight ahead.
func _address_spot() -> Vector3:
	if is_instance_valid(_ball):
		return _ball.global_position + Vector3.UP * 0.01
	var spot := player.global_position + _forward() * ADDRESS_DISTANCE
	var query := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 0.7, spot + Vector3.DOWN * 0.8, 1, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if not hit.is_empty() else spot


## The ball at your feet, if there is one: the club goes to it and it lights up.
func _watch_ball() -> void:
	var golf := use as GolfClubUse
	var best: WorldItem = null
	var best_score := 0.8
	var ideal := player.global_position + _forward() * ADDRESS_DISTANCE
	for node in get_tree().get_nodes_in_group("world_items"):
		var ball := node as WorldItem
		if ball == null or ball.item == null or ball.item.id != golf.ball_id or ball.linear_velocity.length() > 0.6:
			continue
		var to := ball.global_position - player.global_position
		if absf(to.y) > 0.5 or to.dot(_forward()) < 0.2:
			continue
		var score := Vector2(ball.global_position.x - ideal.x, ball.global_position.z - ideal.z).length()
		if score < best_score:
			best = ball
			best_score = score
	_light_ball(best)


func _light_ball(ball: WorldItem) -> void:
	if ball == _ball:
		return
	if is_instance_valid(_ball):
		_ball.set_highlighted(false)
	_ball = ball
	if is_instance_valid(_ball):
		_ball.set_highlighted(true)


## No ball at your feet: one out of your pocket goes down there. (Null if you have none: a practice swing.)
func _tee_up() -> WorldItem:
	var golf := use as GolfClubUse
	for i in player.inventory.size():
		var entry := player.inventory.slots[i]
		if entry != null and entry.kind == InventoryEntry.Kind.ITEM and entry.item != null and entry.item.id == golf.ball_id:
			var ball := WorldItem.spawn_loose(entry.item, player.get_parent(), _address_spot() + Vector3.UP * 0.005)
			player.inventory.remove_at(i)
			ball.set_highlighted(true)
			return ball
	return null


func _hit_ball() -> void:
	if not is_instance_valid(_ball):
		return
	var golf := use as GolfClubUse
	var target := _target()
	var lift := clampf(inverse_lerp(STEEP_PITCH, ENTER_PITCH, player.get_look_pitch()), 0.0, 1.0)
	var loft := deg_to_rad(lerpf(LOFT_LOW, LOFT_HIGH, lift) * smoothstep(0.05, 0.5, _power))   # (a tap is a putt: it rolls)
	var speed := lerpf(golf.ball_speed_min, golf.ball_speed_max, pow(_power, 1.3))
	_ball.set_highlighted(false)
	_ball.sleeping = false
	_ball.global_position += Vector3.UP * 0.02
	_ball.linear_velocity = (target * cos(loft) + Vector3.UP * sin(loft)) * speed
	var shot := GolfShot.new()
	shot.ignore = [player.get_rid()]
	_ball.add_child(shot)
	if _has_drone():
		player.watch_ball(_ball, target)
	_ball = null
	Stats.add(&"golf_shots")
	Cues.play(player, &"golf_hit", -6.0, lerpf(0.85, 1.15, _power))
	player.add_shake(0.1 + 0.2 * _power, 0.15)


## The club hangs from the hands, turned about them by the swing: toe away from you, face to the target.
func _place_club() -> void:
	var yaw := Basis(Vector3.UP, player.get_look_yaw())
	var pivot := player.global_position + yaw * PIVOT
	var target := _target()
	var spot := _address_spot() - _forward() * TOE_REACH - target * BEHIND_BALL
	var rest := spot - pivot
	var up := -rest.normalized()                     # along the shaft, to the hands
	var toe := _forward().slide(up).normalized()
	var held := Basis(toe, up, toe.cross(up))        # (the face is the model's -z: that comes out on the target's side)
	var swing := Basis(rest.cross(target).normalized(), deg_to_rad(_angle))   # negative angle = drawn back, to the right
	var head := pivot + swing * (rest.normalized() * clampf(rest.length(), 0.8, CLUB_LENGTH + 0.1))
	_club.global_transform = Transform3D(swing * held, head)
