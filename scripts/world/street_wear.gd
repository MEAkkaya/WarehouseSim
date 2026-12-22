class_name StreetWear
extends StreetFurniture
## The years on the streets, made from the roads like the rest of the street furniture: sealed cracks, patches, oil and
## storm drains on the tarmac; stop lines and yellow kerbs at the junctions; cracked and replaced slabs, gum, leaves,
## weeds and litter on the pavements; flyers and transformer cans on the utility poles. All flat or tiny, without
## collision, as MultiMesh chunks that are only drawn close by. TownBuilder creates it after the street furniture.

const SEED := 913
const TEXTURES := "res://assets/textures/street/"
## Metres from the camera past which the small things are left out.
const NEAR := 55.0
const PAVEMENT_Y := G + 0.087 + 0.004
## The paving texture's tile (Sidewalk): a replaced slab lines up with it.
const TILE_ALONG := 2.2

var _rng := RandomNumberGenerator.new()
var _marks: Dictionary = {}   # name -> Array[Transform3D]
var _marked: int = 0


func get_counts() -> Dictionary:
	return {"marks": _marked}


func build() -> void:
	_rng.seed = SEED
	for road in TownLayout.ROADS:
		if road.dirt:
			continue
		_tarmac(road)
		if road.walk:
			_pavement(road)
			_kerb_paint(road)
		_stop_lines(road)
	_commit_marks()
	_poles_dressing()


func _process(_delta: float) -> void:
	pass


# ---- collecting --------------------------------------------------------------------------

## A flat mark `size` (x across its own +X, y along its +Z) turned `yaw`, at height y.
func _mark(kind: StringName, p: Vector2, yaw: float, size: Vector2, y: float) -> void:
	if not _marks.has(kind):
		_marks[kind] = [] as Array[Transform3D]
	var basis := Basis(Vector3.UP, yaw).scaled_local(Vector3(size.x, 1.0, size.y))
	(_marks[kind] as Array[Transform3D]).append(Transform3D(basis, Vector3(p.x, y, p.y)))


static func _yaw_along(dir: Vector2) -> float:
	return atan2(dir.x, dir.y)   # local +Z along `dir`


## Not on the tarmac of any road (but `own` itself is not asked).
func _off_other_roads(p: Vector2, own: Dictionary, margin: float) -> bool:
	for road in TownLayout.ROADS:
		if road != own and TownLayout.distance_to_polyline(p, road.points) < float(road.width) * 0.5 + margin:
			return false
	return true


func _tarmac(road: Dictionary) -> void:
	var half: float = float(road.width) * 0.5
	var y: float = G + road.lift + 0.002
	for spot in _along(road.points, 7.0, _rng.randf_range(1.0, 6.0)):
		var p: Vector2 = spot.p
		var dir: Vector2 = spot.dir
		var normal: Vector2 = spot.normal
		if not _clear_of_world(p, road, 0.5):
			continue
		var at := p + normal * _rng.randf_range(-half + 0.9, half - 0.9)
		if _rng.randf() < 0.55:   # a sealed crack, mostly along the road, sometimes across
			var across := _rng.randf() < 0.3
			var yaw := _yaw_along(normal if across else dir) + _rng.randf_range(-0.12, 0.12)
			_mark(&"seal_a" if _rng.randf() < 0.5 else &"seal_b", at, yaw, Vector2(_rng.randf_range(0.8, 1.3), _rng.randf_range(2.0, 3.6)), y + 0.001)
		if _rng.randf() < 0.14:
			_mark(&"patch", p + normal * _rng.randf_range(-half + 1.4, half - 1.4) + dir * 2.5, _yaw_along(dir), Vector2(_rng.randf_range(1.3, 2.4), _rng.randf_range(1.6, 3.2)), y)
		if _rng.randf() < 0.1:
			_mark(&"oil", at + dir * 3.0, _rng.randf() * TAU, Vector2.ONE * _rng.randf_range(0.6, 1.3), y + 0.002)
	if road.parking != 0:   # where cars stand they drip
		for spot in _along(road.points, BAY_LENGTH, BAY_LENGTH):
			for side: float in [-1.0, 1.0]:
				var p: Vector2 = (spot.p as Vector2) + (spot.normal as Vector2) * side * (half - BAY_DEPTH * 0.5)
				var used: bool = road.parking == 3 or (road.parking == 1 and side < 0.0) or (road.parking == 2 and side > 0.0)
				if used and _rng.randf() < 0.4 and _clear_of_world(p, road, 3.0):
					_mark(&"oil", p, _rng.randf() * TAU, Vector2.ONE * _rng.randf_range(0.7, 1.5), y + 0.002)
	if road.walk:
		for side: float in [-1.0, 1.0]:
			for spot in _along(road.points, 19.0, 6.0 if side > 0.0 else 15.0):
				var p: Vector2 = (spot.p as Vector2) + (spot.normal as Vector2) * side * (half - 0.24)
				if _clear_of_world(p, road, 1.2):
					_mark(&"drain", p, _yaw_along(spot.normal), Vector2(0.36, 0.78), y + 0.003)


