class_name VerdictLamp
extends Node3D
## The signal tower at the end of the conveyor belt (scenes/props/verdict_lamp.tscn, placed under LoadingYard in
## world.tscn): when a box is checked it lights GREEN with a ding (right) or RED with a buzzer (wrong). Every lamp in
## the "verdict_lamps" group shows the same verdict, so you can put more of them where you like.

@export var lit_seconds: float = 3.5

@onready var _green: MeshInstance3D = $Green
@onready var _red: MeshInstance3D = $Red
@onready var _light: OmniLight3D = $Light

var _tween: Tween = null


func _ready() -> void:
	add_to_group("verdict_lamps")
	# (own copies: lighting one tower must not light the others)
	_green.material_override = _green.mesh.surface_get_material(0).duplicate()
	_red.material_override = _red.mesh.surface_get_material(0).duplicate()
	_light.light_energy = 0.0


func show_verdict(good: bool) -> void:
	var lamp := _green if good else _red
	var other := _red if good else _green
	var material := lamp.material_override as StandardMaterial3D
	(other.material_override as StandardMaterial3D).emission_enabled = false
	material.emission_enabled = true
	_light.light_color = Color(0.2, 1.0, 0.35) if good else Color(1.0, 0.15, 0.1)
	_light.position.y = lamp.position.y
	Cues.at(self, &"good" if good else &"bad", 6.0)
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	# two quick blinks, then steady
	for i in 2:
		_tween.tween_property(_light, "light_energy", 3.0, 0.08)
		_tween.tween_property(_light, "light_energy", 0.4, 0.16)
	_tween.tween_property(_light, "light_energy", 2.0, 0.1)
	_tween.tween_interval(lit_seconds)
	_tween.tween_property(_light, "light_energy", 0.0, 0.4)
	_tween.tween_callback(func() -> void: material.emission_enabled = false)
