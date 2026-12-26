class_name HomeFlat
extends Node3D
## The light in YOUR flat (node `Daylight` in scenes/buildings/apartment_home.tscn, at the middle of the floor).
##
## Outdoors the sky lights everything evenly, walls or not. In here that is replaced: a ReflectionProbe over the rooms (it draws
## nothing, it only sets the ambient light inside its box) is given just as much light as comes in through the windows and from the
## bulb. So at night with the lamp off it is dark, by day it is bright, and drawn curtains make it dim again.
##   - The sun shines in through the windows as one straight beam with hard shadows (`_beam`): the pattern of the window frames wanders
##     over the floor and the walls with the hours, and curtains, furniture and you throw sharp shadows in it. It is a light of
##     its own, far away on the sun's side: the houses and trees outside do not block it, and the town's sun leaves the rooms out.
##     It never stands higher than BEAM_HIGHEST, so the patches stay long. At night it is the moon, faint and blue.
##   - Each window also has a weak soft light without shadow, as strong as the day and as open as its curtain.
##   - One bulb in the middle of the room (`lamp`), worked by the LightSwitches.
## It does nothing while the camera is further than `AWAKE` metres away.

## The lamp was turned on or off.
signal lamp_switched(on: bool)

const AWAKE := 45.0
## The probe reaches this far into the walls (thinner than they are), so the wall faces themselves are well inside it.
const SKIN := Vector3(0.2, 0.14, 0.2)
## Visual layer 14: everything in the flat. The stairwell's lamps leave it out (they have no shadows and would shine through the wall).
const LAYER := 1 << 13
## Visual layer 15: the outer walls and window frames. The town's sun lights those (they are the front of the house too).
const WALL_LAYER := 1 << 14
## Visual layer 16: your doors and the door frames. They belong to the stairwell too (its lamps light their other side), but the
## moon leaves them out: it has no shadows and would shine on them right through the walls.
const DOOR_LAYER := 1 << 15
const DOORS: Array[NodePath] = [^"../../Doors/Flat3Door", ^"../../DoorFrames"]
## This door has your rooms on both sides: it belongs to the flat altogether.
const INNER_DOOR := ^"../../Doors/BathDoor"
## Built into the room, or the lamp itself: these throw no shadows (NearOnly takes the shadows off everything under Dressing;
## the loose props get theirs back).
const NO_SHADOW: Array[StringName] = [&"Shell", &"KitchenUnits", &"Bathroom", &"Pictures", &"Bulb", &"BulbGlass"]
const BEAM_DISTANCE := 60.0
const BEAM_HIGHEST := 40.0      ## degrees over the horizon
const BEAM_LOWEST := 12.0
const MOON_COLOUR := Color(0.5, 0.68, 1.0)
const DAY_COLOUR := Color(0.86, 0.93, 1.0)
const LOW_SUN_COLOUR := Color(1.0, 0.78, 0.56)
const NIGHT_COLOUR := Color(0.42, 0.52, 0.8)
const LAMP_COLOUR := Color(1.0, 0.86, 0.66)

## The rooms, seen from this node (the middle of the floor): only inside this box does the light change.
@export var rooms: Vector3 = Vector3(4.85, 2.75, 7.9)
@export var lamp: OmniLight3D
## The glass of the bulb: it glows only while the lamp is on.
@export var bulb_glass: Node3D
## The lamps of the stairwell: they do not shine in here.
@export var stair_lights: Node3D
## The window openings, for the shadows of the sun's beam: from, to, from, to... along each outer wall, seen from this node
## (front = the wall at +Z, side = at -X, back = at -Z), and how high they are.
@export var front_windows: PackedFloat32Array = [-2.075, -0.875, -0.175, 1.025]
@export var side_windows: PackedFloat32Array = [-0.5, 0.7, 2.0, 3.2]
@export var back_windows: PackedFloat32Array = [1.125, 2.125]
@export var window_heights: Vector2 = Vector2(0.9, 2.1)
## The window lights, and the curtain in front of each (same order).
@export var window_lights: Array[SpotLight3D] = []
@export var curtains: Array[HomeCurtain] = []
@export_group("Strength")
@export var lamp_energy: float = 2.2
@export var window_energy: float = 0.45
## The beam of the sun, and of the moon.
@export var sun_energy: float = 2.6
@export var moon_energy: float = 0.9
## The beam of a flash of lightning.
@export var flash_energy: float = 4.0
## Light bounced around the room: by an open window in full daylight, by the lamp, and what is always left.
@export var day_ambient: float = 0.55
@export var lamp_ambient: float = 0.42
@export var least_ambient: float = 0.07

