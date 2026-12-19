class_name SeasonalDecor
extends Node3D
## Dresses the town for the season and the holidays (see Calendar): snow on the ground and falling snow in winter, a Christmas tree
## with presents and a snowman, pumpkins and circling bats at Halloween, hearts and balloons for Valentine's, balloons at the
## Lake Festival. One node in world.tscn. Everything is built here from the models in assets/models/seasonal (made by
## RAW blender_scripts/seasonal.py) and is rebuilt whenever the date changes; nothing is saved.
##
## The decorations stand at `_front_spots()`: in front of every town-centre building. Move the tree and the snowman by the exports.

const MODEL_FOLDER := "res://assets/models/seasonal/"
const SNOW_COLOUR := Color(0.92, 0.94, 0.98)
const BAT_COUNT := 16
const SNOW_FLAKES := 1100

@export var tree_spot: Vector3 = Vector3(-6.5, 0.1, 111.0)
@export var snowman_spot: Vector3 = Vector3(6.0, 0.1, 96.0)
## Where the bats circle (the church tower).
@export var bat_centre: Vector3 = Vector3(75.0, 14.0, 72.0)

var _decor: Node3D
var _ground: Array[Dictionary] = []   # {material, colour, texture}
var _ground_found: bool = false
var _snowing: bool = false
var _flakes: CPUParticles3D
var _bats: Array[Dictionary] = []     # {node, angle, radius, height, speed, flap}
var _floaters: Array[Dictionary] = [] # {node, base, phase}
var _time: float = 0.0


func _ready() -> void:
	_decor = Node3D.new()
	_decor.name = "Decor"
	add_child(_decor)
	_flakes = _make_flakes()
	add_child(_flakes)
	Calendar.changed.connect(refresh)
	refresh.call_deferred()


func _process(delta: float) -> void:
	_time += delta
	if _snowing:
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			_flakes.global_position = camera.global_position + Vector3(0.0, 9.0, 0.0)
		_flakes.emitting = Weather.indoors < 0.5
	for bat in _bats:
		bat.angle += bat.speed * delta
		var node: Node3D = bat.node
		node.position = bat_centre + Vector3(cos(bat.angle) * bat.radius, bat.height + sin(_time * 1.3 + bat.flap) * 0.8, sin(bat.angle) * bat.radius)
		node.rotation.y = -bat.angle - PI / 2.0 * signf(bat.speed)
		node.scale = Vector3(1.0 + 0.5 * sin(_time * 14.0 + bat.flap), 1.0, 1.0)
	for floater in _floaters:
		var item: Node3D = floater.node
		item.position.y = floater.base + sin(_time * 1.2 + floater.phase) * 0.12
		item.rotation.y = sin(_time * 0.6 + floater.phase) * 0.4


## Rebuilds everything for today's themes.
func refresh() -> void:
	for child in _decor.get_children():
		child.queue_free()
	_bats.clear()
	_floaters.clear()
	var themes := Calendar.get_themes()
	_set_snow(&"snow" in themes)
	if &"christmas" in themes:
		_build_christmas()
	if &"halloween" in themes:
		_build_halloween()
	if &"valentine" in themes:
		_build_valentine()
	if &"festival" in themes:
		_build_festival()
	if &"snow" in themes:
		_place(&"snowman", snowman_spot, 0.6)


# ------------------------------------------------------------------------------------------------ the themes
func _build_christmas() -> void:
	var tree := _place(&"christmas_tree", tree_spot, 0.0)
	if tree != null:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 0.6
		cylinder.height = 3.0
		shape.shape = cylinder
		shape.position.y = 1.5
		body.add_child(shape)
		tree.add_child(body)
		for i in 5:
			var angle := float(i) * TAU / 5.0 + 0.3
			_place(&"gift", tree_spot + Vector3(cos(angle), 0.0, sin(angle)) * 2.0, angle * 3.0)


func _build_halloween() -> void:
	for spot in _front_spots(1.8):
		_place(&"pumpkin", spot.position, spot.yaw)
	for i in BAT_COUNT:
		var bat := _make(&"bat")
		if bat == null:
			return
		_decor.add_child(bat)
		_bats.append({"node": bat, "angle": randf() * TAU, "radius": randf_range(5.0, 13.0), "height": randf_range(1.0, 7.0),
				"speed": randf_range(0.35, 0.8) * (1.0 if i % 2 == 0 else -1.0), "flap": randf() * TAU})


