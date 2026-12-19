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

var _body: Node3D = null
var _model: HumanModel = null
var _capsule: CollisionShape3D = null
var _cooldown: float = 0.0
var _next_jab: int = 0
var _far_time: float = 0.0
var _rest_yaw: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _sequence: int = 0


func _ready() -> void:
	_body = get_parent() as Node3D
	_model = _body.get_node_or_null("Model") as HumanModel
	_capsule = _body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_rest_yaw = _body.rotation.y
	health = max_health
	add_to_group("fighters")


## Whether a punch can still land on them.
func can_be_hit() -> bool:
	return not down


func is_busy() -> bool:
	return angry or down


## A punch landed: `from` is where it came from, `damage` the health lost.
func take_hit(from: Vector3, damage: float, _knockdown: bool = false) -> void:
	if down:
		return
	health = maxf(0.0, health - damage)
	var away := _body.global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	if health <= 0.0:
		_go_down(away)
		return
	if _body is CharacterBody3D:
		(_body as CharacterBody3D).velocity += away * 1.4   # a shove
	_get_angry()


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
		player.take_punch(_body.global_position, punch_damage)


## Beaten: a ragdoll, the ambulance, and later back on their feet.
func _go_down(away: Vector3) -> void:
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
		_model.start_ragdoll(away * 70.0 + Vector3.UP * 22.0)
	Traffic.call_ambulance(_body.global_position)
	await get_tree().create_timer(revive_seconds).timeout
	if not down or not is_inside_tree():
		return
	_revive()


## Flung by an explosion or a car (WalkingNPC does the ragdoll itself): they start no fight over it.
func _revive() -> void:
	if _model != null:
		_model.stop_ragdoll()
	health = max_health
	if _capsule != null:
		_capsule.disabled = false
	down = false
	got_up.emit()
