class_name FishingHud
extends Control
## The screen part of fishing (scenes/ui/fishing_hud.tscn): one round REEL DIAL that serves the whole catch, and the
## paper salvage tag of a new catch. The dial's pictures are the PNGs in assets/ui/fishing (placeholders: replace a file
## with the same size and name, or assign another texture to the node). It only reads from `fishing`.
##   winding up a cast  the rim is the power (gold lamps = perfect), shown beside the aim
##   a bite             "!" in the middle, the rim runs out: click
##   the fight          track: the catch (?) and your claw (A / D) - rim: line tension - inner ring: line reeled in -
##                      the long button: the YANK charging (Space)

const ART := "res://assets/ui/fishing/"
const RIM_TENSION := preload(ART + "rim_tension.png")
const RIM_POWER := preload(ART + "rim_power.png")
const RIM_BITE := preload(ART + "rim_bite.png")
const CLAW := preload(ART + "claw.png")
const CLAW_ON := preload(ART + "claw_on.png")
const KEY := preload(ART + "key.png")
const KEY_LIT := preload(ART + "key_lit.png")
const MOUSE := preload(ART + "mouse.png")
const MOUSE_LIT := preload(ART + "mouse_lit.png")
const PILL_FILL := preload(ART + "pill_fill.png")
const PILL_READY := preload(ART + "pill_ready.png")
const TRACK_RADIUS := 202.0                       ## of the catch marker, in dial pixels

const GOOD := Color(0.55, 1.0, 0.62)
const WARN := Color(1.0, 0.78, 0.25)
const BAD := Color(1.0, 0.42, 0.34)

@export_group("Placing the dial (screen pixels)")
@export var fight_scale: float = 0.45
@export var fight_lift: float = 276.0             ## its middle above the bottom edge
@export var charge_scale: float = 0.34
@export var charge_offset: Vector2 = Vector2(210.0, 30.0)   ## from the middle of the screen, while casting

var fishing: Fishing = null

var _mode: Fishing.State = Fishing.State.OFF      # what the dial shows (it keeps that while fading out)
var _shown: float = 0.0
var _at := Vector2.ZERO
var _size: float = 0.4
var _punch: float = 0.0                           # a yank kicks the dial
var _flash_left: float = 0.0
var _flash_age: float = 0.0
var _tag_left: float = 0.0
var _tag_age: float = 0.0

@onready var _reel: Control = $Reel
@onready var _rim: TextureProgressBar = $Reel/Rim
@onready var _line: TextureProgressBar = $Reel/Line
@onready var _track: TextureRect = $Reel/Track
@onready var _spool: TextureRect = $Reel/Spool
@onready var _value: Label = $Reel/Value
@onready var _unit: Label = $Reel/Unit
@onready var _ghost: TextureRect = $Reel/Ghost
@onready var _claw: TextureRect = $Reel/Claw
@onready var _arrow: TextureRect = $Reel/Arrow
@onready var _catch: TextureRect = $Reel/Catch
@onready var _stars: Control = $Reel/Stars
@onready var _burst: TextureRect = $Reel/Burst
@onready var _key_a: TextureRect = $Reel/KeyA
@onready var _key_d: TextureRect = $Reel/KeyD
@onready var _mouse: Control = $Reel/Mouse
@onready var _mouse_icon: TextureRect = $Reel/Mouse/Icon
@onready var _mouse_text: Label = $Reel/Mouse/Text
@onready var _pill: TextureProgressBar = $Reel/Pill
@onready var _pill_text: Label = $Reel/Pill/Text
@onready var _banner: Label = $Reel/Banner
@onready var _flash: Label = $Flash
@onready var _tag: Control = $Tag


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reel.visible = false
	_flash.visible = false
	_tag.visible = false


func flash(text: String, colour: Color) -> void:
	_flash.text = text
	_flash.add_theme_color_override("font_color", colour)
	_flash_left = 1.8
	_flash_age = 0.0


