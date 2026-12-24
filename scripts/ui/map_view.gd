class_name MapView
extends Control
## The navigation app's map: a real top-down (orthographic) picture of the town, taken ONCE
## the first time the map is opened (`ensure_snapshot`), with the player's position and
## heading and a few labels drawn on top. North is up. The picture is never refreshed; only
## the player's arrow is redrawn, and only when the player moved or turned.
##
## You can ZOOM (mouse wheel over the map, `zoom_in` / `zoom_out`) and MOVE the view (drag with the
## left mouse button). The map app opens in the phone's sideways (landscape) mode to have room for it.
## The important places are ICONS (see MapPlaces: a round badge with a symbol); there is no text on the map except the
## names of the big areas. Point at an icon to see its name. More icons show as you zoom in, and icons that would overlap
## give way to the more important ones.
##
## How the picture is made: a temporary SubViewport that shares the game's 3D world gets an
## orthographic camera looking straight down. Everything has a visibility range (the buildings and
## trees fade out beyond 330 m), so the town is photographed in TILES x TILES pieces with the
## camera close above each piece, then the pieces are stitched into one image. The pieces are drawn
## unshaded with a camera environment of their own (no fog or sky), so the picture looks the same at any time of day.
## Until the picture is ready (a few frames), the old drawn map from TownLayout is shown.
##
## The picture covers MAP_RECT, which is the town (TownLayout.BOUNDS) plus a wide margin of what lies outside it (the
## cliff wall and the forest on top). The view always FILLS the control with that picture (it never shows the empty
## background) and you cannot drag it past the picture's edge, so the edge of the world never shows as a blank strip.

## Whose position to show.
var player: Node3D = null

var _snapshot: ImageTexture = null
var _capturing: bool = false
var _drawn_pose := Vector3(INF, INF, INF)
var _zoom: float = 1.0
var _centre := Vector2.ZERO        ## the world point in the middle of the view
var _dragging: bool = false
var _press_at: Vector2 = Vector2.ZERO        ## where the button went down: a click that did not travel is a click, not a drag
var _press_moved: bool = false
var _places: Array[Dictionary] = []     ## MapPlaces.resolve: the icons and where they are
var _icons: Dictionary = {}              ## icon id -> Texture2D (or null when the file is missing)
var _icon_boxes: Array[Dictionary] = []  ## the icons drawn last time: {rect, name}, for pointing at them
var _hover: int = -1                     ## index into _icon_boxes of the icon under the mouse
var _street_names: Dictionary = {}       ## road node name -> street name (StreetNames.build), made when first needed

## The part of the world in the picture: the town (TownLayout.BOUNDS) and 90 m of the meadows, woods and hills round it. At zoom 1
## the phone's wide screen shows the whole width, with the town in the middle; drag up or down to see the hills north and south.
const MAP_RECT := Rect2(-150, -185, 600, 575)
## The picture is cut into TILES x TILES pieces; the whole image is IMAGE_WIDTH pixels wide.
const TILES := 4
const IMAGE_WIDTH := 2560
## How high the camera hangs above the ground while taking the picture.
const CAMERA_HEIGHT := 150.0
## Zoom limits (1 = the whole town fits in the view).
const ZOOM_MIN := 1.0
const ZOOM_MAX := 6.0
const ZOOM_STEP := 1.25
## From this zoom on the streets show their names, along the road.
const STREET_NAMES_ZOOM := 2.0
const STREET_NAME_COLOR := Color(1.0, 0.95, 0.7)
## How much closer "Me" zooms in on the player.
const ME_ZOOM := 3.0

## The icon files (a .png of the same name is used when there is one).
const ICON_FOLDER := "res://assets/icons/map/"

const GROUND_COLOR := Color(0.36, 0.52, 0.32)
const ROAD_COLOR := Color(0.86, 0.86, 0.88)
const LABEL_COLOR := Color.WHITE
const CLICK_SLOP := 6.0       ## a press that moves less than this (pixels) is a click
const REMOVE_RADIUS := 16.0   ## clicking this close (pixels) to your own point takes it away


func _ready() -> void:
	custom_minimum_size = Vector2(160, 120)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_centre = TownLayout.BOUNDS.get_center()
	resized.connect(func() -> void:
		_clamp_centre()
		queue_redraw())
	Navigation.changed.connect(queue_redraw)


# ---- Zoom and move ------------------------------------------------------------------------