var lamp_on: bool = true
var _lamp_now: float = 1.0
var _probe: ReflectionProbe
var _beam: SpotLight3D
var _was_home: bool = false
var _door_layer: int = 0
## Curtain -> the sheet that makes its window light-tight once it is closed (no slivers of sun round the hem).
var _sheets: Dictionary[HomeCurtain, MeshInstance3D] = {}
var _last: Color = Color(-1, -1, -1)
var _glow: StandardMaterial3D


func _ready() -> void:
	add_to_group("home_flat")
	_probe = ReflectionProbe.new()
	_probe.size = rooms + SKIN * 2.0
	_probe.position.y = rooms.y / 2.0
	_probe.interior = true
	_probe.cull_mask = 0          # (nothing is drawn into it: it is only here for the ambient light)
	_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	_probe.blend_distance = 0.05
	_probe.max_distance = 1.0
	add_child(_probe)
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if bulb_glass != null:
		for mesh in bulb_glass.find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).material_override = _glow
	_make_beam()
	_sort_layers()
	_update(1.0)


## A spotlight so far away that its rays are as good as parallel. Only the flat's own things are lit by it and throw shadows in it.
func _make_beam() -> void:
	_beam = SpotLight3D.new()
	_beam.spot_range = BEAM_DISTANCE * 3.0
	_beam.spot_attenuation = 0.0
	_beam.spot_angle = rad_to_deg(atan((rooms.length() / 2.0 + 0.4) / BEAM_DISTANCE))
	_beam.spot_angle_attenuation = 0.01
	_beam.light_specular = 0.2
	_beam.light_cull_mask = LAYER | DOOR_LAYER
	_beam.shadow_enabled = true
	_beam.shadow_caster_mask = LAYER | HumanModel.MIRROR_LAYER   # (the last: people, you too)
	_beam.shadow_blur = 0.15
	_beam.shadow_bias = 0.02
	_beam.shadow_normal_bias = 0.3
	add_child(_beam)
	# What the beam has to pass, never drawn: the ceiling and paper-thin walls with a cross in every window. (The real walls and
	# frames are so deep that they would leave only slivers of a slanting sun.)
	_shade(Vector3(0.0, rooms.y + 0.12, 0.0), Vector3(rooms.x + 0.4, 0.2, rooms.z + 0.4))
	_shade_wall(front_windows, Vector3(0.0, 0.0, rooms.z / 2.0), Vector3.RIGHT, rooms.x)
	_shade_wall(side_windows, Vector3(-rooms.x / 2.0, 0.0, 0.0), Vector3.BACK, rooms.z)
	_shade_wall(back_windows, Vector3(0.0, 0.0, -rooms.z / 2.0), Vector3.RIGHT, rooms.x)


## A wall of `length` along `along`, round `middle` (on the floor), with openings.
func _shade_wall(openings: PackedFloat32Array, middle: Vector3, along: Vector3, length: float) -> void:
	var low := window_heights.x
	var high := window_heights.y
	var half := length / 2.0 + 0.1
	_shade_strip(middle, along, -half, half, 0.0, low)
	_shade_strip(middle, along, -half, half, high, rooms.y + 0.1)
	# (thick on the outside up to the windows, or all the way in a wall without any: a thin wall lets slivers of light through where
	# it meets the floor and in the corners. The light comes from above, so below a window this is never in its way.)
	var out := middle.normalized()
	var top := low - 0.01 if not openings.is_empty() else rooms.y + 0.1
	_shade(middle + out * 0.1 + Vector3.UP * (top - 0.1) / 2.0, along * (half + 0.1) * 2.0 + out.abs() * 0.2 + Vector3.UP * (top + 0.1))
	var from := -half
	for i in range(0, openings.size(), 2):
		_shade_strip(middle, along, from, openings[i], low, high)
		from = openings[i + 1]
		var centre := (openings[i] + from) / 2.0
		_shade_strip(middle, along, centre - 0.03, centre + 0.03, low, high)
		_shade_strip(middle, along, openings[i], from, (low + high) / 2.0 - 0.035, (low + high) / 2.0 + 0.035)
		var window := to_global(middle + along * centre + Vector3.UP * (low + high) / 2.0)
		for curtain in curtains:
			if curtain.global_position.distance_to(window) < 1.2:
				_sheets[curtain] = _shade_strip(middle, along, openings[i] - 0.05, from + 0.05, low - 0.05, high + 0.05)
				_sheets[curtain].visible = false
	_shade_strip(middle, along, from, half, low, high)


func _shade_strip(middle: Vector3, along: Vector3, from: float, to: float, low: float, high: float) -> MeshInstance3D:
	var thin := Vector3(0.015, 0.0, 0.015)
	return _shade(middle + along * (from + to) / 2.0 + Vector3.UP * (low + high) / 2.0, along * (to - from) + thin * (Vector3.ONE - along) + Vector3.UP * (high - low))


