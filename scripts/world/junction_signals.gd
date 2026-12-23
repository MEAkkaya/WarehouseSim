class_name JunctionSignals
extends RefCounted
## The hidden traffic lights of the town. Nothing is drawn: at a junction (three or more streets meet, not a roundabout) every street has
## an invisible stop line a few metres before the crossing, and only ONE street at a time has a green. A car that comes to a stop line
## asks (`may_go`): on a red it waits there. Between two greens there is a pause with all of them red (CLEARANCE), so the cars
## that are already in the junction get out before the next street starts, and nobody is cut off.
##
## It works on demand, like a real sensor: a junction nobody is waiting at gives the street of the first car to arrive its green at
## once (a lone car never waits for a cycle). While one street has its green and another is waiting, the green lasts at least
## GREEN_MIN seconds, and goes on while its own cars keep coming, but at most GREEN_MAX; then the street that has waited longest is next.
##
## A junction is made the first time a car asks about it, from the road graph (RoadNet), so moving the drive nodes moves them.

const GREEN_MIN := 2.0     ## a green lasts at least this long (s), however few cars come on it
const GREEN_MAX := 14.0    ## ... and at most this long while another street waits
const CLEARANCE := 2.6     ## all red between two greens (s)
const SEEN_LIFE := 0.8     ## a street counts as waiting this long (s) after a car last asked for it
const IDLE_AFTER := 3.0    ## nobody asked for this long: the junction is free again (the next car to come gets the green at once)

static var _junctions: Dictionary = {}   # Vector2i -> Dictionary (or {} for a junction that has no lights)


## Is a car that comes up to the junction at `at` (from the street that lies the way of the unit vector `from`, seen from the
## junction) allowed to go? Asking is what makes the street count as waiting.
static func may_go(at: Vector2, from: Vector2, now: float) -> bool:
	var key := Vector2i(roundi(at.x), roundi(at.y))
	if not _junctions.has(key):
		_junctions[key] = _make(at)
	var j: Dictionary = _junctions[key]
	if j.is_empty():
		return true
	var arm := 0
	var best := -2.0
	for i in (j.arms as Array).size():
		var d: float = (j.arms[i] as Vector2).dot(from)
		if d > best:
			best = d
			arm = i
	var last: Array = j.last
	var first: Array = j.first
	if now - float(last[arm]) > SEEN_LIFE:
		first[arm] = now   # (it has just started to wait)
	last[arm] = now
	_advance(j, now)
	return int(j.green) == arm


static func _make(at: Vector2) -> Dictionary:
	var arms := RoadNet.signal_arms(at)
	if arms.size() < 3:
		return {}
	var last: Array = []
	var first: Array = []
	for i in arms.size():
		last.append(-100.0)
		first.append(-100.0)
	return {"arms": arms, "green": -1, "since": 0.0, "clear_until": 0.0, "last": last, "first": first, "asked": -100.0, "next": -1}


static func _advance(j: Dictionary, now: float) -> void:
	var arms: Array = j.arms
	var last: Array = j.last
	var first: Array = j.first
	var green: int = j.green
	var waiting := -1   # the street (other than the green one) that has waited longest
	var oldest := INF
	for i in arms.size():
		if i != green and now - float(last[i]) <= SEEN_LIFE and float(first[i]) < oldest:
			oldest = first[i]
			waiting = i
	if green >= 0:
		var own_wants := now - float(last[green]) <= SEEN_LIFE
		var held := now - float(j.since)
		var anyone := waiting >= 0 or own_wants
		if not anyone and now - float(j.since) > IDLE_AFTER and now - maxf(float(last[green]), float(j.since)) > IDLE_AFTER:
			j.green = -1   # (nobody comes: free)
			j.clear_until = now
			return
		if waiting >= 0 and ((not own_wants and held > GREEN_MIN) or held >= GREEN_MAX):
			j.green = -1
			j.next = waiting
			j.clear_until = now + CLEARANCE
		return
	if now < float(j.clear_until):
		return
	var pick: int = j.next
	if pick < 0 or now - float(last[pick]) > SEEN_LIFE:
		pick = waiting if waiting >= 0 else -1
		if pick < 0:
			for i in arms.size():   # (the street asking right now)
				if now - float(last[i]) <= SEEN_LIFE and float(first[i]) < oldest:
					oldest = first[i]
					pick = i
	if pick >= 0:
		j.green = pick
		j.since = now
		j.next = -1