func zoom_in() -> void:
	_zoom_at(ZOOM_STEP, size / 2.0)


func zoom_out() -> void:
	_zoom_at(1.0 / ZOOM_STEP, size / 2.0)


## The whole town in view.
func reset_view() -> void:
	_zoom = 1.0
	_centre = TownLayout.BOUNDS.get_center()
	queue_redraw()


## Zoom in on the player (if not already zoomed in that far) and put them in the middle.
func center_on_player() -> void:
	if player == null:
		return
	_zoom = maxf(_zoom, ME_ZOOM)
	_centre = Vector2(player.global_position.x, player.global_position.z)
	_clamp_centre()
	queue_redraw()


func get_zoom() -> float:
	return _zoom


func _zoom_at(factor: float, at: Vector2) -> void:
	var before := _to_world(at)
	_zoom = clampf(_zoom * factor, ZOOM_MIN, ZOOM_MAX)
	_centre += before - _to_world(at)    # the point under the mouse stays under the mouse
	_clamp_centre()
	queue_redraw()


## Keeps the view inside the picture (it always fits: see _fit_scale).
func _clamp_centre() -> void:
	var bounds := MAP_RECT
	var half := size / (2.0 * _scale())
	for axis in 2:
		var low := bounds.position[axis] + half[axis]
		var high := bounds.end[axis] - half[axis]
		_centre[axis] = bounds.get_center()[axis] if low > high else clampf(_centre[axis], low, high)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_WHEEL_UP and button.pressed:
			_zoom_at(ZOOM_STEP, button.position)
			accept_event()
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN and button.pressed:
			_zoom_at(1.0 / ZOOM_STEP, button.position)
			accept_event()
		elif button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				_press_at = button.position
				_press_moved = false
			elif _dragging and not _press_moved:
				_click(button.position)
			_dragging = button.pressed
			accept_event()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _dragging:
			if motion.position.distance_to(_press_at) > CLICK_SLOP:
				_press_moved = true
			_centre -= motion.relative / _scale()
			_clamp_centre()
			queue_redraw()
			accept_event()
		else:
			var found := -1
			for i in _icon_boxes.size():
				if (_icon_boxes[i].rect as Rect2).has_point(motion.position):
					found = i
					break
			if found != _hover:
				_hover = found
				queue_redraw()


## A click on the map: puts your own point there (on a place's icon it goes to the place), or takes it away again when you
## click close to it. The 3D arrow follows it while nothing else (a job, a tutorial step) is pointing somewhere.
func _click(at: Vector2) -> void:
	if Navigation.has_point(Navigation.PERSONAL):
		var mine: Vector3 = Navigation.get_point(Navigation.PERSONAL).at
		if _to_map(Vector2(mine.x, mine.z)).distance_to(at) < REMOVE_RADIUS:
			Navigation.clear_point(Navigation.PERSONAL)
			return
	var world := _to_world(at)
	var label := "My point"
	for box in _icon_boxes:
		if (box.rect as Rect2).has_point(at):
			world = box.at
			label = box.name
			break
	Navigation.drop_point(Navigation.PERSONAL, world, Navigation.Importance.PLAYER, Navigation.PERSONAL_COLOR, label)


## Redraw only when something changed: the player moved or turned, or the picture arrived.
func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var pose := Vector3.ZERO
	if player != null:
		pose = Vector3(player.global_position.x, player.global_position.z, player.global_rotation.y)
	if pose.distance_to(_drawn_pose) > 0.05:
		_drawn_pose = pose
		queue_redraw()


func has_snapshot() -> bool:
	return _snapshot != null


## Takes the top-down picture (once). Safe to call every time the map opens.
func ensure_snapshot() -> void:
	if _places.is_empty() and get_tree().current_scene != null:
		_places = MapPlaces.resolve(get_tree().current_scene)
		queue_redraw()
	if _snapshot != null or _capturing:
		return
	_capturing = true
	await _capture()
	_capturing = false
	_drawn_pose = Vector3(INF, INF, INF)
	queue_redraw()


