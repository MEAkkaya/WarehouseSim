class_name Fighter
extends CharacterBody3D
## A person you can punch (a test dummy for the fight system; the body is the HumanModel). It has health:
##  - a normal punch hurts and shoves it back a little,
##  - a hit with `knockdown` (the hook) also knocks it down: it plays `knocked_down`, lies there a moment and gets up with
##    `standing_up`,
##  - health 0: the body goes ragdoll for good (until `revive_seconds` later, when it gets up again at its starting spot,
##    so the dummies do not run out).
## It stands still or, with `wander_radius` > 0, strolls around its starting spot.

enum State { STANDING, KNOCKED_DOWN, GETTING_UP, DEAD }

@export var fighter_name: String = "Dummy"
@export var max_health: float = 60.0
## > 0: it walks to random spots within this distance of where it started.
@export var wander_radius: float = 0.0
@export var walk_speed: float = 1.2
## How long it lies on the floor after a knock-down before standing up (s).
@export var lie_seconds: float = 0.6
## Seconds after dying until it gets up again at its starting spot (0 = stays dead).
@export var revive_seconds: float = 25.0

var health: float = 60.0
var state: State = State.STANDING

var _home: Transform3D
var _sequence: int = 0   # counts knock-downs, so a sequence cut short by death does not resume later
var _wander_target: Vector3
var _wait_left: float = 1.0
var _label_left: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

@onready var _body: HumanModel = $Body
@onready var _capsule: CollisionShape3D = $CollisionShape3D
@onready var _label: Label3D = $Label


func _ready() -> void:
	add_to_group("fighters")
	add_to_group("named")
	health = max_health
	_home = global_transform
	_wander_target = global_position
	_refresh_label()


func _physics_process(delta: float) -> void:
	if state != State.STANDING:
		return
	if not is_on_floor():
		velocity.y -= _gravity * delta
	var wanted := Vector3.ZERO
	if wander_radius > 0.0:
		_wait_left -= delta
		var to := _wander_target - global_position
		to.y = 0.0
		if to.length() > 0.3:
			wanted = to.normalized() * walk_speed
			rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), clampf(6.0 * delta, 0.0, 1.0))
		elif _wait_left <= 0.0:
			var angle := randf() * TAU
			_wander_target = _home.origin + Vector3(cos(angle), 0.0, sin(angle)) * randf() * wander_radius
			_wait_left = randf_range(1.0, 4.0)
	velocity.x = move_toward(velocity.x, wanted.x, 12.0 * delta)
	velocity.z = move_toward(velocity.z, wanted.z, 12.0 * delta)
	move_and_slide()


func _process(delta: float) -> void:
	if _label_left > 0.0:
		_label_left -= delta
		if _label_left <= 0.0:
			_refresh_label()


## Whether a punch can still land on it.
func can_be_hit() -> bool:
	return state != State.DEAD


## A punch landed. `from` is where it came from (world), `damage` health points, `knockdown` for the heavy hit.
func take_hit(from: Vector3, damage: float, knockdown: bool, _stance_damage: float = 0.0, _push: float = 0.0) -> void:
	if state == State.DEAD:
		return
	health = maxf(0.0, health - damage)
	_label_left = 3.0
	_refresh_label()
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	if health <= 0.0:
		_die(away)
	elif state == State.STANDING:
		# Turn to face the attacker (so a fall goes backwards, away from them).
		rotation.y = atan2(away.x, away.z)
		if knockdown:
			_knock_down()
		else:
			velocity += away * 1.5   # a shove


func _knock_down() -> void:
	state = State.KNOCKED_DOWN
	_sequence += 1
	var mine := _sequence
	_capsule.set_deferred("disabled", true)
	velocity = Vector3.ZERO
	_body.play_action(&"knocked_down", 1.4)
	await _body.action_finished
	if mine != _sequence or state != State.KNOCKED_DOWN:
		return
	await get_tree().create_timer(lie_seconds).timeout
	if mine != _sequence or state != State.KNOCKED_DOWN:
		return
	state = State.GETTING_UP
	# (without the fall it never lay down: playing standing_up would snap it flat onto the floor)
	if _body.animations.has_animation(&"knocked_down"):
		_body.align_for_stand_up(self)
		_body.play_stand_up(1.5)
		await _body.action_finished
		if mine != _sequence or state != State.GETTING_UP:
			return
	_body.end_action()
	_capsule.disabled = false
	state = State.STANDING


## An explosion (or anything that flings people): thrown as a ragdoll for a few seconds, then back on its feet where it was.
func blast(from: Vector3, force: float) -> void:
	if state == State.DEAD:
		return
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	state = State.DEAD
	_sequence += 1
	_capsule.set_deferred("disabled", true)
	velocity = Vector3.ZERO
	_body.start_ragdoll(away * force + Vector3.UP * force * 0.45)
	await get_tree().create_timer(6.0).timeout
	if state == State.DEAD and health > 0.0:
		_revive()


func _die(away: Vector3) -> void:
	Stats.add(&"fights_won")
	state = State.DEAD
	_sequence += 1
	_capsule.set_deferred("disabled", true)
	velocity = Vector3.ZERO
	_body.start_ragdoll(away * 90.0 + Vector3.UP * 25.0)
	if revive_seconds > 0.0:
		await get_tree().create_timer(revive_seconds).timeout
		if state == State.DEAD:
			_revive()


func _revive() -> void:
	_body.stop_ragdoll()
	global_transform = _home
	health = max_health
	_capsule.disabled = false
	state = State.STANDING
	_refresh_label()


func get_character_name() -> String:
	return fighter_name


func _refresh_label() -> void:
	# only the health, and only just after a hit: the name shows when you look at them (NameSpotter)
	_label.visible = _label_left > 0.0
	_label.text = "%d/%d" % [roundi(health), roundi(max_health)]
