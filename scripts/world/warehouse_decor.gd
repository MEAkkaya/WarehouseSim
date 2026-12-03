class_name WarehouseDecor
extends Node3D
## The cliche factory / warehouse dressing: steel roof trusses and purlins, pipes along the walls, steel pilasters with hazard
## guards, giant wall fans, an overhead gantry crane, skylights with shafts of light, hazard bollards, painted floor markings,
## signs, extinguishers, oil stains and a reflection probe per room (so the polished floor reflects the lamps).
##
## Everything is built from primitives with a few shared materials; the repeated things (beams, pipes, pilasters, bollards, floor
## lines) are MultiMeshes, so a room costs a handful of draw calls. `rooms` are indexes into WarehouseLayout.LIGHT_ROOMS (the
## number is the same as for the ceiling lights): the interior (scenes/levels/warehouse.tscn) uses 1-6, the always-loaded hall
## (world.tscn) uses 0. The switches below turn a feature off.
##
## Heights: floor top 0.1, roof underside WarehouseLayout.ceiling_for_room() (13 in the warehouse, 8.5 in the hall). The lamps hang from the trusses on chains (see CeilingLights).

@export var rooms: Array[int] = [1, 2, 3, 4, 5, 6]
@export var trusses: bool = true
@export var pipes: bool = true
@export var pilasters: bool = true
@export var fans: bool = true
@export var crane: bool = true
@export var skylights: bool = true
@export var markings: bool = true
@export var signs: bool = true
@export var stains: bool = true
## Tall pallet racking full of cardboard boxes along the walls of the extra stock room (decoration: you cannot take these boxes).
@export var stock_racks: bool = true
## Rust streaks, stains and litter on the walls and floor (the decals in assets/textures/decals).
@export var wall_decals: bool = true
@export var reflections: bool = true
## The furniture of the entrance hall (room 0): lockers, vending machines, benches, plants, notice board, banner, welcome mat.
@export var hall_props: bool = true

const FLOOR_Y := 0.1

## Walls' door gaps that pilasters and fans must keep clear of, per room index: [axis ("x" = a wall along x), fixed coordinate,
## from, to]. (Measured from scenes/levels/warehouse.tscn and world.tscn.)
const CLEAR: Dictionary = {
	1: [["x", -4.6, 14.2, 19.3], ["x", -4.6, 43.2, 48.3], ["x", 9.8, 22.0, 30.5]],
}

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
var _crane_bridge: Node3D = null
var _crane_trolley: Node3D = null
var _crane_range: Rect2 = Rect2()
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
		if trusses:
			_add_trusses(room)
		if pipes and room.size.x > 20.0 and room.size.y > 10.0:
			_add_pipes(room, index)
		if pilasters and index in [1, 6]:
			_add_pilasters(room, index)
		if fans and index in [1, 6]:
			_add_fans(room, index)
		if skylights and index in [1, 4, 6]:
			_add_skylights(room, index)
		if reflections:
			_add_reflection_probe(room)
		if stains and room.size.x > 14.0 and room.size.y > 10.0:
			_add_stains(room, index)
	if 0 in rooms and hall_props:
		_add_hall_props()
	if stock_racks and 6 in rooms:
		_add_stock_racks()
	if wall_decals:
		if 1 in rooms:
			_add_corridor_decals()
		if 6 in rooms:
			_add_stock_decals()
	if 1 in rooms:
		_add_dock_plates()
		if crane:
			_add_crane(WarehouseLayout.LIGHT_ROOMS[1])
		if markings:
			_add_corridor_markings()
		if signs:
			_add_corridor_signs()
			_add_wall_lettering()
		_add_dock_doors()
		_add_beacons()
		_add_cones_and_wet_floor_signs()
	_flush()
	set_process(not _spinners.is_empty() or _crane_bridge != null or _shaft_material != null or not _beacons.is_empty())


func _begin_room(index: int) -> void:
	_ceiling = WarehouseLayout.ceiling_for_room(index)
	_truss_top = _ceiling - 0.12
	_truss_bottom = WarehouseLayout.truss_bottom_for_room(index)