func yanked() -> void:
	_punch = 1.0
	flash("YANK!", Color(1.0, 0.85, 0.3))


func show_catch(item: ItemData, clean: bool, streak: int) -> void:
	($Tag/Paper/Name as Label).text = item.display_name
	($Tag/Paper/Name as Label).add_theme_font_size_override("font_size", 42 if item.display_name.length() < 18 else 32)
	($Tag/Paper/Price as Label).text = "Trash collection pays $%d" % item.price
	($Tag/Paper/Note as Label).text = "CLEAN CATCH  -  luck x%d" % streak if clean else ""
	_tag_left = 3.8
	_tag_age = 0.0
	_flash_left = 0.0


func clear() -> void:
	_flash_left = 0.0
	_tag_left = 0.0
	_shown = 0.0
	_mode = Fishing.State.OFF
	if is_node_ready():
		_reel.visible = false
		_flash.visible = false
		_tag.visible = false


func _process(delta: float) -> void:
	if fishing == null or not visible:
		return
	var clock := Time.get_ticks_msec() / 1000.0
	var state := fishing.state
	var wanted := state == Fishing.State.CHARGE or state == Fishing.State.BITE or state == Fishing.State.FIGHT
	if wanted and state != _mode:
		_set_mode(state)
	_shown = move_toward(_shown, 1.0 if wanted else 0.0, delta * 7.0)
	_punch = move_toward(_punch, 0.0, delta * 3.5)
	_reel.visible = _shown > 0.0
	if _reel.visible:
		match state:
			Fishing.State.CHARGE:
				_update_charge(clock)
			Fishing.State.BITE:
				_update_bite(clock)
			Fishing.State.FIGHT:
				_update_fight(clock)
		_place(delta, clock)
	_update_flash(delta)
	_update_tag(delta)


## Shows the parts that belong to `state`.
func _set_mode(state: Fishing.State) -> void:
	var fight := state == Fishing.State.FIGHT
	var bite := state == Fishing.State.BITE
	if _shown <= 0.0:                      # appearing: no gliding in from the last place
		_at = _spot(state)
		_size = charge_scale if state == Fishing.State.CHARGE else fight_scale
	_mode = state
	for part: CanvasItem in [_line, _track, _claw, _catch, _key_a, _key_d, _pill, _banner]:
		part.visible = fight
	for part: CanvasItem in [_ghost, _arrow, _stars]:
		part.visible = false
	_spool.visible = not bite
	($Reel/Cap as CanvasItem).visible = not bite
	_value.visible = not bite
	_unit.visible = not bite
	_burst.visible = bite
	_rim.texture_progress = RIM_TENSION if fight else (RIM_BITE if bite else RIM_POWER)
	_rim.tint_progress = Color.WHITE


func _spot(state: Fishing.State) -> Vector2:
	if state == Fishing.State.CHARGE:
		return size / 2.0 + charge_offset
	return Vector2(size.x / 2.0, size.y - fight_lift)


func _place(delta: float, clock: float) -> void:
	var blend := 1.0 - exp(-12.0 * delta)
	_at = _at.lerp(_spot(_mode), blend)
	_size = lerpf(_size, charge_scale if _mode == Fishing.State.CHARGE else fight_scale, blend)
	var pop := 1.0 + 2.2 * pow(_shown - 1.0, 3.0) + 1.2 * pow(_shown - 1.0, 2.0)   # overshoots a little
	var shake := Vector2.ZERO
	if _mode == Fishing.State.FIGHT and fishing.get_tension() > fishing.sweet_to:
		var strength := inverse_lerp(fishing.sweet_to, 1.0, fishing.get_tension())
		shake = Vector2(sin(clock * 83.0), cos(clock * 97.0)) * 4.5 * strength
	_reel.position = _at + shake
	_reel.scale = Vector2.ONE * _size * (0.75 + 0.25 * pop) * (1.0 + 0.12 * _punch)
	_reel.modulate.a = _shown


