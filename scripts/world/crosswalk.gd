class_name Crosswalk
extends Node3D
## A zebra crossing over a road, with a paved landing and a "pedestrians" sign on each side.
## Put it on the road: the origin is the middle of the crossing, local +x runs ACROSS the road (the way people walk),
## local +z along the road. RoadSide leaves a gap in the guard rails around it (the node is in the group "crossings").

## Width of the road to cross (the highway is 10 m).
@export var road_width: float = 10.0
## Length of the stripes along the road.
@export var crossing_length: float = 3.4
## How far the paved landing reaches beyond the road edge.
@export var landing_depth: float = 3.6
## Height of the road surface under the stripes.
@export var surface_y: float = 0.102

const STRIPE_WIDTH := 0.55
const STRIPE_GAP := 0.5
const LANDING_TOP := 0.177        # as high as the sidewalks (8.7 cm above the ground)
const GROUND_TOP := 0.09


func _ready() -> void:
	add_to_group("crossings")
	_build_stripes()
	for side in [-1.0, 1.0]:
		_build_landing(side)
		_build_sign(side)


func _build_stripes() -> void:
	var count := int(floor((road_width - 0.4) / (STRIPE_WIDTH + STRIPE_GAP)))
	var start := -float(count) * (STRIPE_WIDTH + STRIPE_GAP) * 0.5 + STRIPE_GAP * 0.5
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var half := crossing_length * 0.5
	for i in count:
		var x0 := start + float(i) * (STRIPE_WIDTH + STRIPE_GAP)
		var x1 := x0 + STRIPE_WIDTH
		var base := vertices.size()
		vertices.append_array([Vector3(x0, 0.0, -half), Vector3(x1, 0.0, -half), Vector3(x1, 0.0, half), Vector3(x0, 0.0, half)])
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = _up_normals(vertices.size())
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.92, 0.92, 0.9)
	material.roughness = 1.0
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.name = "Stripes"
	instance.mesh = mesh
	instance.position.y = surface_y - GROUND_TOP + 0.012
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


static func _up_normals(count: int) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(count)
	normals.fill(Vector3.UP)
	return normals


## A paved pad on one side, as high as the sidewalks, with a collider you walk onto.
func _build_landing(side: float) -> void:
	var height := LANDING_TOP - GROUND_TOP
	var body := StaticBody3D.new()
	body.name = "Landing" + ("East" if side > 0.0 else "West")
	var centre_x := side * (road_width * 0.5 + landing_depth * 0.5 - 0.3)
	var size := Vector3(landing_depth + 0.6, height, crossing_length + 1.0)
	body.position = Vector3(centre_x, height * 0.5, 0.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.74, 0.74, 0.76)
	material.roughness = 1.0
	mesh.material = material
	mesh_instance.mesh = mesh
	body.add_child(mesh_instance)
	add_child(body)


func _build_sign(side: float) -> void:
	var sign_node := TrafficSign.new()
	sign_node.kind = TrafficSign.Kind.PEDESTRIAN
	sign_node.name = "Sign" + ("East" if side > 0.0 else "West")
	# beside the landing on the drivers' right, a little before the stripes: east side for the traffic that comes along -z (from the
	# +z end), west side for the traffic that comes along +z; the face looks at them
	sign_node.position = Vector3(side * (road_width * 0.5 + 0.9), LANDING_TOP - GROUND_TOP, side * (crossing_length * 0.5 + 0.8))
	sign_node.rotation.y = 0.0 if side > 0.0 else PI
	add_child(sign_node)