func _process(delta: float) -> void:
	_time += delta
	for entry in _spinners:
		if is_instance_valid(entry[0]):   # (while the interior unloads, parts go before this node does)
			(entry[0] as Node3D).rotation.z += float(entry[1]) * delta
	if is_instance_valid(_crane_bridge) and is_instance_valid(_crane_trolley):
		# The bridge rolls slowly along the runway, the trolley across it; both stop for a moment at each end (smoothstep).
		var u := _ease(fmod(_time / 40.0, 2.0))
		var v := _ease(fmod(_time / 13.0, 2.0))
		_crane_bridge.position.x = lerpf(_crane_range.position.x, _crane_range.end.x, u)
		_crane_trolley.position.z = lerpf(_crane_range.position.y, _crane_range.end.y, v)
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


# ---------------------------------------------------------------------------------------------------------- pipes
## Three coloured pipes (fire sprinkler red, water blue, gas yellow) and a grey cable tray along the long walls, high up, with
## a bracket every 3 m.
func _add_pipes(room: Rect2, index: int) -> void:
	var rise := maxf(0.0, _ceiling - 10.0) * 0.8   # (in the tall rooms the pipes run higher up the wall, above the lamps)
	var along_x := room.size.x >= room.size.y
	var x0 := room.position.x
	var z0 := room.position.y
	var x1 := x0 + room.size.x
	var z1 := z0 + room.size.y
	var inset := 0.42
	if along_x:
		var zn := z0 + inset
		var zs := z1 - inset
		_pipes_red.append(_pipe(Vector3(x0 + 0.3, 7.55 + rise, zn), Vector3(x1 - 0.3, 7.55 + rise, zn), 0.2))
		_pipes_blue.append(_pipe(Vector3(x0 + 0.3, 7.15 + rise, zn), Vector3(x1 - 0.3, 7.15 + rise, zn), 0.15))
		_pipes_yellow.append(_pipe(Vector3(x0 + 0.3, 6.8 + rise, zn), Vector3(x1 - 0.3, 6.8 + rise, zn), 0.12))
		_pipes_grey.append(_pipe(Vector3(x0 + 0.3, 7.4 + rise, zs), Vector3(x1 - 0.3, 7.4 + rise, zs), 0.18))
		_pipes_red.append(_pipe(Vector3(x0 + 0.3, 7.0 + rise, zs), Vector3(x1 - 0.3, 7.0 + rise, zs), 0.1))
		var n := int((x1 - x0) / 3.0)
		for i in n:
			var x := x0 + 1.5 + i * 3.0
			_dark_beams.append(_beam(Vector3(x, 6.65 + rise, zn - 0.05), Vector3(x, 7.75 + rise, zn - 0.05), 0.06))
			_dark_beams.append(_beam(Vector3(x, 6.9 + rise, zs + 0.05), Vector3(x, 7.55 + rise, zs + 0.05), 0.06))
	else:
		var xw := x0 + inset
		var xe := x1 - inset
		_pipes_red.append(_pipe(Vector3(xw, 7.55 + rise, z0 + 0.3), Vector3(xw, 7.55 + rise, z1 - 0.3), 0.2))
		_pipes_blue.append(_pipe(Vector3(xw, 7.15 + rise, z0 + 0.3), Vector3(xw, 7.15 + rise, z1 - 0.3), 0.15))
		_pipes_grey.append(_pipe(Vector3(xe, 7.4 + rise, z0 + 0.3), Vector3(xe, 7.4 + rise, z1 - 0.3), 0.18))
		var n := int((z1 - z0) / 3.0)
		for i in n:
			var z := z0 + 1.5 + i * 3.0
			_dark_beams.append(_beam(Vector3(xw - 0.05, 6.9 + rise, z), Vector3(xw - 0.05, 7.75 + rise, z), 0.06))
			_dark_beams.append(_beam(Vector3(xe + 0.05, 6.9 + rise, z), Vector3(xe + 0.05, 7.55 + rise, z), 0.06))


