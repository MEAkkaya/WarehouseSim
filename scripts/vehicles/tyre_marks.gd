class_name TyreMarks
extends Node3D
## The black marks a sliding car leaves on the ground: soft dark strokes laid down as Decals (they paint onto whatever
## ground is under them, kerbs and slopes included). A ring of POOL decals is reused: the oldest mark is recycled first, and
## every mark fades out over its last FADE_SECONDS. One TyreMarks node per scene, found or created with `TyreMarks.fetch`.

const POOL := 180
const LIFETIME := 45.0
const FADE_SECONDS := 10.0
const CHECK_SECONDS := 0.5

static var _texture: ImageTexture = null

var _decals: Array[Decal] = []
var _born: PackedFloat32Array = PackedFloat32Array()
var _next: int = 0
var _clock: float = 0.0
var _timer: float = 0.0


static func fetch(from: Node) -> TyreMarks:
	var scene := from.get_tree().current_scene
	var found := scene.get_node_or_null("TyreMarks") as TyreMarks
	if found == null:
		found = TyreMarks.new()
		found.name = "TyreMarks"
		scene.add_child(found)
	return found


## Wipes every mark (and frees the decals).
static func clear_all(from: Node) -> void:
	var scene := from.get_tree().current_scene
	var found := scene.get_node_or_null("TyreMarks") as TyreMarks
	if found != null:
		found.queue_free()


## One stroke: `at` on the ground, along `heading` (a flat direction), `length` metres long. `strength` 0..1 is how black.
func stamp(at: Vector3, heading: Vector3, width: float, length: float, strength: float) -> void:
	if heading.length() < 0.01:
		return
	var decal: Decal
	if _decals.size() < POOL:
		decal = Decal.new()
		decal.texture_albedo = _stroke()
		decal.upper_fade = 0.4
		decal.lower_fade = 0.4
		add_child(decal)
		_decals.append(decal)
		_born.append(0.0)
		_next = _decals.size() % POOL
		decal = _decals[_decals.size() - 1]
		_born[_decals.size() - 1] = _clock
	else:
		decal = _decals[_next]
		_born[_next] = _clock
		_next = (_next + 1) % POOL
	decal.size = Vector3(width, 0.6, length)
	decal.global_transform = Transform3D(Basis.looking_at(heading.normalized(), Vector3.UP), at + Vector3.UP * 0.02)
	decal.modulate = Color(1.0, 1.0, 1.0, clampf(strength, 0.1, 1.0))
	decal.visible = true


func _process(delta: float) -> void:
	_clock += delta
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = CHECK_SECONDS
	for i in _decals.size():
		var age := _clock - _born[i]
		if age > LIFETIME:
			_decals[i].visible = false
		elif age > LIFETIME - FADE_SECONDS and _decals[i].visible:
			var fade := (LIFETIME - age) / FADE_SECONDS
			var colour := _decals[i].modulate
			colour.a = minf(colour.a, fade)
			_decals[i].modulate = colour


## A soft black stroke: dark in the middle, feathered at the sides and at both ends, a little streaky.
static func _stroke() -> ImageTexture:
	if _texture == null:
		var width := 16
		var length := 64
		var image := Image.create(width, length, false, Image.FORMAT_RGBA8)
		for y in length:
			var along := sin(PI * (float(y) + 0.5) / float(length))
			for x in width:
				var across := 1.0 - absf((float(x) + 0.5) / float(width) * 2.0 - 1.0)
				var streak := 0.85 + 0.15 * sin(float(y) * 1.7 + float(x) * 2.3)
				var alpha := clampf(smoothstep(0.0, 0.5, across) * smoothstep(0.0, 0.45, along) * streak * 0.8, 0.0, 1.0)
				image.set_pixel(x, y, Color(0.03, 0.03, 0.03, alpha))
		_texture = ImageTexture.create_from_image(image)
	return _texture
