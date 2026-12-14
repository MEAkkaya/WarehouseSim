class_name CeilingLights
extends Node3D
## Ceiling lights for the roofed warehouse: a grid of lamps in every room (see
## WarehouseLayout.LIGHT_ROOMS). They are one node in the world scene, so the building is lit
## whether or not the interior is loaded. They go out during a power outage (the event
## sets GameState.blackout).

## Distance between two lamps and how far they reach, in metres.
@export var spacing: float = 8.0
@export var light_range: float = 13.0
@export var energy: float = 1.1

var _lamps: Array[OmniLight3D] = []


func _ready() -> void:
	# The lamps: industrial high-bay domes hanging on two chains under the roof trusses (a cone shade, a bright disc under it).
	var shade_material := StandardMaterial3D.new()
	shade_material.albedo_color = Color(0.78, 0.8, 0.82)
	shade_material.metallic = 0.8
	shade_material.roughness = 0.3
	var disc_material := ApartmentKit.material(Color(1.0, 0.97, 0.88), 6.0)
	var chain_material := StandardMaterial3D.new()
	chain_material.albedo_color = Color(0.15, 0.16, 0.18)
	var shade_mesh := CylinderMesh.new()
	shade_mesh.top_radius = 0.1
	shade_mesh.bottom_radius = 0.5
	shade_mesh.height = 0.34
	shade_mesh.radial_segments = 16
	shade_mesh.rings = 1
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 0.42
	disc_mesh.bottom_radius = 0.42
	disc_mesh.height = 0.03
	disc_mesh.radial_segments = 16
	disc_mesh.rings = 1
	var chain_mesh := CylinderMesh.new()
	chain_mesh.top_radius = 0.012
	chain_mesh.bottom_radius = 0.012
	chain_mesh.height = 1.0
	chain_mesh.radial_segments = 4
	chain_mesh.rings = 1
	var shades: Array[Transform3D] = []
	var discs: Array[Transform3D] = []
	var chains: Array[Transform3D] = []
	var room_index := -1
	for room in WarehouseLayout.LIGHT_ROOMS:
		room_index += 1
		# the lamp (middle of the shade): under the low ceiling in the lobby, in the hall on long chains 8 m above the floor
		var low := room_index == 0
		var hang_y := WarehouseLayout.ceiling_for_room(room_index) - 0.25 if low else 8.0
		var chain_top := WarehouseLayout.truss_bottom_for_room(room_index)
		var reach := 7.0 if low else light_range * 1.15
		var columns := maxi(1, roundi(room.size.x / spacing))
		var rows := maxi(1, roundi(room.size.y / spacing))
		for i in columns:
			for j in rows:
				var at := Vector3(room.position.x + (i + 0.5) * room.size.x / columns, hang_y,
						room.position.y + (j + 0.5) * room.size.y / rows)
				var lamp := OmniLight3D.new()
				lamp.position = at + Vector3(0, -0.3, 0)
				lamp.light_energy = energy * 0.6 if low else energy * 1.15
				lamp.light_color = Color(1.0, 0.96, 0.88)
				lamp.omni_range = reach
				lamp.shadow_enabled = false
				add_child(lamp)
				_lamps.append(lamp)
				shades.append(Transform3D(Basis.from_scale(Vector3.ONE * (0.6 if low else 1.0)), at))
				discs.append(Transform3D(Basis.from_scale(Vector3.ONE * (0.6 if low else 1.0)), at + Vector3(0, -0.1 if low else -0.17, 0)))
				if low:
					continue   # (fixed to the lobby's ceiling: no chains)
				# two chains up to the truss
				for dx in [-0.3, 0.3]:
					var top := Vector3(at.x + dx, chain_top, at.z)
					var bottom := Vector3(at.x + dx * 0.55, at.y + 0.1, at.z)
					chains.append(_chain(bottom, top))
	_multi(shade_mesh, shade_material, shades)
	_multi(disc_mesh, disc_material, discs)
	_multi(chain_mesh, chain_material, chains)
	set_process(true)


static func _chain(a: Vector3, b: Vector3) -> Transform3D:
	var dir := b - a
	var basis := Basis(Quaternion(Vector3.UP, dir.normalized())).scaled_local(Vector3(1.0, dir.length(), 1.0))
	return Transform3D(basis, (a + b) * 0.5)


func _multi(mesh: Mesh, material: Material, transforms: Array[Transform3D]) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in transforms.size():
		multi.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _process(_delta: float) -> void:
	var on := not (GameState.blackout and GameState.on_shift)
	if visible != on:
		visible = on