# ------------------------------------------------------------------------------------------------------- pilasters
## Steel columns against the long walls every ~7 m, each with a yellow/black guard at the foot and a bracket at the top. They
## keep clear of the door gaps (CLEAR).
func _add_pilasters(room: Rect2, index: int) -> void:
	var x0 := room.position.x
	var z0 := room.position.y
	var x1 := x0 + room.size.x
	var z1 := z0 + room.size.y
	var along_x := room.size.x >= room.size.y
	var count := maxi(2, roundi((x1 - x0 if along_x else z1 - z0) / 7.2))
	var clear: Array = CLEAR.get(index, [])
	for side in 2:
		for i in count:
			var t := (i + 0.5) / count
			var p: Vector3
			var gap_axis := "x" if along_x else "z"
			var fixed := 0.0
			if along_x:
				fixed = (z0 + 0.62) if side == 0 else (z1 - 0.62)
				p = Vector3(lerpf(x0, x1, t), 0.0, fixed)
			else:
				fixed = (x0 + 0.62) if side == 0 else (x1 - 0.62)
				p = Vector3(fixed, 0.0, lerpf(z0, z1, t))
			var blocked := false
			for gap in clear:
				var coordinate := p.x if gap[0] == "x" else p.z
				var wall := p.z if gap[0] == "x" else p.x
				if absf(wall - float(gap[1])) < 1.6 and coordinate > float(gap[2]) and coordinate < float(gap[3]):
					blocked = true
			if blocked:
				continue
			# the column (an I-beam: web + two flanges), the guard, a base plate and a top bracket
			_beams.append(_beam(Vector3(p.x, FLOOR_Y, p.z), Vector3(p.x, _truss_bottom, p.z), 0.22 + (_ceiling - 8.5) * 0.02))
			_beams.append(_beam(Vector3(p.x, FLOOR_Y + 0.02, p.z), Vector3(p.x, FLOOR_Y + 0.06, p.z), 0.55))
			_hazard.append(_beam(Vector3(p.x, FLOOR_Y, p.z), Vector3(p.x, FLOOR_Y + 1.3, p.z), 0.4))
			_beams.append(_beam(Vector3(p.x, _truss_bottom - 0.15, p.z), Vector3(p.x, _truss_bottom + 0.05, p.z), 0.45))
			if signs and (i + side) % 2 == 0:
				_add_extinguisher(p, along_x, side == 0)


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
## Big louvred exhaust fans high on the long walls, the blades turning slowly.
func _add_fans(room: Rect2, index: int) -> void:
	var x0 := room.position.x
	var z0 := room.position.y
	var x1 := x0 + room.size.x
	var z1 := z0 + room.size.y
	var along_x := room.size.x >= room.size.y
	if index == 6:
		for x in [30.2, 38.4]:
			_add_fan(Vector3(x, 10.6, z0 + 0.12), 0.0)
		return
	if index == 1:
		# the corridor: on the south wall, between the dock windows (the north wall carries the big slogan)
		for x in [18.0, 35.2, 49.8]:
			_add_fan(Vector3(x, 5.4, z1 - 0.12), PI)
		return
	var count := 2 if room.size.x < 30.0 else 3
	for i in count:
		var t := (i + 0.5) / count
		var side := (i + index) % 2
		var at: Vector3
		var yaw := 0.0
		if along_x:
			var x := lerpf(x0, x1, t) + (3.2 if index == 1 else 0.0)
			if side == 0:
				at = Vector3(x, 5.4, z0 + 0.12)
				yaw = 0.0
			else:
				at = Vector3(x, 5.4, z1 - 0.12)
				yaw = PI
		else:
			var z := lerpf(z0, z1, t)
			if side == 0:
				at = Vector3(x0 + 0.12, 5.4, z)
				yaw = PI * 0.5
			else:
				at = Vector3(x1 - 0.12, 5.4, z)
				yaw = -PI * 0.5
		_add_fan(at, yaw)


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


