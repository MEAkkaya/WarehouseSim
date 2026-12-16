class_name GamblingMachine
extends Interactable
## A game in the back room: pay the bet, wait a few seconds, maybe win `payout` times
## the bet. The odds are (slightly) against you. Places its own model and sign.

@export var title: String = "Slot machine"
@export var bet: int = 20
@export_range(0.0, 1.0) var win_chance: float = 0.3
## A win pays bet x payout.
@export var payout: float = 3.0
@export var duration: float = 2.5
@export var size: Vector3 = Vector3(0.8, 1.9, 0.7)
@export var color: Color = Color(0.7, 0.1, 0.35)

const SYMBOLS: Array[String] = ["7", "$", "BAR", "♥", "★"]
## The model of each game, and the size it was made at (a different `size` stretches it).
const MODELS: Dictionary = {
	"SLOTS": ["slot_machine", Vector3(0.8, 1.9, 0.7)],
	"HIGH ROLLER": ["slot_machine_gold", Vector3(0.8, 1.9, 0.7)],
	"POKER TABLE": ["poker_table", Vector3(2.4, 0.95, 1.4)],
	"ROULETTE (lucky number)": ["roulette_table", Vector3(1.6, 0.95, 1.6)],
}

var _screen: Label3D      ## the reels, over the machine
var _spin_left: float = 0.0
var _flick: float = 0.0


func _ready() -> void:
	ApartmentKit.body_shape(self, size)
	var model: Array = MODELS.get(title, MODELS["SLOTS"])
	var node := PropModel.add(self, model[0])
	node.scale = size / (model[1] as Vector3)
	PropModel.tint(node, color)
	# (small enough that the signs of machines standing side by side do not run into each other)
	var slug: String = {"SLOTS": "game_slots", "HIGH ROLLER": "game_high", "POKER TABLE": "game_poker",
			"ROULETTE (lucky number)": "game_roulette"}.get(title, "")
	if slug.is_empty():
		ApartmentKit.label(self, title, Vector3(0, size.y + 0.4, 0), 0.0035, Color(1, 0.85, 0.3), true)
	else:
		SignModel.add(self, slug, Vector3(0.0, size.y + 0.4, 0.0))
		SignModel.post(self, Vector3(0.0, size.y + 0.26, 0.0), 0.26)   # the post stands on the cabinet, not through it
	_screen = Label3D.new()
	_screen.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_screen.no_depth_test = true
	_screen.pixel_size = 0.0035
	_screen.font_size = 72
	_screen.outline_size = 20
	_screen.position = Vector3(0, size.y + 0.85, 0)
	_screen.visible = false
	add_child(_screen)
	set_process(false)


func can_interact(who: Node) -> bool:
	return not GameState.on_shift and not (who as Player).busy


func get_prompt(_who: Node) -> String:
	if GameState.bank < bet:
		return "%s: bet $%d (not enough money)" % [title, bet]
	return "%s: bet $%d (%d%% to win $%d)" % [title, bet, roundi(win_chance * 100.0), roundi(bet * payout)]


func interact(who: Node) -> void:
	var player := who as Player
	if not GameState.spend_money(bet):
		player.hud.deny()
		return
	Stats.add(&"gambles")
	Stats.add(&"gambled_wagered", bet)
	player.start_activity(&"gambling", duration, 0.0, _resolve)
	_spin_left = duration
	_screen.visible = true
	_screen.modulate = Color.WHITE
	set_process(true)
	Cues.at(self, &"spin", 2.0)
	super(who)


## The reels flicker while it spins; the result stays up for a moment.
func _process(delta: float) -> void:
	_spin_left -= delta
	_flick -= delta
	if _spin_left > 0.0:
		if _flick <= 0.0:
			_flick = 0.09
			_screen.text = "%s  %s  %s" % [SYMBOLS.pick_random(), SYMBOLS.pick_random(), SYMBOLS.pick_random()]
	elif _spin_left < -3.0:
		_screen.visible = false
		set_process(false)


func _resolve() -> void:
	_spin_left = 0.0
	if randf() < win_chance:
		var win := roundi(bet * payout)
		GameState.add_money(win)
		Stats.add(&"gambled_won", win)
		var symbol: String = SYMBOLS.pick_random()
		_screen.text = "%s  %s  %s" % [symbol, symbol, symbol]
		_screen.modulate = Color(1.0, 0.85, 0.25)
		Cues.at(self, &"good", 4.0)
		Cues.at(self, &"coin", 2.0, 1.1)
	else:
		var reels := SYMBOLS.duplicate()
		reels.shuffle()
		_screen.text = "%s  %s  %s" % [reels[0], reels[1], reels[2]]
		_screen.modulate = Color(1.0, 0.4, 0.35)
		Cues.at(self, &"bad", 0.0)
