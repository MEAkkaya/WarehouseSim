class_name DialogueBox
extends Control
## The speech bubble at the bottom of the screen: a person says something, you click through the lines, and when they ask
## you something the answers are buttons under the text, in the SAME bubble. Anything bigger than an answer (a shop,
## a menu) opens its own container (see ShopPanel) and the bubble waits behind it.
##
## It is used with `await`, so a conversation reads like a script (see Talker):
##
##     dialogue.begin(person, player)
##     await dialogue.say("Clerk", "Welcome to the shop!")
##     var pick := await dialogue.ask("Clerk", "What can I do for you?", ["Show me the goods", "Nothing, thanks"])
##     dialogue.end()
##
## `say` and `ask` return at once with the bubble closed (`is_open` false, `ask` gives -1) when the player leaves with
## Esc, so after every await a conversation checks `is_open`. While it is open the player cannot move or look
## (`Player.frozen`), the mouse is free, and the player turns to look at the speaker.
## Keys: click, Space, E or Enter = next line; 1-9 = an answer; Esc = walk away.
##
## LOOKS: the bubble can be skinned (DialogueSkin: `standard` cream, `red` jagged, `glitch` dark and flickering; drawn and
## animated by BubbleArt). `begin(speaker, player, &"red")` picks one for the whole conversation, `set_skin(&"glitch")`
## switches in the middle of it (a different skin per line is fine). The bubble pops in, the name tag rides on its top edge,
## the arrow bobs when a line is finished.
## A CALL: `begin(null, player)` is a conversation on the phone: there is nobody to look at.
## FACING: while the bubble is open the player's view keeps turning smoothly to the speaker's eyes (the speaker, if it has
## `get_eye_point()`, turns to the player by itself: see Talker).

## The words appear at this many letters a second, spoken as they come (SpeechVoice). A click shows the whole line at once.
const LETTERS_PER_SECOND := 32.0
## A short breath after these (s).
const BREATHS := {",": 0.12, ".": 0.26, "!": 0.26, "?": 0.26, ":": 0.18}
const BUBBLE_WIDTH := 780.0
const TURN_RATE := 7.0

var is_open: bool = false
## What is going on: the bubble waits for a click on the line, or for an answer.
var _waiting_for_line: bool = false
var _choice_count: int = 0

var _player: Player = null
var _speaker_node: Node3D = null
var _name_label: Label
var _text: RichTextLabel
var _answers: VBoxContainer
var _hint: Label
var _bubble: PanelContainer
var _tag: PanelContainer
var _pad: StyleBoxEmpty
var _shown: float = 0.0
var _breath: float = 0.0
var _voice: SpeechVoice
var _was_frozen: bool = false
var skin: DialogueSkin = DialogueSkin.get_skin(&"standard")
var _time: float = 0.0
var _pop_tween: Tween = null
## Emitted when the player moves on: with the answer number (0 and up), or -1 for "next line" and for leaving.
signal _resumed(value: int)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_bubble = PanelContainer.new()
	_bubble.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bubble.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bubble.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bubble.offset_left = -BUBBLE_WIDTH / 2.0
	_bubble.offset_right = BUBBLE_WIDTH / 2.0
	_bubble.offset_bottom = -118.0
	_pad = StyleBoxEmpty.new()
	_bubble.add_theme_stylebox_override("panel", _pad)
	_bubble.draw.connect(func() -> void: BubbleArt.draw(_bubble, skin, _time, _waiting_for_line and _line_done()))
	add_child(_bubble)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_bubble.add_child(column)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = false
	_text.fit_content = true
	_text.scroll_active = false
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.custom_minimum_size = Vector2(0.0, 58.0)
	_text.add_theme_font_size_override("normal_font_size", 24)
	column.add_child(_text)
	_answers = VBoxContainer.new()
	_answers.add_theme_constant_override("separation", 6)
	column.add_child(_answers)
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	column.add_child(_hint)
	# the name tag rides on the bubble's top edge (placed every frame, see _process)
	_tag = PanelContainer.new()
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label = Label.new()
	_name_label.add_theme_font_size_override("font_size", 22)
	_tag.add_child(_name_label)
	add_child(_tag)
	_voice = SpeechVoice.new()
	add_child(_voice)
	_apply_skin()


