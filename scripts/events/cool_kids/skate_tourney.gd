class_name SkateTourney
extends Node
## The skate jam: two minutes on the arena, fenced in, nothing on the screen but the clock and your tricks. Every banked
## line adds to your score; a bail loses the line. The best of the field is always around 90,000.

const SECONDS := 120.0
const COUNTDOWN := 3.0
const LAST_LINE := 12.0      ## after the bell, the most a line still running is waited for
const BOARD := "res://scenes/props/skateboard.tscn"
const RIVALS: Array[String] = ["Dex Moreno", "Pip Larsen", "Nova Kite", "Benny Grind", "Sol Vertigo", "June Ollie"]

static var active: SkateTourney = null

var score: int = 0
var time_left: float = SECONDS
var _player: Player = null
var _site: CoolKidsSite = null
var _ui: TourneyUI = null
var _board: Vehicle = null
var _countdown: float = COUNTDOWN
var _after: float = 0.0
var _over: bool = false
var _hidden: Array[CanvasItem] = []
var _combos: Array[SkateCombo] = []


static func start(site: CoolKidsSite, player: Player) -> SkateTourney:
	if active != null or site == null or site.arena == null:
		return active
	var tourney := SkateTourney.new()
	tourney._site = site
	tourney._player = player
	site.add_child(tourney)
	return tourney


func _ready() -> void:
	active = self
	_player.exit_vehicle(true)
	var at := _site.spot("SkateStart")
	_board = _site.make_board(BOARD, at)
	_player.teleport_to(at.origin, at.basis.get_euler().y)
	_player.hud.phone.close()
	_player.hud.phone.locked = true
	_player.enter_vehicle(_board)
	_player.frozen = true
	_site.set_fenced(true)
	_ui = TourneyUI.new()
	add_child(_ui)
	for node in get_tree().get_nodes_in_group("vehicles"):
		var board := node as Skateboard
		if board != null and board.global_position.distance_to(_site.global_position) < 40.0:
			_combos.append(board.combo)
			board.combo.banked.connect(_on_banked)


func _on_banked(total: int, _count: int, _best: bool) -> void:
	if not _over and _countdown <= 0.0:
		score += total


func _process(delta: float) -> void:
	if _over:
		return
	_hide_hud()
	if _countdown > 0.0:
		_countdown -= delta
		_ui.show_clock(str(ceili(_countdown)))
		if _countdown <= 0.0:
			_player.frozen = false
		return
	time_left = maxf(0.0, time_left - delta)
	_ui.show_clock(TourneyUI.clock_text(ceilf(time_left)), TourneyUI.number(score), "",
			Color(1.0, 0.4, 0.35) if time_left < 10.0 else Color.WHITE)
	if time_left > 0.0:
		return
	_after += delta
	if _after < LAST_LINE and _combos.any(func(c: SkateCombo) -> bool: return c.is_open()):
		return
	_finish()


## Nothing on the screen but the tricks.
func _hide_hud() -> void:
	var root := _player.get_node("HUD/Root")
	for child in root.get_children():
		var item := child as CanvasItem
		if item != null and item.visible and not item is SkateHud:
			item.visible = false
			_hidden.append(item)


## The field's scores, the best of them always around 90,000.
static func rival_scores(rng: RandomNumberGenerator) -> Array[int]:
	var scores: Array[int] = [rng.randi_range(86000, 94000), rng.randi_range(68000, 80000), rng.randi_range(52000, 66000),
			rng.randi_range(38000, 50000), rng.randi_range(24000, 36000), rng.randi_range(9000, 22000)]
	return scores


func _finish() -> void:
	_over = true
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var names := RIVALS.duplicate()
	names.shuffle()
	var scores := rival_scores(rng)
	var table: Array = [["You", score]]
	for i in scores.size():
		table.append([names[i], scores[i]])
	table.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var rows: Array = []
	for entry in table:
		rows.append([entry[0], TourneyUI.number(entry[1]), entry[0] == "You"])
	var prize := TourneyPrize.give("skate", _player, _site) if table[0][0] == "You" else ""
	_player.frozen = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_ui.show_table("SKATE JAM", rows, prize)
	await _ui.closed
	_end()


func _end() -> void:
	for item in _hidden:
		if is_instance_valid(item):
			item.visible = true
	_hidden.clear()
	for combo in _combos:
		if combo.banked.is_connected(_on_banked):
			combo.banked.disconnect(_on_banked)
	_site.set_fenced(false)
	if is_instance_valid(_player):
		_player.frozen = false
		_player.hud.phone.locked = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	active = null
	queue_free()


func _exit_tree() -> void:
	if active == self:
		active = null
