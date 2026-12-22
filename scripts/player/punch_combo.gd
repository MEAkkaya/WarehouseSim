class_name PunchCombo
extends Node
## The player's bare-handed fighting. HOLD the right mouse button (empty hands) to raise your guard (the `guard` clip: arms up);
## while it is held, a left click throws a jab, left - right - left - right... Click again while a jab is on its way and the
## next one follows as soon as this one has landed. Let go of the right button and the arms come down: clicking does nothing
## (it is the normal interact again). The jabs are arm-only clips on the body's upper-body layer, so you can walk (slowly)
## with your guard up. At the moment the fist arrives the jab hits the nearest person (group "fighters": a Combatant) in front of the player.

## [clip, playback speed, impact time in the clip (s), damage, knocks down]. (Impact times measured from the clips: the
## hand is at its furthest 0.2 s in.)
const ATTACKS := [
	{"clip": &"jab_left", "speed": 1.2, "impact": 0.21, "damage": 8.0, "stance": 4.0, "knockdown": false},
	{"clip": &"jab_right", "speed": 1.2, "impact": 0.21, "damage": 8.0, "stance": 4.0, "knockdown": false},
]
## Seconds after the last jab before the combo starts over (with the left jab).
const COMBO_RESET := 1.1
## How soon after the fist lands (s) the next jab may start.
const CHAIN_DELAY := 0.1
const REACH := 1.8
const CONE_DEGREES := 55.0

var player: Player = null
var body: HumanModel = null
## True while the guard is up (the player sets it from the right mouse button).
var guarding: bool = false

var _next: int = 0
var _active: bool = false
var _time: float = 0.0
var _landed: bool = false
var _queued: bool = false
var _idle_time: float = 0.0


func _ready() -> void:
	body.upper_finished.connect(_on_jab_finished)


func _process(delta: float) -> void:
	if not _active:
		_idle_time += delta
		if _idle_time > COMBO_RESET:
			_next = 0
		return
	_time += delta
	var attack: Dictionary = ATTACKS[(_next + ATTACKS.size() - 1) % ATTACKS.size()]
	var impact: float = attack.impact / attack.speed
	if not _landed and _time >= impact:
		_landed = true
		_land(attack)
	if _queued and guarding and _time >= impact + CHAIN_DELAY:
		_start()


## Raises or lowers the guard. A jab on its way still finishes, but no new one follows.
func set_guard(on: bool) -> void:
	if on == guarding:
		return
	guarding = on
	body.set_guard(on)
	if not on:
		_queued = false


## True while a jab is being thrown (the player walks slower meanwhile).
func is_active() -> bool:
	return _active


## The click: throw the next jab (or line it up if one is on its way). Only with the guard up.
func request() -> void:
	if not guarding or not GameState.can_exert():
		return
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
	GameState.exert(Player.PUNCH_ENERGY)
	body.play_upper_action(attack.clip, attack.speed)


## The body says a jab clip has ended (the last one played, not one that was replaced by the next).
func _on_jab_finished(clip: StringName) -> void:
	var last: Dictionary = ATTACKS[(_next + ATTACKS.size() - 1) % ATTACKS.size()]
	if _active and clip == last.clip:
		_active = false
		_idle_time = 0.0


func _land(attack: Dictionary) -> void:
	var forward := -player.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var best: Node3D = null
	var best_distance := REACH
	for node in get_tree().get_nodes_in_group("fighters"):
		var fighter := node as Node3D   # (a Fighter dummy or a person's Combatant)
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
		best.take_hit(player.global_position, attack.damage, attack.knockdown, attack.stance)
		Stats.add(&"punches_landed")
		if attack.knockdown:
			Stats.add(&"knockdowns")
		player.add_shake(0.5 if attack.knockdown else 0.25, 0.2)