func _build_valentine() -> void:
	var spots := _front_spots(3.2)
	for i in spots.size():
		var spot: Dictionary = spots[i]
		_place(&"balloons", spot.position + Vector3(0.0, 0.0, 0.0), spot.yaw)
		var heart := _place(&"heart", spot.position + Vector3(0.0, 3.0, 0.0), spot.yaw)
		if heart != null:
			heart.scale = Vector3.ONE * 1.4
			_floaters.append({"node": heart, "base": heart.position.y, "phase": float(i)})


func _build_festival() -> void:
	for spot in _front_spots(3.2):
		_place(&"balloons", spot.position, spot.yaw)


# ------------------------------------------------------------------------------------------------ helpers
func _make(id: StringName) -> Node3D:
	var path := "%s%s.glb" % [MODEL_FOLDER, id]
	if not ResourceLoader.exists(path):
		return null
	return (load(path) as PackedScene).instantiate() as Node3D


func _place(id: StringName, at: Vector3, yaw: float) -> Node3D:
	var node := _make(id)
	if node == null:
		return null
	_decor.add_child(node)
	node.position = at
	node.rotation.y = yaw
	return node


## In front of every town-centre building, either side of the door: [{position, yaw}].
func _front_spots(depth: float) -> Array[Dictionary]:
	var spots: Array[Dictionary] = []
	var centre := get_tree().current_scene.get_node_or_null("Town/Buildings/TownCentre")
	if centre == null:
		return spots
	for building: Node in centre.get_children():
		var node := building as Node3D
		if node == null:
			continue
		for side in [-1.0, 1.0]:
			var at := node.global_transform * Vector3(side * 2.6, 0.0, 4.9 + depth - 1.8)
			at.y = 0.1
			spots.append({"position": at, "yaw": node.global_rotation.y})
	return spots


# ------------------------------------------------------------------------------------------------ snow
func _set_snow(on: bool) -> void:
	if _snowing and not on:
		_flakes.restart()   # (the flakes still in the air go with it)
	_snowing = on
	_flakes.emitting = on
	if not _ground_found:
		_find_ground()
	for entry in _ground:
		var material: StandardMaterial3D = entry.material
		material.albedo_color = SNOW_COLOUR if on else entry.colour
		material.albedo_texture = null if on else entry.texture


## The green ground materials (fields, the town's ground slab, the park lawn): their colour and texture are kept to put back.
func _find_ground() -> void:
	_ground_found = true
	var scene := get_tree().current_scene
	var roots: Array[Node] = []
	for path in ["Town/Fields", "TownBuilder/Ground", "Town/Props/Park"]:
		var root := scene.get_node_or_null(path)
		if root != null:
			roots.append(root)
	var seen := {}
	for root in roots:
		for node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			var material: Material = mesh.material_override
			if material == null and mesh.mesh != null and mesh.mesh.get_surface_count() > 0:
				material = mesh.mesh.surface_get_material(0)
			if material is StandardMaterial3D and not seen.has(material):
				var colour := (material as StandardMaterial3D).albedo_color
				if colour.g > colour.r * 1.1 and colour.g > colour.b * 1.1:
					seen[material] = true
					_ground.append({"material": material, "colour": colour, "texture": (material as StandardMaterial3D).albedo_texture})


func _make_flakes() -> CPUParticles3D:
	var flakes := CPUParticles3D.new()
	flakes.name = "Snowfall"
	flakes.top_level = true
	flakes.amount = SNOW_FLAKES
	flakes.lifetime = 9.0
	flakes.preprocess = 9.0
	flakes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flakes.emission_box_extents = Vector3(18.0, 0.5, 18.0)
	flakes.direction = Vector3.DOWN
	flakes.spread = 12.0
	flakes.gravity = Vector3(0.4, -1.0, 0.2)
	flakes.initial_velocity_min = 0.4
	flakes.initial_velocity_max = 1.1
	flakes.angular_velocity_min = -30.0
	flakes.angular_velocity_max = 30.0
	flakes.scale_amount_min = 0.6
	flakes.scale_amount_max = 1.2
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.albedo_color = Color(1.0, 1.0, 1.0, 0.9)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = false
	quad.material = material
	flakes.mesh = quad
	flakes.emitting = false
	return flakes
