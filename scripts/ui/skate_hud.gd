class_name SkateHud
extends Control
## The show on the screen while skating (scenes/ui/skate_hud.tscn): the name of every trick pops up, the combo and its
## multiplier build at the bottom, and when it is banked the total counts up with a word for how good it was. It only
## draws a SkateCombo. Move, resize and recolour the nodes in the scene as you like.
## It sits low, under the board; whenever the hotbar is back (you are off the board) it moves up out of its way.

## The word for a banked combo: [least total, word, colour], best first.
const RATINGS := [
	[60000, "LEGENDARY!", Color(1.0, 0.35, 0.9)],
	[25000, "INSANE!", Color(1.0, 0.35, 0.3)],
	[10000, "SICK!", Color(1.0, 0.6, 0.15)],
	[3500, "SWEET!", Color(1.0, 0.85, 0.2)],
	[1000, "NICE!", Color(0.55, 1.0, 0.55)],
]
## How many tricks of the line are written out.
const SHOWN := 4
const OVER_HOTBAR := 66.0       ## pixels it all moves up while the hotbar is on screen

## The player's HUD, to see whether its hotbar is showing.
var player_hud: PlayerHUD = null

@onready var _pop_template: Control = $PopTemplate
@onready var _combo_box: Control = $Combo
@onready var _tricks: Label = $Combo/Tricks
@onready var _base: Label = $Combo/Row/Base
@onready var _mult: Label = $Combo/Row/Mult
@onready var _link: ProgressBar = $Combo/Link
@onready var _rating: Label = $Rating
@onready var _best: Label = $Best

var _combo: SkateCombo = null
var _fisheye := SkateFisheye.new()
var _shown_base: float = 0.0
var _ending: Tween = null       # the banked / bailed animation
var _mult_punch: Tween = null
var _pops: int = 0
var _moves: Label = null          # the moves learned from John and their keys
var _combo_home: Array[float] = []   # where the combo sits in the scene (left, top, right, bottom offsets)


func _ready() -> void:
	_pop_template.visible = false
	_combo_box.visible = false
	_rating.visible = false
	_best.visible = false
	add_child(_fisheye)
	_combo_home = [_combo_box.offset_left, _combo_box.offset_top, _combo_box.offset_right, _combo_box.offset_bottom]


## The arrow signs of the learned moves' keys.
const KEY_SIGNS := {&"trick_left": "\u2190", &"trick_right": "\u2192", &"trick_up": "\u2191", &"trick_down": "\u2193"}


## While on the board: the moves you have learned, each beside its key.
func show_moves(on: bool) -> void:
	if _moves == null:
		_moves = Label.new()
		_moves.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_moves.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_moves.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_moves.offset_right = -24.0
		_moves.offset_bottom = -90.0
		_moves.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_moves.add_theme_font_size_override("font_size", 20)
		_moves.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		_moves.add_theme_constant_override("outline_size", 6)
		_moves.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_moves)
	var lines: PackedStringArray = []
	for i in CoolKids.lessons:
		lines.append("%s  %s" % [Skateboard.NAMES[CoolKids.LESSONS[i]], KEY_SIGNS[CoolKids.LESSON_ACTIONS[i]]])
	_moves.text = "\n".join(lines)
	_moves.visible = on


## Shows `combo` from now on.
func watch(combo: SkateCombo) -> void:
	if _combo == combo:
		return
	if _combo != null:
		_combo.added.disconnect(_on_added)
		_combo.banked.disconnect(_on_banked)
		_combo.failed.disconnect(_on_failed)
	_combo = combo
	combo.added.connect(_on_added)
	combo.banked.connect(_on_banked)
	combo.failed.connect(_on_failed)


func _process(delta: float) -> void:
	position.y = -OVER_HOTBAR if player_hud != null and player_hud.is_hotbar_visible() else 0.0
	_pop_template.position.y = size.y * _pop_template.anchor_top - 40.0 - position.y
	var open := _combo != null and _combo.is_open()
	_fisheye.points = float(_combo.total()) if open else 0.0
	if not open:
		return
	_shown_base = move_toward(_shown_base, _combo.base, maxf(60.0, absf(_combo.base - _shown_base) * 9.0) * delta)
	_base.text = _number(int(_shown_base))
	_link.value = clampf(_combo.link / SkateCombo.LINK_SECONDS, 0.0, 1.0) * 100.0