# ---------------------------------------------------------------------------------------------------------- crane
## An overhead gantry crane: two runway beams along the long walls on top of the pilasters, a yellow bridge that rolls along them,
## a trolley that crosses the bridge and a hook block on a chain.
func _add_crane(room: Rect2) -> void:
	var x0 := room.position.x + 1.0
	var x1 := room.position.x + room.size.x - 1.0
	var z_a := room.position.y + 0.5
	var z_b := room.position.y + room.size.y - 0.5
	var y := 6.35
	_dark_beams.append(_beam(Vector3(x0, y, z_a), Vector3(x1, y, z_a), 0.38))
	_dark_beams.append(_beam(Vector3(x0, y, z_b), Vector3(x1, y, z_b), 0.38))
	# yellow edge stripes on the runway beams
	_yellow.append(_beam(Vector3(x0, y - 0.2, z_a), Vector3(x1, y - 0.2, z_a), 0.06))
	_yellow.append(_beam(Vector3(x0, y - 0.2, z_b), Vector3(x1, y - 0.2, z_b), 0.06))
	_crane_bridge = Node3D.new()
	_crane_bridge.position = Vector3(x0 + 3.0, y - 0.42, 0.0)
	add_child(_crane_bridge)
	# girder (two), end trucks, trolley, chain, hook block
	for dx in [-0.5, 0.5]:
		_add_part(_crane_bridge, Vector3(dx, 0.0, (z_a + z_b) * 0.5), Vector3(0.18, 0.5, z_b - z_a), "yellow")
	for z in [z_a, z_b]:
		_add_part(_crane_bridge, Vector3(0.0, 0.18, z), Vector3(1.4, 0.45, 0.8), "yellow")
		_add_part(_crane_bridge, Vector3(0.0, 0.5, z), Vector3(0.9, 0.2, 0.5), "dark_steel")
	_crane_trolley = Node3D.new()
	_crane_trolley.position = Vector3(0.0, -0.1, (z_a + z_b) * 0.5)
	_crane_bridge.add_child(_crane_trolley)
	_add_part(_crane_trolley, Vector3(0, -0.34, 0), Vector3(1.5, 0.45, 0.9), "dark_steel")
	_add_part(_crane_trolley, Vector3(0, -0.6, 0), Vector3(0.5, 0.25, 0.5), "yellow")
	var chain := MeshInstance3D.new()
	chain.mesh = _cylinder_mesh()
	chain.material_override = _mat("dark_steel")
	chain.scale = Vector3(0.05, 2.0, 0.05)
	chain.position = Vector3(0, -1.65, 0)
	_crane_trolley.add_child(chain)
	_add_part(_crane_trolley, Vector3(0, -2.8, 0), Vector3(0.38, 0.5, 0.3), "yellow")
	var hook := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.1
	ring.outer_radius = 0.17
	hook.mesh = ring
	hook.material_override = _mat("dark_steel")
	hook.position = Vector3(0, -3.15, 0)
	hook.rotation.x = PI * 0.5
	_crane_trolley.add_child(hook)
	_crane_range = Rect2(Vector2(x0 + 3.0, z_a + 1.2), Vector2(x1 - x0 - 6.0, z_b - z_a - 2.4))
	_crane_bridge.position.z = 0.0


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
	var count := maxi(1, roundi(room.size.x / 11.0))
	var rows := 1 if room.size.y < 16.0 else 2
	for i in count:
		for j in rows:
			var cx := room.position.x + (i + 0.5) * room.size.x / count + 1.4
			var cz := room.position.y + (j + 0.5) * room.size.y / rows
			if index == 1:
				cz = room.position.y + room.size.y * 0.5 + 3.4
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
## Rust streaks under the pipes, the fans and the windows, grease splatters near the robot and the forklift, a little litter at the
## walls. (No cracks: the concrete-crack decal does not belong on marble or corrugated iron; and nothing gory.) (Wall faces: north z = -4.73 (normal +z), south z = 9.85 (normal -z), east x = 53.35.)
func _add_corridor_decals() -> void:
	var north := Vector3(0, 0, 1)
	var south := Vector3(0, 0, -1)
	var east := Vector3(-1, 0, 0)
	for x in [22.5, 31.0, 40.0]:
		_wall_decal("leakage_soft.png", Vector3(x, 5.0, -4.73), north, Vector2(2.2, 3.4), 0.55)
	_wall_decal("leakage_soft.png", Vector3(18.0, 3.3, 9.85), south, Vector2(2.4, 3.6), 0.6)     # under the first fan
	_wall_decal("leakage_soft.png", Vector3(49.8, 3.3, 9.85), south, Vector2(2.4, 3.6), 0.6)     # under the last fan
	_wall_decal("leakage_soft.png", Vector3(53.35, 4.6, 1.0), east, Vector2(2.2, 3.4), 0.5)
	# grease around the robot, the forklift and the belt's end
	_floor_decal("splatter.png", Vector3(24.8, 0, 8.2), Vector2(2.4, 1.8), 0.3, 0.32)
	_floor_decal("splatter.png", Vector3(49.0, 0, 7.4), Vector2(2.0, 1.5), 1.4, 0.3)
	_floor_decal("industrial_leak_soft.png", Vector3(36.0, 0, 8.4), Vector2(2.8, 2.8), 0.6, 0.5)
	_floor_decal("industrial_leak_soft.png", Vector3(16.0, 0, 8.0), Vector2(2.4, 2.4), 2.2, 0.45)
	# litter behind the barrels and in the corners
	_litter(Vector3(53.35, 0, 5.8), east, 3.2)
	_litter(Vector3(30.0, 0, 9.85), south, 3.6)
	_litter(Vector3(12.0, 0, -4.73), north, 3.0)


