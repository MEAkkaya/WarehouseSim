class_name FlagBeacon
extends Node3D
## The light on a waypoint of a quest or a job: a tall beam you can see from the other end of the town and a ring on the ground round the exact
## spot. `Navigation` makes one for every shown waypoint and takes it away again; nothing else has to build beacons.

const BEAM_HEIGHT := 90.0
const BEAM_RADIUS := 0.35              ## up close; the shader widens it with the distance
const RING_SIZE := 2.6

var _beam: ShaderMaterial
var _ring: ShaderMaterial


func _init() -> void:
	var column := CylinderMesh.new()
	column.top_radius = BEAM_RADIUS
	column.bottom_radius = BEAM_RADIUS
	column.height = BEAM_HEIGHT
	column.radial_segments = 16
	column.rings = 1
	column.cap_top = false
	column.cap_bottom = false
	_beam = _light(column, "res://assets/shaders/flag_beam.gdshader", BEAM_HEIGHT * 0.5)
	var plate := PlaneMesh.new()
	plate.size = Vector2(RING_SIZE, RING_SIZE)
	_ring = _light(plate, "res://assets/shaders/flag_ring.gdshader", 0.06)


func set_color(color: Color) -> void:
	_beam.set_shader_parameter("tint", color)
	_ring.set_shader_parameter("tint", color)


func _light(mesh: Mesh, shader_path: String, height: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(shader_path)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position.y = height
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.extra_cull_margin = 8.0   # (the shader makes the beam wider than its mesh)
	add_child(node)
	return material
