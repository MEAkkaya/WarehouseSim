class_name Phone
extends Control

## The map app was opened (the tutorial listens).
signal map_opened

## The player's phone: hidden at the bottom right of the screen, opened and put
## away with the Esc key. It slides up; the HOME page shows the date, time, weekday and weather and a grid
## of apps, four to a row, that scrolls when there are more than fit. The apps show
## no name: hover one to read it below the grid. Put an icon file at
## assets/icons/phone/<app id>.png or .svg (ids: bank, messages, contacts, map, job, stats, places,
## quests, achievements, pause, settings, menu) and it replaces the letter on the button; the coloured tile behind
## it is APP_COLORS. The icons that come with the game are from Lucide (see assets/icons/phone/CREDITS.md).
##
## Apps: Bank (your balance), Messages (news and quest offers, see Messages), Contacts (the numbers
## people have given you), Map, Job (the company rules, today's
## event and the employee ranking), Stats,
## Places, Quests, Pause (pauses the game; closing the phone resumes it), Settings
## (volume, fullscreen, mouse sensitivity) and Main Menu (saves and leaves).
##
## A return button at the bottom middle of the phone (or Esc again) puts it away.
##
## SIDEWAYS (landscape) apps: a page that has the meta "landscape" (`page.set_meta("landscape", true)`)
## wants the phone turned. Opening it turns the phone a quarter turn, moves it to the middle of the
## screen and enlarges it (the page is then laid out in a wide screen, the return button on the right);
## leaving it (Back, another page, or putting the phone away) turns it back. The Map app does this.
## Only the layout code is shared: build the page as usual and add the meta.
##
## The game does NOT pause while the phone is out (unless you use the Pause app) -
## using it at work is a good way to get caught. Settings and Main Menu do not count as
## phone use for the supervisors. While it is open the mouse is free to tap the apps,
## so you cannot look around (you can still walk).
##
## The whole screen is built in code below, which keeps the scene file trivial.

const WIDTH := 340.0
const HEIGHT := 590.0
## Apps per row on the home screen, the size of an app button and the gap between them.
const APP_COLUMNS := 4
const APP_SIZE := 64.0
const APP_GAP := 12.0
const ICON_FOLDER := "res://assets/icons/phone/"
## The colour of each app's tile.
const APP_COLORS := {
	"bank": Color(0.2, 0.58, 0.38), "map": Color(0.24, 0.5, 0.85), "job": Color(0.9, 0.62, 0.15),
	"messages": Color(0.25, 0.68, 0.32), "contacts": Color(0.66, 0.45, 0.32), "stats": Color(0.55, 0.38, 0.8), "places": Color(0.85, 0.3, 0.3),
	"quests": Color(0.2, 0.62, 0.65), "calendar": Color(0.82, 0.3, 0.45), "achievements": Color(0.93, 0.5, 0.18), "pause": Color(0.45, 0.48, 0.55),
	"settings": Color(0.4, 0.45, 0.55), "menu": Color(0.3, 0.32, 0.4), "dev": Color(0.12, 0.12, 0.14),
}
const MARGIN := 24.0
## Sideways mode: how long the quarter turn takes, and how much of the screen the phone may fill (x: width, y: height).
const TURN_SECONDS := 0.45
const LANDSCAPE_FILL := Vector2(0.84, 0.88)
const SHELL_RADIUS := 30
const SHELL_MARGIN := 9
const SCREEN_RADIUS := 22
const SCREEN_MARGIN := 14

## How long the slide up/down takes, in seconds.
@export var slide_seconds: float = 0.35

## True while something else has the screen (a tournament): the keys do not take the phone out.
var locked: bool = false
var is_open: bool = false
## True while the phone lies sideways (a landscape app is open).
var is_landscape: bool:
	get: return _landscape

var _tween: Tween = null
var _home_page: Control
var _bank_page: Control
var _map_page: Control
var _job_page: Control
var _messages_page: Control
var _messages_list: VBoxContainer
var _messages_dot: Panel
var _contacts_page: Control
var _contacts_list: VBoxContainer
var _contacts_dot: Panel
var _quests_page: Control
var _quests_list: VBoxContainer
var _ach_page: Control
var _ach_list: VBoxContainer
var _ach_count: Label
var _ach_dot: Panel
var _calendar_page: Control
var _calendar_box: VBoxContainer
var _stats_page: Control
var _places_page: Control
var _settings_page: Control
var _graphics_page: Control
var _graphics_panel: GraphicsPanel
var _menu_page: Control
var _current_page: Control
var _pages_box: Control
var _paused_label: Label
var _app_caption: Label
var _volume_slider: HSlider
var _fullscreen_box: CheckBox
var _sensitivity_slider: HSlider
var _sensitivity_label: Label
var _stats_label: Label
var _places_label: Label
var _rules_label: Label
var _ranking_label: Label
var _time_label: Label
var _day_label: Label
var _date_label: Label
var _weather_label: Label
var _balance_label: Label
var _unpaid_label: Label
var _map: MapView
var _player: Player = null
var _landscape: bool = false      ## the layout is the wide one (phone turned)
var _turn: float = 0.0            ## 0 = upright, 1 = turned a quarter (only while the turn plays)
var _turning: bool = false
var _queued_page: Control = null
var _body: BoxContainer
var _return_button: Button
var _shell_style: StyleBoxFlat
var _screen_style: StyleBoxFlat


