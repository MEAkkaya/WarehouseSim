class_name CarSpots
extends Node3D
## The places cars are kept (one node in world.tscn, `Town/CarSpots`): Marker3D children Home and Warehouse (where the active car
## waits in front of those buildings, the marker's -Z is the car's nose) and Autopark1, Autopark2... (the bays of the car park
## where bought cars appear), plus CarZone areas (stepping into one is "going home"). See Garage.


func _ready() -> void:
	Garage.attach(self)