func _on_added(text: String, points: int, count: int) -> void:
	_stop_ending()
	if count == 1:
		_shown_base = 0.0
	_combo_box.visible = true
	var line := _combo.names.slice(maxi(0, count - SHOWN))
	_tricks.text = ("... + " if count > SHOWN else "") + " + ".join(line)
	_mult.text = "x%d" % count
	_mult.modulate = _heat(count)
	if _mult_punch != null:
		_mult_punch.kill()
	_mult.pivot_offset = _mult.size / 2.0
	_mult.scale = Vector2.ONE * (1.9 if count > 1 else 1.0)
	_mult_punch = create_tween()
	_mult_punch.tween_property(_mult, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop_trick(text, points)


## The name jumps in big, settles, then drifts up and fades.
func _pop_trick(text: String, points: int) -> void:
	var pop := _pop_template.duplicate() as Control
	(pop.get_node("Name") as Label).text = text.to_upper()
	(pop.get_node("Points") as Label).text = "+%d" % points
	pop.modulate = _colour_of(points)
	pop.visible = true
	pop.set_meta(&"pop", true)
	add_child(pop)
	_pops += 1
	var side := -1.0 if _pops % 2 == 0 else 1.0
	var from := _pop_template.position + Vector2(side * randf_range(20.0, 90.0), randf_range(-6.0, 10.0))
	pop.position = from
	pop.pivot_offset = pop.size / 2.0
	pop.scale = Vector2.ONE * 2.2
	pop.rotation = side * randf_range(0.12, 0.2)
	pop.modulate.a = 0.0
	var tween := pop.create_tween()
	tween.set_parallel(true)
	tween.tween_property(pop, "modulate:a", 1.0, 0.08)
	tween.tween_property(pop, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(pop, "rotation", side * 0.04, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_interval(0.35)
	tween.chain().tween_property(pop, "position", Vector2(side * 25.0, -90.0), 0.5).as_relative().set_trans(Tween.TRANS_SINE)
	tween.tween_property(pop, "modulate:a", 0.0, 0.5)
	tween.chain().tween_callback(pop.queue_free)
	# older ones make way
	for other in get_children():
		if other != pop and other.has_meta(&"pop"):
			(other as Control).position.y -= 68.0


func _on_banked(sum: int, count: int, record: bool) -> void:
	_stop_ending()
	_tricks.text = "%d trick%s" % [count, "" if count == 1 else "s"]
	_link.value = 0.0
	_mult.text = ""
	_base.pivot_offset = _base.size / 2.0
	_ending = create_tween()
	_ending.tween_method(func(value: float) -> void: _base.text = _number(int(value)), _shown_base, float(sum), 0.45) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_ending.parallel().tween_property(_base, "modulate", Color(1.0, 0.86, 0.25), 0.3)
	_ending.tween_property(_base, "scale", Vector2.ONE * 1.35, 0.1)
	_ending.tween_property(_base, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ending.tween_interval(0.9)
	_ending.tween_property(_combo_box, "modulate:a", 0.0, 0.4)
	_ending.tween_callback(_hide_combo)
	for rating in RATINGS:
		if sum >= int(rating[0]) and count > 1:
			_say(_rating, str(rating[1]), rating[2])
			break
	if record:
		_say(_best, "NEW BEST  %s" % _number(sum), Color(0.6, 0.9, 1.0))


func _on_failed(_sum: int) -> void:
	_stop_ending()
	_link.value = 0.0
	_mult.text = ""
	_tricks.text = "BAILED"
	_combo_box.modulate = Color(1.0, 0.35, 0.3)
	_ending = create_tween()
	for i in 6:
		var way := 14.0 * (1.0 if i % 2 == 0 else -1.0) * (1.0 - i / 6.0)
		_ending.tween_property(_combo_box, "position:x", _combo_box.position.x + way, 0.04)
	_ending.tween_property(_combo_box, "position:y", _combo_box.position.y + 40.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_ending.parallel().tween_property(_combo_box, "modulate:a", 0.0, 0.7)
	_ending.tween_callback(_hide_combo)


## A big word that jumps in and fades again.
func _say(label: Label, text: String, colour: Color) -> void:
	label.text = text
	label.modulate = colour
	label.visible = true
	label.pivot_offset = label.size / 2.0
	label.scale = Vector2.ONE * 0.3
	var tween := label.create_tween()
	tween.tween_property(label, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tween.tween_interval(1.0)
	tween.tween_property(label, "modulate:a", 0.0, 0.35)
	tween.tween_callback(label.hide)


func _stop_ending() -> void:
	if _ending != null:
		_ending.kill()
		_ending = null
	_combo_box.modulate = Color.WHITE
	_combo_box.offset_left = _combo_home[0]
	_combo_box.offset_top = _combo_home[1]
	_combo_box.offset_right = _combo_home[2]
	_combo_box.offset_bottom = _combo_home[3]
	_base.modulate = Color.WHITE
	_base.scale = Vector2.ONE


func _hide_combo() -> void:
	_combo_box.visible = false
	_stop_ending()


## Trick colours by what they are worth.
func _colour_of(points: int) -> Color:
	if points >= 350:
		return Color(1.0, 0.45, 0.95)
	if points >= 200:
		return Color(1.0, 0.62, 0.18)
	if points >= 120:
		return Color(1.0, 0.9, 0.3)
	return Color(0.95, 0.97, 1.0)


## The multiplier burns hotter the higher it is.
func _heat(count: int) -> Color:
	return Color(1.0, 0.95, 0.4).lerp(Color(1.0, 0.25, 0.2), clampf((count - 2) / 8.0, 0.0, 1.0))


## 12450 -> "12,450"
func _number(value: int) -> String:
	var text := str(value)
	var at := text.length() - 3
	while at > 0:
		text = text.insert(at, ",")
		at -= 3
	return text
