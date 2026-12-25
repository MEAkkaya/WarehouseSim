extends Node
## Global game state, registered as an AUTOLOAD named "GameState"
## (Project Settings > Globals > Autoload), so any script can write
## `GameState.bank` without finding a node - like a static/singleton in C#.
##
## It owns the things that exist once for the whole game: the bank account, the body
## (health, energy, tiredness, meals) and the in-game clock. It knows nothing about the scene (the
## warehouse, the player) - those read it and react to its signals.

## Emitted when the bank balance changes.
signal bank_changed(bank: int)
## Money came in (positive) or went out (negative); `what` is the short name it is listed under (see PickupFeed).
signal money_moved(amount: int, what: String)
## Emitted when energy (or how much there can be of it) changes.
signal energy_changed(energy: float, max_energy: float)
## Emitted every time the in-game MINUTE changes (not every frame).
signal time_changed
## The town can be put straight again: you are somewhere you cannot see it change (at home, at work, asleep). Things that
## come and go with the date are built or removed now (see CoolKidsSite).
signal world_refreshed
## Emitted when a new day starts (at midnight).
signal day_started(day: int)
## Emitted when the player clocks in (true) or out (false).
signal shift_changed(on_shift: bool)
## Emitted when health changes.
signal health_changed(health: float, max_health: float)
## Emitted when a meal is eaten or wears off.
signal meals_changed
## Emitted when the shift multiplier or the unpaid shift earnings change.
signal multiplier_changed(multiplier: float, unpaid: int)
## Emitted when a shift is paid out on clocking out.
signal payout_made(amount: int, multiplier: float)
## Emitted when the phone is opened or put away (supervisors will care later).
signal phone_toggled(open: bool)
## The company's loudspeaker (the boss announces the day's event): the one banner on the screen. NOT for the result of
## something the player did - that is shown by the world itself (see Cues).
signal announcement(text: String)
## Something at work knocked the player out (wrecking ball, burning floor...). The
## warehouse carries them outside.
signal knocked_out(reason: String)
## Set before emitting `knocked_out`: the hit points you wake up with (negative = leave them as they are).
var knockout_health: float = -1.0
## You got the "Tired" status, or slept it off (see `tired`).
signal tired_changed(tired: bool)

## Hour of day the first day starts at.
const START_HOUR: float = 8.0
## The week: the first day of the game is a Monday.
const WEEKDAYS: Array[String] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
const START_WEEKDAY: int = 0

## Pay for one correctly shipped order (flat, before the multiplier).
const BASE_ORDER_PAY: int = 7
## Each correct order raises the multiplier by this much (it starts at 1.0).
const MULTIPLIER_STEP: float = 0.05

## ENERGY is your breath: sprinting, jumping and hard riding use it up in seconds, and it comes back on its own once
## you ease off. (Flat out on foot it lasts about 12 seconds.)
const BASE_MAX_HEALTH: float = 100.0
const BASE_MAX_ENERGY: float = 100.0
## Real seconds after the last effort before energy starts coming back, and how fast it does (per second).
const REGEN_DELAY: float = 1.5
const REGEN_PER_SECOND: float = 16.0
## Run it down to nothing and you are winded: no sprinting until this share is back.
const RECOVERED_AT: float = 0.25
## TIREDNESS (0..100, hidden) builds slowly while you are awake, faster at work. Until it is full it does nothing.
## At 100 you get the "Tired" status (see `tired`): half the energy until you sleep.
const TIRED_PER_HOUR: float = 2.5
const WORK_TIRED_PER_HOUR: float = 5.0
const TIRED_PER_ENERGY: float = 0.0   # (effort no longer makes you tired: running out of breath only costs a breather)
## Only the last this many meals count.
const MEAL_SLOTS: int = 3
## The share of your maximum energy that is left while you are tired.
const TIRED_ENERGY_SHARE: float = 0.5
## Sleep removes the "Tired" status once tiredness is down to this (about an hour in the starter bed). A short nap
## buys a few hours, a full night more than a day.
const SLEPT_OFF_AT: float = 90.0
## Knocked out at work: the pay for that shift is cut to this fraction.
const KNOCKED_OUT_PAY_FACTOR: float = 0.5