func _pavement(road: Dictionary) -> void:
	var half: float = float(road.width) * 0.5
	for side: float in [-1.0, 1.0]:
		for spot in _along(road.points, TILE_ALONG, TILE_ALONG * 0.5):
			var dir: Vector2 = spot.dir
			var out: Vector2 = (spot.normal as Vector2) * side
			var middle: Vector2 = (spot.p as Vector2) + out * (half + 1.0)
			if not _clear_of_world(middle, road, 2.2):
				continue
			var at := middle + out * _rng.randf_range(-0.5, 0.5) + dir * _rng.randf_range(-0.9, 0.9)
			var roll := _rng.randf()
			if roll < 0.05:
				_mark(&"slab", middle, _yaw_along(dir), Vector2(1.93, 2.12), PAVEMENT_Y - 0.002)
			elif roll < 0.13:
				_mark(&"crack_a" if _rng.randf() < 0.5 else &"crack_b", at, _rng.randf() * TAU, Vector2.ONE * _rng.randf_range(0.9, 1.6), PAVEMENT_Y)
			elif roll < 0.21:
				_mark(&"gum", at, _rng.randf() * TAU, Vector2.ONE * _rng.randf_range(0.9, 1.5), PAVEMENT_Y + 0.001)
			elif roll < 0.27:
				_mark(&"damp", at, _rng.randf() * TAU, Vector2.ONE * _rng.randf_range(0.8, 1.6), PAVEMENT_Y)
			elif roll < 0.31:
				_mark(&"plate", at, _yaw_along(dir), Vector2(0.5, 0.5), PAVEMENT_Y + 0.001)
			elif roll < 0.37:
				_mark(&"leaves", middle + out * 0.6, _rng.randf() * TAU, Vector2.ONE * _rng.randf_range(0.9, 1.5), PAVEMENT_Y + 0.002)
			# weeds push up at the back edge and in the gutter; litter lies in the gutter
			if _rng.randf() < 0.3:
				_small(&"weed", middle + out * _rng.randf_range(1.0, 1.14) + dir * _rng.randf_range(-1.0, 1.0), G + 0.01)
			if _rng.randf() < 0.1:
				_small(&"weed_small", (spot.p as Vector2) + out * (half - 0.05) + dir * _rng.randf_range(-1.0, 1.0), G + road.lift)
			if _rng.randf() < 0.07:
				var litter: StringName = [&"paper", &"can", &"cup"][_rng.randi() % 3]
				_small(litter, (spot.p as Vector2) + out * (half - _rng.randf_range(0.1, 0.45)) + dir * _rng.randf_range(-1.0, 1.0), G + road.lift + 0.002)


func _small(kind: StringName, p: Vector2, y: float) -> void:
	if not _marks.has(kind):
		_marks[kind] = [] as Array[Transform3D]
	var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled_local(Vector3.ONE * _rng.randf_range(0.7, 1.25))
	(_marks[kind] as Array[Transform3D]).append(Transform3D(basis, Vector3(p.x, y, p.y)))


## Yellow paint along the kerb where a street meets another: no parking here.
func _kerb_paint(road: Dictionary) -> void:
	var half: float = float(road.width) * 0.5
	for spot in _along(road.points, 1.0, 0.5):
		var p: Vector2 = spot.p
		var near := false
		for other in TownLayout.ROADS:
			if other != road and not other.dirt:
				var away := TownLayout.distance_to_polyline(p, other.points) - float(other.width) * 0.5
				if away > 0.3 and away < 6.0:
					near = true
		if not near:
			continue
		for side: float in [-1.0, 1.0]:
			var at: Vector2 = p + (spot.normal as Vector2) * side * (half + 0.07)
			if _off_other_roads(at, road, 0.25):
				_mark(&"kerb", at, _yaw_along(spot.dir), Vector2(0.14, 1.02), PAVEMENT_Y - 0.001)


## A white bar across the near lane of a road that runs into another.
func _stop_lines(road: Dictionary) -> void:
	var line: PackedVector2Array = road.points
	var half: float = float(road.width) * 0.5
	for end in 2:
		var tip := line[0] if end == 0 else line[line.size() - 1]
		var inward := ((line[1] - line[0]) if end == 0 else (line[line.size() - 2] - tip)).normalized()
		var host := 0.0
		for other in TownLayout.ROADS:
			if other != road and not other.dirt and TownLayout.distance_to_polyline(tip, other.points) < float(other.width) * 0.5 + 0.5:
				host = maxf(host, float(other.width) * 0.5)
		if host <= 0.0:
			continue
		var right := Vector2(inward.y, -inward.x)   # of the drivers coming up to the junction
		var p := tip + inward * (host + 1.4) + right * (half * 0.5)
		if _off_other_roads(p, road, 0.3):
			_mark(&"stopline", p, _yaw_along(inward), Vector2(half - 0.35, 0.34), G + road.lift + 0.009)