func _capture() -> void:
	var bounds := MAP_RECT
	var tile_world := bounds.size / float(TILES)
	var image_size := Vector2i(IMAGE_WIDTH, roundi(IMAGE_WIDTH * bounds.size.y / bounds.size.x))
	var tile_pixels := Vector2i(image_size.x / TILES, image_size.y / TILES)
	var image := Image.create(tile_pixels.x * TILES, tile_pixels.y * TILES, false, Image.FORMAT_RGB8)
	var viewport := SubViewport.new()
	viewport.size = tile_pixels
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.debug_draw = Viewport.DEBUG_DRAW_UNSHADED   # plain colours: no sun, shadows or glare, the same at any hour
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = tile_world.y
	camera.near = 1.0
	camera.far = CAMERA_HEIGHT + 80.0
	camera.cull_mask &= ~(1 << (WeatherView.LAYER - 1))   # (no raindrops on the map)
	camera.cull_mask &= ~HumanModel.MIRROR_LAYER           # (nor the parts of the player's body that only the mirror shows)
	camera.environment = _flat_environment()
	# The project interpolates movement between physics ticks; a camera that jumps from tile to tile must not.
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	viewport.add_child(camera)
	camera.make_current()
	for ty in TILES:
		for tx in TILES:
			var centre := bounds.position + Vector2((tx + 0.5) * tile_world.x, (ty + 0.5) * tile_world.y)
			camera.global_position = Vector3(centre.x, CAMERA_HEIGHT, centre.y)
			camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)   # straight down, screen up = north (-z)
			camera.reset_physics_interpolation()
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var piece := viewport.get_texture().get_image()
			piece.convert(Image.FORMAT_RGB8)
			image.blit_rect(piece, Rect2i(Vector2i.ZERO, tile_pixels), Vector2i(tx * tile_pixels.x, ty * tile_pixels.y))
	viewport.queue_free()
	image.generate_mipmaps()
	_snapshot = ImageTexture.create_from_image(image)


## No fog, no sky: just a flat background colour.
func _flat_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.3, 0.2)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	return env


# World (x, z) metres -> pixel in this control; the map keeps its proportions.
# Pixels per metre when the whole town just fits, and with the zoom.
## (the smallest scale that still fills the control with the picture: no empty strip at any side)
func _fit_scale() -> float:
	return maxf(size.x / MAP_RECT.size.x, size.y / MAP_RECT.size.y)


func _scale() -> float:
	return maxf(_fit_scale(), 0.0001) * _zoom


func _to_map(p: Vector2) -> Vector2:
	return size / 2.0 + (p - _centre) * _scale()


func _to_world(m: Vector2) -> Vector2:
	return _centre + (m - size / 2.0) / _scale()


func _rect_to_map(rect: Rect2) -> Rect2:
	return Rect2(_to_map(rect.position), rect.size * _scale())


func _polyline_to_map(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(_to_map(p))
	return out


func _ellipse_to_map(center: Vector2, radius: Vector2, axis: Vector2 = Vector2.RIGHT) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in 36:
		var angle := TAU * k / 36.0
		out.append(_to_map(center + axis * cos(angle) * radius.x - axis.orthogonal() * sin(angle) * radius.y))
	return out


func _draw() -> void:
	var s := _scale()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.2, 0.3, 0.2))
	if _snapshot != null:
		draw_texture_rect(_snapshot, _rect_to_map(MAP_RECT), false)
	else:
		_draw_schematic(s)
		_text("Loading map...", Vector2(8, size.y - 8), Color.WHITE)
	# The big areas (the only text on the map)
	_label("Industrial", Vector2(30, -80))
	_label("Neighbourhood", Vector2(36, 150), 1.0, true)
	_label("Lakes", Vector2(195, 175))
	_label("Farmland", Vector2(250, 20))
	_draw_street_names()
	_draw_places()
	_draw_points()
	# North marker
	_text("N", Vector2(size.x - 14, 14), Color.WHITE)
	_draw_scale_bar()
	# You
	if player != null:
		_draw_player()


