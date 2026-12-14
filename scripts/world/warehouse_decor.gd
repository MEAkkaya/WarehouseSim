class_name WarehouseDecor
extends Node3D
## The cliche factory / warehouse dressing: steel roof trusses and purlins, pipes along the walls, steel pilasters with hazard
## guards, giant wall fans, skylights with shafts of light, hazard bollards, painted floor markings,
## signs, extinguishers, oil stains and a reflection probe per room (so the polished floor reflects the lamps).
##
## Everything is built from primitives with a few shared materials; the repeated things (beams, pipes, pilasters, bollards, floor
## lines) are MultiMeshes, so a room costs a handful of draw calls. `rooms` are indexes into WarehouseLayout.LIGHT_ROOMS (the
## number is the same as for the ceiling lights): the interior (scenes/levels/warehouse.tscn) uses 1-3, the always-loaded staff lobby
## (world.tscn) uses 0. Things that stand in one particular place (racks, docks, markings, signs) are placed by number below. The switches below turn a feature off.
##
## Heights: floor top 0.1, roof underside WarehouseLayout.ceiling_for_room() (13 in the warehouse, 3.7 in the lobby). The lamps hang from the trusses on chains (see CeilingLights).

@export var rooms: Array[int] = [1, 2, 3]
@export var trusses: bool = true
@export var pipes: bool = true
@export var pilasters: bool = true
@export var fans: bool = true
@export var skylights: bool = true
@export var markings: bool = true
@export var signs: bool = true
@export var stains: bool = true
## Tall pallet racking full of cardboard boxes in the reserve stock area (decoration: you cannot take these boxes).
@export var stock_racks: bool = true
## Rust streaks, stains and litter on the walls and floor (the decals in assets/textures/decals).
@export var wall_decals: bool = true
@export var reflections: bool = true
## The furniture of the staff lobby (room 0): lockers, security gate, time clock, vending machines, bench, plants, signs.
@export var hall_props: bool = true

const FLOOR_Y := 0.1

static var _materials: Dictionary = {}
static var _unit_box: BoxMesh = null
static var _unit_cylinder: CylinderMesh = null

var _beams: Array[Transform3D] = []          # galvanised steel (trusses, purlins, columns)
var _dark_beams: Array[Transform3D] = []     # dark steel (crane rails, brackets)
var _hazard: Array[Transform3D] = []         # yellow/black guards and bollards
var _yellow: Array[Transform3D] = []         # yellow paint (crane, lines on the floor)
var _lines: Array[Transform3D] = []          # painted floor lines
var _pipes_red: Array[Transform3D] = []
var _pipes_blue: Array[Transform3D] = []
var _pipes_yellow: Array[Transform3D] = []
var _pipes_grey: Array[Transform3D] = []
var _spinners: Array = []                    # [node, radians per second]
var _shaft_material: ShaderMaterial = null
var _skylight_material: StandardMaterial3D = null
var _beacons: Array = []                     # [OmniLight3D, phase]
var _cones: Array[Transform3D] = []
var _rack_blue: Array[Transform3D] = []      # pallet racking: uprights and braces
var _rack_orange: Array[Transform3D] = []    # pallet racking: load beams
var _pallet_wood: Array[Transform3D] = []
var _cardboard: Array = [[], [], []]         # three cardboard tones (arrays of Transform3D)
var _time: float = 0.0
## Heights of the room being built (see _begin_room): the roof's underside, and the top / bottom chords of the trusses.
var _ceiling: float = 8.5
var _truss_top: float = 8.38
var _truss_bottom: float = 7.86


func _ready() -> void:
	for index in rooms:
		var room: Rect2 = WarehouseLayout.LIGHT_ROOMS[index]
		_begin_room(index)
		if index == 0:
			continue   # (the lobby has a low ceiling: only its furniture)
		if trusses:
			_add_trusses(room)
		if skylights:
			_add_skylights(room, index)
		if reflections:
			_add_reflection_probe(room)
		if stains and room.size.y > 14.0:
			_add_stains(room, index)
	if 0 in rooms and hall_props:
		_begin_room(0)
		_add_hall_props()
	if 1 in rooms:
		_begin_room(1)
		if pipes:
			_add_pipes()
		if pilasters:
			_add_pilasters()
		if fans:
			_add_fans()
		if stock_racks:
			_add_stock_racks()
		if wall_decals:
			_add_wear_decals()
		_add_dock_plates()
		if markings:
			_add_floor_markings()
		if signs:
			_add_signs()
			_add_wall_lettering()
		_add_dock_doors()
		_add_beacons()
		_add_cones_and_wet_floor_signs()
	_flush()
	set_process(not _spinners.is_empty() or _shaft_material != null or not _beacons.is_empty())


func _begin_room(index: int) -> void:
	_ceiling = WarehouseLayout.ceiling_for_room(index)
	_truss_top = _ceiling - 0.12
	_truss_bottom = WarehouseLayout.truss_bottom_for_room(index)


func _process(delta: float) -> void:
	_time += delta
	for entry in _spinners:
		if is_instance_valid(entry[0]):   # (while the interior unloads, parts go before this node does)
			(entry[0] as Node3D).rotation.z += float(entry[1]) * delta
	for entry in _beacons:
		if not is_instance_valid(entry[0]):
			continue
		var pulse := pow(maxf(0.0, sin(_time * 4.2 + float(entry[1]))), 2.0)
		(entry[0] as OmniLight3D).light_energy = 0.15 + 3.2 * pulse
	var day := _daylight()
	if _shaft_material != null:
		_shaft_material.set_shader_parameter("strength", 0.16 * day)
	if _skylight_material != null:
		# (unshaded: the colour is what you see; dark navy at night / in a blackout, bright blue-white by day)
		_skylight_material.albedo_color = Color(0.02, 0.03, 0.06).lerp(Color(0.85, 0.93, 1.0), day)


## 0 (night, or a power outage) .. 1 (day).
func _daylight() -> float:
	if GameState.blackout and GameState.on_shift:
		return 0.0
	return smoothstep(-0.05, 0.4, GameState.get_sun_height())


## Goes 0 -> 1 -> 0 over t = 0 .. 2, flat at both ends.
func _ease(t: float) -> float:
	var x := t if t <= 1.0 else 2.0 - t
	return smoothstep(0.0, 1.0, smoothstep(0.1, 0.9, x))


