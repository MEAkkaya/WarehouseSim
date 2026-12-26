class_name TvScreen
extends MeshInstance3D
## The picture on a TV that is on: brighter than white, so it glows (bloom), and it throws a faint, unsteady light into the room.
## The picture is the mesh's own material (unshaded, any texture). Front = +Z. A TvSet turns it on and off (`set_on`).

## How bright the picture is: 1 = as painted. It climbs steeply (5 is about 35 times the light): a dark picture needs 4 to 5
## before its bright spots glow, a light one much less.
@export var brightness: float = 4.6
@export var light_colour: Color = Color(0.62, 0.78, 1.0)
@export var light_energy: float = 0.42
@export var light_range: float = 3.2
## How much the light wavers, as if the scenes were changing (0 = steady).
@export_range(0.0, 1.0) var flicker: float = 0.35

## The model of the TV: its little "glow" lamp goes out with the picture.
@export var cabinet: Node3D

var on: bool = true
var _light: OmniLight3D
var _tween: Tween = null
var _lamps: Array[MeshInstance3D] = []
var _aim: float = 1.0
var _left: float = 0.0


func _ready() -> void:
	var picture := get_active_material(0) as StandardMaterial3D
	if picture != null:
		picture = picture.duplicate() as StandardMaterial3D
		picture.albedo_color = Color(brightness, brightness, brightness)
		material_override = picture
	_light = OmniLight3D.new()
	_light.light_color = light_colour
	_light.light_energy = light_energy
	_light.omni_range = light_range
	_light.light_specular = 0.2
	_light.light_cull_mask = HomeFlat.LAYER | HomeFlat.DOOR_LAYER | HumanModel.MIRROR_LAYER   # (no shadows: it must not shine through the wall)
	_light.position.z = 0.35
	add_child(_light)
	if cabinet != null:
		for node in cabinet.find_children("*", "MeshInstance3D", true, false):
			_lamps.append(node as MeshInstance3D)


## Off, the picture shrinks to a line and a dot like on an old tube; behind it is the model's dark glass.
func set_on(now_on: bool) -> void:
	if on == now_on:
		return
	on = now_on
	for lamp in _lamps:
		for i in lamp.mesh.get_surface_count():
			var paint := lamp.mesh.surface_get_material(i)
			if paint != null and paint.resource_name == "glow":
				lamp.set_surface_override_material(i, null if on else _dark())
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	if on:
		visible = true
		_tween.tween_property(self, "scale", Vector3(1.0, 0.02, 1.0), 0.08)
		_tween.tween_property(self, "scale", Vector3.ONE, 0.12)
	else:
		_tween.tween_property(self, "scale", Vector3(1.0, 0.02, 1.0), 0.09)
		_tween.tween_property(self, "scale", Vector3(0.02, 0.02, 1.0), 0.12)
		_tween.tween_callback(hide)


func _dark() -> StandardMaterial3D:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.03, 0.03)
	return dark


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_left -= delta
	if _left <= 0.0:
		_left = randf_range(0.15, 1.4)
		_aim = 1.0 - randf() * flicker
	_light.light_energy = lerpf(_light.light_energy, light_energy * _aim if on else 0.0, minf(delta * (9.0 if on else 25.0), 1.0))