func _ready() -> void:
	# Find the player this HUD belongs to (Phone -> Root -> HUD -> Player).
	var node: Node = self
	while node != null and not node is Player:
		node = node.get_parent()
	_player = node as Player
	set_anchors_preset(Control.PRESET_TOP_LEFT)   # the pose (position, size, turn) is set in _apply_pose
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS   # the phone works while the game is paused (Pause app)
	_build_ui()
	_apply_slide(0.0)
	visible = false
	get_viewport().size_changed.connect(func() -> void: _apply_pose.call_deferred())
	GameState.time_changed.connect(_refresh)
	GameState.bank_changed.connect(_refresh)
	GameState.multiplier_changed.connect(_refresh)
	Career.event_changed.connect(_refresh)
	Weather.changed.connect(_refresh)
	GameState.day_started.connect(_refresh)
	Achievements.changed.connect(_refresh_ach_dot)
	Messages.changed.connect(func() -> void: _refresh_messages.call_deferred())   # (a button in the list may have caused it)
	_refresh()
	_refresh_ach_dot()
	_refresh_messages()
	Contacts.changed.connect(_refresh_contacts)
	_refresh_contacts()


func _unhandled_input(event: InputEvent) -> void:
	if locked:
		return
	if event.is_action_pressed("phone"):
		toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("map"):
		toggle_map()
		get_viewport().set_input_as_handled()


## The M key: the phone comes up already showing the navigation app; M again (with the map showing) puts the phone away.
func toggle_map() -> void:
	if is_open and _current_page == _map_page:
		close()
		return
	if not is_open:
		open()
		if _tween != null and _tween.is_valid():
			await _tween.finished   # (let the phone slide up first: turning it sideways would cut the slide short)
		if not is_open:
			return
	_show_page(_map_page)


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func open() -> void:
	if is_open:
		return
	is_open = true
	visible = true
	if _turn > 0.0 or _landscape or _turning:    # (opened again in the middle of putting it away)
		_turning = false
		_queued_page = null
		_landscape = false
		_turn = 0.0
		_apply_frame_style()
	_pages_box.modulate.a = 1.0
	_show_page(_home_page)
	_refresh_paused_label()
	_refresh()
	# A free cursor so the apps can be tapped.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_update_phone_use()
	_slide_to(1.0)


func close() -> void:
	if not is_open:
		return
	is_open = false
	if _is_settings_page(_current_page):
		GameSettings.save_settings()
	if get_tree().paused:
		get_tree().paused = false   # putting the phone away resumes a paused game
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_update_phone_use()
	_put_away()


## Settings and Main Menu are not "using the phone": the supervisors do not mind.
func counts_as_phone_use() -> bool:
	return is_open and not _is_settings_page(_current_page) and _current_page != _menu_page \
			and not _current_page.has_meta("quiet")


func _is_settings_page(page: Control) -> bool:
	return page == _settings_page or page == _graphics_page


func _update_phone_use() -> void:
	GameState.set_phone_open(counts_as_phone_use())