## Money in the bank. Money earned during a shift is only paid out when you
## leave the warehouse; until then it is "unpaid" (see `shift_earnings`).
var bank: int = 0
var max_health: float = BASE_MAX_HEALTH
var health: float = BASE_MAX_HEALTH
## The energy you can have right now: never less than BASE_MAX_ENERGY, unless you are tired (then half).
var max_energy: float = BASE_MAX_ENERGY
var energy: float = BASE_MAX_ENERGY
var tiredness: float = 0.0
## The "Tired" status, shown on the HUD: comes when tiredness is full, goes only by sleeping.
var tired: bool = false
var winded: bool = false
## What you ate, oldest first: {"item": ItemData, "until": total in-game hours}.
var meals: Array[Dictionary] = []
## From your furniture (set by Career).
var furniture_energy: float = 0.0
var recovery_factor: float = 1.0
## Set while in bed: you do not get more tired.
var sleeping: bool = false
var _effort_wait: float = 0.0
var _meal_recovery: float = 0.0
var _meal_healing: float = 0.0
## Base pay earned this shift and not yet paid, and the multiplier it will be
## paid with. The payout when you clock out is `shift_earnings * multiplier`.
var shift_earnings: int = 0
var multiplier: float = 1.0
var orders_this_shift: int = 0
## Multiplies the payout of the shift that is about to end (1.0 normally, lower after
## a knock-out). Reset after every payout.
var shift_pay_factor: float = 1.0
## True while the phone is out. The game keeps running, so a supervisor can
## catch you using it.
var phone_open: bool = false
## Gravity for loose items and the player (1.0 normal; the Low Gravity event lowers it).
var gravity_scale: float = 1.0
## The Power Outage event: the warehouse is dark while this is set (and on shift).
var blackout: bool = false
## Days passed counter (1 = the first day). It is internal (seeds, bans, timers): the
## game only SHOWS weekdays (see `weekday`); the Stats app shows `get_days_passed()`.
var day: int = 1
## Hour of the day as a decimal: 0.0 = midnight, 12.5 = 12:30.
var hour: float = START_HOUR
## How many in-game minutes pass per real second (1.0 = a day lasts 24 minutes).
var minutes_per_second: float = 1.0
## Set false to freeze the clock (menus, cinematics).
var clock_running: bool = true
## True while the player is inside the warehouse (between clocking in and out).
var on_shift: bool = false
## Hour of the day the current shift started (only meaningful while on_shift).
var shift_start_hour: float = 0.0

var _last_minute: int = -1


func _process(delta: float) -> void:
	if clock_running:
		var hours := minutes_per_second * delta / 60.0
		advance_hours(hours)
		_live(delta, hours)


# ---- Clock ------------------------------------------------------------------

## Moves the clock forward (negative values are not supported).
func advance_hours(hours: float) -> void:
	hour += hours
	while hour >= 24.0:
		hour -= 24.0
		day += 1
		day_started.emit(day)
	var minute := int(hour * 60.0)
	if minute != _last_minute:
		_last_minute = minute
		time_changed.emit()


## Today as a weekday: 0 = Monday ... 6 = Sunday.
var weekday: int:
	get:
		return (day - 1 + START_WEEKDAY) % 7


func get_weekday_name(short: bool = false) -> String:
	var weekday_name := WEEKDAYS[weekday]
	return weekday_name.left(3) if short else weekday_name


## Whole days since the start (0 on the first day).
func get_days_passed() -> int:
	return day - 1


## The weekday (0-6) of a moment given in total hours since the start.
func weekday_of_total_hours(total_hours: float) -> int:
	return (int(floor(total_hours / 24.0)) + START_WEEKDAY) % 7


