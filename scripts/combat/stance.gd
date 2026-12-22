class_name Stance
extends RefCounted
## How firmly somebody stands (their poise). Every blow wears it down by its STANCE DAMAGE, apart from the health it costs:
## at nothing they are knocked off their feet. Left alone for a moment it comes back. People have 40; give an enemy or a
## monster more and light blows will not move it, while something heavy and blunt still can.

## Seconds after the last blow before it starts to come back, and how much of the whole comes back per second then.
const REGEN_DELAY := 2.5
const REGEN_PER_SECOND := 0.5

var max_value: float = 40.0
var value: float = 40.0

var _wait: float = 0.0


func _init(maximum: float = 40.0) -> void:
	max_value = maximum
	value = maximum


## A blow with this much stance damage. True = it broke them (the stance is whole again for when they get up).
func hit(amount: float) -> bool:
	if amount <= 0.0:
		return false
	value -= amount
	_wait = REGEN_DELAY
	if value > 0.0:
		return false
	refill()
	return true


## Worn down to half or less: they stagger at the next blows.
func is_shaken() -> bool:
	return value <= max_value * 0.5


func refill() -> void:
	value = max_value
	_wait = 0.0


func update(delta: float) -> void:
	if value >= max_value:
		return
	_wait -= delta
	if _wait <= 0.0:
		value = minf(max_value, value + max_value * REGEN_PER_SECOND * delta)