# ---------------------------------------------------------------------------------------------------------- materials
static func _mat(key: String) -> Material:
	if _materials.has(key):
		return _materials[key]
	var m: Material
	match key:
		"steel":
			m = _standard(Color(0.62, 0.65, 0.68), 0.7, 0.38)
		"dark_steel":
			m = _standard(Color(0.17, 0.19, 0.22), 0.6, 0.45)
		"yellow":
			m = _standard(Color(0.95, 0.74, 0.05), 0.1, 0.4)
		"line":
			m = _standard(Color(0.95, 0.76, 0.06), 0.0, 0.3)
		"red":
			m = _standard(Color(0.72, 0.08, 0.05), 0.3, 0.35)
		"blue":
			m = _standard(Color(0.08, 0.3, 0.72), 0.3, 0.35)
		"grey_pipe":
			m = _standard(Color(0.5, 0.52, 0.55), 0.8, 0.3)
		"black":
			m = _standard(Color(0.04, 0.04, 0.05), 0.2, 0.6)
		"hazard":
			var s := ShaderMaterial.new()
			s.shader = load("res://assets/shaders/hazard_stripes.gdshader")
			m = s
		"white_panel":
			m = _standard(Color(0.93, 0.93, 0.9), 0.0, 0.5)
		"green_sign":
			var g := _standard(Color(0.05, 0.6, 0.25), 0.0, 0.4)
			g.emission_enabled = true
			g.emission = Color(0.1, 0.9, 0.3)
			g.emission_energy_multiplier = 1.6
			m = g
		"lamp_red":
			var r := _standard(Color(0.9, 0.05, 0.03), 0.0, 0.3)
			r.emission_enabled = true
			r.emission = Color(1.0, 0.1, 0.05)
			r.emission_energy_multiplier = 3.0
			m = r
		"lamp_green":
			var gr := _standard(Color(0.05, 0.8, 0.2), 0.0, 0.3)
			gr.emission_enabled = true
			gr.emission = Color(0.1, 1.0, 0.3)
			gr.emission_energy_multiplier = 3.0
			m = gr
		"lamp_orange":
			var o := _standard(Color(1.0, 0.45, 0.05), 0.0, 0.2)
			o.emission_enabled = true
			o.emission = Color(1.0, 0.45, 0.05)
			o.emission_energy_multiplier = 3.5
			m = o
		"locker":
			m = _standard(Color(0.26, 0.4, 0.55), 0.5, 0.4)
		"vend_red":
			m = _standard(Color(0.7, 0.1, 0.08), 0.3, 0.35)
		"vend_blue":
			m = _standard(Color(0.08, 0.25, 0.6), 0.3, 0.35)
		"vend_glow":
			var vg := _standard(Color(1.0, 0.95, 0.8), 0.0, 0.3)
			vg.emission_enabled = true
			vg.emission = Color(0.95, 0.8, 0.55)
			vg.emission_energy_multiplier = 0.55
			m = vg
		"cork":
			m = _standard(Color(0.62, 0.45, 0.27), 0.0, 0.9)
		"wood":
			m = _textured("wood_table", 0.9, Color(1.0, 1.0, 1.0))
		"diamond_plate":
			m = _textured("metal_plate", 1.1, Color(1.9, 1.9, 1.9))
		"pot":
			m = _standard(Color(0.35, 0.2, 0.15), 0.0, 0.6)
		"leaf":
			m = _standard(Color(0.18, 0.4, 0.14), 0.0, 0.7)
		"mat":
			m = _standard(Color(0.1, 0.1, 0.12), 0.0, 0.95)
		"rack_blue":
			m = _standard(Color(0.08, 0.24, 0.62), 0.5, 0.4)
		"rack_orange":
			m = _standard(Color(0.95, 0.42, 0.05), 0.4, 0.4)
		"pallet_wood":
			m = _standard(Color(0.6, 0.45, 0.26), 0.0, 0.85)
		"cardboard0":
			m = _standard(Color(0.72, 0.55, 0.34), 0.0, 0.9)
		"cardboard1":
			m = _standard(Color(0.64, 0.48, 0.29), 0.0, 0.9)
		"cardboard2":
			m = _standard(Color(0.8, 0.64, 0.42), 0.0, 0.9)
		"cone":
			m = _standard(Color(1.0, 0.35, 0.05), 0.0, 0.5)
		"rubber":
			m = _standard(Color(0.07, 0.07, 0.08), 0.0, 0.9)
		"red_sign":
			m = _standard(Color(0.75, 0.06, 0.05), 0.0, 0.5)
		"blue_sign":
			m = _standard(Color(0.05, 0.22, 0.5), 0.0, 0.5)
		_:
			m = _standard(Color(1, 0, 1), 0.0, 0.5)
	_materials[key] = m
	return m


