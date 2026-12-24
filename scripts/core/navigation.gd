extends Node
## Autoload `Navigation`: the waypoints (flags) the game points you at, and the one 3D arrow that does the pointing.
##
## Every waypoint has an IMPORTANCE, a whole number: higher is more important, and any number of waypoints can share one. Only the waypoints of the
## HIGHEST importance there is right now are shown in the world; the rest wait until those are gone. Among them the arrow follows the CLOSEST.
## In use (Importance): PLAYER 0 (your click on the map, always the same id so there is only one), QUEST 1 (quests, the tutorial), JOB 2 (work
## with a clock, the pizza delivery). Any other number works too: 3 beats a job.
##
## `Navigation.set_point(&"pizza", where, Navigation.Importance.JOB, colour, "Delivery")`, or `drop_point` with a spot on the map, which lands on the
## ground by itself. `clear_point(&"pizza")` takes it away. Shown waypoints above PLAYER have a beacon of light in the world (FlagBeacon). Every
## waypoint is a pin on the phone's map, shown or waiting. It counts only in the place it was set in: one in the town does nothing in the warehouse.

## A flag was set, moved or removed.
signal changed

enum Importance { PLAYER = 0, QUEST = 1, JOB = 2 }

const PERSONAL := &"personal"          ## the id of the player's own waypoint
const TOWN := "res://scenes/levels/world.tscn"
## The arrow only changes to another waypoint of the same importance when that one is this much closer (metres), or it would jump to and fro half way between two.
const SWITCH_MARGIN := 3.0

const ARROW_SCENE := "res://assets/models/props/nav_arrow.glb"
## The arrow is HUD only: it lives in its own little 3D world (a SubViewport, a box at the top middle of the screen), so there is nothing of
## it in the game world. Its camera stands still and looks LEVEL from right behind the arrow (0 degrees), the way your own eyes would: look at the
## target and it points straight away from you, look above it and it points down, look under it and it points up.
const HUD_BOX := Vector2(260.0, 190.0)
const HUD_TOP := 104.0                 ## the box's distance from the top of the screen (under the pizza job's clock and pay)
## A flat arrow seen level from its side is only a plank, so it leans its top face towards you (degrees) as it turns sideways or back.
const LEAN_SIDE := 32.0
const LEAN_AHEAD := 0.0
const HUD_DISTANCE := 1.9
const HUD_FOV := 60.0
const HUD_ALPHA := 0.65                ## how solid the arrow is
const ARROW_SCALE := 0.78
const FACE_POINT := 1.5                ## metres: the direction is taken from a point this far in front of your face
const AIM_HEIGHT := 1.0                ## a point stands on the floor; the arrow aims this far above it
const MAX_TILT := 50.0                 ## degrees: the most the nose goes up or down
const TURN_SPEED := 14.0               ## how fast the arrow follows (bigger = snappier)
const PERSONAL_COLOR := Color(0.35, 0.8, 1.0)
const DEFAULT_COLOR := Color(1.0, 0.62, 0.15)
## Your own point goes when you get this close.
const PERSONAL_ARRIVED := 5.0

## id -> {id, at: Vector3, importance: int, color: Color, label: String, lift: float, place: String, dropping: bool}
var _points: Dictionary = {}
var _following: StringName = &""       ## the waypoint the arrow follows now
var _beacons: Dictionary = {}          ## id -> FlagBeacon, for the shown waypoints above PLAYER
## Reasons the arrow is hidden (a cinematic, the creator...).
var _hidden: Dictionary = {}

var _layer: CanvasLayer
var _distance: Label
var _arrow: Node3D                      ## NavigationPivot, inside the HUD viewport's own world: it carries the turning and the scale; the imported model is its child
var _hud: SubViewportContainer
var _hud_camera: Camera3D
var _aim: float = 0.0                   ## where the arrow should point: 0 = ahead, positive = right (radians, counted on past a full turn)
var _yaw: float = 0.0                   ## where it points now, easing after _aim
var _tilt: float = 0.0                  ## nose up (positive) or down
var _aim_known: bool = false            ## false: the next aim is taken as it is, not turned to
var _shown_metres: int = -1


