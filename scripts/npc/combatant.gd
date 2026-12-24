class_name Combatant
extends Node3D
## The fighting side of a person (a street person, a coworker, a shopkeeper): HEALTH, a TEMPER and a fist. Add it as a child of
## the person's body (WalkingNPC and Talker do it themselves); it sits at the person's feet and joins the group "fighters",
## which is where the player's jabs look for somebody to hit (PunchCombo calls `can_be_hit()` and `take_hit()`).
##
##  - A punch hurts. The person turns on you, raises their fists (the same `guard` stance as yours) and is ANGRY.
##  - An angry person who can walk (`mobile`) comes after you and jabs when you are close; one who cannot (a shopkeeper behind
##    a counter) holds their ground and jabs if you stay in reach. Your own guard halves what a jab costs you.
##  - They calm down when you get far away (or get in a car, or are knocked out). Health does not come back by itself.
##  - Health 0: they go down as a ragdoll, the ambulance comes, and some time later they get up again, healed.
## The person's body decides what "calm" means: while `is_busy()` a WalkingNPC does not follow its day.

signal calmed
signal got_up

## Which physics layer the people's bodies are on (the player's mask has it, the cars' do not: cars use their own distance check).
const PEOPLE_LAYER := 64

@export var max_health: float = 60.0
## How firmly they stand (see Stance): 40 for people; more for something that should not be floored easily.
@export var max_stance: float = 40.0
## Walks after you when angry (false: stands its ground).
@export var mobile: bool = true
@export var chase_speed: float = 2.7
## Seconds they lie there when beaten, before they get up healed.
@export var revive_seconds: float = 25.0
## Health points a jab of theirs costs you.
@export var punch_damage: float = 6.0

## How far a punch of theirs reaches, how close they come, and how far you must get before they give up.
const REACH := 1.9
const CLOSE_ENOUGH := 1.25
const FORGET_DISTANCE := 32.0
## Seconds between their jabs.
const JAB_GAP := 1.15
## The jab clips (the same two as the player's), the second in the clip when the fist lands.
const JABS: Array[StringName] = [&"jab_left", &"jab_right"]
const JAB_IMPACT := 0.18

var health: float = 60.0
var angry: bool = false
var down: bool = false
var stance: Stance = null

## Seconds on the floor after a blow that floors them (they are not beaten: they get up and are angry).
const FLOORED_SECONDS := 3.0
## Seconds from lying to the start of the standing-up move.
const RISE_BLEND := 0.5

var _body: Node3D = null
var _model: HumanModel = null
var _capsule: CollisionShape3D = null
var _cooldown: float = 0.0
var _next_jab: int = 0
var _far_time: float = 0.0
var _rest_yaw: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _sequence: int = 0
var _rising: bool = false


func _ready() -> void:
	_body = get_parent() as Node3D
	_model = _body.get_node_or_null("Model") as HumanModel
	_capsule = _body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_rest_yaw = _body.rotation.y
	health = max_health
	stance = Stance.new(max_stance)
	add_to_group("fighters")


## Whether a punch can still land on them.
func can_be_hit() -> bool:
	return not down


func is_busy() -> bool:
	return angry or down


## A blow landed: `from` is where it came from, `damage` the health lost, `stance_damage` what it takes off their stance
## (at nothing they are floored) and `push` how hard it throws them if it floors them.
func take_hit(from: Vector3, damage: float, knockdown: bool = false, stance_damage: float = 0.0, push: float = 0.0) -> void:
	if down:
		return
	health = maxf(0.0, health - damage)
	var away := _body.global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	if health <= 0.0:
		_go_down(away, push)
		return
	if stance.hit(stance_damage) or knockdown:
		_floor(away, maxf(push, 3.0))
		return
	if _body is CharacterBody3D:
		(_body as CharacterBody3D).velocity += away * 1.4   # a shove
	_get_angry()
	if stance.is_shaken() and stance_damage > 0.0:
		_stumble(away)