## "Mon 08:30"
func get_clock_text() -> String:
	var total_minutes := int(hour * 60.0)
	return "%s %02d:%02d" % [get_weekday_name(true), total_minutes / 60, total_minutes % 60]


## Sun height: 1.0 at noon, 0.0 at 06:00 and 18:00, -1.0 at midnight.
func get_sun_height() -> float:
	return sin((hour - 6.0) / 24.0 * TAU)


func is_night() -> bool:
	return get_sun_height() < 0.0


# ---- Money ------------------------------------------------------------------

func add_money(amount: int, what: String = "Money") -> void:
	bank += amount
	bank_changed.emit(bank)
	money_moved.emit(amount, what)


## What the clinic takes for a treatment: a fifth of what you have (nothing when you are broke).
const TREATMENT_SHARE: float = 0.2


func get_treatment_price() -> int:
	return int(ceil(float(bank) * TREATMENT_SHARE)) if bank > 0 else 0


## Pays `amount` out of the bank if there is enough. Returns whether it worked.
func spend_money(amount: int) -> bool:
	if bank < amount:
		return false
	add_money(-amount)
	return true


## Hours since the very start of day 1 (always grows; used for bans and timers).
func get_total_hours() -> float:
	return (day - 1) * 24.0 + hour


# ---- Energy and tiredness ---------------------------------------------------

## True while you have the breath for a sprint, a jump, a punch...
func can_exert() -> bool:
	return not winded and energy > 0.0


## Spends energy on an effort.
func exert(amount: float) -> void:
	if amount <= 0.0:
		return
	_effort_wait = REGEN_DELAY
	tiredness = minf(100.0, tiredness + amount * TIRED_PER_ENERGY)
	energy = maxf(0.0, energy - amount)
	if energy <= 0.0:
		winded = true
	_recompute()


func restore_energy(amount: float) -> void:
	energy = clampf(energy + amount, 0.0, max_energy)
	energy_changed.emit(energy, max_energy)


## See `world_refreshed`.
func refresh_world() -> void:
	world_refreshed.emit()


## Takes tiredness away (a break, coffee...). It puts off the "Tired" status but does not cure it: only sleep does.
func rest(amount: float) -> void:
	tiredness = clampf(tiredness - amount, 0.0, 100.0)
	_recompute()


## The same, by sleeping: this also ends the "Tired" status.
func sleep_off(amount: float) -> void:
	rest(amount)
	if tiredness <= SLEPT_OFF_AT:
		set_tired(false)


func set_tired(on: bool) -> void:
	if tired == on:
		return
	tired = on
	_recompute()
	tired_changed.emit(tired)


## One moment of being alive: tiredness, breath, the meals in your stomach.
func _live(delta: float, hours: float) -> void:
	var before := Vector3(energy, max_energy, tiredness)
	if not sleeping:
		tiredness = minf(100.0, tiredness + (WORK_TIRED_PER_HOUR if on_shift else TIRED_PER_HOUR) * hours)
	var now := get_total_hours()
	if meals.any(func(meal: Dictionary) -> bool: return meal.until <= now):
		meals.assign(meals.filter(func(meal: Dictionary) -> bool: return meal.until > now))
		_count_meals()
		meals_changed.emit()
	if _meal_healing > 0.0 and health < max_health:
		heal(_meal_healing * hours)
	_effort_wait = maxf(0.0, _effort_wait - delta)
	_recompute(false)
	if _effort_wait <= 0.0 and energy < max_energy:
		energy = minf(max_energy, energy + REGEN_PER_SECOND * (recovery_factor + _meal_recovery) * delta)
	if winded and energy >= max_energy * RECOVERED_AT:
		winded = false
	if not before.is_equal_approx(Vector3(energy, max_energy, tiredness)):
		energy_changed.emit(energy, max_energy)
	if tiredness >= 100.0:
		set_tired(true)