## The streets' names, written along the road (upright, the right way up) once you have zoomed in; repeated on a long street, left out
## where the road bends too much under the text or the text would run off the screen. The icons are drawn over them.
func _draw_street_names() -> void:
	if _zoom < STREET_NAMES_ZOOM or TownLayout.ROADS.is_empty() or _places.is_empty():
		return   # (without the places the streets would all get numbers)
	if _street_names.is_empty():
		_street_names = StreetNames.build(_places)
	var font := ThemeDB.fallback_font
	var font_size := 11
	var screen := Rect2(Vector2.ZERO, size).grow(-6.0)
	for road in TownLayout.ROADS:
		var label: String = _street_names.get(String(road.name), "")
		if label.is_empty():
			continue
		var line := _polyline_to_map(road.points)
		var along := PackedFloat32Array([0.0])
		for i in range(1, line.size()):
			along.append(along[i - 1] + line[i - 1].distance_to(line[i]))
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var step := maxf(width * 3.0, 280.0)
		var d := width * 0.5 + 24.0
		while d < along[along.size() - 1] - width * 0.5:
			var a := _at_distance(line, along, d - width * 0.5)
			var b := _at_distance(line, along, d + width * 0.5)
			var middle := _at_distance(line, along, d)
			var chord := (a + b) * 0.5
			if screen.has_point(a) and screen.has_point(b) and middle.distance_to(chord) < width * 0.1:
				var angle := (b - a).angle()
				if absf(angle) > PI * 0.5:
					angle += PI   # (never upside down)
				draw_set_transform(chord, angle)
				var origin := Vector2(-width * 0.5, 4.0)
				draw_string_outline(font, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(0.0, 0.0, 0.0, 0.85))
				draw_string(font, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, STREET_NAME_COLOR)
				draw_set_transform(Vector2.ZERO, 0.0)
			d += step


## The point `distance` along a polyline whose running lengths are `along`.
func _at_distance(line: PackedVector2Array, along: PackedFloat32Array, distance: float) -> Vector2:
	for i in range(1, line.size()):
		if along[i] >= distance:
			var length := along[i] - along[i - 1]
			return line[i - 1].lerp(line[i], clampf((distance - along[i - 1]) / length, 0.0, 1.0)) if length > 0.0 else line[i]
	return line[line.size() - 1]


## The icons (they keep their size on screen while you zoom; a few more show with every zoom step).
func _draw_places() -> void:
	_icon_boxes.clear()
	var diameter := clampf(21.0 + _zoom * 2.0, 23.0, 34.0)
	var taken: Array[Rect2] = []
	var screen := Rect2(Vector2.ZERO, size).grow(diameter)
	for place in _places:
		if _zoom < float(place.zoom) or (place.event and not CoolKids.is_on()):
			continue
		var centre := _to_map(place.at as Vector2)
		if not screen.has_point(centre):
			continue
		var box := Rect2(centre - Vector2.ONE * diameter * 0.5, Vector2.ONE * diameter)
		var clash := false
		for other in taken:
			if other.grow(1.5).intersects(box):
				clash = true
				break
		if clash:
			continue
		taken.append(box)
		_icon_boxes.append({"rect": box, "name": place.name, "at": place.at})
		draw_circle(centre + Vector2(0.0, 1.3), diameter * 0.5 + 1.3, Color(0.0, 0.0, 0.0, 0.4))
		draw_circle(centre, diameter * 0.5, place.color as Color)
		draw_arc(centre, diameter * 0.5, 0.0, TAU, 28, Color.WHITE, 1.5, true)
		var texture := _icon(String(place.icon))
		if texture != null:
			draw_texture_rect(texture, box.grow(-diameter * 0.17), false)
	if _hover >= 0 and _hover < _icon_boxes.size():
		var box: Rect2 = _icon_boxes[_hover].rect
		var font := ThemeDB.fallback_font
		var label: String = _icon_boxes[_hover].name
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var at := Vector2(clampf(box.get_center().x - width * 0.5, 4.0, size.x - width - 4.0), box.position.y - 8.0)
		draw_rect(Rect2(at + Vector2(-5.0, -14.0), Vector2(width + 10.0, 20.0)), Color(0.05, 0.07, 0.1, 0.85))
		draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)


## The picture of an icon: `assets/icons/map/<id>.png` if it exists, else `<id>.svg`. Null when there is none.
func _icon(id: String) -> Texture2D:
	if not _icons.has(id):
		var texture: Texture2D = null
		for extension in [".png", ".svg"]:
			if ResourceLoader.exists(ICON_FOLDER + id + extension):
				texture = load(ICON_FOLDER + id + extension) as Texture2D
				break
		_icons[id] = texture
	return _icons[id]


