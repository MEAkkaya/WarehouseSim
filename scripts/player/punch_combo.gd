class_name PunchCombo
extends Node
## The player's bare-handed fighting: left click with empty hands throws punches in a fixed order, right - left - right hook,
## then starts again. Click again while a punch is on its way and the next one follows as soon as this one has landed.
## Each punch plays its Mixamo clip on the player's body (a HumanModel) and, at the moment the fist arrives, hits the nearest
## Fighter in front of the player. The hook is heavy and knocks the target down. Not clicking for a while starts the
## combo over with the right punch.

## [clip, playback speed, impact time in the clip (s), damage, knocks down]. (Impact times measured from the clips.)
const ATTACKS := [
	{"clip": &"punch_right", "speed": 1.5, "impact": 0.35, "damage": 8.0, "knockdown": false},
	{"clip": &"punch_left", "speed": 1.5, "impact": 0.60, "damage": 8.0, "knockdown": false},
	{"clip": &"hook_right", "speed": 2.0, "impact": 1.20, "damage": 16.0, "knockdown": true},
]
## Seconds after the last punch before the combo starts over.
const COMBO_RESET := 1.1
## How soon after the fist lands (s) the next punch may start.
const CHAIN_DELAY := 0.1
const REACH := 1.8
const CONE_DEGREES := 55.0

var player: Player = null
var body: HumanModel = null

var _next: int = 0
var _active: bool = false
var _time: float = 0.0
var _landed: bool = false
var _queued: bool = false
var _idle_time: float = 0.0


func _process(delta: float) -> void:
	if not _active:
		_idle_time += delta
		if _idle_time > COMBO_RESET:
			_next = 0
		return
	_time += delta
	var attack: Dictionary = ATTACKS[(_next + ATTACKS.size() - 1) % ATTACKS.size()]
	var impact: float = attack.impact / attack.speed
	var length: float = body.animations.get_animation(attack.clip).length / attack.speed
	if not _landed and _time >= impact:
		_landed = true
		_land(attack)
	if _queued and _time >= impact + CHAIN_DELAY:
		_start()
	elif _time >= length:
		_active = false
		_idle_time = 0.0
		body.end_action()


## True while a punch is being thrown (the player walks slower meanwhile).
func is_active() -> bool:
	return _active


## The click: throw the next punch (or line it up if one is on its way).
func request() -> void:
	if not _active:
		if _idle_time > COMBO_RESET:
			_next = 0
		_start()
	else:
		_queued = true


func _start() -> void:
	var attack: Dictionary = ATTACKS[_next]
	_next = (_next + 1) % ATTACKS.size()
	_active = true
	_queued = false
	_landed = false
	_time = 0.0
	body.play_action(attack.clip, attack.speed)


func _land(attack: Dictionary) -> void:
	var forward := -player.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var best: Fighter = null
	var best_distance := REACH
	for node in get_tree().get_nodes_in_group("fighters"):
		var fighter := node as Fighter
		if fighter == null or not fighter.can_be_hit():
			continue
		var to := fighter.global_position - player.global_position
		to.y = 0.0
		var distance := to.length()
		if distance > best_distance or (distance > 0.05 and rad_to_deg(forward.angle_to(to)) > CONE_DEGREES):
			continue
		best = fighter
		best_distance = distance
	if best != null:
		best.take_hit(player.global_position, attack.damage, attack.knockdown)
		player.add_shake(0.5 if attack.knockdown else 0.25, 0.2)
