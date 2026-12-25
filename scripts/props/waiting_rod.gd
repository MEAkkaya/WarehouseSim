class_name WaitingRod
extends Node3D
## A fishing rod left leaning on its rest, its line in the water (scenes/props/farmer_camp.tscn): the node is the butt of the
## rod, its +y runs up along the rod. The float lies on the water at `float_spot` (in the parent's space, its height is the
## water's). Now and then the float twitches; nothing ever bites. Nothing moves while the player is far away.

@export var float_spot: Vector3 = Vector3(0.3, 0.0, -9.0)
@export var near: float = 40.0

const ROD_SCENE := preload("res://scenes/props/fishing_rod_view.tscn")
const BOBBER_SCENE := preload("res://scenes/props/bobber.tscn")

var _rod: FishingRodView = null
var _bobber: Node3D = null
var _line: ImmediateMesh = null
var _home: Vector3
var _clock: float = 0.0
var _twitch: float = 0.0
var _twitch_in: float = 6.0


func _ready() -> void:
	_rod = ROD_SCENE.instantiate() as FishingRodView
	add_child(_rod)
	_rod.set_bend(0.12)
	_bobber = BOBBER_SCENE.instantiate() as Node3D
	_bobber.top_level = true
	add_child(_bobber)
	_bobber.scale = Vector3.ONE * 1.5
	var drawn := MeshInstance3D.new()
	_line = ImmediateMesh.new()
	drawn.mesh = _line
	drawn.top_level = true
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color(0.93, 0.95, 0.97)
	drawn.material_override = white
	add_child(drawn)
	drawn.global_transform = Transform3D.IDENTITY
	_home = (get_parent() as Node3D).global_transform * float_spot
	_home.y = Water.level() + 0.02
	_draw()


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.global_position.distance_to(global_position) > near:
		return
	_clock += delta
	_twitch_in -= delta
	if _twitch_in <= 0.0:
		_twitch_in = randf_range(7.0, 18.0)
		_twitch = 1.0
		Water.ripple(self, _home, 0.35, 0.9)
	_twitch = move_toward(_twitch, 0.0, delta * 1.6)
	_rod.set_bend(0.12 + 0.1 * _twitch * absf(sin(_clock * 17.0)))
	_draw()


func _draw() -> void:
	_bobber.global_position = _home + Vector3(sin(_clock * 0.5) * 0.06, sin(_clock * 2.1) * 0.012 - 0.05 * _twitch * absf(sin(_clock * 17.0)),
			cos(_clock * 0.4) * 0.05)
	_bobber.rotation = Vector3(sin(_clock * 1.6) * 0.08, 0.0, cos(_clock * 1.3) * 0.08)
	_line.clear_surfaces()
	_line.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for point in _rod.get_line_guides():
		_line.surface_add_vertex(_rod.global_transform * point)
	var tip := _rod.global_transform * _rod.get_tip()
	var end := _bobber.global_position + Vector3.UP * 0.1
	for i in range(1, 17):
		var t := i / 16.0
		var at := tip.lerp(end, t) + Vector3.DOWN * sin(PI * t) * 0.35
		at.y = maxf(at.y, minf(end.y, _home.y))
		_line.surface_add_vertex(at)
	_line.surface_end()
