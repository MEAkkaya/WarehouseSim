class_name PaperLabel
extends Label3D
## Text on a small tag (a shelf number, a price, a name). A normal Label3D floats in the air and (with billboard on)
## turns to face you; this one never turns: it is a real tag (a Blender model, stretched to the text) with the text
## printed on it, so it can be stuck on a wall or a person, tied to a post or hung from the ceiling by two strings.
## Names of places are not written with this: they have their own sign models (see SignModel).
##
## Use it like a Label3D (`PaperLabel.new()`, or give an existing Label3D node this script),
## after changing `text` at run time call `fit_paper()` so the tag grows or shrinks with it.
##
## The text colour (`modulate`) is used as the ink colour, made light enough to read on the dark tag.

## Past this distance the tag loses its shaped ends (they are too small to see).
const END_RANGE := 22.0

## Also print the text on the back of the tag (for signs you walk around).
@export var two_sided: bool = false
## > 0: the tag hangs from two strings this long (they go up from its top corners).
@export var hang_length: float = 0.0
## The floor height (in the parent's space) to which a post is drawn under the tag.
## NaN = no post. Posts are for signs that would otherwise float in the air.
@export var post_to_y: float = NAN

static var _meshes: Dictionary = {}

var _tag: Node3D = null
var _middle: MeshInstance3D = null
var _ends: Array[MeshInstance3D] = []
var _back: Label3D = null
var _extras: Array[Node3D] = []


func _ready() -> void:
	billboard = BaseMaterial3D.BILLBOARD_DISABLED
	outline_size = 0
	fit_paper()


## Changes the text and refits the tag.
func set_paper_text(new_text: String) -> void:
	text = new_text
	fit_paper()


## Makes the tag the right size for the current text (call it after changing `text`).
func fit_paper() -> void:
	modulate = _ink(modulate)
	var font := ThemeDB.fallback_font
	var size := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size) * pixel_size
	var pad := 0.035 + 0.25 * pixel_size * font_size * 0.2
	var width := size.x + pad * 2.0
	var height := size.y + pad * 1.4
	if _tag == null:
		_tag = Node3D.new()
		add_child(_tag, false, Node.INTERNAL_MODE_FRONT)
		_middle = _piece("tag_mid", _tag)
		for side in 2:
			var end := _piece("tag_end", _tag)
			end.visibility_range_end = END_RANGE
			_ends.append(end)
	# The tag is just behind the text; the model is 1 x 1 x 1 (the ends are 1 high).
	_tag.visible = not text.is_empty()
	var middle_width := maxf(width - height * 0.5, 0.01)
	_tag.position = Vector3(0.0, 0.0, -0.0055)
	_middle.scale = Vector3(middle_width, height, 0.004)
	for side in 2:
		var end := _ends[side]
		end.scale = Vector3(height, height, 0.004)
		end.rotation.z = 0.0 if side == 0 else PI
		end.position = Vector3((-0.5 if side == 0 else 0.5) * middle_width, 0.0, 0.0)
	for extra in _extras:
		extra.queue_free()
	_extras.clear()
	if hang_length > 0.0:
		for side in [-1.0, 1.0]:
			_add_post(Vector3(side * (middle_width / 2.0), height / 2.0 + hang_length, -0.0035), hang_length, 0.2)
	if not is_nan(post_to_y):
		var length := position.y - height / 2.0 - post_to_y
		if length > 0.05:
			_add_post(Vector3(0.0, -height / 2.0, -0.022), length, 0.8)
	if two_sided:
		if _back == null:
			_back = Label3D.new()
			add_child(_back, false, Node.INTERNAL_MODE_FRONT)
		_back.rotation = Vector3(0.0, PI, 0.0)
		_back.position = Vector3(0.0, 0.0, -0.0075)
		_back.text = text
		_back.font_size = font_size
		_back.pixel_size = pixel_size
		_back.outline_size = 0
		_back.modulate = modulate
		_back.horizontal_alignment = horizontal_alignment


func _piece(slug: String, parent: Node3D) -> MeshInstance3D:
	if not _meshes.has(slug):
		var scene := (load(SignModel.DIR + slug + ".glb") as PackedScene).instantiate()
		var found := scene.find_children("*", "MeshInstance3D", true, false)
		_meshes[slug] = (found[0] as MeshInstance3D).mesh
		scene.free()
	var node := MeshInstance3D.new()
	node.mesh = _meshes[slug]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node, false, Node.INTERNAL_MODE_FRONT)
	return node


## A post (or string) `length` long hanging down from `top`.
func _add_post(top: Vector3, length: float, thickness: float) -> void:
	var post := _piece("sign_post", self)
	post.position = top
	post.scale = Vector3(thickness, length, thickness)
	_extras.append(post)


## Ink: the given colour, lightened until it can be read on the dark tag (dark grey becomes cream).
static func _ink(color: Color) -> Color:
	if color.v > 0.8 and color.s < 0.55:
		return color
	return Color.from_hsv(color.h, minf(color.s, 0.3), 0.97)


## A paper label made in code: `PaperLabel.make(parent, "TEXT", position, 0.01)`.
static func make(parent: Node, label_text: String, at: Vector3, label_pixel_size: float = 0.01,
		ink: Color = Color.WHITE, double_sided: bool = false, font: int = 56) -> PaperLabel:
	var label := PaperLabel.new()
	label.text = label_text
	label.pixel_size = label_pixel_size
	label.font_size = font
	label.modulate = ink
	label.two_sided = double_sided
	label.position = at
	parent.add_child(label)
	return label
