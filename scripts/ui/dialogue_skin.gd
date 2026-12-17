class_name DialogueSkin
extends Resource
## How a dialogue bubble looks. `DialogueSkin.get_skin(&"standard")` gives one by name: the built-in ones are
##   standard : the cream bubble (slightly wobbly and lopsided, never a perfect rectangle) with the blue name tag and a bobbing blue arrow
##   red      : a dark bubble with a jagged, boiling red outline and lightning (for threats)
##   glitch   : a dark, flickering bubble with scan lines, glitch bars and a hooded silhouette (for the unknown)
## To make another one without touching code: save a DialogueSkin resource as res://data/dialogue_skins/<name>.tres
## (the inspector shows every field below) and use that name; a file wins over a built-in of the same name.
## The drawing and the animation are in BubbleArt, the use is in DialogueBox (`begin(..., skin_id)` or `set_skin`).

enum Shape { ROUNDED, WOBBLY, JAGGED, GLITCH }
enum Sparks { NONE, STROKES, LIGHTNING }

const FOLDER := "res://data/dialogue_skins/"

@export var id: StringName = &"standard"
@export var shape: Shape = Shape.WOBBLY
@export var sparks: Sparks = Sparks.NONE
## A hooded silhouette on the left (the text moves over to make room).
@export var portrait: bool = false
@export_group("Bubble")
@export var fill: Color = Color(0.97, 0.94, 0.85, 0.97)
@export var outline: Color = Color(0.24, 0.26, 0.36)
@export var outline_width: float = 3.0
## Sparks and the arrow.
@export var accent: Color = Color(0.36, 0.5, 0.86)
@export var spark_color: Color = Color(1.0, 0.78, 0.2)
@export_group("Text")
@export var text_color: Color = Color(0.2, 0.2, 0.28)
@export var hint_color: Color = Color(0.5, 0.5, 0.58)
@export_group("Name tag")
@export var tag_fill: Color = Color(0.36, 0.5, 0.86)
@export var tag_outline: Color = Color(0.2, 0.26, 0.5)
@export var tag_text: Color = Color.WHITE
@export var tag_tilt_degrees: float = -2.0
@export_group("Answers")
@export var answer_fill: Color = Color(0.9, 0.88, 0.8)
@export var answer_hover: Color = Color(0.8, 0.87, 1.0)
@export var answer_pressed: Color = Color(0.65, 0.77, 0.98)
@export var answer_text: Color = Color(0.2, 0.2, 0.28)
@export var answer_hover_text: Color = Color(0.15, 0.25, 0.6)

var _box: StyleBoxFlat = null


## The skin called `skin_id` (a file in data/dialogue_skins first, then the built-in ones; unknown = standard).
static func get_skin(skin_id: StringName) -> DialogueSkin:
	var path := "%s%s.tres" % [FOLDER, skin_id]
	if ResourceLoader.exists(path):
		var loaded := load(path) as DialogueSkin
		if loaded != null:
			return loaded
	var skin := DialogueSkin.new()
	skin.id = skin_id
	match skin_id:
		&"red":
			skin.shape = Shape.JAGGED
			skin.sparks = Sparks.LIGHTNING
			skin.fill = Color(0.1, 0.05, 0.07, 0.97)
			skin.outline = Color(0.88, 0.27, 0.27)
			skin.accent = Color(1.0, 0.35, 0.35)
			skin.spark_color = Color(0.92, 0.22, 0.22)
			skin.text_color = Color(1.0, 0.58, 0.58)
			skin.hint_color = Color(0.7, 0.32, 0.32)
			skin.tag_fill = Color(0.3, 0.06, 0.08)
			skin.tag_outline = Color(0.88, 0.27, 0.27)
			skin.tag_text = Color(1.0, 0.45, 0.45)
			skin.tag_tilt_degrees = -3.0
			skin.answer_fill = Color(0.2, 0.07, 0.09)
			skin.answer_hover = Color(0.42, 0.1, 0.12)
			skin.answer_pressed = Color(0.58, 0.12, 0.14)
			skin.answer_text = Color(1.0, 0.62, 0.62)
			skin.answer_hover_text = Color(1.0, 0.88, 0.88)
		&"glitch":
			skin.shape = Shape.GLITCH
			skin.portrait = true
			skin.fill = Color(0.1, 0.07, 0.15, 0.96)
			skin.outline = Color(0.86, 0.66, 0.96)
			skin.outline_width = 2.0
			skin.accent = Color(1.0, 0.85, 0.95)
			skin.text_color = Color(1.0, 0.78, 0.92)
			skin.hint_color = Color(0.6, 0.5, 0.72)
			skin.tag_fill = Color(0.03, 0.02, 0.05)
			skin.tag_outline = Color(0.9, 0.85, 1.0)
			skin.tag_text = Color.WHITE
			skin.tag_tilt_degrees = 0.0
			skin.answer_fill = Color(0.18, 0.12, 0.26)
			skin.answer_hover = Color(0.3, 0.2, 0.42)
			skin.answer_pressed = Color(0.42, 0.26, 0.58)
			skin.answer_text = Color(1.0, 0.8, 0.93)
			skin.answer_hover_text = Color.WHITE
		_:
			skin.id = &"standard"
	return skin


## The rounded bubble's box (drawn by BubbleArt for the ROUNDED shape: a plain, symmetric rounded rectangle).
func get_box() -> StyleBoxFlat:
	if _box == null:
		_box = StyleBoxFlat.new()
		_box.bg_color = fill
		_box.set_corner_radius_all(26)
		_box.set_border_width_all(int(outline_width))
		_box.border_color = outline
		_box.shadow_color = Color(0, 0, 0, 0.3)
		_box.shadow_size = 8
		_box.shadow_offset = Vector2(0, 4)
		_box.anti_aliasing = true
	return _box
