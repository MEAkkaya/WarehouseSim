class_name WarehouseOutside
extends Node3D
## The area outside the warehouse: the plaza in front of the main door, the parking lot
## beside it (its parked cars are real vehicles under Town/Vehicles) and the loading yards along the front wall (the
## trucks and the robot are in LoadingYard). All flat grey-box pieces, built in code from the
## numbers below - replace them with models whenever you have them.

const G := TownLayout.GROUND_TOP

## Rectangles (x, z) of the paved areas.
const PLAZA := Rect2(-3.5, 10.0, 13.5, 18.0)
const PARKING := Rect2(-15.0, 10.0, 11.5, 18.0)
const YARD := Rect2(10.0, 10.0, 42.0, 14.0)
## Outside the inbound docks, west of the parking lot.
const INBOUND_YARD := Rect2(-24.0, 10.0, 9.0, 14.0)


func _ready() -> void:
	_pave(PLAZA, Color(0.5, 0.5, 0.53))
	_pave(PARKING, Color(0.7, 0.7, 0.72))
	_pave(YARD, Color(0.4, 0.4, 0.43))
	_pave(INBOUND_YARD, Color(0.4, 0.4, 0.43))
	_parking_lines()
	# Markings in the loading yard: a yellow line in front of the loading gap, and the bay's side lines.
	var bay := WarehouseLayout.TRUCK_BAY
	var line := ApartmentKit.box(self, Vector3(bay.x, G + 0.03, 11.0), Vector3(7.0, 0.02, 0.2), Color(0.95, 0.8, 0.15), false)
	line.name = "BayLine"
	for side: float in [-1.7, 1.7]:
		ApartmentKit.box(self, Vector3(bay.x + side, G + 0.03, bay.z + 1.0), Vector3(0.15, 0.02, 12.0), Color(0.95, 0.95, 0.95), false)
	SignModel.add(self, "parking", Vector3(-9.0, G + 2.4, 27.5))
	SignModel.add(self, "company_deliveries", Vector3(34.0, G + 5.375, 23.9))


## A flat visual slab on the ground (no collision: you walk on the town's ground).
func _pave(rect: Rect2, color: Color) -> void:
	ApartmentKit.box(self, Vector3(rect.get_center().x, G + 0.012, rect.get_center().y),
			Vector3(rect.size.x, 0.03, rect.size.y), color, false)


## White lines between the parking bays, 3 m apart, a double row of bays.
func _parking_lines() -> void:
	var z := PARKING.position.y + 2.0
	while z < PARKING.end.y - 1.0:
		ApartmentKit.box(self, Vector3(PARKING.position.x + 3.2, G + 0.035, z), Vector3(5.2, 0.02, 0.12), Color.WHITE, false)
		ApartmentKit.box(self, Vector3(PARKING.end.x - 3.2, G + 0.035, z), Vector3(5.2, 0.02, 0.12), Color.WHITE, false)
		z += 3.0