func _add_stock_decals() -> void:
	var north := Vector3(0, 0, 1)
	_wall_decal("leakage_soft.png", Vector3(28.0, 4.6, -80.55), north, Vector2(2.2, 3.4), 0.6)
	_wall_decal("leakage_soft.png", Vector3(41.0, 4.6, -80.55), north, Vector2(2.2, 3.4), 0.55)
	_litter(Vector3(34.0, 0, -80.55), north, 5.0)
	_litter(Vector3(24.0, 0, -80.55), north, 3.0)
	_litter(Vector3(44.5, 0, -80.55), north, 3.0)


## Steel diamond plates (the dock levelers) in front of the dock doors.
func _add_dock_plates() -> void:
	for x in [32.0, 38.9, 46.2]:
		var plate := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(3.3, 0.03, 1.3)
		plate.mesh = mesh
		plate.material_override = _mat("diamond_plate")
		plate.position = Vector3(x, FLOOR_Y + 0.015, 9.15)
		add_child(plate)
		_add_part(self, Vector3(x, FLOOR_Y + 0.035, 8.48), Vector3(3.36, 0.04, 0.06), "yellow")


# ------------------------------------------------------------------------------------------------------- markings
## Yellow lane lines, hazard hatches in front of the doors and the loading gap, an outline around the robot and pallet, floor text.
func _add_corridor_markings() -> void:
	# lane line along the north wall (a pedestrian lane in front of the doors and the desk)
	_lines.append(_flat(Vector3(32.0, 0, -3.35), Vector2(41.5, 0.12)))
	# outline of the robot / pallet / loading gap area (WORK_FLOOR_BLOCKED: Rect2(22.6, 5.8, 6.0, 4.2))
	var outline := Rect2(22.2, 5.3, 6.9, 4.5)
	_lines.append(_flat(Vector3(outline.position.x + outline.size.x * 0.5, 0, outline.position.y), Vector2(outline.size.x, 0.12)))
	_lines.append(_flat(Vector3(outline.position.x, 0, outline.position.y + outline.size.y * 0.5), Vector2(0.12, outline.size.y)))
	_lines.append(_flat(Vector3(outline.end.x, 0, outline.position.y + outline.size.y * 0.5), Vector2(0.12, outline.size.y)))
	# the belt: a lane line along its north side
	_lines.append(_flat(Vector3(18.3, 0, 7.4), Vector2(9.0, 0.1)))
	# a long forklift lane down the east end
	_lines.append(_flat(Vector3(46.5, 0, 4.2), Vector2(0.12, 11.0)))
	_lines.append(_flat(Vector3(41.0, 0, 4.2), Vector2(0.12, 11.0)))
	# hazard hatches in front of the two doors in the north wall, the loading gap and the warehouse door
	_hatch(Vector3(16.8, 0, -3.3), Vector2(3.4, 1.0))
	_hatch(Vector3(45.8, 0, -3.3), Vector2(3.4, 1.0))
	_hatch(Vector3(26.25, 0, 9.4), Vector2(6.5, 0.9))
	_hatch(Vector3(11.1, 0, 7.0), Vector2(1.0, 3.2))
	# text on the floor
	_floor_text("LOADING", Vector3(26.25, 0, 3.6), PI, 1.0)
	_floor_text("MIND THE FORKLIFT", Vector3(44.0, 0, 7.0), PI * 0.5, 0.6)
	_floor_text("DOCK 1", Vector3(26.25, 0, 8.3), PI, 0.5)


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
func _add_corridor_signs() -> void:
	# a big company banner at the west end and a safety board
	_board("THE COMPANY\nYOU ARE THE COMPANY", Vector3(11.0, 6.0, 7.4), Vector2(6.0, 1.6), PI * 0.5, "blue_sign", Color(1, 1, 1), 72)
	_board("SAFETY FIRST\n(PRODUCTIVITY SECOND)", Vector3(52.9, 5.0, 3.2), Vector2(5.2, 1.4), -PI * 0.5, "red_sign", Color(1, 1, 1), 64)
	_board("DAYS WITHOUT AN ACCIDENT:  0", Vector3(52.9, 3.2, -0.2), Vector2(4.2, 0.9), -PI * 0.5, "white_panel", Color(0.1, 0.1, 0.1), 56)
	_board("HARD HATS ARE NOT\nREQUIRED. NEITHER IS REST.", Vector3(26.25, 5.6, 9.78), Vector2(5.0, 1.0), PI, "yellow", Color(0.05, 0.05, 0.05), 56)
	# green EXIT signs above the doors in the north wall
	_exit_sign(Vector3(16.8, 3.55, -4.64), 0.0)
	_exit_sign(Vector3(45.8, 3.55, -4.64), 0.0)