## The maximums, from furniture and meals. Never below the base, except that being tired halves the energy.
func _recompute(tell: bool = true) -> void:
	var meal_energy := 0.0
	var meal_health := 0.0
	for meal in meals:
		meal_energy += (meal.item as ItemData).meal_energy
		meal_health += (meal.item as ItemData).meal_health
	max_energy = BASE_MAX_ENERGY + maxf(0.0, furniture_energy + meal_energy)
	if tired:
		max_energy *= TIRED_ENERGY_SHARE
	energy = minf(energy, max_energy)
	if not is_equal_approx(max_health, BASE_MAX_HEALTH + meal_health):
		max_health = BASE_MAX_HEALTH + meal_health
		health = minf(health, max_health)
		health_changed.emit(health, max_health)
	if tell:
		energy_changed.emit(energy, max_energy)


## Furniture was bought or a game loaded.
func refresh_body() -> void:
	_count_meals()
	_recompute()


# ---- Food --------------------------------------------------------------------

## Eats or uses `item`: what works at once, and a meal slot if it is a meal. Eating the same thing again starts it over
## (it does not stack).
func eat(item: ItemData) -> void:
	Stats.add(&"meals_eaten")
	if item.meal_hours <= 0.0 and (item.health_restore > 0.0 or item.wakes > 0.0):
		Stats.add(&"medicine_taken")
	if item.meal_hours > 0.0:
		meals.assign(meals.filter(func(meal: Dictionary) -> bool: return meal.item.id != item.id))
		meals.append({"item": item, "until": get_total_hours() + item.meal_hours})
		while meals.size() > MEAL_SLOTS:
			meals.pop_front()
		if meals.size() >= MEAL_SLOTS:
			Stats.set_max(&"full_meals", 1.0)
		refresh_body()
		meals_changed.emit()
	if item.health_restore > 0.0:
		heal(item.health_restore)
	if item.wakes > 0.0:
		rest(item.wakes)
	restore_energy(item.energy_restore)


## Hours a meal still works.
func get_meal_hours_left(meal: Dictionary) -> float:
	return maxf(0.0, meal.until - get_total_hours())


func _count_meals() -> void:
	_meal_recovery = 0.0
	_meal_healing = 0.0
	for meal in meals:
		_meal_recovery += (meal.item as ItemData).meal_recovery
		_meal_healing += (meal.item as ItemData).meal_healing


# ---- Shift (the warehouse entrance is the boundary) --------------------------

## The player walked into the warehouse.
func clock_in() -> void:
	if on_shift:
		return
	on_shift = true
	shift_start_hour = hour
	_reset_shift_pay()
	shift_changed.emit(true)


## The player walked out: whatever was earned is paid out now, times the
## multiplier, into the bank.
func clock_out() -> void:
	if not on_shift:
		return
	on_shift = false
	var payout := roundi(get_pending_payout() * shift_pay_factor)
	var wages := "Wages" if shift_pay_factor >= 1.0 else "Half wages"
	shift_pay_factor = 1.0
	var paid_multiplier := multiplier
	if payout > 0:
		add_money(payout, wages)
	_reset_shift_pay()
	if payout > 0:
		payout_made.emit(payout, paid_multiplier)
	shift_changed.emit(false)


## Hours worked in the current shift (handles passing midnight).
func get_shift_hours() -> float:
	return fposmod(hour - shift_start_hour, 24.0) if on_shift else 0.0


# ---- Orders, pay and the multiplier (step 2.3) ---------------------------------

## Called when a shipped box has been checked. A correct box pays the order's base
## pay and raises the multiplier; a wrong box (or one with no bill - `order` may be
## null) throws the multiplier back to 1.0.
func order_shipped(order: Order, correct: bool) -> void:
	if not on_shift:
		return
	if correct and order != null:
		shift_earnings += BASE_ORDER_PAY
		orders_this_shift += 1
		Career.on_order_completed()
		multiplier += MULTIPLIER_STEP
		Stats.add(&"orders_correct")
		Stats.set_max(&"best_multiplier", multiplier)
		Career.count_order_for_events()
	else:
		multiplier = 1.0
		Stats.add(&"orders_wrong")
	multiplier_changed.emit(multiplier, shift_earnings)


