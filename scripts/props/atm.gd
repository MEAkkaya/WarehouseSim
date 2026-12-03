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
	ApartmentKit.body_box(self, size, Color(0.28, 0.3, 0.34))
	# the screen and the keypad
	ApartmentKit.box(self, Vector3(0.0, 1.45, size.z / 2.0 + 0.01), Vector3(0.42, 0.3, 0.03), Color(0.2, 0.75, 0.85), false, 1.4)
	ApartmentKit.box(self, Vector3(0.0, 1.05, size.z / 2.0 + 0.01), Vector3(0.36, 0.2, 0.03), Color(0.7, 0.7, 0.72), false)
	ApartmentKit.box(self, Vector3(0.0, 0.8, size.z / 2.0 + 0.05), Vector3(0.3, 0.05, 0.12), Color(0.1, 0.1, 0.1), false)   # the cash slot
	ApartmentKit.label(self, "ATM", Vector3(0.0, size.y + 0.12, size.z / 2.0 + 0.01), 0.005, Color.WHITE)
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
	_screen_left = screen_seconds
	set_process(true)
	Cues.at(self, &"ready", -4.0, 1.3)
	super(who)


func _process(delta: float) -> void:
	_screen_left -= delta
	if _screen_left <= 0.0:
		_screen.visible = false
		set_process(false)