func _ready() -> void:
	process_priority = 100   # after the player has moved the camera this frame
	_layer = CanvasLayer.new()
	_layer.layer = 4
	add_child(_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(root)
	_distance = Label.new()
	_distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_distance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_distance.add_theme_font_size_override("font_size", 20)
	_distance.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_distance.add_theme_constant_override("outline_size", 5)
	_build_arrow(root)
	# plain 2D, in FRONT of the arrow (it is added after it): pinned to the middle of the arrow's box
	_distance.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_distance.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_distance.offset_left = -80.0
	_distance.offset_right = 80.0
	_distance.offset_top = HUD_TOP + HUD_BOX.y * 0.5 - 14.0
	_distance.offset_bottom = HUD_TOP + HUD_BOX.y * 0.5 + 14.0
	_distance.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(_distance)
	_show(false)


## Puts (or moves) a waypoint. `label` is what the map shows when you point at the pin; the arrow aims `lift` metres above `at`.
func set_point(id: StringName, at: Vector3, importance: int = Importance.QUEST, color: Color = DEFAULT_COLOR, label: String = "", lift: float = AIM_HEIGHT) -> void:
	_put(id, at, importance, color, label, lift, false)


## Drops a waypoint on the map spot (x, z) from the sky: it lands on the first GROUND under it (a road, a hillside, the bed of a lake). Roofs, trees and
## the invisible walls of the border are passed through, so a building's icon means its street level.
func drop_point(id: StringName, spot: Vector2, importance: int = Importance.QUEST, color: Color = DEFAULT_COLOR, label: String = "") -> void:
	_put(id, Vector3(spot.x, 0.0, spot.y), importance, color, label, 0.0, true)


func _put(id: StringName, at: Vector3, importance: int, color: Color, label: String, lift: float, dropping: bool) -> void:
	var scene := get_tree().current_scene
	# (the map is always the town's, also when you look at it in the warehouse)
	var place := TOWN if dropping else (scene.scene_file_path if scene != null else "")
	_points[id] = {"id": id, "at": at, "importance": importance, "color": color, "label": label, "lift": lift, "place": place, "dropping": dropping}
	_land_points()
	changed.emit()


## Lands the points that are still in the air. Without the town (you are in the warehouse) they wait until it is there.
func _land_points() -> void:
	for point: Dictionary in _points.values():
		if not point.dropping:
			continue
		var scene := get_tree().current_scene as Node3D
		if scene == null or not scene.has_node("TownBuilder/Ground"):
			return
		point.dropping = false
		point.at.y = _ground_under(scene, point.at)


func _ground_under(scene: Node3D, at: Vector3) -> float:
	var space := scene.get_world_3d().direct_space_state
	var passed: Array[RID] = []
	var floors: Array[float] = []
	for i in 16:
		var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, 300.0, at.z), Vector3(at.x, -50.0, at.z), 1, passed)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			break
		var path := String(scene.get_path_to(hit.collider as Node))
		if path.begins_with("TownBuilder/Ground") or path.begins_with("TownBuilder/Lakes") or path.begins_with("Town/Cliffs"):
			# a pavement, a doorstep or a deck lying on that ground is what you stand on
			var height: float = hit.position.y
			for level in floors:
				if level < hit.position.y + 0.7:
					height = maxf(height, level)
			return height
		passed.append(hit.rid)
		floors.append(hit.position.y)
	return 0.0


func clear_point(id: StringName) -> void:
	if _points.erase(id):
		changed.emit()


func has_point(id: StringName) -> bool:
	return _points.has(id)


func get_point(id: StringName) -> Dictionary:
	return _points.get(id, {})


## Every waypoint, shown or waiting: [{id, at, importance, color, label}] (the map draws them all).
func all_points() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in _points:
		out.append((_points[id] as Dictionary).duplicate())
	return out


## The waypoints that are shown now: the ones of this place with the highest importance.
func shown_points() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for point: Dictionary in _points.values():
		if not _is_in_this_place(point):
			continue
		if not out.is_empty() and point.importance > out[0].importance:
			out.clear()
		if out.is_empty() or point.importance == out[0].importance:
			out.append(point)
	return out