## What you would be paid if you clocked out right now.
func get_pending_payout() -> int:
	return roundi(shift_earnings * multiplier)


func _reset_shift_pay() -> void:
	shift_earnings = 0
	multiplier = 1.0
	orders_this_shift = 0
	multiplier_changed.emit(multiplier, shift_earnings)


# ---- Health ------------------------------------------------------------------

func damage(amount: float) -> void:
	health = clampf(health - amount, 0.0, max_health)
	health_changed.emit(health, max_health)


func heal(amount: float) -> void:
	health = clampf(health + amount, 0.0, max_health)
	health_changed.emit(health, max_health)


# ---- Phone -------------------------------------------------------------------

func set_phone_open(open: bool) -> void:
	if phone_open != open:
		phone_open = open
		phone_toggled.emit(open)


# ---- Saving --------------------------------------------------------------------

func get_save_data() -> Dictionary:
	var eaten: Array = []
	for meal in meals:
		eaten.append([String(meal.item.id), get_meal_hours_left(meal)])
	return {"bank": bank, "health": health, "energy": energy, "tiredness": tiredness, "tired": tired, "meals": eaten, "day": day, "hour": hour}


## Call after reset(). Career.load_save_data() must follow (it fixes the energy limit).
func load_save_data(data: Dictionary) -> void:
	bank = int(data.get("bank", 0))
	day = maxi(1, int(data.get("day", 1)))
	hour = clampf(float(data.get("hour", START_HOUR)), 0.0, 23.99)
	_last_minute = -1
	tiredness = clampf(float(data.get("tiredness", 0.0)), 0.0, 100.0)
	tired = bool(data.get("tired", false))
	meals.clear()
	for saved: Array in data.get("meals", []):
		var path := "res://data/items/%s.tres" % saved[0]
		if ResourceLoader.exists(path):
			meals.append({"item": load(path), "until": get_total_hours() + float(saved[1])})
	refresh_body()
	health = clampf(float(data.get("health", max_health)), 1.0, max_health)
	energy = clampf(float(data.get("energy", max_energy)), 0.0, max_energy)
	winded = false
	meals_changed.emit()
	bank_changed.emit(bank)
	health_changed.emit(health, max_health)
	energy_changed.emit(energy, max_energy)
	tired_changed.emit(tired)
	time_changed.emit()


# ---- New game ----------------------------------------------------------------

## Back to the very start (the main menu's Play button calls this).
func reset() -> void:
	CharacterRegistry.reset()   # (a new game: nobody is remembered, the player makes a new face)
	bank = 0
	tiredness = 0.0
	tired = false
	winded = false
	sleeping = false
	meals.clear()
	furniture_energy = 0.0
	recovery_factor = 1.0
	refresh_body()
	health = max_health
	energy = max_energy
	day = 1
	hour = START_HOUR
	_last_minute = -1
	clock_running = true
	on_shift = false
	phone_open = false
	shift_pay_factor = 1.0
	gravity_scale = 1.0
	blackout = false
	Stats.reset()
	Achievements.reset()
	Garage.reset()
	Quests.reset()
	Messages.reset()
	Contacts.reset()
	CoolKids.reset()
	HomeStorage.reset()
	Campfire.reset()
	Navigation.reset()
	Tutorial.reset()
	_reset_shift_pay()
	SaveGame.pending_vehicles = {}
	Weather.reset()
	Career.reset()
	bank_changed.emit(bank)
	health_changed.emit(health, max_health)
	energy_changed.emit(energy, max_energy)
	tired_changed.emit(tired)
	meals_changed.emit()
	time_changed.emit()