## A box that only throws a shadow.
func _shade(at: Vector3, box_size: Vector3) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = box_size
	piece.mesh = box
	piece.position = at
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	piece.layers = LAYER
	add_child(piece)
	return piece


## Puts what is in the flat on its own visual layers (again when you come home: you may have bought furniture).
func _sort_layers() -> void:
	_door_layer = 0
	var walls := get_parent().get_node_or_null("ExteriorWalls")
	for node in get_parent().find_children("*", "GeometryInstance3D", true, false):
		var drawn := node as GeometryInstance3D
		if drawn.layers == 1:
			_put_on(drawn, WALL_LAYER if walls != null and walls.is_ancestor_of(drawn) else LAYER)
	var inner := get_node_or_null(INNER_DOOR)
	if inner != null:
		for node in inner.find_children("*", "GeometryInstance3D", true, false):
			_put_on(node as GeometryInstance3D, LAYER)
	for path in DOORS:
		var door := get_node_or_null(path)
		if door != null:
			for node in door.find_children("*", "GeometryInstance3D", true, false):
				# (the lining's room half and the sill are on your side of the door: no light from the stairwell on them)
				_put_on(node as GeometryInstance3D, LAYER if node.name.begins_with("Room") else DOOR_LAYER)
	var dressing := get_parent().get_node_or_null("Dressing")
	if dressing != null:
		for prop in dressing.get_children():
			if not NO_SHADOW.has(prop.name):
				for mesh in prop.find_children("*", "MeshInstance3D", true, false):
					(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if stair_lights != null:
		for node in stair_lights.get_children():
			if node is Light3D:
				(node as Light3D).light_cull_mask &= ~(LAYER | WALL_LAYER)
	for name_of_light in ["Sun", "Moon"]:
		var light := get_tree().current_scene.get_node_or_null(name_of_light) as DirectionalLight3D if get_tree().current_scene != null else null
		if light != null:
			light.light_cull_mask &= ~(LAYER if name_of_light == "Sun" else LAYER | DOOR_LAYER)


## Moves something drawn to other layers. The renderer remembers which lights shine on it and does not look again when only the
## layers change (it then logs "did not unpair geometries from light" when the world closes), so it is taken off its lights first.
func _put_on(drawn: GeometryInstance3D, layers: int) -> void:
	if drawn.layers == layers:
		return
	var instance := drawn.get_instance()
	RenderingServer.instance_set_visible(instance, false)
	drawn.layers = layers
	RenderingServer.instance_set_visible(instance, drawn.is_visible_in_tree())


## Turns the beam to where the sun (at night the moon) stands.
func _aim_beam(height: float) -> void:
	var by_day := height > 0.0
	var up := deg_to_rad(clampf(absf(height) * 75.0, BEAM_LOWEST, BEAM_HIGHEST))
	var turn := deg_to_rad((GameState.hour - 12.0) * 15.0 + (0.0 if by_day else 180.0))
	var towards := Basis.from_euler(Vector3(-up, turn, 0.0)).z    # (from the room to the sun)
	var middle := global_position + Vector3(0.0, rooms.y / 2.0, 0.0)
	_beam.look_at_from_position(middle + towards * BEAM_DISTANCE, middle)
	# (it fades out at sunrise and sunset, when it changes sides)
	var strength := smoothstep(0.0, 0.16, absf(height))
	if by_day:
		var warm := exp(-pow(height / 0.45, 2.0))
		_beam.light_color = Color(1.0, 0.93, 0.8).lerp(Color(1.0, 0.62, 0.32), warm)
		_beam.light_energy = sun_energy * strength * (1.0 - maxf(Weather.rain, Weather.fog))
	else:
		_beam.light_color = MOON_COLOUR
		_beam.light_energy = moon_energy * strength * (1.0 - 0.8 * maxf(Weather.rain, Weather.fog))
	# Lightning: for a moment the beam comes in through the front and the side windows at once.
	var flash := flash_energy * Weather.flash
	if flash > _beam.light_energy:
		var slant := deg_to_rad(sin(deg_to_rad(Weather.flash_yaw)) * 14.0)
		var bolt := (global_basis * Vector3(-0.72, 0.55, 0.7).rotated(Vector3.UP, slant)).normalized()
		_beam.look_at_from_position(middle + bolt * BEAM_DISTANCE, middle)
		_beam.light_color = Thunder.FLASH_COLOUR
		_beam.light_energy = flash
	_beam.visible = _beam.light_energy > 0.01


## Is this point inside your flat?
static func is_home(point: Vector3, tree: SceneTree) -> bool:
	var flat := tree.get_first_node_in_group("home_flat") as HomeFlat
	return flat != null and flat.contains(point)


func contains(point: Vector3) -> bool:
	var at := global_transform.affine_inverse() * point
	return absf(at.x) <= rooms.x / 2.0 and absf(at.z) <= rooms.z / 2.0 and at.y > -0.3 and at.y < rooms.y + 0.1


func set_lamp(on: bool) -> void:
	if lamp_on == on:
		return
	lamp_on = on
	lamp_switched.emit(on)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var near := camera != null and camera.global_position.distance_to(global_position) < AWAKE
	if near:
		var home := contains(camera.global_position)
		if home and not _was_home:
			_sort_layers()
		if home or _was_home:
			_take_in(home)
		if home != _was_home:
			_shut_out_moon(home)
		_was_home = home
		_side_with_door(home)
		_update(delta)
	else:
		_beam.visible = false


## While you are inside, the moon leaves the outer walls out as well: it would show in the hairlines between them and the rooms.
func _shut_out_moon(home: bool) -> void:
	var moon := get_tree().current_scene.get_node_or_null("Moon") as DirectionalLight3D if get_tree().current_scene != null else null
	if moon != null:
		moon.light_cull_mask = moon.light_cull_mask & ~WALL_LAYER if home else moon.light_cull_mask | WALL_LAYER


## Your front door has the stairwell's lamps on its other side, and they (no shadows) would catch its edges on yours: while you are
## in and it is shut, it belongs to the rooms.
func _side_with_door(home: bool) -> void:
	var door := get_node_or_null(DOORS[0]) as SwingDoor
	if door == null:
		return
	var layer := LAYER if home and not door.is_open() else DOOR_LAYER
	if layer == _door_layer:
		return
	_door_layer = layer
	for node in door.find_children("*", "GeometryInstance3D", true, false):
		if not node.get_parent().name == &"Lining":
			_put_on(node as GeometryInstance3D, layer)


## You, and what is in your hand, count as part of the flat while you are in it: the moon and the stairwell's lamps would
## light you through the walls, so in the dark your hand would shine. (Every frame, because the hand changes with the hotbar.)
func _take_in(home: bool) -> void:
	var player := get_tree().get_first_node_in_group("players")
	if player == null:
		return
	var from := 1 if home else LAYER
	var to := LAYER if home else 1
	for node in player.find_children("*", "GeometryInstance3D", true, false):
		var drawn := node as GeometryInstance3D
		if drawn.layers & from:
			_put_on(drawn, (drawn.layers & ~from) | to)


func _update(delta: float) -> void:
	var height := GameState.get_sun_height()
	_aim_beam(height)
	for curtain in _sheets:
		_sheets[curtain].visible = curtain.openness < 0.02
	var day := smoothstep(-0.1, 0.35, height) * (1.0 - 0.45 * maxf(Weather.rain, Weather.fog * 0.6))
	var low := exp(-pow(height / 0.28, 2.0)) * (1.0 - Weather.rain)
	var sky := NIGHT_COLOUR.lerp(DAY_COLOUR.lerp(LOW_SUN_COLOUR, low), smoothstep(-0.1, 0.1, height))
	var outside := lerpf(0.2, 1.0, day)
	sky = sky.lerp(Thunder.FLASH_COLOUR, Weather.flash)
	outside = lerpf(outside, 1.4, Weather.flash)
	var open := 0.0
	for i in window_lights.size():
		var here: float = curtains[i].openness if i < curtains.size() and curtains[i] != null else 1.0
		if i < curtains.size() and curtains[i] != null and curtains[i].is_blind:
			here = lerpf(0.0, 0.8, here)
		here = maxf(here, 0.07)   # (a little always glows through the cloth)
		open += here / window_lights.size()
		var light := window_lights[i]
		light.light_color = sky
		light.light_energy = window_energy * outside * here
		light.visible = light.light_energy > 0.02
	_lamp_now = move_toward(_lamp_now, 1.0 if lamp_on else 0.0, delta * 9.0)
	if lamp != null:
		lamp.light_color = LAMP_COLOUR
		lamp.light_energy = lamp_energy * _lamp_now
		lamp.visible = _lamp_now > 0.01
	var total := sky * (day_ambient * outside * open) + LAMP_COLOUR * (lamp_ambient * _lamp_now) + sky * least_ambient
	total.a = 1.0
	# (off, the glass is as dark as the room; on, it is brighter than white: it glows)
	_glow.albedo_color = (Color(0.8, 0.78, 0.72) * total).lerp(Color(2.6, 2.2, 1.6), _lamp_now)
	if absf(total.r - _last.r) + absf(total.g - _last.g) + absf(total.b - _last.b) > 0.004:
		_last = total
		_probe.ambient_color = total
		_probe.ambient_color_energy = 1.0