## The waypoint the arrow follows (empty = none): the closest of the shown ones.
func active_point() -> Dictionary:
	var here := _here()
	var best: Dictionary = {}
	var best_distance := INF
	for point in shown_points():
		var distance := here.distance_to(point.at) - (SWITCH_MARGIN if point.id == _following else 0.0)
		if distance < best_distance:
			best = point
			best_distance = distance
	return best


func _is_in_this_place(point: Dictionary) -> bool:
	var scene := get_tree().current_scene
	return scene != null and (point.place == "" or point.place == scene.scene_file_path)


## Where you are (the camera when there is no player).
func _here() -> Vector3:
	var player := get_tree().get_first_node_in_group("players") as Node3D
	if player != null:
		return player.global_position
	var camera := get_viewport().get_camera_3d()
	return camera.global_position if camera != null else Vector3.ZERO


## One beacon for every shown waypoint above PLAYER, none for anything else.
func _update_beacons() -> void:
	var lit: Dictionary = {}
	for point in shown_points():
		if point.importance > Importance.PLAYER:
			lit[point.id] = point
	for id in _beacons.keys():
		if not lit.has(id):
			_beacons[id].queue_free()
			_beacons.erase(id)
	for id in lit:
		if not _beacons.has(id):
			_beacons[id] = FlagBeacon.new()
			add_child(_beacons[id])
		var beacon: FlagBeacon = _beacons[id]
		beacon.global_position = lit[id].at
		beacon.set_color(lit[id].color)
		beacon.visible = _hidden.is_empty()


## Hides the arrow and the beacons for a reason ("cinematic", "creator") and shows it again when every reason is gone.
func set_arrow_hidden(reason: StringName, hidden: bool) -> void:
	if hidden:
		_hidden[reason] = true
	else:
		_hidden.erase(reason)


## A new game or a loaded one: nothing is pointed at.
func reset() -> void:
	_points.clear()
	_hidden.clear()
	_following = &""
	changed.emit()


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var player := get_tree().get_first_node_in_group("players") as Player
	_land_points()
	var point := active_point()
	# your own point goes when you are there
	if player != null and _points.has(PERSONAL):
		var mine: Vector3 = _points[PERSONAL].at
		if Vector2(mine.x - player.global_position.x, mine.z - player.global_position.z).length() < PERSONAL_ARRIVED:
			clear_point(PERSONAL)
			point = active_point()
	_following = point.get("id", &"")
	_update_beacons()
	if point.is_empty() or camera == null or not _hidden.is_empty():
		_show(false)
		return
	_show(true)
	# the distance you read is from you to the point
	var eye := camera.global_position
	var target: Vector3 = point.at + Vector3.UP * float(point.lift)
	var flat := Vector2(target.x - eye.x, target.z - eye.z).length()
	var metres := roundi(flat)
	if metres != _shown_metres:
		_shown_metres = metres
		_distance.text = "%d m" % metres
	if flat < 0.3:
		return   # you stand on it: there is no direction to show
	# The direction is taken from an invisible point in front of your face: it goes up and down as you look up and down. Close to the target
	# it comes nearer, so it can never be BEHIND the target (that would turn the arrow round).
	var face := eye - camera.global_basis.z * minf(FACE_POINT, flat * 0.5)
	var to := target - face
	# split it along your own level right and ahead (the camera's right-hand side stays level however far you look up or down)
	var right := Vector3(camera.global_basis.x.x, 0.0, camera.global_basis.x.z).normalized()
	var ahead := Vector3.UP.cross(right)
	var to_right := to.dot(right)
	var to_ahead := to.dot(ahead)
	var aim := atan2(to_right, to_ahead)
	var limit := deg_to_rad(MAX_TILT)
	# the tilt is measured from where you LOOK, not from the horizon: looking straight at the target gives a straight arrow, whatever its
	# height. Looking up or down only counts for what is in front of you (the cosine fades it out to the sides)
	var look_up := asin(clampf(-camera.global_basis.z.y, -1.0, 1.0))
	var tilt := clampf(atan2(to.y, Vector2(to_right, to_ahead).length()) - look_up * maxf(cos(aim), 0.0), -limit, limit)
	if not _aim_known:
		_aim_known = true
		_aim = aim
		_yaw = aim
		_tilt = tilt
	# _aim counts on past a full turn instead of jumping from +180 to -180, so however fast you spin the arrow follows the way you turned
	# and never takes a short cut backwards
	_aim += wrapf(aim - _aim, -PI, PI)
	var ease_by := 1.0 - exp(-delta * TURN_SPEED)
	_yaw = lerpf(_yaw, _aim, ease_by)
	_tilt = lerpf(_tilt, tilt, ease_by)
	_pose_arrow(_yaw, _tilt)


