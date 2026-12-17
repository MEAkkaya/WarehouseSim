class_name Atm
extends Interactable
## The bank's cash machine, in the wall outside. For now it only shows, on its own screen, what you have (the money in
## this game lives in the bank account) and what the rent costs. Front = +z.

@export var size: Vector3 = Vector3(0.7, 1.9, 0.6)
## How long the figures stay on the screen, in seconds.
@export var screen_seconds: float = 6.0

var _screen: Label3D
var _screen_left: float = 0.0


func _ready() -> void:
	ApartmentKit.body_shape(self, size)
	PropModel.add(self, "atm")
	SignModel.add(self, "atm", Vector3(0.0, size.y + 0.13, size.z / 2.0 - 0.02))
	_screen = Label3D.new()
	_screen.pixel_size = 0.0008
	_screen.font_size = 52
	_screen.outline_size = 0
	_screen.modulate = Color(0.02, 0.1, 0.14)
	_screen.position = Vector3(0.0, 1.45, size.z / 2.0 + 0.028)
	_screen.visible = false
	add_child(_screen)
	set_process(false)


func get_prompt(_who: Node) -> String:
	return "Use the ATM"


func interact(who: Node) -> void:
	_screen.text = "BALANCE\n$%d\n\nRENT $%d\nDUE MONDAY" % [GameState.bank, Career.RENT_PER_WEEK]
	_screen.visible = true
	Stats.add(&"atm_uses")
	_screen_left = screen_seconds
	set_process(true)
	Cues.at(self, &"ready", -4.0, 1.3)
	super(who)


func _process(delta: float) -> void:
	_screen_left -= delta
	if _screen_left <= 0.0:
		_screen.visible = false
		set_process(false)