func _exit_sign(at: Vector3, yaw: float) -> void:
	_board("EXIT", at, Vector2(0.9, 0.35), yaw, "green_sign", Color(1, 1, 1), 64)


# --------------------------------------------------------------------------------------------------- dock doors etc.
## Three roll-up dock doors in the south wall (decoration: the real gap is the loading line at x 23..29.5): ribbed steel
## shutter, yellow frame, rubber bumpers, a traffic light and a number plate; above each a window that shows daylight.
func _add_dock_doors() -> void:
	_ensure_daylight_materials()
	var z := 9.84
	var number := 2
	for x in [32.0, 38.9, 46.2]:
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
		number += 1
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


## Orange warning beacons at both sides of the loading gap and over the robot; they pulse.
func _add_beacons() -> void:
	var spots := [Vector3(22.55, 4.3, 9.78), Vector3(29.95, 4.3, 9.78), Vector3(24.0, 6.0, 6.2)]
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
	for at in [Vector3(22.0, 0, 5.1), Vector3(29.4, 0, 5.1), Vector3(22.0, 0, 9.6), Vector3(29.4, 0, 9.6), Vector3(14.6, 0, -3.0), Vector3(19.2, 0, -3.0), Vector3(43.6, 0, -3.0), Vector3(48.0, 0, -3.0)]:
		_cones.append(Transform3D(Basis(), Vector3(at.x, FLOOR_Y + 0.35, at.z)))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.025
	cone.bottom_radius = 0.17
	cone.height = 0.7
	cone.radial_segments = 12
	cone.rings = 1
	_multi(cone, _mat("cone"), _cones)
	for at in [Vector3(37.5, 0, 2.2), Vector3(15.5, 0, 6.2)]:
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
	north.position = Vector3(31.25, 5.8, -4.7)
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