## Turns the arrow about the vertical axis, tips its nose, and leans the whole of it towards you when it points sideways or back.
func _pose_arrow(yaw: float, tilt: float) -> void:
	var sideways := 1.0 if cos(yaw) < 0.0 else smoothstep(0.0, 0.7, absf(sin(yaw)))   # 0 ahead, 1 from about 45 degrees on
	var lean := deg_to_rad(lerpf(LEAN_AHEAD, LEAN_SIDE, sideways))
	var turned := Basis(Vector3.RIGHT, lean) * Basis(Vector3.UP, -yaw) * Basis(Vector3.RIGHT, tilt)
	_arrow.basis = turned.scaled(Vector3.ONE * ARROW_SCALE)


func _show(on: bool) -> void:
	_hud.visible = on
	_distance.visible = on
	if not on:
		_aim_known = false
		_shown_metres = -1


## The arrow model (assets/models/props/nav_arrow.glb: a thick, half transparent green arrow built in Blender), shown in a transparent
## box of its own: its own 3D world, the arrow at the origin and one level camera behind it.
func _build_arrow(root: Control) -> void:
	_hud = SubViewportContainer.new()
	_hud.stretch = true
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_hud.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hud.offset_left = -HUD_BOX.x * 0.5
	_hud.offset_right = HUD_BOX.x * 0.5
	_hud.offset_top = HUD_TOP
	_hud.offset_bottom = HUD_TOP + HUD_BOX.y
	_hud.modulate.a = HUD_ALPHA   # the whole picture is see-through, not each face: you never see the bottom through the top
	root.add_child(_hud)
	var view := SubViewport.new()
	view.size = Vector2i(HUD_BOX)
	view.transparent_bg = true
	view.own_world_3d = true
	view.handle_input_locally = false
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_hud.add_child(view)
	_hud_camera = Camera3D.new()
	_hud_camera.fov = HUD_FOV
	view.add_child(_hud_camera)
	_hud_camera.position = Vector3(0.0, 0.0, HUD_DISTANCE)   # level, looking along -Z
	_hud_camera.current = true
	# SubViewport > Camera3D, NavigationPivot > ArrowModel (the imported scene, left exactly as it was exported)
	_arrow = Node3D.new()
	_arrow.name = "NavigationPivot"
	_arrow.scale = Vector3.ONE * ARROW_SCALE
	view.add_child(_arrow)
	var model := (load(ARROW_SCENE) as PackedScene).instantiate() as Node3D
	model.name = "ArrowModel"
	_arrow.add_child(model)
	# the model stands on its origin; hang it on its own MIDDLE, so it turns on the spot and sits in the centre of its box
	var bounds := AABB()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := (node as MeshInstance3D).global_transform * (node as MeshInstance3D).get_aabb()
		bounds = part if bounds.size == Vector3.ZERO else bounds.merge(part)
	model.position -= _arrow.to_local(bounds.get_center())
	# unlit and SOLID (HUD_ALPHA makes the finished picture see-through)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		for surface in mesh_node.mesh.get_surface_count():
			var source := mesh_node.mesh.surface_get_material(surface) as BaseMaterial3D
			var material := StandardMaterial3D.new()
			if source != null:
				material.albedo_color = Color(source.albedo_color, 1.0)
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.cull_mode = BaseMaterial3D.CULL_BACK
			mesh_node.set_surface_override_material(surface, material)