## The drawn map from the layout data, shown while the real picture is being taken.
func _draw_schematic(s: float) -> void:
	draw_rect(_rect_to_map(TownLayout.BOUNDS), GROUND_COLOR)
	for field in TownLayout.FIELDS:
		draw_rect(_rect_to_map(field.rect), field.color)
	draw_rect(_rect_to_map(TownLayout.INDUSTRIAL), Color(0.52, 0.52, 0.55))
	draw_rect(_rect_to_map(TownLayout.NEIGHBOURHOOD), Color(0.78, 0.7, 0.58, 0.8))
	for lake in TownLayout.LAKES:
		if lake.beach:
			draw_colored_polygon(_ellipse_to_map(lake.center - Vector2(0, 6), lake.radius + Vector2(9, 9), lake.axis), Color(0.83, 0.77, 0.57))
		draw_colored_polygon(_ellipse_to_map(lake.center, lake.radius, lake.axis), Color(0.2, 0.36, 0.62))
	for road in TownLayout.ROADS:
		draw_polyline(_polyline_to_map(road.points), ROAD_COLOR, maxf(road.width * s, 1.6), true)
	draw_polyline(_polyline_to_map(TownLayout.RAIL), Color(0.12, 0.12, 0.14), 2.2, true)
	draw_polyline(_polyline_to_map(TownLayout.RAIL), Color(0.9, 0.9, 0.9), 0.8, true)
	draw_rect(_rect_to_map(Rect2(-24, -52, 76, 62)), Color(0.15, 0.3, 0.75))


## The places the game points you at (a job, a tutorial step, your own click): a pin each, the one the arrow follows bigger.
func _draw_points() -> void:
	var active: Dictionary = Navigation.active_point()
	for point in Navigation.all_points():
		var at := _to_map(Vector2(point.at.x, point.at.z))
		if not Rect2(Vector2.ZERO, size).grow(20.0).has_point(at):
			continue
		var big: bool = not active.is_empty() and point.id == active.id
		var r := 9.0 if big else 6.5
		var colour: Color = point.color
		var head := at + Vector2(0.0, -r * 2.0)
		draw_colored_polygon(PackedVector2Array([at, head + Vector2(-r * 0.8, r * 0.45), head + Vector2(r * 0.8, r * 0.45)]), Color(0.0, 0.0, 0.0, 0.45))
		draw_colored_polygon(PackedVector2Array([at + Vector2(0.0, -1.0), head + Vector2(-r * 0.75, r * 0.4), head + Vector2(r * 0.75, r * 0.4)]), colour)
		draw_circle(head, r, colour)
		draw_arc(head, r, 0.0, TAU, 22, Color.WHITE, 1.6, true)
		draw_circle(head, r * 0.38, Color.WHITE)


func _draw_player() -> void:
	var at := _to_map(Vector2(player.global_position.x, player.global_position.z))
	var yaw := player.global_rotation.y
	# Facing -Z (north) at yaw 0.
	var direction := Vector2(-sin(yaw), -cos(yaw))
	var tip := at + direction * 8.0
	var left := at + direction.rotated(2.5) * 6.0
	var right := at + direction.rotated(-2.5) * 6.0
	draw_colored_polygon(PackedVector2Array([tip, left, right]), Color(0.95, 0.15, 0.15))
	draw_polyline(PackedVector2Array([tip, left, right, tip]), Color.WHITE, 1.2, true)


## A scale bar at the bottom left: the longest round length that fits in 150 pixels.
func _draw_scale_bar() -> void:
	var metres := 10.0
	for length: float in [10.0, 20.0, 50.0, 100.0, 200.0]:
		if length * _scale() <= 150.0:
			metres = length
	var width := metres * _scale()
	var from := Vector2(12.0, size.y - 14.0)
	draw_line(from + Vector2(0, 1.5), from + Vector2(width, 1.5), Color.BLACK, 5.0)
	draw_line(from, from + Vector2(width, 0), Color.WHITE, 2.0)
	draw_line(from + Vector2(0, -4), from + Vector2(0, 4), Color.WHITE, 2.0)
	draw_line(from + Vector2(width, -4), from + Vector2(width, 4), Color.WHITE, 2.0)
	_text("%d m" % int(metres), from + Vector2(width + 6.0, 4.0), Color.WHITE)


func _label(text: String, world: Vector2, min_zoom: float = 1.0, hide_when_zoomed: bool = false) -> void:
	if _zoom < min_zoom or (hide_when_zoomed and _zoom >= 2.0):
		return
	var at := _to_map(world)
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	_text(text, at - Vector2(width / 2.0, 0), LABEL_COLOR)


func _text(text: String, at: Vector2, color: Color) -> void:
	var font := ThemeDB.fallback_font
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 4, Color.BLACK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)
