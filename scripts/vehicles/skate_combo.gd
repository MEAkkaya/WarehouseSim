class_name SkateCombo
extends RefCounted
## The score of the tricks you string together on the skateboard. It is only for show: nothing in the game reads it.
## Every trick adds its points and raises the multiplier; the combo stays open while you are in the air, grinding or on
## two wheels, and for a moment after you are back on four. Another trick in that moment carries it on, otherwise it is
## "banked" (base x multiplier). A bail throws it away. SkateHud draws it.

signal added(text: String, points: int, count: int)
signal banked(total: int, count: int, best: bool)
signal failed(total: int)

## Seconds of rolling you have to add the next trick.
const LINK_SECONDS := 2.4

## The best combo since the game was started.
static var best: int = 0

var names: Array[String] = []
var base: float = 0.0
var link: float = 0.0      # seconds left to carry it on


func is_open() -> bool:
	return not names.is_empty()


func multiplier() -> int:
	return names.size()


func total() -> int:
	return int(base) * multiplier()


## A new trick.
func add(text: String, points: int) -> void:
	names.append(text)
	base += points
	link = LINK_SECONDS
	added.emit(text, points, names.size())


## More points for a trick that is still going on (a grind, a grab, a manual).
func extend(points: float) -> void:
	if is_open():
		base += points


## Something is going on: the clock is full again.
func hold() -> void:
	link = LINK_SECONDS


## Just rolling: the moment to carry it on runs out.
func run_down(seconds: float) -> void:
	if not is_open():
		return
	link -= seconds
	if link <= 0.0:
		bank()


func bank() -> void:
	if not is_open():
		return
	var sum := total()
	var count := multiplier()
	var record := sum > best and count > 1
	if record:
		best = sum
	_clear()
	banked.emit(sum, count, record)


func fail() -> void:
	if not is_open():
		return
	var sum := total()
	_clear()
	failed.emit(sum)


func _clear() -> void:
	names.clear()
	base = 0.0
	link = 0.0