## Changes the bubble's look (see DialogueSkin: standard, red, glitch, or a file in data/dialogue_skins).
func set_skin(skin_id: StringName) -> void:
	skin = DialogueSkin.get_skin(skin_id)
	_apply_skin()


func _apply_skin() -> void:
	_pad.content_margin_left = 32.0 + (BubbleArt.PORTRAIT_WIDTH if skin.portrait else 0.0)
	_pad.content_margin_right = 32.0
	_pad.content_margin_top = 40.0
	_pad.content_margin_bottom = 22.0
	_text.add_theme_color_override("default_color", skin.text_color)
	_hint.add_theme_color_override("font_color", skin.hint_color)
	var tag_style := StyleBoxFlat.new()
	tag_style.bg_color = skin.tag_fill
	tag_style.set_corner_radius_all(16)
	tag_style.set_border_width_all(3)
	tag_style.border_color = skin.tag_outline
	tag_style.content_margin_left = 20.0
	tag_style.content_margin_right = 20.0
	tag_style.content_margin_top = 3.0
	tag_style.content_margin_bottom = 4.0
	tag_style.anti_aliasing = true
	_tag.add_theme_stylebox_override("panel", tag_style)
	_tag.rotation = deg_to_rad(skin.tag_tilt_degrees)
	_name_label.add_theme_color_override("font_color", skin.tag_text)
	_bubble.queue_redraw()


## Starts a conversation with `speaker` (the person in the world, null = on the phone). The player stops, looks at them and gets the mouse.
func begin(speaker: Node3D, player: Player, skin_id: StringName = &"standard") -> void:
	if is_open:
		return
	set_skin(skin_id)
	is_open = true
	_player = player
	_speaker_node = speaker
	player.hud.phone.close()
	_was_frozen = player.frozen
	player.frozen = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_clear_answers()
	_text.text = ""
	_bubble.visible = false
	_time = 0.0


## The conversation is over (or the player walked away).
func end() -> void:
	if not is_open:
		return
	is_open = false
	_waiting_for_line = false
	_choice_count = 0
	_voice.hush()
	_tag.visible = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_player):
		_player.frozen = _was_frozen
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_resumed.emit(-1)


## Hides the bubble while something else (the shop container) is in front, and shows it again with `show_bubble`.
func hide_bubble() -> void:
	_bubble.visible = false


func show_bubble() -> void:
	if is_open:
		_bubble.visible = true


## The speaker says one line. Returns when the player clicks past it (or has left: then `is_open` is false).
func say(speaker: String, words: String) -> void:
	if not is_open:
		return
	_present(speaker, words)
	_clear_answers()
	_hint.text = "Click to continue      Esc: %s" % _leave_word()
	_waiting_for_line = true
	await _resumed
	_waiting_for_line = false


## The speaker says something and the player answers: returns the number of the answer (0 and up), -1 if they left.
func ask(speaker: String, words: String, options: Array) -> int:
	if not is_open:
		return -1
	_present(speaker, words)
	_clear_answers()
	_choice_count = options.size()
	for i in options.size():
		var button := Button.new()
		button.text = "%d.  %s" % [i + 1, options[i]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 21)
		button.add_theme_color_override("font_color", skin.answer_text)
		button.add_theme_color_override("font_hover_color", skin.answer_hover_text)
		button.add_theme_color_override("font_pressed_color", skin.answer_hover_text)
		button.add_theme_stylebox_override("normal", _answer_style(skin.answer_fill))
		button.add_theme_stylebox_override("hover", _answer_style(skin.answer_hover))
		button.add_theme_stylebox_override("pressed", _answer_style(skin.answer_pressed))
		var number := i
		button.pressed.connect(func() -> void: _choose(number))
		_answers.add_child(button)
	_hint.text = "Click or press a number      Esc: %s" % _leave_word()
	var pick: int = await _resumed
	_choice_count = 0
	return pick if is_open else -1