func _update_charge(clock: float) -> void:
	var power := fishing.get_power()
	var perfect := power >= fishing.perfect_from
	_rim.value = power * 100.0
	_spool.rotation = -power * TAU
	_value.text = "%d" % roundi(power * 100.0)
	_unit.text = "PERFECT" if perfect else "POWER"
	_value.modulate = WARN if perfect else Color.WHITE
	_unit.modulate = WARN if perfect else Color.WHITE
	_set_mouse(true, "LET GO", WARN if perfect and fmod(clock, 0.16) < 0.08 else Color.WHITE)


func _update_bite(clock: float) -> void:
	_rim.value = fishing.get_bite_left() * 100.0
	var beat := 1.0 + 0.1 * sin(clock * 24.0)
	_burst.scale = Vector2.ONE * beat
	_burst.rotation = sin(clock * 17.0) * 0.07
	var on := fmod(clock, 0.22) < 0.13
	_set_mouse(on, "CLICK!", WARN if on else Color.WHITE)


func _update_fight(clock: float) -> void:
	var tension := fishing.get_tension()
	var held := fishing.is_gripping()
	var pull := fishing.get_pull()
	var bolting := pull != Fishing.Pull.CALM
	var dazed := fishing.is_dazed()
	var reeling := Input.is_action_pressed("interact")
	var fish := fishing.get_fish_angle()
	_rim.value = tension * 100.0
	_rim.tint_progress = Color(1.6, 1.6, 1.6) if tension > 0.89 and fmod(clock, 0.14) < 0.07 else Color.WHITE
	_line.value = clampf(fishing.get_progress(), 0.0, 1.0) * 100.0
	_spool.rotation = fishing.get_reel_turns() * TAU
	_value.text = "%.1f" % maxf(0.0, fishing.get_line_left())
	_unit.text = "m left"
	_value.modulate = Color.WHITE
	_unit.modulate = Color.WHITE
	# the claw and the catch on the track
	_claw.rotation = deg_to_rad(fishing.get_claw_angle())
	_claw.texture = CLAW_ON if held else CLAW
	var tremble := Vector2(sin(clock * 53.0), cos(clock * 61.0)) * (5.0 if bolting else 1.5)
	if dazed:
		tremble = Vector2.ZERO
	_catch.position = _on_track(fish) - _catch.size / 2.0 + tremble
	_catch.scale = Vector2.ONE * (1.0 + (0.12 * absf(sin(clock * 16.0)) if bolting else 0.05 * sin(clock * 5.0)))
	_catch.rotation = sin(clock * (22.0 if bolting else 6.0)) * (0.3 if bolting else 0.1)
	_catch.modulate = Color(0.75, 0.85, 1.0) if dazed else Color.WHITE
	_ghost.visible = bolting
	_arrow.visible = bolting and (pull == Fishing.Pull.PULLING or fmod(clock, 0.2) < 0.13)
	if bolting:
		var way := fishing.get_pull_side()
		_ghost.position = _on_track(fishing.get_bolt_angle()) - _ghost.size / 2.0
		_ghost.rotation = clock * 2.5
		_ghost.visible = absf(fishing.get_bolt_angle() - fish) > 6.0
		_arrow.scale = Vector2(way, 1.0)
		_arrow.rotation = deg_to_rad(fish + way * (30.0 + fmod(clock * 40.0, 8.0)))
		_arrow.visible = _arrow.visible and absf(fishing.get_bolt_angle() - fish) > 18.0
	_stars.visible = dazed
	if dazed:
		for i in _stars.get_child_count():
			var star := _stars.get_child(i) as Control
			var a := clock * 6.0 + i * TAU / 3.0
			star.position = _on_track(fish) + Vector2(cos(a) * 58.0, sin(a) * 20.0 - 34.0) - star.size / 2.0
	# the buttons
	var off := fish - fishing.get_claw_angle()
	_set_key(_key_a, Input.is_action_pressed("move_left"), not held and off < 0.0, clock)
	_set_key(_key_d, Input.is_action_pressed("move_right"), not held and off > 0.0, clock)
	if tension > fishing.sweet_to and not held:
		_set_mouse(reeling, "EASE OFF!", BAD if fmod(clock, 0.2) < 0.12 else Color.WHITE)
	else:
		_set_mouse(reeling, "REEL", GOOD if reeling and held else Color.WHITE)
	var ready := fishing.is_yank_ready()
	_pill.texture_progress = PILL_READY if ready else PILL_FILL
	_pill.value = fishing.get_yank_charge() * 100.0
	_pill.scale = Vector2.ONE * (1.0 + 0.07 * absf(sin(clock * 9.0)) if ready else 1.0)
	_pill_text.text = "SPACE  YANK!" if ready else "SPACE  YANK"
	_pill_text.modulate = Color.WHITE if ready else Color(1.0, 1.0, 1.0, 0.65)
	# one short call above the dial
	if dazed:
		_say("DAZED - REEL IT IN!", GOOD)
	elif pull == Fishing.Pull.WARNING:
		_say("IT IS ABOUT TO BOLT!", WARN if fmod(clock, 0.18) < 0.12 else Color.WHITE)
	elif pull == Fishing.Pull.PULLING:
		_say("HOLDING ON!" if held else "CHASE IT!", GOOD if held else BAD)
	elif ready:
		_say("YANK IT!", WARN)
	elif not held:
		_say("GET THE CLAW ON IT", Color.WHITE)
	else:
		_say("", Color.WHITE)