# ---- drawing --------------------------------------------------------------------------------

func _commit_marks() -> void:
	for kind: StringName in _marks:
		var list: Array[Transform3D] = _marks[kind]
		_marked += list.size()
		var reach := NEAR
		if kind in [&"stopline", &"kerb", &"patch", &"seal_a", &"seal_b"]:
			reach = 110.0
		_multimesh(String(kind), _mesh_of(kind), list, reach, false)


func _mesh_of(kind: StringName) -> Mesh:
	match kind:
		&"stopline":
			return _flat(null, Color(0.9, 0.9, 0.86))
		&"kerb":
			return _flat(null, Color(0.93, 0.74, 0.12))
		&"weed":
			return _tuft(0.17, 9)
		&"weed_small":
			return _tuft(0.09, 6)
		&"paper":
			var ball := SphereMesh.new()
			ball.radius = 0.055
			ball.height = 0.075
			ball.radial_segments = 6
			ball.rings = 3
			ball.material = _plain(Color(0.88, 0.86, 0.8))
			return ball
		&"can":
			var can := CylinderMesh.new()
			can.top_radius = 0.033
			can.bottom_radius = 0.033
			can.height = 0.12
			can.radial_segments = 8
			can.rings = 1
			can.material = _plain(Color(0.72, 0.16, 0.14))
			var tool := SurfaceTool.new()
			tool.append_from(can, 0, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.0, 0.033, 0.0)))
			var lying := tool.commit()
			lying.surface_set_material(0, can.material)
			return lying
		&"cup":
			var cup := CylinderMesh.new()
			cup.top_radius = 0.045
			cup.bottom_radius = 0.03
			cup.height = 0.11
			cup.radial_segments = 8
			cup.rings = 1
			cup.material = _plain(Color(0.93, 0.93, 0.95))
			var tool := SurfaceTool.new()
			tool.append_from(cup, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.04, 0.0)))
			var lying := tool.commit()
			lying.surface_set_material(0, cup.material)
			return lying
	return _flat(load(TEXTURES + String(kind) + ".png") as Texture2D, Color.WHITE)


static func _plain(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.9
	return material


## A 1 x 1 m square lying flat; with a texture it is see-through where the picture is.
static func _flat(texture: Texture2D, colour: Color) -> Mesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var material := _plain(colour)
	if texture != null:
		material.albedo_texture = texture
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.texture_repeat = false
	plane.material = material
	return plane


## A clump of thin blades.
static func _tuft(height: float, blades: int) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = blades * 31
	for i in blades:
		var a := TAU * float(i) / blades + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-out.z, 0.0, out.x) * height * 0.13
		var foot := out * height * rng.randf_range(0.05, 0.4)
		var tip := foot + out * height * rng.randf_range(0.2, 0.6) + Vector3.UP * height * rng.randf_range(0.6, 1.2)
		tool.set_color(Color(0.22, 0.34, 0.12))
		tool.set_normal(Vector3.UP)
		tool.add_vertex(foot - side)
		tool.add_vertex(foot + side)
		tool.set_color(Color(0.45, 0.6, 0.22))
		tool.add_vertex(tip)
	var mesh := tool.commit()
	var material := _plain(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, material)
	return mesh


## Flyers pasted round some utility poles, a transformer can high on a few.
func _poles_dressing() -> void:
	var flyers: Array[Transform3D] = []
	var cans: Array[Transform3D] = []
	var i := 0
	for spot in pole_spots:
		var t := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(spot.x, G, spot.y))
		if _rng.randf() < 0.65:
			flyers.append(t.translated(Vector3.UP * _rng.randf_range(1.35, 1.65)))
		if i % 4 == 1:
			cans.append(t.translated(Vector3.UP * 7.1))
		i += 1
	var band := CylinderMesh.new()
	band.top_radius = 0.17
	band.bottom_radius = 0.175
	band.height = 0.44
	band.cap_top = false
	band.cap_bottom = false
	band.radial_segments = 12
	band.rings = 1
	var paper := _plain(Color.WHITE)
	paper.albedo_texture = load(TEXTURES + "flyers.png") as Texture2D
	paper.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	paper.uv1_scale = Vector3(1.0, 2.0, 1.0)   # (the side of a CylinderMesh is the top half of its UVs)
	band.material = paper
	_multimesh("Flyers", band, flyers, NEAR, false)
	var can := CylinderMesh.new()
	can.top_radius = 0.24
	can.bottom_radius = 0.24
	can.height = 0.7
	can.radial_segments = 12
	can.rings = 1
	can.material = _plain(Color(0.55, 0.57, 0.6))
	var tool := SurfaceTool.new()
	tool.append_from(can, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.34)))
	var hung := tool.commit()
	hung.surface_set_material(0, can.material)
	_multimesh("Transformers", hung, cans, 160.0, false)