func _leave_word() -> String:
	return "walk away" if is_instance_valid(_speaker_node) else "hang up"


func _answer_style(colour: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.set_corner_radius_all(10)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style


func _present(speaker: String, words: String) -> void:
	_name_label.text = speaker
	_text.text = words
	_text.visible_characters = 0
	_shown = 0.0
	_breath = 0.0
	_voice.start(speaker, skin == DialogueSkin.get_skin(&"glitch"))
	if not _bubble.visible:
		_bubble.visible = true
		_pop(0.86, true)
	else:
		_pop(0.975, false)   # (a little bounce for every new line)


## A short pop of the bubble: it grows from `from` to full size (and fades in when `fade`).
func _pop(from: float, fade: bool) -> void:
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	_bubble.scale = Vector2(from, from)
	_bubble.modulate.a = 0.0 if fade else 1.0
	_pop_tween = create_tween().set_parallel(true)
	_pop_tween.tween_property(_bubble, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if fade:
		_pop_tween.tween_property(_bubble, "modulate:a", 1.0, 0.14)


func _line_done() -> bool:
	return _text.visible_characters >= _text.get_total_character_count()


func _clear_answers() -> void:
	for child in _answers.get_children():
		child.queue_free()
	_answers.visible = true


func _choose(number: int) -> void:
	if _choice_count > 0 and number < _choice_count:
		_resumed.emit(number)


func _process(delta: float) -> void:
	if not is_open:
		return
	_time += delta
	# the player keeps looking at the speaker's eyes (smoothly, so a speaker that moves is followed)
	if is_instance_valid(_player) and is_instance_valid(_speaker_node):
		var eyes: Vector3 = _speaker_node.call("get_eye_point") if _speaker_node.has_method("get_eye_point") else _speaker_node.global_position + Vector3(0.0, 1.6, 0.0)
		_player.face_point(eyes, delta, TURN_RATE)
	_bubble.pivot_offset = Vector2(_bubble.size.x * 0.5, _bubble.size.y)
	_bubble.queue_redraw()
	# the name tag sits on the bubble's top-left edge and follows its pop
	var wanted := _bubble.position + Vector2(30.0, -_tag.size.y * 0.55)
	var pivot := _bubble.position + _bubble.pivot_offset
	_tag.scale = _bubble.scale
	_tag.position = pivot + (wanted - pivot) * _bubble.scale.x
	_tag.modulate = _bubble.modulate
	_tag.visible = _bubble.visible
	if not _bubble.visible or AutoPause.is_away:
		return
	if _text.visible_characters < _text.get_total_character_count():
		_breath -= delta
		if _breath <= 0.0:
			_reveal(delta)


## The next letters appear and are spoken; after a comma or a full stop the speaker takes a breath.
func _reveal(delta: float) -> void:
	var words := _text.text
	var before := _text.visible_characters
	_shown += delta * LETTERS_PER_SECOND
	for i in range(before, mini(int(_shown), words.length())):
		_text.visible_characters = i + 1
		_voice.letter(words, i)
		if BREATHS.has(words[i]) and i + 1 < words.length() and words[i + 1] == " ":
			_breath = BREATHS[words[i]]
			_shown = i + 1
			return


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			end()
			return
		if _choice_count > 0 and key.keycode >= KEY_1 and key.keycode <= KEY_9:
			get_viewport().set_input_as_handled()
			_choose(key.keycode - KEY_1)
			return
		if _waiting_for_line and (key.keycode == KEY_SPACE or key.keycode == KEY_ENTER or key.keycode == KEY_E):
			get_viewport().set_input_as_handled()
			_next()
			return
		if is_open and (key.keycode == KEY_SPACE or key.keycode == KEY_ENTER):
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if _waiting_for_line and _bubble.visible:
			get_viewport().set_input_as_handled()
			_next()


## A click on a line: the first one shows all of it, the next one moves on.
func _next() -> void:
	if _text.visible_characters < _text.get_total_character_count():
		_shown = float(_text.get_total_character_count())
		_text.visible_characters = _text.get_total_character_count()
		_voice.hush()
		return
	_resumed.emit(-1)