## A material from `assets/textures/<name>_diff_1k.png`, `_arm_1k.png` (ambient occlusion / roughness / metallic) and `_nor_gl_1k.png`,
## mapped in world space (triplanar), one repeat per `meters` metres.
static func _textured(texture_name: String, meters: float, tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/%s_diff_1k.png" % texture_name)
	m.albedo_color = tint
	m.orm_texture = load("res://assets/textures/%s_arm_1k.png" % texture_name)
	m.normal_enabled = true
	m.normal_texture = load("res://assets/textures/%s_nor_gl_1k.png" % texture_name)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / meters
	return m


static func _standard(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


static func _box_mesh() -> BoxMesh:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_box.size = Vector3.ONE
	return _unit_box


static func _cylinder_mesh() -> CylinderMesh:
	if _unit_cylinder == null:
		_unit_cylinder = CylinderMesh.new()
		_unit_cylinder.top_radius = 0.5
		_unit_cylinder.bottom_radius = 0.5
		_unit_cylinder.height = 1.0
		_unit_cylinder.radial_segments = 12
		_unit_cylinder.rings = 1
	return _unit_cylinder


# ------------------------------------------------------------------------------------------------------------ helpers
## A box (unit cube scaled) from `a` to `b`, `t` thick.
static func _beam(a: Vector3, b: Vector3, t: float) -> Transform3D:
	var dir := b - a
	var length := dir.length()
	var up := Vector3.UP if absf(dir.normalized().y) < 0.95 else Vector3.RIGHT
	var basis := Basis.looking_at(dir.normalized(), up).scaled_local(Vector3(t, t, length))
	return Transform3D(basis, (a + b) * 0.5)


## A cylinder from `a` to `b`, `d` thick.
static func _pipe(a: Vector3, b: Vector3, d: float) -> Transform3D:
	var dir := b - a
	var basis := Basis(Quaternion(Vector3.UP, dir.normalized())).scaled_local(Vector3(d, dir.length(), d))
	return Transform3D(basis, (a + b) * 0.5)


## A flat box lying on the floor.
static func _flat(center: Vector3, size: Vector2, yaw: float = 0.0, height: float = 0.012) -> Transform3D:
	var basis := Basis(Vector3.UP, yaw).scaled_local(Vector3(size.x, height, size.y))
	return Transform3D(basis, Vector3(center.x, FLOOR_Y + height * 0.5 + 0.002, center.z))


func _multi(mesh: Mesh, material: Material, transforms: Array[Transform3D], shadows: bool = false) -> void:
	if transforms.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in transforms.size():
		multi.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _flush() -> void:
	var box := _box_mesh()
	_multi(box, _mat("steel"), _beams)
	_multi(box, _mat("dark_steel"), _dark_beams)
	_multi(box, _mat("hazard"), _hazard)
	_multi(box, _mat("yellow"), _yellow)
	_multi(box, _mat("line"), _lines)
	_multi(box, _mat("rack_blue"), _rack_blue)
	_multi(box, _mat("rack_orange"), _rack_orange)
	_multi(box, _mat("pallet_wood"), _pallet_wood)
	for k in 3:
		var list: Array[Transform3D] = []
		list.assign(_cardboard[k])
		_multi(box, _mat("cardboard%d" % k), list)
	var cylinder := _cylinder_mesh()
	_multi(cylinder, _mat("red"), _pipes_red)
	_multi(cylinder, _mat("blue"), _pipes_blue)
	_multi(cylinder, _mat("yellow"), _pipes_yellow)
	_multi(cylinder, _mat("grey_pipe"), _pipes_grey)


func _board(text: String, center: Vector3, size: Vector2, yaw: float, back: String, text_color: Color, font_size: int = 64, thick: float = 0.05) -> void:
	var panel := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x, size.y, thick)
	panel.mesh = mesh
	panel.material_override = _mat(back)
	panel.position = center
	panel.rotation.y = yaw
	add_child(panel)
	var lines := text.split("
")
	var longest := 1
	for line in lines:
		longest = maxi(longest, line.length())
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = minf(size.x * 0.92 / (longest * font_size * 0.62), size.y * 0.8 / (lines.size() * font_size * 1.2))
	label.modulate = text_color
	label.outline_size = 0
	label.double_sided = false
	label.position = Vector3(0, 0, thick * 0.5 + 0.004)
	panel.add_child(label)


# ------------------------------------------------------------------------------------------------------------ roof
## Trusses across the short side of the room every ~5.5 m (a Warren lattice between a top and a bottom chord) and purlins along
## the long side, just under the roof.
func _add_trusses(room: Rect2) -> void:
	var span_along_z := room.size.x >= room.size.y
	var span := room.size.y if span_along_z else room.size.x
	var run := room.size.x if span_along_z else room.size.y
	var count := maxi(2, roundi(run / 5.5))
	for i in count:
		var t := (i + 0.5) * run / count
		var a: Vector3
		var b: Vector3
		if span_along_z:
			a = Vector3(room.position.x + t, 0.0, room.position.y + 0.2)
			b = Vector3(room.position.x + t, 0.0, room.position.y + room.size.y - 0.2)
		else:
			a = Vector3(room.position.x + 0.2, 0.0, room.position.y + t)
			b = Vector3(room.position.x + room.size.x - 0.2, 0.0, room.position.y + t)
		_add_truss(a, b)
	# purlins: thin beams along the run, every ~2.6 m across the span
	var lines := maxi(2, roundi(span / 2.6))
	for j in lines:
		var s := (j + 0.5) * span / lines
		var y := _truss_top + 0.08
		if span_along_z:
			_beams.append(_beam(Vector3(room.position.x + 0.2, y, room.position.y + s), Vector3(room.position.x + room.size.x - 0.2, y, room.position.y + s), 0.1))
		else:
			_beams.append(_beam(Vector3(room.position.x + s, y, room.position.y + 0.2), Vector3(room.position.x + s, y, room.position.y + room.size.y - 0.2), 0.1))


func _add_truss(a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	var panels := maxi(4, roundi(length / 1.7))
	var along := (b - a) / panels
	_beams.append(_beam(Vector3(a.x, _truss_top, a.z), Vector3(b.x, _truss_top, b.z), 0.2))
	_beams.append(_beam(Vector3(a.x, _truss_bottom, a.z), Vector3(b.x, _truss_bottom, b.z), 0.16))
	for i in panels + 1:
		var p := a + along * i
		_beams.append(_beam(Vector3(p.x, _truss_bottom, p.z), Vector3(p.x, _truss_top, p.z), 0.09))
		if i < panels:
			var q := a + along * (i + 1)
			if i % 2 == 0:
				_beams.append(_beam(Vector3(p.x, _truss_bottom, p.z), Vector3(q.x, _truss_top, q.z), 0.08))
			else:
				_beams.append(_beam(Vector3(p.x, _truss_top, p.z), Vector3(q.x, _truss_bottom, q.z), 0.08))


# --------------------------------------------------------------------------------------------------------------- pipes
## Three coloured pipes (fire sprinkler red, water blue, gas yellow) and a grey cable tray high up along the outer walls.
func _add_pipes() -> void:
	var inner := WarehouseLayout.BUILDING.grow(-0.42)
	var x0 := inner.position.x
	var x1 := inner.end.x
	var z0 := inner.position.y
	var z1 := inner.end.y
	for run: Array in [[_pipes_red, 9.95, 0.2], [_pipes_blue, 9.55, 0.15], [_pipes_yellow, 9.2, 0.12]]:
		var y: float = run[1]
		for z: float in [z0, z1]:
			(run[0] as Array).append(_pipe(Vector3(x0, y, z), Vector3(x1, y, z), run[2]))
	for x: float in [x0, x1]:
		_pipes_grey.append(_pipe(Vector3(x, 9.8, z0), Vector3(x, 9.8, z1), 0.18))
		_pipes_red.append(_pipe(Vector3(x, 9.4, z0), Vector3(x, 9.4, z1), 0.1))


# ------------------------------------------------------------------------------------------------------- pilasters

## Steel columns against the outer walls, each with a yellow/black guard at the foot and a bracket at the top; every
## other one carries a fire extinguisher. They keep clear of the docks, the doors and the reserve racking.
func _add_pilasters() -> void:
	var spots: Array = []   # [position, along_x, first_side]
	for z: float in [-35.0, -27.0, -19.0, -11.0, -3.0, 4.5]:
		spots.append([Vector3(-23.55, 0.0, z), false, true])
		spots.append([Vector3(51.55, 0.0, z), false, false])
	for x: float in [-6.5, 9.0, 17.0, 25.0, 50.5]:
		spots.append([Vector3(x, 0.0, 9.55), true, false])
	for i in spots.size():
		var p: Vector3 = spots[i][0]
		_beams.append(_beam(Vector3(p.x, FLOOR_Y, p.z), Vector3(p.x, _truss_bottom, p.z), 0.3))
		_beams.append(_beam(Vector3(p.x, FLOOR_Y + 0.02, p.z), Vector3(p.x, FLOOR_Y + 0.06, p.z), 0.55))
		_hazard.append(_beam(Vector3(p.x, FLOOR_Y, p.z), Vector3(p.x, FLOOR_Y + 1.3, p.z), 0.4))
		_beams.append(_beam(Vector3(p.x, _truss_bottom - 0.15, p.z), Vector3(p.x, _truss_bottom + 0.05, p.z), 0.45))
		if signs and i % 3 == 0:
			_add_extinguisher(p, spots[i][1], spots[i][2])


## A red extinguisher on a white panel at chest height, on the face of a column that looks into the room.
func _add_extinguisher(column: Vector3, along_x: bool, first_side: bool) -> void:
	var toward := Vector3.ZERO
	if along_x:
		toward = Vector3(0, 0, 1) if first_side else Vector3(0, 0, -1)
	else:
		toward = Vector3(1, 0, 0) if first_side else Vector3(-1, 0, 0)
	var at := column + toward * 0.15
	var yaw := atan2(toward.x, toward.z)
	var panel := MeshInstance3D.new()
	panel.mesh = _box_mesh()
	panel.material_override = _mat("white_panel")
	panel.scale = Vector3(0.4, 0.6, 0.04)
	panel.position = Vector3(at.x, 1.45, at.z)
	panel.rotation.y = yaw
	add_child(panel)
	var body := MeshInstance3D.new()
	body.mesh = _cylinder_mesh()
	body.material_override = _mat("red")
	body.scale = Vector3(0.16, 0.5, 0.16)
	body.position = Vector3(at.x, 1.4, at.z) + toward * 0.1
	add_child(body)
	var cap := MeshInstance3D.new()
	cap.mesh = _box_mesh()
	cap.material_override = _mat("black")
	cap.scale = Vector3(0.07, 0.1, 0.07)
	cap.position = Vector3(at.x, 1.7, at.z) + toward * 0.1
	add_child(cap)
	var arrow := Label3D.new()
	arrow.text = "FIRE"
	arrow.font_size = 48
	arrow.pixel_size = 0.0035
	arrow.modulate = Color(0.75, 0.06, 0.05)
	arrow.outline_size = 0
	arrow.position = Vector3(at.x, 1.82, at.z) + toward * 0.03
	arrow.rotation.y = yaw
	add_child(arrow)


# ----------------------------------------------------------------------------------------------------------- fans
## Big louvred exhaust fans high on the outer walls, the blades turning slowly.
func _add_fans() -> void:
	for z: float in [-31.0, -8.0]:
		_add_fan(Vector3(-23.73, 5.6, z), PI * 0.5)
		_add_fan(Vector3(51.73, 5.6, z), -PI * 0.5)
	for x: float in [13.0, 21.0]:
		_add_fan(Vector3(x, 5.4, 9.73), PI)


func _add_fan(at: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = at
	root.rotation.y = yaw
	add_child(root)
	var frame := MeshInstance3D.new()
	frame.mesh = _box_mesh()
	frame.material_override = _mat("dark_steel")
	frame.scale = Vector3(3.0, 3.0, 0.34)
	frame.position = Vector3(0, 0, 0.17)
	root.add_child(frame)
	var hole := MeshInstance3D.new()
	hole.mesh = _cylinder_mesh()
	hole.material_override = _mat("black")
	hole.scale = Vector3(2.7, 0.06, 2.7)
	hole.rotation.x = PI * 0.5
	hole.position = Vector3(0, 0, 0.36)
	root.add_child(hole)
	var hub := Node3D.new()
	hub.position = Vector3(0, 0, 0.42)
	root.add_child(hub)
	for k in 5:
		var blade := MeshInstance3D.new()
		blade.mesh = _box_mesh()
		blade.material_override = _mat("steel")
		blade.scale = Vector3(1.15, 0.3, 0.035)
		blade.position = Vector3(0.62, 0, 0).rotated(Vector3(0, 0, 1), TAU * k / 5.0)
		blade.rotation = Vector3(0.0, 0.0, TAU * k / 5.0 + 0.18)
		blade.rotate_object_local(Vector3(1, 0, 0), 0.35)
		hub.add_child(blade)
	var cap := MeshInstance3D.new()
	cap.mesh = _cylinder_mesh()
	cap.material_override = _mat("yellow")
	cap.scale = Vector3(0.38, 0.14, 0.38)
	cap.rotation.x = PI * 0.5
	cap.position = Vector3(0, 0, 0.0)
	hub.add_child(cap)
	# a protective grille: a few concentric / radial bars in front
	for r in 3:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.outer_radius = 0.5 + r * 0.42
		torus.inner_radius = torus.outer_radius - 0.035
		torus.rings = 24
		torus.ring_segments = 4
		ring.mesh = torus
		ring.material_override = _mat("steel")
		ring.rotation.x = PI * 0.5
		ring.position = Vector3(0, 0, 0.5)
		root.add_child(ring)
	for k in 6:
		var spoke := MeshInstance3D.new()
		spoke.mesh = _box_mesh()
		spoke.material_override = _mat("steel")
		spoke.scale = Vector3(1.4, 0.03, 0.03)
		spoke.rotation.z = TAU * k / 6.0
		spoke.position = Vector3(0, 0, 0.5)
		root.add_child(spoke)
	_spinners.append([hub, 1.4 if randf() < 0.5 else -1.1])


func _add_part(parent: Node3D, at: Vector3, size: Vector3, material: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = _box_mesh()
	part.material_override = _mat(material)
	part.scale = size
	part.position = at
	parent.add_child(part)
	return part


# ------------------------------------------------------------------------------------------------------- skylights
## Bright roof windows between the trusses, each with a fake shaft of daylight (crossing translucent planes) that fades with
## the sun.
func _add_skylights(room: Rect2, index: int) -> void:
	_ensure_daylight_materials()
	var count := maxi(1, roundi(room.size.x / 19.0))
	var rows := 1
	for i in count:
		for j in rows:
			var cx := room.position.x + (i + 0.5) * room.size.x / count + 1.4
			var cz := room.position.y + (j + 0.5) * room.size.y / rows
			var panel := MeshInstance3D.new()
			var quad := BoxMesh.new()
			quad.size = Vector3(5.0, 0.04, 1.5)
			panel.mesh = quad
			panel.material_override = _skylight_material
			panel.position = Vector3(cx, _ceiling - 0.03, cz)
			add_child(panel)
			# two crossing planes make the shaft
			for k in 2:
				var plane := MeshInstance3D.new()
				var q := QuadMesh.new()
				q.size = Vector2(5.0 if k == 0 else 1.5, _ceiling - 0.3)
				plane.mesh = q
				plane.material_override = _shaft_material
				plane.position = Vector3(cx, _ceiling - 0.15 - (_ceiling - 0.3) * 0.5, cz)
				if k == 0:
					plane.rotation.x = 0.0
				else:
					plane.rotation.y = PI * 0.5
				plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(plane)


func _ensure_daylight_materials() -> void:
	if _shaft_material != null:
		return
	_shaft_material = ShaderMaterial.new()
	_shaft_material.shader = load("res://assets/shaders/light_shaft.gdshader")
	_skylight_material = StandardMaterial3D.new()
	_skylight_material.albedo_color = Color(0.85, 0.93, 1.0)
	_skylight_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


# ------------------------------------------------------------------------------------------------------ reflections
## One reflection probe per room: the polished floor reflects the room (lamps, walls, trusses) instead of the sky.
func _add_reflection_probe(room: Rect2) -> void:
	var probe := ReflectionProbe.new()
	probe.size = Vector3(room.size.x, _ceiling + 0.2, room.size.y)
	probe.position = Vector3(room.position.x + room.size.x * 0.5, (_ceiling + 0.2) * 0.5, room.position.y + room.size.y * 0.5)
	probe.interior = true
	probe.box_projection = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 1.0
	probe.max_distance = 0.0
	add_child(probe)


# ---------------------------------------------------------------------------------------------------------- stains
## Dark stains on the floor (the leak and splatter decals), a few per big room.
func _add_stains(room: Rect2, index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + index
	var count := clampi(roundi(room.size.x * room.size.y / 90.0), 3, 8)
	for i in count:
		var leak := i % 3 != 2
		var at := Vector3(room.position.x + rng.randf_range(2.0, room.size.x - 2.0), 0.0, room.position.y + rng.randf_range(2.0, room.size.y - 2.0))
		if leak:
			_floor_decal("industrial_leak_soft.png", at, Vector2(rng.randf_range(2.0, 3.4), rng.randf_range(2.0, 3.4)), rng.randf() * TAU, rng.randf_range(0.45, 0.8))
		else:
			_floor_decal("splatter.png", at, Vector2(rng.randf_range(1.6, 2.6), rng.randf_range(1.2, 2.0)), rng.randf() * TAU, rng.randf_range(0.18, 0.35))


static var _decal_textures: Dictionary = {}


static func _decal_texture(file: String) -> Texture2D:
	if not _decal_textures.has(file):
		_decal_textures[file] = load("res://assets/textures/decals/" + file)
	return _decal_textures[file]


## A decal lying on the floor: `size` is (along x, along z) before `yaw`.
func _floor_decal(file: String, at: Vector3, size: Vector2, yaw: float, alpha: float = 1.0, normal_file: String = "") -> void:
	var decal := Decal.new()
	decal.texture_albedo = _decal_texture(file)
	if normal_file != "":
		decal.texture_normal = _decal_texture(normal_file)
	decal.size = Vector3(size.x, 0.5, size.y)
	decal.position = Vector3(at.x, FLOOR_Y + 0.15, at.z)
	decal.rotation.y = yaw
	decal.upper_fade = 0.3
	decal.lower_fade = 0.3
	decal.modulate = Color(1, 1, 1, alpha)
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 35.0
	decal.distance_fade_length = 10.0
	add_child(decal)


## A decal on a wall. `wall_normal` points out of the wall into the room (horizontal), `at` is the point on the wall face,
## `size` is (width, height), `roll` turns it in the wall's plane.
func _wall_decal(file: String, at: Vector3, wall_normal: Vector3, size: Vector2, alpha: float = 1.0, roll: float = 0.0, normal_file: String = "", tint: Color = Color.WHITE) -> void:
	var decal := Decal.new()
	decal.texture_albedo = _decal_texture(file)
	if normal_file != "":
		decal.texture_normal = _decal_texture(normal_file)
	decal.size = Vector3(size.x, 0.5, size.y)
	var yaw := atan2(wall_normal.x, wall_normal.z)
	# (the decal projects along its -Y: lay it down with +90 degrees about X so it projects along -Z, then turn it to the wall)
	decal.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.UP, roll)
	decal.position = at + wall_normal * 0.1
	decal.modulate = Color(tint.r, tint.g, tint.b, alpha)
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 30.0
	decal.distance_fade_length = 10.0
	add_child(decal)


## A strip of litter along the foot of a wall (`wall_normal` points into the room).
func _litter(at_wall: Vector3, wall_normal: Vector3, length: float) -> void:
	var decal := Decal.new()
	decal.texture_albedo = _decal_texture("litter_edge_base.png")
	decal.texture_normal = _decal_texture("litter_edge_normal.jpg")
	decal.size = Vector3(length, 0.5, length * 0.25)
	decal.rotation.y = atan2(-wall_normal.x, -wall_normal.z)   # (the texture's debris line is on its +Z side: that side goes to the wall)
	var inward := wall_normal * (length * 0.25 * 0.2)
	decal.position = Vector3(at_wall.x, FLOOR_Y + 0.15, at_wall.z) + inward
	decal.upper_fade = 0.3
	decal.lower_fade = 0.3
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 30.0
	decal.distance_fade_length = 10.0
	add_child(decal)


# ---------------------------------------------------------------------------------------------------------- wear
## Rust streaks on the walls, grease splatters near the robot and the forklifts, a little litter at the walls. (No cracks:
## the concrete-crack decal does not belong on marble or corrugated iron; and nothing gory.)
func _add_wear_decals() -> void:
	var south := Vector3(0, 0, -1)
	var east := Vector3(-1, 0, 0)
	var west := Vector3(1, 0, 0)
	for z: float in [-33.0, -13.0]:
		_wall_decal("leakage_soft.png", Vector3(-23.85, 4.8, z), west, Vector2(2.2, 3.4), 0.55)
		_wall_decal("leakage_soft.png", Vector3(51.85, 4.6, z + 6.0), east, Vector2(2.2, 3.4), 0.5)
	for x: float in [13.0, 21.0]:
		_wall_decal("leakage_soft.png", Vector3(x, 3.3, 9.85), south, Vector2(2.4, 3.6), 0.6)   # under the fans
	# grease around the robot, the forklifts and the inbound docks
	_floor_decal("splatter.png", Vector3(31.8, 0, 8.3), Vector2(2.4, 1.8), 0.3, 0.32)
	_floor_decal("splatter.png", Vector3(48.6, 0, 7.4), Vector2(2.0, 1.5), 1.4, 0.3)
	_floor_decal("industrial_leak_soft.png", Vector3(43.0, 0, 7.6), Vector2(2.8, 2.8), 0.6, 0.5)
	_floor_decal("industrial_leak_soft.png", Vector3(-17.0, 0, 7.0), Vector2(2.4, 2.4), 2.2, 0.45)
	_floor_decal("splatter.png", Vector3(16.0, 0, -47.0), Vector2(2.0, 1.6), 0.9, 0.3)
	# litter in the corners and behind the barrels
	_litter(Vector3(51.85, 0, 5.8), east, 3.2)
	_litter(Vector3(20.0, 0, 9.85), south, 3.6)
	_litter(Vector3(-23.85, 0, -3.0), west, 3.0)
	_litter(Vector3(10.0, 0, -51.85), Vector3(0, 0, 1), 5.0)


## The dock doors along the front wall (x of each middle): inbound west, shipping east. (The open one is at GAP_X.)
const DOCK_X: Array[float] = [-21.0, -16.0, -11.0, 40.5, 46.5]
const DOCK_NUMBERS: Array[int] = [1, 2, 3, 5, 6]


## Steel diamond plates (the dock levelers) in front of the dock doors.
func _add_dock_plates() -> void:
	for x in DOCK_X:
		var plate := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(3.3, 0.03, 1.3)
		plate.mesh = mesh
		plate.material_override = _mat("diamond_plate")
		plate.position = Vector3(x, FLOOR_Y + 0.015, 9.15)
		add_child(plate)
		_add_part(self, Vector3(x, FLOOR_Y + 0.035, 8.48), Vector3(3.36, 0.04, 0.06), "yellow")


# ------------------------------------------------------------------------------------------------------- markings
## Yellow walkway lines, hazard hatches in front of the lobby door and the loading gap, an outline around the robot and
## pallet, floor text. (Lines only, no painted slabs: the floor heating event must show the whole floor as hot.)
func _add_floor_markings() -> void:
	for z: float in [-39.8, -35.6, -21.0, -17.0]:
		_lines.append(_flat(Vector3(14.0, 0, z), Vector2(74.0, 0.12)))
	for x: float in [-23.1, 1.5, 27.0]:
		_lines.append(_flat(Vector3(x, 0, -28.6), Vector2(0.12, 13.0)))   # between the pick towers
	# outline of the robot / pallet / loading gap area
	var outline := Rect2(29.2, 5.3, 6.9, 4.5)
	_lines.append(_flat(Vector3(outline.position.x + outline.size.x * 0.5, 0, outline.position.y), Vector2(outline.size.x, 0.12)))
	_lines.append(_flat(Vector3(outline.end.x, 0, outline.position.y + outline.size.y * 0.5), Vector2(0.12, outline.size.y)))
	# the belt: a lane line along its north side; a forklift lane down the east end
	_lines.append(_flat(Vector3(15.5, 0, -5.2), Vector2(23.0, 0.1)))
	_lines.append(_flat(Vector3(44.0, 0, 4.4), Vector2(0.12, 9.0)))
	_hatch(Vector3(33.25, 0, 9.4), Vector2(6.5, 0.9))
	_hatch(Vector3(0.0, 0, -0.7), Vector2(3.4, 1.0))
	_floor_text("LOADING", Vector3(33.25, 0, 3.0), PI, 1.0)
	_floor_text("DOCK 4", Vector3(33.25, 0, 8.3), PI, 0.5)
	_floor_text("MIND THE FORKLIFT", Vector3(47.5, 0, 4.0), PI * 0.5, 0.6)
	_floor_text("KEEP CLEAR", Vector3(-16.0, 0, 3.6), PI, 0.8)


func _hatch(center: Vector3, size: Vector2) -> void:
	var plane := MeshInstance3D.new()
	plane.mesh = _box_mesh()
	plane.material_override = _mat("hazard")
	plane.scale = Vector3(size.x, 0.012, size.y)
	plane.position = Vector3(center.x, FLOOR_Y + 0.008, center.z)
	add_child(plane)


func _floor_text(text: String, at: Vector3, yaw: float, size: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = 0.0045 * size
	label.modulate = Color(0.95, 0.76, 0.06)
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.rotation = Vector3(-PI * 0.5, yaw, 0.0)
	label.position = Vector3(at.x, FLOOR_Y + 0.016, at.z)
	add_child(label)


# ---------------------------------------------------------------------------------------------------------- signs
func _add_signs() -> void:
	_board("THE COMPANY\nYOU ARE THE COMPANY", Vector3(-23.75, 6.6, -24.0), Vector2(6.0, 1.6), PI * 0.5, "blue_sign", Color(1, 1, 1), 72)
	_board("SAFETY FIRST\n(PRODUCTIVITY SECOND)", Vector3(51.75, 5.0, -22.0), Vector2(5.2, 1.4), -PI * 0.5, "red_sign", Color(1, 1, 1), 64)
	_board("DAYS WITHOUT AN ACCIDENT:  0", Vector3(51.75, 3.2, -2.0), Vector2(4.2, 0.9), -PI * 0.5, "white_panel", Color(0.1, 0.1, 0.1), 56)
	_board("HARD HATS ARE NOT\nREQUIRED. NEITHER IS REST.", Vector3(33.25, 5.6, 9.78), Vector2(5.0, 1.0), PI, "yellow", Color(0.05, 0.05, 0.05), 56)
	_exit_sign(Vector3(0.0, 3.4, -0.16), PI)   # over the lobby door, seen from the hall


func _exit_sign(at: Vector3, yaw: float) -> void:
	_board("EXIT", at, Vector2(0.9, 0.35), yaw, "green_sign", Color(1, 1, 1), 64)


# --------------------------------------------------------------------------------------------------- dock doors etc.
## Roll-up dock doors in the south wall (decoration: the real gap is the loading line at x 30..36.5): ribbed steel
## shutter, yellow frame, rubber bumpers, a traffic light and a number plate; above each a window that shows daylight.
func _add_dock_doors() -> void:
	_ensure_daylight_materials()
	var z := 9.84
	for i in DOCK_X.size():
		var x := DOCK_X[i]
		var number := DOCK_NUMBERS[i]
		_add_part(self, Vector3(x, 1.95, z - 0.03), Vector3(3.3, 3.7, 0.1), "steel")
		for k in 9:
			_dark_beams.append(_beam(Vector3(x - 1.62, 0.5 + k * 0.4, z - 0.09), Vector3(x + 1.62, 0.5 + k * 0.4, z - 0.09), 0.035))
		_yellow.append(_beam(Vector3(x - 1.72, FLOOR_Y, z - 0.07), Vector3(x - 1.72, 3.85, z - 0.07), 0.14))
		_yellow.append(_beam(Vector3(x + 1.72, FLOOR_Y, z - 0.07), Vector3(x + 1.72, 3.85, z - 0.07), 0.14))
		_yellow.append(_beam(Vector3(x - 1.72, 3.85, z - 0.07), Vector3(x + 1.72, 3.85, z - 0.07), 0.14))
		_add_part(self, Vector3(x - 1.95, 0.45, z - 0.2), Vector3(0.3, 0.7, 0.3), "rubber")
		_add_part(self, Vector3(x + 1.95, 0.45, z - 0.2), Vector3(0.3, 0.7, 0.3), "rubber")
		# the traffic light and the number plate
		_add_part(self, Vector3(x + 2.15, 3.0, z - 0.08), Vector3(0.22, 0.6, 0.12), "black")
		_add_part(self, Vector3(x + 2.15, 3.12, z - 0.16), Vector3(0.13, 0.13, 0.05), "lamp_red")
		_add_part(self, Vector3(x + 2.15, 2.88, z - 0.16), Vector3(0.13, 0.13, 0.05), "lamp_green")
		_board("DOCK %d" % number, Vector3(x, 4.25, z - 0.06), Vector2(1.6, 0.45), PI, "yellow", Color(0.05, 0.05, 0.05), 64)
		# the window above
		_add_part(self, Vector3(x, 5.9, z - 0.05), Vector3(3.1, 1.5, 0.12), "dark_steel")
		var pane := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(2.9, 1.3, 0.05)
		pane.mesh = mesh
		pane.material_override = _skylight_material
		pane.position = Vector3(x, 5.9, z - 0.11)
		add_child(pane)
		for mullion in [-0.72, 0.0, 0.72]:
			_add_part(self, Vector3(x + mullion, 5.9, z - 0.14), Vector3(0.06, 1.3, 0.05), "dark_steel")


## Orange warning beacons at both sides of the loading gap; they pulse.
func _add_beacons() -> void:
	var spots := [Vector3(29.55, 4.3, 9.78), Vector3(36.95, 4.3, 9.78)]
	var phase := 0.0
	for at in spots:
		_add_part(self, at, Vector3(0.3, 0.12, 0.3), "dark_steel")
		var dome := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.15
		sphere.height = 0.26
		sphere.radial_segments = 12
		sphere.rings = 6
		dome.mesh = sphere
		dome.material_override = _mat("lamp_orange")
		dome.position = at + Vector3(0, 0.15, 0)
		add_child(dome)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.5, 0.1)
		light.omni_range = 5.5
		light.light_energy = 1.0
		light.shadow_enabled = false
		light.position = at + Vector3(0, 0.3, -0.2)
		add_child(light)
		_beacons.append([light, phase])
		phase += 2.1


## Traffic cones around the robot area and the hatches, and yellow "wet floor" A-frames.
func _add_cones_and_wet_floor_signs() -> void:
	for at in [Vector3(29.0, 0, 5.1), Vector3(36.4, 0, 5.1), Vector3(36.4, 0, 9.5), Vector3(-2.6, 0, -0.9), Vector3(2.6, 0, -0.9)]:
		_cones.append(Transform3D(Basis(), Vector3(at.x, FLOOR_Y + 0.35, at.z)))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.025
	cone.bottom_radius = 0.17
	cone.height = 0.7
	cone.radial_segments = 12
	cone.rings = 1
	_multi(cone, _mat("cone"), _cones)
	for at in [Vector3(-8.5, 0, -3.0), Vector3(30.5, 0, -14.0)]:
		for side in [-1.0, 1.0]:
			var leg := MeshInstance3D.new()
			leg.mesh = _box_mesh()
			leg.material_override = _mat("yellow")
			leg.scale = Vector3(0.42, 0.62, 0.02)
			leg.position = Vector3(at.x, FLOOR_Y + 0.31, at.z + side * 0.13)
			leg.rotation.x = -side * 0.22
			add_child(leg)
		var text := Label3D.new()
		text.text = "CAUTION\nWET FLOOR"
		text.font_size = 40
		text.pixel_size = 0.0019
		text.modulate = Color(0.05, 0.05, 0.05)
		text.outline_size = 0
		text.position = Vector3(at.x, FLOOR_Y + 0.33, at.z + 0.16)
		text.rotation.x = -0.22
		add_child(text)
		var text2 := text.duplicate() as Label3D
		text2.position = Vector3(at.x, FLOOR_Y + 0.33, at.z - 0.16)
		text2.rotation = Vector3(0.22, PI, 0)
		add_child(text2)


## Huge stencilled company slogans high on the long walls.
func _add_wall_lettering() -> void:
	var north := Label3D.new()
	north.text = "SAFETY   -   EFFICIENCY   -   OBEDIENCE"
	north.font_size = 128
	north.pixel_size = 0.0098
	north.modulate = Color(0.22, 0.27, 0.33)
	north.outline_size = 0
	north.double_sided = false
	north.position = Vector3(12.0, 8.4, 9.8)
	north.rotation.y = PI
	add_child(north)


# ------------------------------------------------------------------------------------------------------ the entrance hall
## A solid box (collision) with no mesh, so the player cannot walk through lockers and machines.
func _solid(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = center
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)


## The staff lobby (x -7..7, z 0..10, 3.7 m high; the main door is the gap x -2..2 in the south wall, the way on to the
## warehouse floor the same gap in the north wall): lockers on the west wall, the security gate and turnstiles in front
## of the inner door, the time clock, vending machines and a bench on the east wall.
func _add_hall_props() -> void:
	var west := -6.6
	# lockers z 1.6 .. 7.6, 12 of them
	for i in 12:
		var z := 1.6 + i * 0.5
		_add_part(self, Vector3(west, 0.1 + 0.95, z), Vector3(0.46, 1.9, 0.48), "locker")
		_dark_beams.append(_beam(Vector3(west + 0.24, 1.5, z), Vector3(west + 0.24, 1.7, z), 0.22))
		_dark_beams.append(_beam(Vector3(west + 0.24, 1.18, z), Vector3(west + 0.24, 1.38, z), 0.22))
		_dark_beams.append(_beam(Vector3(west + 0.25, 0.95, z + 0.15), Vector3(west + 0.25, 1.05, z + 0.15), 0.04))
	_solid(Vector3(west, 1.05, 4.35), Vector3(0.5, 1.9, 6.0))
	_board("STAFF LOCKERS", Vector3(-6.86, 2.55, 4.35), Vector2(3.0, 0.4), PI * 0.5, "yellow", Color(0.05, 0.05, 0.05), 48)
	# the security gate (walk through it) and a turnstile post on each side
	for x: float in [-0.95, 0.95]:
		_add_part(self, Vector3(x, 1.25, 1.3), Vector3(0.18, 2.3, 0.5), "dark_steel")
		_solid(Vector3(x, 1.25, 1.3), Vector3(0.18, 2.3, 0.5))
	_add_part(self, Vector3(0.0, 2.45, 1.3), Vector3(2.08, 0.16, 0.5), "dark_steel")
	_add_part(self, Vector3(0.0, 2.45, 1.57), Vector3(0.3, 0.08, 0.03), "lamp_green")
	for x: float in [-1.75, 1.75]:
		_add_part(self, Vector3(x, 0.6, 3.0), Vector3(0.22, 1.0, 1.1), "steel")
		_add_part(self, Vector3(x, 1.12, 3.0), Vector3(0.26, 0.05, 1.14), "yellow")
		_solid(Vector3(x, 0.6, 3.0), Vector3(0.22, 1.0, 1.1))
	# the time clock beside the way in
	_add_part(self, Vector3(6.82, 1.45, 1.4), Vector3(0.14, 0.55, 0.45), "dark_steel")
	_add_part(self, Vector3(6.73, 1.62, 1.4), Vector3(0.03, 0.1, 0.3), "lamp_green")
	_board("TIME CLOCK", Vector3(6.86, 2.2, 1.4), Vector2(1.0, 0.28), -PI * 0.5, "white_panel", Color(0.05, 0.05, 0.05), 48)
	# vending machines
	var machines := [[3.0, "vend_red", "SODA"], [4.3, "vend_blue", "SNACKS"]]
	for entry in machines:
		var z: float = entry[0]
		_add_part(self, Vector3(6.4, 1.05, z), Vector3(0.9, 1.9, 1.05), entry[1])
		_add_part(self, Vector3(5.94, 1.25, z), Vector3(0.03, 1.1, 0.75), "vend_glow")
		_add_part(self, Vector3(5.94, 0.4, z), Vector3(0.03, 0.2, 0.75), "black")
		var label := Label3D.new()
		label.text = entry[2]
		label.font_size = 48
		label.pixel_size = 0.004
		label.modulate = Color(1, 1, 1)
		label.outline_size = 0
		label.position = Vector3(5.93, 1.88, z)
		label.rotation.y = -PI * 0.5
		add_child(label)
		_solid(Vector3(6.4, 1.05, z), Vector3(0.9, 1.9, 1.05))
	# a bench
	_add_part(self, Vector3(6.35, 0.5, 6.8), Vector3(0.5, 0.08, 2.2), "wood")
	_add_part(self, Vector3(6.62, 0.8, 6.8), Vector3(0.08, 0.55, 2.2), "wood")
	for dz: float in [-0.9, 0.9]:
		_add_part(self, Vector3(6.35, 0.3, 6.8 + dz), Vector3(0.4, 0.4, 0.08), "dark_steel")
	_solid(Vector3(6.4, 0.5, 6.8), Vector3(0.6, 1.0, 2.2))
	# notice board on the north wall, east of the door
	_add_part(self, Vector3(4.5, 1.9, 0.14), Vector3(3.0, 1.4, 0.06), "dark_steel")
	_add_part(self, Vector3(4.5, 1.9, 0.18), Vector3(2.88, 1.28, 0.04), "cork")
	var notes := [[-1.0, 0.3, "ALL\nMEMOS ARE\nMANDATORY"], [0.0, -0.2, "LOST:\nONE (1)\nSPIRIT"], [0.95, 0.25, "BREAKS\nARE A\nMYTH"]]
	for note in notes:
		var sheet := MeshInstance3D.new()
		var sheet_mesh := BoxMesh.new()
		sheet_mesh.size = Vector3(0.7, 0.55, 0.01)
		sheet.mesh = sheet_mesh
		sheet.material_override = _mat("white_panel")
		sheet.position = Vector3(4.5 + float(note[0]), 1.9 + float(note[1]) * 0.8, 0.22)
		sheet.rotation.z = float(note[0]) * 0.05
		add_child(sheet)
		var text := Label3D.new()
		text.text = note[2]
		text.font_size = 40
		text.pixel_size = 0.0026
		text.modulate = Color(0.1, 0.1, 0.12)
		text.outline_size = 0
		text.position = Vector3(0, 0, 0.008)
		sheet.add_child(text)
	_board("THE COMPANY LOVES YOU.\nYOU OWE THE COMPANY.", Vector3(-4.5, 2.4, 0.14), Vector2(3.8, 0.9), 0.0, "blue_sign", Color(1, 1, 1), 64)
	_board("PLEASE ENJOY YOUR OBLIGATIONS.", Vector3(4.5, 2.8, 9.8), Vector2(4.2, 0.5), PI, "red_sign", Color(1, 1, 1), 64)
	# sad potted plants in the south corners
	for at: Vector3 in [Vector3(-6.3, 0, 9.2), Vector3(6.3, 0, 9.2)]:
		var pot := MeshInstance3D.new()
		pot.mesh = _cylinder_mesh()
		pot.material_override = _mat("pot")
		pot.scale = Vector3(0.5, 0.45, 0.5)
		pot.position = Vector3(at.x, FLOOR_Y + 0.22, at.z)
		add_child(pot)
		for k in 3:
			var leaf := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.28 - k * 0.04
			sphere.height = sphere.radius * 2.0
			sphere.radial_segments = 8
			sphere.rings = 4
			leaf.mesh = sphere
			leaf.material_override = _mat("leaf")
			leaf.position = Vector3(at.x + (k - 1) * 0.1, FLOOR_Y + 0.62 + k * 0.28, at.z + (k % 2) * 0.08)
			add_child(leaf)
		_solid(Vector3(at.x, 0.5, at.z), Vector3(0.5, 0.8, 0.5))
	# mats and floor lines
	_flat_mat(Vector3(0.0, 0, 8.7), Vector2(3.4, 1.8))
	_floor_text("WELCOME", Vector3(0.0, 0, 8.7), PI, 0.7)
	_hatch(Vector3(0.0, 0, 0.55), Vector2(3.6, 0.7))


func _flat_mat(center: Vector3, size: Vector2) -> void:
	var mat := MeshInstance3D.new()
	mat.mesh = _box_mesh()
	mat.material_override = _mat("mat")
	mat.scale = Vector3(size.x, 0.02, size.y)
	mat.position = Vector3(center.x, FLOOR_Y + 0.011, center.z)
	add_child(mat)


# ------------------------------------------------------------------------------------------------------ reserve stock
const RACK_BEAMS: Array[float] = [0.25, 1.95, 3.65, 5.35, 7.05]
const RACK_HEIGHT := 8.75
const RACK_DEPTH := 1.1
## Tall pallet racking (blue uprights, orange beams) in the reserve stock area: along the back wall, and a second row
## behind the walkway wall with gaps at the two ways in. Every pallet position is loaded with cardboard boxes (a few left
## empty), with some pallets and a pallet jack on the floor.
func _add_stock_racks() -> void:
	_add_rack(Vector3(-22.0, 0.0, -51.2), false, 50.0, 18, 11)
	_add_rack(Vector3(-22.0, 0.0, -43.4), false, 17.0, 6, 12)
	_add_rack(Vector3(5.0, 0.0, -43.4), false, 17.0, 6, 14)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for at: Vector2 in [Vector2(-13.0, -47.8), Vector2(2.0, -48.8), Vector2(21.0, -46.6), Vector2(27.0, -49.0)]:
		_add_pallet_load(at, FLOOR_Y, false, rng, 3)
		_solid(Vector3(at.x, 0.75, at.y), Vector3(1.2, 1.3, 1.0))
	_add_pallet_jack(Vector3(17.5, FLOOR_Y, -46.4), 1.2)


func _rack_point(start: Vector3, along_z: bool, a: float, d: float, y: float) -> Vector3:
	return Vector3(start.x + d, y, start.z + a) if along_z else Vector3(start.x + a, y, start.z + d)


func _add_rack(start: Vector3, along_z: bool, length: float, bays: int, seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var bay := length / bays
	var half := RACK_DEPTH * 0.5 - 0.06
	for i in bays + 1:
		var a := i * bay
		for d in [-half, half]:
			_rack_blue.append(_beam(_rack_point(start, along_z, a, d, FLOOR_Y), _rack_point(start, along_z, a, d, RACK_HEIGHT), 0.1))
		for k in 4:
			var y := 0.6 + k * 2.0
			_rack_blue.append(_beam(_rack_point(start, along_z, a, -half, y), _rack_point(start, along_z, a, half, y + 1.6), 0.04))
			_rack_blue.append(_beam(_rack_point(start, along_z, a, -half, y + 1.8), _rack_point(start, along_z, a, half, y + 1.8), 0.05))
	for level in RACK_BEAMS.size():
		var y: float = RACK_BEAMS[level] + FLOOR_Y
		for i in bays:
			for d in [-half, half]:
				_rack_orange.append(_beam(_rack_point(start, along_z, i * bay + 0.05, d, y), _rack_point(start, along_z, (i + 1) * bay - 0.05, d, y), 0.12))
			for j in 2:
				if rng.randf() < 0.18:
					continue
				var a_center := i * bay + bay * (0.27 + 0.46 * j)
				var c := _rack_point(start, along_z, a_center, 0.0, 0.0)
				_add_pallet_load(Vector2(c.x, c.z), y + 0.06, along_z, rng, 2 + rng.randi() % 2)
	var mid := _rack_point(start, along_z, length * 0.5, 0.0, RACK_HEIGHT * 0.5)
	_solid(mid, Vector3(RACK_DEPTH, RACK_HEIGHT, length) if along_z else Vector3(length, RACK_HEIGHT, RACK_DEPTH))


## One pallet with `layers` layers of 2 x 2 cardboard boxes on it; `along_z`: the pallet's long side runs along z.
func _add_pallet_load(center: Vector2, base_y: float, along_z: bool, rng: RandomNumberGenerator, layers: int) -> void:
	var long_side := Vector3(1.0, 0.14, 1.2) if along_z else Vector3(1.2, 0.14, 1.0)
	_pallet_wood.append(Transform3D(Basis.from_scale(long_side), Vector3(center.x, base_y + 0.07, center.y)))
	var y := base_y + 0.14
	var tone := rng.randi() % 3
	for k in layers:
		var height := rng.randf_range(0.34, 0.46)
		for col in 2:
			for row in 2:
				if k == layers - 1 and rng.randf() < 0.2:
					continue
				var a := (col - 0.5) * 0.6
				var d := (row - 0.5) * 0.5
				var offset := Vector3(d, 0.0, a) if along_z else Vector3(a, 0.0, d)
				var size := Vector3(0.47, height * rng.randf_range(0.94, 1.0), 0.57) if along_z else Vector3(0.57, height * rng.randf_range(0.94, 1.0), 0.47)
				(_cardboard[(tone + (col + row) % 2) % 3] as Array).append(Transform3D(Basis.from_scale(size), Vector3(center.x, y + size.y * 0.5, center.y) + offset))
		y += height + 0.005


## A hand pallet truck: two forks, a body, a handle with a grip and a small wheel under the handle.
func _add_pallet_jack(at: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = at
	root.rotation.y = yaw
	add_child(root)
	for side in [-0.27, 0.27]:
		_add_part(root, Vector3(side, 0.06, 0.55), Vector3(0.16, 0.08, 1.1), "rack_orange")
	_add_part(root, Vector3(0.0, 0.14, -0.05), Vector3(0.7, 0.16, 0.3), "rack_orange")
	_add_part(root, Vector3(0.0, 0.5, -0.25), Vector3(0.12, 0.9, 0.12), "dark_steel").rotation.x = -0.35
	_add_part(root, Vector3(0.0, 0.93, -0.4), Vector3(0.4, 0.06, 0.08), "black")
	_add_part(root, Vector3(0.0, 0.05, -0.05), Vector3(0.12, 0.1, 0.12), "black")