## Lockers along the north wall, two vending machines, benches along the west wall, sad plants, a notice board, a welcome mat
## and the company's banners. (Hall: x -10..10, z -14..10; the main door is the gap x -2..2 in the south wall, the way on to the
## warehouse floor the gap at x = 10, z 5.5..8.5.)
func _add_hall_props() -> void:
	var wall_z := -13.82
	# lockers x -9.4 .. -3.4, 12 of them
	for i in 12:
		var x := -9.4 + i * 0.5
		_add_part(self, Vector3(x, 0.1 + 0.95, wall_z + 0.25), Vector3(0.48, 1.9, 0.46), "locker")
		_dark_beams.append(_beam(Vector3(x, 1.5, wall_z + 0.49), Vector3(x, 1.7, wall_z + 0.49), 0.22))
		_dark_beams.append(_beam(Vector3(x, 1.18, wall_z + 0.49), Vector3(x, 1.38, wall_z + 0.49), 0.22))
		_dark_beams.append(_beam(Vector3(x + 0.15, 0.95, wall_z + 0.5), Vector3(x + 0.15, 1.05, wall_z + 0.5), 0.04))
	_add_part(self, Vector3(-6.4, 2.08, wall_z + 0.25), Vector3(6.0, 0.06, 0.48), "dark_steel")
	_solid(Vector3(-6.4, 1.05, wall_z + 0.25), Vector3(6.0, 1.9, 0.5))
	_board("STAFF LOCKERS   (CONTENTS ARE COMPANY PROPERTY)", Vector3(-6.4, 2.55, wall_z + 0.04), Vector2(5.8, 0.4), 0.0, "yellow", Color(0.05, 0.05, 0.05), 48)
	# vending machines
	var machines := [[1.8, "vend_red", "SODA"], [3.1, "vend_blue", "SNACKS"]]
	for entry in machines:
		var x: float = entry[0]
		_add_part(self, Vector3(x, 1.05, wall_z + 0.5), Vector3(1.05, 1.9, 0.9), entry[1])
		_add_part(self, Vector3(x, 1.25, wall_z + 0.96), Vector3(0.75, 1.1, 0.03), "vend_glow")
		_add_part(self, Vector3(x, 0.4, wall_z + 0.96), Vector3(0.75, 0.2, 0.03), "black")
		var label := Label3D.new()
		label.text = entry[2]
		label.font_size = 48
		label.pixel_size = 0.004
		label.modulate = Color(1, 1, 1)
		label.outline_size = 0
		label.position = Vector3(x, 1.88, wall_z + 0.97)
		add_child(label)
		_solid(Vector3(x, 1.05, wall_z + 0.5), Vector3(1.05, 1.9, 0.9))
	# notice board
	_add_part(self, Vector3(6.6, 1.9, wall_z + 0.08), Vector3(3.0, 1.4, 0.06), "dark_steel")
	_add_part(self, Vector3(6.6, 1.9, wall_z + 0.12), Vector3(2.88, 1.28, 0.04), "cork")
	var notes := [[-1.0, 0.3, "ALL\nMEMOS ARE\nMANDATORY"], [0.0, -0.2, "LOST:\nONE (1)\nSPIRIT"], [0.95, 0.25, "BREAKS\nARE A\nMYTH"]]
	for note in notes:
		var sheet := MeshInstance3D.new()
		var sheet_mesh := BoxMesh.new()
		sheet_mesh.size = Vector3(0.7, 0.55, 0.01)
		sheet.mesh = sheet_mesh
		sheet.material_override = _mat("white_panel")
		sheet.position = Vector3(6.6 + float(note[0]), 1.9 + float(note[1]) * 0.8, wall_z + 0.16)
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
	# big banners
	_board("THE COMPANY LOVES YOU.   YOU OWE THE COMPANY.", Vector3(0.0, 5.7, wall_z + 0.04), Vector2(15.0, 1.5), 0.0, "blue_sign", Color(1, 1, 1), 80)
	_board("WELCOME TO WORK.   PLEASE ENJOY YOUR OBLIGATIONS.", Vector3(0.0, 5.7, 9.79), Vector2(12.0, 1.3), PI, "red_sign", Color(1, 1, 1), 72)
	# benches along the west wall
	for z in [-9.0, -5.0]:
		_add_part(self, Vector3(-9.35, 0.5, z), Vector3(0.5, 0.08, 2.2), "wood")
		_add_part(self, Vector3(-9.62, 0.8, z), Vector3(0.08, 0.55, 2.2), "wood")
		for dz in [-0.9, 0.9]:
			_add_part(self, Vector3(-9.35, 0.3, z + dz), Vector3(0.4, 0.4, 0.08), "dark_steel")
		_solid(Vector3(-9.4, 0.5, z), Vector3(0.6, 1.0, 2.2))
	# sad potted plants
	for at in [Vector3(-9.2, 0, 8.6), Vector3(9.2, 0, -12.8), Vector3(9.2, 0, 1.0), Vector3(-1.0, 0, -12.9), Vector3(4.6, 0, -12.9)]:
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
	_flat_mat(Vector3(8.6, 0, 7.0), Vector2(1.6, 3.2))
	_floor_text("WELCOME", Vector3(0.0, 0, 8.7), PI, 0.7)
	_hatch(Vector3(9.6, 0, 7.0), Vector2(0.9, 3.4))