## Turns the phone back upright if it lies sideways, then slides it down and hides it.
func _put_away() -> void:
	_turning = false
	_queued_page = null
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	if _landscape or _turn > 0.0:
		if _landscape:
			_landscape = false
			_turn = 1.0
			_apply_frame_style()
			_apply_page(_home_page)
		_tween.tween_method(_set_turn, _turn, 0.0, TURN_SECONDS * 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(_apply_slide, _slide, 0.0, slide_seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(func() -> void: visible = false)


func _slide_to(target: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_apply_slide, _slide, target, slide_seconds)
	if target == 0.0:
		_tween.tween_callback(func() -> void: visible = false)


var _slide: float = 0.0


## 0 = hidden below the screen edge, 1 = fully up.
func _apply_slide(amount: float) -> void:
	_slide = amount
	_apply_pose()


func _set_turn(value: float) -> void:
	_turn = value
	_apply_pose()


## The area the phone lives in (the HUD).
func _area() -> Vector2:
	var parent := get_parent_control()
	return parent.size if parent != null else get_viewport_rect().size


## How much bigger the phone is when it lies sideways: as large as the screen allows (at least x1).
func _landscape_scale() -> float:
	var area := _area()
	return clampf(minf(area.x * LANDSCAPE_FILL.x / HEIGHT, area.y * LANDSCAPE_FILL.y / WIDTH), 1.0, 2.4)


## Position, size, rotation and scale of the phone from the slide (0..1) and the turn (0..1).
## Upright: WIDTH x HEIGHT at the bottom right. While turning, the upright phone rotates a quarter turn
## counter-clockwise (its bottom goes to the right), grows and moves to the middle of the screen. Then the
## wide layout takes over: HEIGHT x WIDTH times the scale, no rotation, which looks exactly the same.
func _apply_pose() -> void:
	var area := _area()
	var k := _landscape_scale()
	if _landscape:
		size = Vector2(HEIGHT, WIDTH) * k
		pivot_offset = size / 2.0
		rotation = 0.0
		scale = Vector2.ONE
		position = (area - size) / 2.0
		return
	size = Vector2(WIDTH, HEIGHT)
	pivot_offset = size / 2.0
	var top := area.y + lerpf(12.0, -HEIGHT - MARGIN, _slide)
	var rest := Vector2(area.x - MARGIN - WIDTH / 2.0, top + HEIGHT / 2.0)
	var centre := rest.lerp(area / 2.0, _turn)
	rotation = -PI / 2.0 * _turn
	scale = Vector2.ONE * lerpf(1.0, k, _turn)
	position = centre - size / 2.0


## The bezel and the screen margins grow with the phone when it lies sideways, so the turn and the
## wide layout look the same where they meet.
func _apply_frame_style() -> void:
	var k := _landscape_scale() if _landscape else 1.0
	_shell_style.set_corner_radius_all(roundi(SHELL_RADIUS * k))
	_shell_style.set_content_margin_all(SHELL_MARGIN * k)
	_screen_style.set_corner_radius_all(roundi(SCREEN_RADIUS * k))
	_screen_style.set_content_margin_all(SCREEN_MARGIN * k)
	_body.vertical = not _landscape                                   # screen above the bar / screen left of the bar
	_body.add_theme_constant_override("separation", roundi(6 * k))
	_return_button.custom_minimum_size = Vector2(20, 76) * k if _landscape else Vector2(76, 20)
	_apply_pose()


func _refresh(_a: Variant = null, _b: Variant = null) -> void:
	if _time_label == null:
		return
	var minutes := int(GameState.hour * 60.0)
	_time_label.text = "%02d:%02d" % [minutes / 60, minutes % 60]
	_date_label.text = "%d %s" % [Calendar.get_day_of_season(), Calendar.get_season_name()]
	_day_label.text = GameState.get_weekday_name()
	_weather_label.text = Weather.get_title()
	_stats_label.text = Stats.get_text()
	_refresh_quests()
	_places_label.text = _places_text()
	_balance_label.text = "$" + _money(GameState.bank)
	_rules_label.text = Career.get_notice_text()
	var lines: PackedStringArray = []
	var rank := 0
	for entry in Career.get_ranking():
		rank += 1
		lines.append("%d. %s%s   %d" % [rank, entry.name, " <" if entry.is_player else "", entry.score])
	_ranking_label.text = "ORDERS TODAY\n" + "\n".join(lines)
	if GameState.on_shift:
		_unpaid_label.text = "Unpaid this shift: $%s  (x%.2f)" % [_money(GameState.get_pending_payout()), GameState.multiplier]
	else:
		_unpaid_label.text = "Not on shift"


## 1234567 -> "1,234,567"
func _money(amount: int) -> String:
	var digits := str(amount)
	var out := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += ","
		out += digits[i]
	return out


func _show_page(page: Control) -> void:
	if _turning:
		_queued_page = page       # (shown when the turn is over)
		return
	var wants_landscape := page.has_meta("landscape")
	if is_open and visible and wants_landscape != _landscape:
		_turn_to(page, wants_landscape)
	else:
		_apply_page(page)


## Turns the phone for `page`. To sideways: the upright phone (still showing its old page) turns, grows and moves
## to the middle, the old page fades out at the end, then the wide layout shows the new page. Back to upright: the
## new page is shown in the turned phone, which turns back to the corner.
func _turn_to(page: Control, to_landscape: bool) -> void:
	_turning = true
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	if to_landscape:
		_tween.tween_method(_set_turn, _turn, 1.0, TURN_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_tween.parallel().tween_property(_pages_box, "modulate:a", 0.0, TURN_SECONDS * 0.4).set_delay(TURN_SECONDS * 0.6)
		_tween.tween_callback(func() -> void:
			_landscape = true
			_apply_frame_style()
			_apply_page(page))
		_tween.tween_property(_pages_box, "modulate:a", 1.0, 0.2)
	else:
		_landscape = false
		_turn = 1.0
		_apply_frame_style()
		_apply_page(page)
		_pages_box.modulate.a = 0.0
		_tween.tween_method(_set_turn, 1.0, 0.0, TURN_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_tween.parallel().tween_property(_pages_box, "modulate:a", 1.0, TURN_SECONDS * 0.4).set_delay(TURN_SECONDS * 0.4)
	_tween.tween_callback(func() -> void:
		_turning = false
		if _queued_page != null:
			var queued := _queued_page
			_queued_page = null
			_show_page(queued))


func _apply_page(page: Control) -> void:
	if _is_settings_page(_current_page) and not _is_settings_page(page):
		GameSettings.save_settings()
	_current_page = page
	_refresh()
	for p: Control in _pages_box.get_children():
		p.visible = p == page
	if page == _graphics_page:
		_graphics_panel.refresh()
	if page == _map_page:
		map_opened.emit()
		_map.player = _player
		_map.ensure_snapshot()   # the top-down picture, taken once (the first time the map opens)
	if page == _settings_page:
		_volume_slider.set_value_no_signal(GameSettings.master_volume)
		_fullscreen_box.set_pressed_no_signal(GameSettings.fullscreen)
		_sensitivity_slider.set_value_no_signal(GameSettings.mouse_sensitivity)
		_update_sensitivity_label()
	if is_open:
		_update_phone_use()


# ---- Building the screen -----------------------------------------------------------

func _build_ui() -> void:
	var shell := PanelContainer.new()
	shell.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shell_style = _style(Color(0.06, 0.06, 0.08), SHELL_RADIUS, SHELL_MARGIN)
	shell.add_theme_stylebox_override("panel", _shell_style)
	add_child(shell)
	_body = BoxContainer.new()   # the screen, and next to it the return button on the bezel (below it when upright)
	_body.vertical = true
	_body.add_theme_constant_override("separation", 6)
	shell.add_child(_body)
	var screen := PanelContainer.new()
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_screen_style = _style(Color(0.1, 0.14, 0.22), SCREEN_RADIUS, SCREEN_MARGIN)
	screen.add_theme_stylebox_override("panel", _screen_style)
	_body.add_child(screen)
	_body.add_child(_make_return_button())
	var pages := VBoxContainer.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.add_child(pages)
	_pages_box = pages

	# Home: date, time, day, weather and the apps
	_home_page = VBoxContainer.new()
	_home_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_child(_home_page)
	_date_label = _make_label(_home_page, "", 17)
	_date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_date_label.add_theme_color_override("font_color", Color(0.95, 0.75, 0.3))
	_time_label = _make_label(_home_page, "08:00", 46)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_day_label = _make_label(_home_page, "Monday", 19)
	_day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weather_label = _make_label(_home_page, "", 16)
	_weather_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weather_label.add_theme_color_override("font_color", Color(0.7, 0.74, 0.84))
	_paused_label = _make_label(_home_page, "GAME PAUSED", 16)
	_paused_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_paused_label.add_theme_color_override("font_color", Color(0.95, 0.8, 0.35))
	_paused_label.custom_minimum_size = Vector2(0, 22)   # (keeps its room, so the grid does not jump)
	_paused_label.text = ""
	_add_gap(_home_page, 2)
	# the apps: a grid that scrolls when it is taller than the space
	var apps_scroll := ScrollContainer.new()
	apps_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	apps_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_home_page.add_child(apps_scroll)
	var apps := GridContainer.new()
	apps.columns = APP_COLUMNS
	apps.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	apps.add_theme_constant_override("h_separation", int(APP_GAP))
	apps.add_theme_constant_override("v_separation", int(APP_GAP))
	apps_scroll.add_child(apps)
	_add_app(apps, "bank", "$", func() -> void: _show_page(_bank_page))
	_add_app(apps, "messages", "M", func() -> void: _show_page(_messages_page))
	_add_app(apps, "contacts", "C", _open_contacts)
	_add_app(apps, "map", "N", func() -> void: _show_page(_map_page))
	_add_app(apps, "job", "J", func() -> void: _show_page(_job_page))
	_add_app(apps, "stats", "%", func() -> void: _show_page(_stats_page))
	_add_app(apps, "places", "@", func() -> void: _show_page(_places_page))
	_add_app(apps, "quests", "?", func() -> void: _show_page(_quests_page))
	_add_app(apps, "calendar", "C", _open_calendar)
	_add_app(apps, "achievements", "*", _open_achievements)
	_add_app(apps, "pause", "II", _toggle_pause)
	_add_app(apps, "settings", "=", func() -> void: _show_page(_settings_page))
	_add_app(apps, "menu", "<", func() -> void: _show_page(_menu_page))
	# the name of the app under the mouse (the buttons themselves show no name)
	_app_caption = _make_label(_home_page, "", 18)
	_app_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_app_caption.custom_minimum_size = Vector2(0, 24)

	# Bank app
	_bank_page = VBoxContainer.new()
	_bank_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_child(_bank_page)
	_make_label(_bank_page, "BANK", 22)
	_balance_label = _make_label(_bank_page, "$0", 40)
	_add_spacer(_bank_page, 10)
	_unpaid_label = _make_label(_bank_page, "Not on shift", 15)
	_unpaid_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_spacer(_bank_page)
	_bank_page.add_child(_make_back_button())

	# Map app: a SIDEWAYS app (the phone turns, see the header). A bar with the zoom buttons above the map.
	_map_page = VBoxContainer.new()
	_map_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_page.set_meta("landscape", true)
	pages.add_child(_map_page)
	var map_bar := HBoxContainer.new()
	map_bar.add_theme_constant_override("separation", 6)
	_map_page.add_child(map_bar)
	_make_label(map_bar, "MAP", 22)
	var map_hint := _make_label(map_bar, "   Wheel: zoom   Drag: move   Click: pin", 13)
	map_hint.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
	map_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var map_gap := Control.new()
	map_gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_bar.add_child(map_gap)
	_map = MapView.new()
	_add_map_button(map_bar, "-", "Zoom out", func() -> void: _map.zoom_out())
	_add_map_button(map_bar, "+", "Zoom in", func() -> void: _map.zoom_in())
	_add_map_button(map_bar, "Me", "Zoom in on you", func() -> void: _map.center_on_player())
	_add_map_button(map_bar, "All", "Show the whole town", func() -> void: _map.reset_view())
	_add_map_button(map_bar, "Back", "Back to the home screen", func() -> void: _show_page(_home_page), 70.0)
	_map_page.add_child(_map)

	# Job app: the fixed rules, the boss' event of the day and the best employee of the day
	_job_page = VBoxContainer.new()
	_job_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_child(_job_page)
	_make_label(_job_page, "JOB", 22)
	var job_scroll := ScrollContainer.new()
	job_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	job_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_job_page.add_child(job_scroll)
	var job := VBoxContainer.new()
	job.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	job.add_theme_constant_override("separation", 10)
	job_scroll.add_child(job)
	_rules_label = _make_label(job, "", 15)
	_rules_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ranking_label = _make_label(job, "", 15)
	var ranking_note := _make_label(job, "Best employee of the day (3+ orders) gets a bonus at midnight.", 13)
	ranking_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ranking_note.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
	_job_page.add_child(_make_back_button())

	# Messages app: news and quest offers, one box each
	_messages_page = VBoxContainer.new()
	_messages_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_child(_messages_page)
	_make_label(_messages_page, "MESSAGES", 22)
	var mail_scroll := ScrollContainer.new()
	mail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_messages_page.add_child(mail_scroll)
	_messages_list = VBoxContainer.new()
	_messages_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_messages_list.add_theme_constant_override("separation", 8)
	mail_scroll.add_child(_messages_list)
	_messages_page.add_child(_make_back_button())

	# Contacts app: the people who have given you their number
	_contacts_page = VBoxContainer.new()
	_contacts_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_child(_contacts_page)
	_make_label(_contacts_page, "CONTACTS", 22)
	var contact_scroll := ScrollContainer.new()
	contact_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	contact_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_contacts_page.add_child(contact_scroll)
	_contacts_list = VBoxContainer.new()
	_contacts_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contacts_list.add_theme_constant_override("separation", 8)
	contact_scroll.add_child(_contacts_list)
	_contacts_page.add_child(_make_back_button())

	# Stats app: days passed and everything else we count
	_stats_page = VBoxContainer.new()
	_stats_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_child(_stats_page)
	_make_label(_stats_page, "STATS", 22)
	_stats_label = _make_label(_stats_page, "", 13)
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_spacer(_stats_page)
	_stats_page.add_child(_make_back_button())

	# Quests app: the quest log with descriptions
	_quests_page = VBoxContainer.new()
	_quests_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_child(_quests_page)
	_make_label(_quests_page, "QUESTS", 22)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_quests_page.add_child(scroll)
	_quests_list = VBoxContainer.new()
	_quests_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quests_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_quests_list)
	_quests_page.add_child(_make_back_button())

	# Calendar app: the season as a grid of days, with the special days marked
	_calendar_page = VBoxContainer.new()
	_calendar_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_child(_calendar_page)
	_make_label(_calendar_page, "CALENDAR", 22)
	_calendar_box = VBoxContainer.new()
	_calendar_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_calendar_box.add_theme_constant_override("separation", 6)
	_calendar_page.add_child(_calendar_box)
	_calendar_page.add_child(_make_back_button())

	# Achievements app: everything there is to do, and what has been done
	_ach_page = VBoxContainer.new()
	_ach_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_child(_ach_page)
	var ach_head := HBoxContainer.new()
	_ach_page.add_child(ach_head)
	var ach_title := _make_label(ach_head, "ACHIEVEMENTS", 20)
	ach_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ach_count = _make_label(ach_head, "", 16)
	_ach_count.add_theme_color_override("font_color", Color(0.95, 0.75, 0.3))
	var ach_scroll := ScrollContainer.new()
	ach_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ach_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_ach_page.add_child(ach_scroll)
	_ach_list = VBoxContainer.new()
	_ach_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ach_list.add_theme_constant_override("separation", 4)
	ach_scroll.add_child(_ach_list)
	_ach_page.add_child(_make_back_button())

	# Places app: where to go, and when it is open
	_places_page = VBoxContainer.new()
	_places_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_child(_places_page)
	_make_label(_places_page, "PLACES", 22)
	_places_label = _make_label(_places_page, "", 14)
	_places_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_spacer(_places_page)
	_places_page.add_child(_make_back_button())

	# Settings app: the same three settings as the main menu's, applied at once
	_settings_page = VBoxContainer.new()
	_settings_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_child(_settings_page)
	_make_label(_settings_page, "SETTINGS", 22)
	_add_spacer(_settings_page, 10)
	_make_label(_settings_page, "Master volume", 15)
	_volume_slider = _make_slider(_settings_page, 0.0, 1.0, 0.05)
	_volume_slider.value_changed.connect(func(v: float) -> void:
		GameSettings.master_volume = v
		GameSettings.apply())
	_add_spacer(_settings_page, 10)
	_fullscreen_box = CheckBox.new()
	_fullscreen_box.text = "Fullscreen"
	_fullscreen_box.toggled.connect(func(on: bool) -> void:
		GameSettings.fullscreen = on
		GameSettings.apply())
	_settings_page.add_child(_fullscreen_box)
	_add_spacer(_settings_page, 10)
	_sensitivity_label = _make_label(_settings_page, "", 15)
	_sensitivity_slider = _make_slider(_settings_page, 0.0008, 0.006, 0.0001)
	_sensitivity_slider.value_changed.connect(func(v: float) -> void:
		GameSettings.mouse_sensitivity = v
		if _player != null:
			_player.mouse_sensitivity = v
		_update_sensitivity_label())
	_add_spacer(_settings_page, 10)
	var graphics_button := Button.new()
	graphics_button.text = "Graphics..."
	graphics_button.custom_minimum_size = Vector2(0, 40)
	graphics_button.pressed.connect(func() -> void: _show_page(_graphics_page))
	_settings_page.add_child(graphics_button)
	_add_spacer(_settings_page)
	_settings_page.add_child(_make_back_button())

	# Graphics (opened from Settings): presets and every option, applied at once
	_graphics_page = VBoxContainer.new()
	_graphics_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_child(_graphics_page)
	_make_label(_graphics_page, "GRAPHICS", 22)
	_graphics_panel = GraphicsPanel.new()
	_graphics_panel.font_size = 14
	_graphics_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_graphics_page.add_child(_graphics_panel)
	var graphics_back := Button.new()
	graphics_back.text = "Back"
	graphics_back.custom_minimum_size = Vector2(0, 40)
	graphics_back.pressed.connect(func() -> void: _show_page(_settings_page))
	_graphics_page.add_child(graphics_back)

	# Main Menu app: save and leave to the main menu
	_menu_page = VBoxContainer.new()
	_menu_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_child(_menu_page)
	_make_label(_menu_page, "MAIN MENU", 22)
	_add_spacer(_menu_page, 10)
	var menu_note := _make_label(_menu_page, "Leave to the main menu? The game is saved. If you are in the warehouse you are clocked out first (your shift is paid) and carried things stay behind.", 15)
	menu_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_spacer(_menu_page)
	var leave := Button.new()
	leave.text = "Exit to main menu"
	leave.custom_minimum_size = Vector2(0, 44)
	leave.pressed.connect(func() -> void: SaveGame.exit_to_main_menu())
	_menu_page.add_child(leave)
	_menu_page.add_child(_make_back_button())

	if DevPage.AVAILABLE:   # DEV-ONLY (delete this line and _build_dev_app below before release)
		_build_dev_app(apps, pages)   # DEV-ONLY


## Opens the Contacts app; new numbers count as looked at.
func _open_contacts() -> void:
	_show_page(_contacts_page)
	Contacts.mark_seen()


## Rebuilds the contact list (one box each) and the dot on the app's icon.
func _refresh_contacts() -> void:
	_contacts_dot.visible = Contacts.has_new()
	for child in _contacts_list.get_children():
		_contacts_list.remove_child(child)
		child.queue_free()
	var known := Contacts.get_known()
	if known.is_empty():
		var none := _make_label(_contacts_list, "No contacts.", 15)
		none.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
		return
	for person in known:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _style(Color(0.2, 0.23, 0.3), 10, 10))
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 0)
		panel.add_child(column)
		var who := _make_label(column, person.person_name, 17)
		who.add_theme_color_override("font_color", Color(0.95, 0.8, 0.35))
		if person.role != "":
			var role := _make_label(column, person.role, 13)
			role.add_theme_color_override("font_color", Color(0.7, 0.74, 0.84))
		if person.can_call:
			var button := Button.new()
			button.text = "Call"
			button.focus_mode = Control.FOCUS_NONE
			button.size_flags_horizontal = Control.SIZE_SHRINK_END
			button.custom_minimum_size = Vector2(84, 30)
			var id := person.id
			button.pressed.connect(func() -> void: _call(id))
			column.add_child(button)
		_contacts_list.add_child(panel)


## Calls somebody from the Contacts app: whoever answers for them in the world (group "phone_lines") does the talking.
func _call(id: StringName) -> void:
	for line in get_tree().get_nodes_in_group("phone_lines"):
		if line.get("phone_id") == id and not _player.busy and not _player.hud.dialogue.is_open:
			line.call(&"take_call", _player)
			return


## Rebuilds the message list, newest on top, and the dot on the app's icon.
func _refresh_messages() -> void:
	_messages_dot.visible = not Messages.inbox.is_empty()
	for child in _messages_list.get_children():
		_messages_list.remove_child(child)
		child.queue_free()
	if Messages.inbox.is_empty():
		var none := _make_label(_messages_list, "No messages.", 15)
		none.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
		return
	for i in range(Messages.inbox.size() - 1, -1, -1):
		_messages_list.add_child(_make_message_box(Messages.inbox[i]))


## One message: who, what, and Seen - or Accept when it offers a quest.
func _make_message_box(message: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var style := _style(Color(0.2, 0.23, 0.3), 10, 10)
	var offer := not (message.quest as Dictionary).is_empty()
	if offer:
		style.border_color = Color(0.95, 0.75, 0.3)
		style.border_width_left = 3
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	var sender := _make_label(column, message.sender, 15)
	sender.add_theme_color_override("font_color", Color(0.95, 0.8, 0.35))
	var body := _make_label(column, message.text, 13)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var button := Button.new()
	button.text = "Accept" if offer else "Seen"
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.custom_minimum_size = Vector2(84, 30)
	var id: StringName = message.id
	if offer:
		button.pressed.connect(func() -> void: Messages.accept(id))
	else:
		button.pressed.connect(func() -> void: Messages.dismiss(id))
	column.add_child(button)
	return panel


## Rebuilds the quest list: every quest with its title and (if it has one) description.
func _refresh_quests() -> void:
	for child in _quests_list.get_children():
		_quests_list.remove_child(child)
		child.queue_free()
	if Quests.quests.is_empty():
		var none := _make_label(_quests_list, "No active quests.", 15)
		none.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
		return
	for quest in Quests.quests:
		var title := _make_label(_quests_list, "* " + quest.title, 17)
		title.add_theme_color_override("font_color", Color(0.95, 0.8, 0.35))
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if quest.description != "":
			var body := _make_label(_quests_list, quest.description, 13)
			body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.add_theme_color_override("font_color", Color(0.8, 0.82, 0.88))


## The venues with opening hours (every TimedDoor registers its venue in a group).
func _places_text() -> String:
	var text := ""
	for node in get_tree().get_nodes_in_group("venues"):
		var door := node as TimedDoor
		text += "%s\n   %s\n   %s\n\n" % [door.venue_name, door.get_hours().describe(),
				"OPEN NOW" if door.get_hours().is_open_now() else "closed right now"]
	if text == "":
		text = "Nothing to see yet."
	return text


func _style(color: Color, radius: int, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	return style


func _make_label(parent: Control, text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


## A fixed gap (a spacer takes all the space left over).
func _add_gap(parent: Control, height: float) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, height)
	parent.add_child(gap)


func _add_spacer(parent: Control, min_height: float = 0.0) -> void:
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.custom_minimum_size = Vector2(0, min_height)
	parent.add_child(spacer)


## An app button on the home screen: no name (it shows below the grid while the mouse is on it).
## It shows assets/icons/phone/<id>.png when that file exists, else the `glyph`.
func _add_app(grid: GridContainer, id: String, glyph: String, on_pressed: Callable) -> void:
	var button := Button.new()
	button.custom_minimum_size = Vector2(APP_SIZE, APP_SIZE)
	button.add_theme_font_size_override("font_size", 26)
	var icon_path := ICON_FOLDER + id + ".png"
	if not ResourceLoader.exists(icon_path):
		icon_path = ICON_FOLDER + id + ".svg"
	if ResourceLoader.exists(icon_path):
		button.icon = load(icon_path)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	else:
		button.text = glyph
	var tile: Color = APP_COLORS.get(id, Color(0.35, 0.38, 0.45))
	button.add_theme_stylebox_override("normal", _tile_style(tile))
	button.add_theme_stylebox_override("hover", _tile_style(tile.lightened(0.15)))
	button.add_theme_stylebox_override("pressed", _tile_style(tile.darkened(0.2)))
	button.add_theme_stylebox_override("focus", _tile_style(tile.lightened(0.15)))
	button.add_theme_color_override("font_color", Color.WHITE)
	if id == "achievements":
		_ach_dot = _make_dot(button)
	elif id == "messages":
		_messages_dot = _make_dot(button)
	elif id == "contacts":
		_contacts_dot = _make_dot(button)
	button.pressed.connect(on_pressed)
	button.mouse_entered.connect(func() -> void: _app_caption.text = _app_name(id))
	button.mouse_exited.connect(func() -> void: _app_caption.text = "")
	grid.add_child(button)


## The red dot at the corner of an app button (hidden until there is something new).
func _make_dot(button: Button) -> Panel:
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(14, 14)
	dot.size = Vector2(14, 14)
	dot.position = Vector2(APP_SIZE - 12.0, -2.0)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.95, 0.15, 0.15)
	style.set_corner_radius_all(7)
	style.set_border_width_all(2)
	style.border_color = Color.WHITE
	dot.add_theme_stylebox_override("panel", style)
	dot.visible = false
	button.add_child(dot)
	return dot


## The rounded coloured tile behind an app icon (the margins keep the icon from touching the edge).
func _tile_style(colour: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.set_corner_radius_all(16)
	style.set_content_margin_all(13.0)
	return style


## What an app is called (the caption under the grid).
func _app_name(id: String) -> String:
	match id:
		"bank": return "Bank"
		"map": return "Map"
		"job": return "Job"
		"messages": return "Messages"
		"contacts": return "Contacts"
		"stats": return "Stats"
		"places": return "Places"
		"quests": return "Quests"
		"achievements": return "Achievements"
		"calendar": return "Calendar"
		"pause": return "Resume game" if get_tree().paused else "Pause game"
		"settings": return "Settings"
		"menu": return "Main menu"
	return id.capitalize()


## The red dot on the Achievements icon: something was unlocked and not looked at yet.
func _refresh_ach_dot() -> void:
	if _ach_dot != null:
		_ach_dot.visible = Achievements.has_unseen()


## The Calendar app: today's date, the 30 days of this season (today lit, special days coloured) and what the special days are.
func _open_calendar() -> void:
	for child in _calendar_box.get_children():
		child.queue_free()
	var head := _make_label(_calendar_box, "%s, Year %d" % [Calendar.get_season_name(), Calendar.get_year()], 18)
	head.add_theme_color_override("font_color", Color(0.95, 0.75, 0.3))
	_make_label(_calendar_box, "Today: %s %d, %s" % [Calendar.get_season_name(), Calendar.get_day_of_season(), GameState.get_weekday_name()], 14)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	_calendar_box.add_child(grid)
	var season := Calendar.get_season()
	var today := Calendar.get_day_of_season()
	var specials := Calendar.get_season_holidays(season)
	for day_number in range(1, Calendar.DAYS_PER_SEASON + 1):
		var cell := Label.new()
		cell.text = str(day_number)
		cell.custom_minimum_size = Vector2(42, 32)
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.16, 0.17, 0.2)
		style.set_corner_radius_all(6)
		for special in specials:
			if day_number >= special.from and day_number <= special.to:
				style.bg_color = Color(0.5, 0.22, 0.34) if day_number != special.peak else Color(0.85, 0.3, 0.45)
		if day_number == today:
			style.set_border_width_all(3)
			style.border_color = Color(1.0, 0.85, 0.3)
		cell.add_theme_stylebox_override("normal", style)
		grid.add_child(cell)
	for special in specials:
		var line := _make_label(_calendar_box, "%s %d: %s" % [Calendar.get_season_name(), special.peak, special.name], 14)
		line.add_theme_color_override("font_color", Color(0.95, 0.6, 0.7))
	if season == 3:
		_make_label(_calendar_box, "Winter: snow all season.", 13)
	_show_page(_calendar_page)


## The Achievements app: draws the list (new ones tagged), then counts them as seen.
func _open_achievements() -> void:
	_build_achievements()
	_show_page(_ach_page)
	Achievements.mark_seen()


func _build_achievements() -> void:
	for child in _ach_list.get_children():
		_ach_list.remove_child(child)
		child.queue_free()
	_ach_count.text = "%d / %d" % [Achievements.get_unlocked_count(), Achievements.get_available_count()]
	for group in Achievements.GROUPS:
		var header := _make_label(_ach_list, group.to_upper(), 13)
		header.add_theme_color_override("font_color", Color(0.65, 0.7, 0.8))
		for entry: Dictionary in Achievements.entries:
			if entry.group == group:
				_ach_list.add_child(_make_achievement_row(entry))


func _make_achievement_row(entry: Dictionary) -> Control:
	var done := Achievements.is_unlocked(entry.id)
	var planned: bool = entry.planned
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.3, 0.42, 0.3, 0.9) if done else Color(0.2, 0.22, 0.27, 0.9)
	style.set_corner_radius_all(8)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var mark := Panel.new()
	mark.custom_minimum_size = Vector2(16, 16)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var mark_style := StyleBoxFlat.new()
	mark_style.set_corner_radius_all(8)
	mark_style.bg_color = Color(0.45, 0.9, 0.5) if done else Color(0.0, 0.0, 0.0, 0.0)
	mark_style.set_border_width_all(2)
	mark_style.border_color = Color(0.45, 0.9, 0.5) if done else Color(0.5, 0.53, 0.6)
	mark.add_theme_stylebox_override("panel", mark_style)
	row.add_child(mark)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	var title := _make_label(words, entry.title, 15)
	title.add_theme_color_override("font_color", Color(0.65, 0.67, 0.72) if planned else Color.WHITE)
	var text := _make_label(words, "Coming soon" if planned else entry.text, 12)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_color_override("font_color", Color(0.62, 0.65, 0.72) if not done else Color(0.85, 0.95, 0.85))
	var side := ""
	if Achievements.is_new(entry.id):
		side = "NEW"
	else:
		side = Achievements.get_progress_text(entry)
	if side != "":
		var tag := _make_label(row, side, 12)
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tag.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	return panel


## The Pause app: freezes (or resumes) the whole game. Putting the phone away resumes it.
func _toggle_pause() -> void:
	get_tree().paused = not get_tree().paused
	_refresh_paused_label()
	_app_caption.text = _app_name("pause")


func _refresh_paused_label() -> void:
	_paused_label.text = "GAME PAUSED" if get_tree().paused else ""


## The return button at the bottom middle of the phone (like a phone's home bar): a click puts
## the phone away, from any page. Esc does the same. It takes no keyboard focus, so Space or
## Enter never presses it by accident.
func _make_return_button() -> CenterContainer:
	var row := CenterContainer.new()
	var button := Button.new()
	_return_button = button
	button.custom_minimum_size = Vector2(76, 20)
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = "Put the phone away (Esc)"
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("normal", _style(Color(0.42, 0.44, 0.5), 10, 0))
	button.add_theme_stylebox_override("hover", _style(Color(0.68, 0.7, 0.76), 10, 0))
	button.add_theme_stylebox_override("pressed", _style(Color(0.95, 0.96, 1.0), 10, 0))
	button.pressed.connect(close)
	row.add_child(button)
	return row


## A small button of the map app's top bar.
func _add_map_button(bar: Control, text: String, tip: String, on_pressed: Callable, width: float = 40.0) -> void:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(width, 32)
	button.pressed.connect(on_pressed)
	bar.add_child(button)


## Every app's Back button returns to the home screen (Esc puts the phone away).
func _make_back_button() -> Button:
	var button := Button.new()
	button.text = "Back"
	button.custom_minimum_size = Vector2(0, 40)
	button.pressed.connect(func() -> void: _show_page(_home_page))
	return button


func _make_slider(parent: Control, low: float, high: float, step: float) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.custom_minimum_size = Vector2(0, 26)
	parent.add_child(slider)
	return slider


func _update_sensitivity_label() -> void:
	_sensitivity_label.text = "Mouse sensitivity (%.1f)" % (GameSettings.mouse_sensitivity / 0.0025)


# DEV-ONLY ------------------------------------------------------------------------------------
# The "Dev" app (cheats). DELETE this function, the two lines that call it in _build_ui and the
# folder scripts/dev/ before publishing the game. See docs/DEV_TOOLS.md.
func _build_dev_app(apps: GridContainer, pages: Control) -> void:
	var page := VBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.set_meta("quiet", true)   # (the supervisors do not count it as phone use)
	pages.add_child(page)
	_make_label(page, "DEV TOOLS", 22)
	var dev := DevPage.new()
	dev.player = _player
	dev.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dev.teleported.connect(close)
	page.add_child(dev)
	page.add_child(_make_back_button())
	_add_app(apps, "dev", "DEV", func() -> void: _show_page(page))