## A point of the track, in the dial's own pixels (0 degrees = up).
func _on_track(degrees: float) -> Vector2:
	var angle := deg_to_rad(degrees)
	return Vector2(sin(angle), -cos(angle)) * TRACK_RADIUS


func _say(text: String, colour: Color) -> void:
	_banner.text = text
	_banner.modulate = colour


func _set_mouse(lit: bool, text: String, colour: Color) -> void:
	_mouse.visible = true
	_mouse_icon.texture = MOUSE_LIT if lit else MOUSE
	_mouse_text.text = text
	_mouse_text.modulate = colour


## A keycap goes down while held, and nudges you when it is the one to press.
func _set_key(key: TextureRect, down: bool, call_for: bool, clock: float) -> void:
	key.texture = KEY_LIT if down else KEY
	(key.get_node("Letter") as Control).position.y = 13.0 if down else 6.0
	key.scale = Vector2.ONE * (1.0 + 0.1 * absf(sin(clock * 10.0)) if call_for and not down else 1.0)
	key.self_modulate = Color(1.9, 1.6, 0.8) if call_for and not down and fmod(clock, 0.3) < 0.18 else Color.WHITE
	(key.get_node("Hint") as Control).visible = call_for


func _update_flash(delta: float) -> void:
	_flash_left -= delta
	_flash_age += delta
	_flash.visible = _flash_left > 0.0
	if not _flash.visible:
		return
	_flash.size.x = size.x
	_flash.position = Vector2(0.0, size.y / 2.0 - 190.0)
	_flash.pivot_offset = _flash.size / 2.0
	_flash.scale = Vector2.ONE * (1.0 + 0.45 * maxf(0.0, 1.0 - _flash_age * 6.0))
	_flash.modulate.a = clampf(_flash_left * 2.0, 0.0, 1.0)


## The tag drops in from above on its string and swings to rest.
func _update_tag(delta: float) -> void:
	_tag_left -= delta
	_tag_age += delta
	_tag.visible = _tag_left > 0.0
	if not _tag.visible:
		return
	var t := clampf(_tag_age / 0.35, 0.0, 1.0) - 1.0
	var drop := 1.0 + 2.2 * t * t * t + 1.2 * t * t
	_tag.position = Vector2(size.x / 2.0, lerpf(-220.0, 70.0, drop))
	_tag.rotation = 0.22 * exp(-_tag_age * 2.2) * sin(_tag_age * 10.0)
	_tag.modulate.a = clampf(_tag_left * 2.0, 0.0, 1.0)