func _flat_mat(center: Vector3, size: Vector2) -> void:
	var mat := MeshInstance3D.new()
	mat.mesh = _box_mesh()
	mat.material_override = _mat("mat")
	mat.scale = Vector3(size.x, 0.02, size.y)
	mat.position = Vector3(center.x, FLOOR_Y + 0.011, center.z)
	add_child(mat)


# ------------------------------------------------------------------------------------------------------ extra stock room
const RACK_BEAMS: Array[float] = [0.25, 1.95, 3.65, 5.35, 7.05]
const RACK_HEIGHT := 8.75
const RACK_DEPTH := 1.1
## The x of the middle of each double-row rack island in the extra stock room.
const ISLAND_X: Array[float] = [29.25, 34.4, 39.55]


## Tall pallet racking (blue uprights, orange beams) along both long walls and the back wall of the extra stock room, every
## pallet position loaded with cardboard boxes (a few left empty), a forklift to serve it, a pallet jack and some pallets on the floor.
func _add_stock_racks() -> void:
	# along the long walls (the north parts, then a shorter piece at the south end) and the back wall
	_add_rack(Vector3(24.65, 0.0, -77.6), true, 17.4, 6, 11)
	_add_rack(Vector3(44.15, 0.0, -77.6), true, 17.4, 6, 12)
	_add_rack(Vector3(24.65, 0.0, -58.8), true, 6.0, 2, 14)
	_add_rack(Vector3(44.15, 0.0, -58.8), true, 6.0, 2, 15)
	_add_rack(Vector3(27.4, 0.0, -79.7), false, 14.2, 5, 13)
	# three double-row islands in the middle (aisles of about 3 m for the forklift), cut by a cross aisle at z -69 .. -62
	var rack_seed := 20
	for x in ISLAND_X:
		for row in [-0.55, 0.55]:
			_add_rack(Vector3(x + row, 0.0, -78.8), true, 9.6, 4, rack_seed)
			_add_rack(Vector3(x + row, 0.0, -61.8), true, 7.6, 3, rack_seed + 50)
			rack_seed += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for at in [Vector2(34.4, -67.6), Vector2(39.6, -62.6), Vector2(42.4, -68.0), Vector2(30.4, -62.8)]:
		_add_pallet_load(at, FLOOR_Y, true, rng, 3)
		_solid(Vector3(at.x, 0.75, at.y), Vector3(1.0, 1.3, 1.2))
	_add_pallet_jack(Vector3(29.4, FLOOR_Y, -66.2), 1.2)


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