## Nearly off their feet: they reel back, and their next jab waits.
func _stumble(away: Vector3) -> void:
	_cooldown = maxf(_cooldown, 1.4)
	if _body is CharacterBody3D:
		(_body as CharacterBody3D).velocity += away * 2.2
	if _model != null:
		var tween := create_tween()
		tween.tween_property(_model, "rotation:x", 0.3, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(_model, "rotation:x", 0.0, 0.45).set_trans(Tween.TRANS_SINE)


## Knocked off their feet (not beaten): a ragdoll thrown `push` hard, then they climb to their feet where they landed.
func _floor(away: Vector3, push: float) -> void:
	down = true
	angry = false
	_sequence += 1
	var mine := _sequence
	Stats.add(&"knockdowns")
	if _capsule != null:
		_capsule.set_deferred("disabled", true)
	if _body is CharacterBody3D:
		(_body as CharacterBody3D).velocity = Vector3.ZERO
	if _model != null:
		_model.set_guard(false)
		_model.start_ragdoll(away * push * 13.0 + Vector3.UP * push * 5.0)
	await get_tree().create_timer(FLOORED_SECONDS).timeout
	if mine != _sequence or not is_inside_tree():
		return
	if _model != null:
		var rising := rise()
		if rising > 0.0:
			await get_tree().create_timer(rising).timeout
			if mine != _sequence or not is_inside_tree():
				return
	if _capsule != null:
		_capsule.disabled = false
	down = false
	_get_angry()


## Gets up out of the ragdoll: a walker where they came to lie (the bones glide from there into standing up), somebody
## behind a counter at their post. Returns how long it takes.
func rise() -> float:
	if _model == null or not _model.is_limp():
		return 0.0
	if not mobile:
		_model.stop_ragdoll()
		if not _model.animations.has_animation(&"standing_up"):
			return 0.0
		var speed := 1.6
		_model.play_stand_up(speed)
		return _model.animations.get_animation(&"standing_up").length / speed
	var lying := _model.capture_ragdoll_pose()
	var hips := _model.get_ragdoll_position()
	var query := PhysicsRayQueryParameters3D.create(hips + Vector3.UP * 0.6, hips + Vector3.DOWN * 3.0, 1)
	var found := _body.get_world_3d().direct_space_state.intersect_ray(query)
	_body.global_position = Vector3(hips.x, found.position.y if not found.is_empty() else _body.global_position.y, hips.z)
	_model.stop_ragdoll()
	return _model.get_up_from(lying, _body, RISE_BLEND)


func _get_angry() -> void:
	if angry:
		_far_time = 0.0
		return
	angry = true
	_far_time = 0.0
	_cooldown = 0.5
	if _model != null:
		_model.set_guard(true)


func _calm_down() -> void:
	if not angry:
		return
	angry = false
	if _model != null:
		_model.set_guard(false)
	if _body is CharacterBody3D:
		(_body as CharacterBody3D).velocity = Vector3.ZERO
	calmed.emit()
	if not _body.has_method("follow_schedule"):
		# someone who stands in one place turns back to the way they stood
		var from := _body.rotation.y
		var tween := create_tween()
		tween.tween_method(func(k: float) -> void: _body.rotation.y = lerp_angle(from, _rest_yaw, k), 0.0, 1.0, 0.7)


func _physics_process(delta: float) -> void:
	stance.update(delta)
	if not angry or down:
		return
	var player := get_tree().get_first_node_in_group("players") as Player
	if player == null:
		return
	var to := player.global_position - _body.global_position
	to.y = 0.0
	var distance := to.length()
	# they let go when you are far away, in a vehicle, or out cold
	if player.vehicle != null or player.frozen or GameState.health <= 0.0:
		_far_time += delta * 3.0
	elif distance > FORGET_DISTANCE:
		_far_time += delta
	else:
		_far_time = maxf(0.0, _far_time - delta)
	if _far_time > 4.0:
		_calm_down()
		return
	if distance > 0.05:
		_body.rotation.y = lerp_angle(_body.rotation.y, atan2(-to.x, -to.z), clampf(9.0 * delta, 0.0, 1.0))
	if mobile and _body is CharacterBody3D:
		var walker := _body as CharacterBody3D
		var wanted := to.normalized() * chase_speed if distance > CLOSE_ENOUGH and distance < FORGET_DISTANCE else Vector3.ZERO
		walker.velocity.x = move_toward(walker.velocity.x, wanted.x, 14.0 * delta)
		walker.velocity.z = move_toward(walker.velocity.z, wanted.z, 14.0 * delta)
		walker.velocity.y = 0.0 if walker.is_on_floor() else walker.velocity.y - _gravity * delta
		walker.move_and_slide()
	_cooldown -= delta
	if _cooldown <= 0.0 and distance <= REACH and player.vehicle == null and not player.frozen:
		_cooldown = JAB_GAP + randf() * 0.5
		_jab(player)


## Throws one jab; if the player is still in front of the fist when it lands, they feel it.
func _jab(player: Player) -> void:
	var clip := JABS[_next_jab]
	_next_jab = (_next_jab + 1) % JABS.size()
	if _model != null:
		_model.play_upper_action(clip, 1.2)
	var mine := _sequence
	await get_tree().create_timer(JAB_IMPACT).timeout
	if mine != _sequence or down or not angry or not is_instance_valid(player):
		return
	var to := player.global_position - _body.global_position
	to.y = 0.0
	if to.length() <= REACH + 0.35:
		player.take_punch(_body.global_position, punch_damage, 4.0)


## Beaten: a ragdoll, the ambulance, and later back on their feet.
func _go_down(away: Vector3, push: float = 0.0) -> void:
	down = true
	if angry:
		angry = false
		calmed.emit()
	_sequence += 1
	Stats.add(&"fights_won")
	if _capsule != null:
		_capsule.set_deferred("disabled", true)
	if _body is CharacterBody3D:
		(_body as CharacterBody3D).velocity = Vector3.ZERO
	if _model != null:
		_model.set_guard(false)
		_model.start_ragdoll(away * maxf(70.0, push * 13.0) + Vector3.UP * 22.0)
	Traffic.call_ambulance(_body.global_position)
	await get_tree().create_timer(revive_seconds).timeout
	if not down or not is_inside_tree():
		return
	_revive()


## Hurt by a car or a blast. `lethal` false leaves them at 1 health at least. True when this took the last of it (then call
## `go_down_limp` once they are flying).
func hurt(amount: float, lethal: bool = true) -> bool:
	if down or amount <= 0.0:
		return false
	health = maxf(0.0 if lethal else minf(health, 1.0), health - amount)
	return health <= 0.0


## Dead to the world after a car or a blast (WalkingNPC did the ragdoll itself): the ambulance comes, and later they get up healed.
## The ambulance is called for this and for a beaten person only: anybody just thrown down gets up by themselves.
func go_down_limp() -> void:
	if down:
		return
	down = true
	if angry:
		angry = false
		calmed.emit()
	_sequence += 1
	if _capsule != null:
		_capsule.set_deferred("disabled", true)
	Traffic.call_ambulance(_body.global_position)
	await get_tree().create_timer(revive_seconds).timeout
	if not down or not is_inside_tree():
		return
	_revive()


## Flung by an explosion or a car (WalkingNPC does the ragdoll itself): they start no fight over it.
func _revive() -> void:
	if _rising:
		return
	_rising = true
	var seconds := rise()
	if seconds > 0.0:
		await get_tree().create_timer(seconds).timeout
	_rising = false
	if not is_inside_tree():
		return
	health = max_health
	stance.refill()
	if _capsule != null:
		_capsule.disabled = false
	down = false
	got_up.emit()
