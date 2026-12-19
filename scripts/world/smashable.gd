class_name Smashable
extends RefCounted
## One thing in the town that a car can smash (a sign, a street lamp, a hydrant, a bench, a bush...). It describes the thing
## to Debris: where it stands, what it looks like (so a loose copy can fly), what shapes it has, and how to hide / show the
## original. A solid shape that belongs to one carries it as the meta `smash` (see `Smashable.attach`); the car finds it
## when it hits that shape (Car._feel_impacts).
##
## The profiles in `make` say how each kind behaves: the speed (m/s) a car needs to break it, how much of its speed the
## car loses plowing through, the mass of the loose copy, whether it topples like a pole, and the damage it does to the car.

var kind: StringName = &"generic"
var origin: Transform3D = Transform3D.IDENTITY
## The look: {mesh: Mesh, xf: Transform3D (relative to origin), material: Material or null}.
var visuals: Array[Dictionary] = []
## The shape of the loose copy: {shape: Shape3D, xf: Transform3D (relative to origin)}.
var shapes: Array[Dictionary] = []
## The solid shapes of the original, switched off while it is broken.
var collision_nodes: Array[CollisionShape3D] = []
var hide: Callable = Callable()
var show: Callable = Callable()
## Fills `visuals` and `shapes` when the thing is first smashed (so that hundreds of them cost nothing until then).
var prepare: Callable = Callable()
var min_speed: float = 3.5
var resistance: float = 0.2
var mass: float = 6.0
var tip: bool = false
var damage: float = 3.0
var broken: bool = false


static func make(kind_name: StringName) -> Smashable:
	var s := Smashable.new()
	s.kind = kind_name
	match kind_name:
		&"sign":
			s.min_speed = 3.0
			s.resistance = 0.12
			s.mass = 5.0
			s.tip = true
			s.damage = 2.0
		&"lamp":
			s.min_speed = 5.5
			s.resistance = 0.35
			s.mass = 40.0
			s.tip = true
			s.damage = 7.0
		&"light":
			s.min_speed = 6.0
			s.resistance = 0.4
			s.mass = 50.0
			s.tip = true
			s.damage = 8.0
		&"hydrant":
			s.min_speed = 5.5
			s.resistance = 0.4
			s.mass = 30.0
			s.damage = 8.0
		&"bench":
			s.min_speed = 4.5
			s.resistance = 0.3
			s.mass = 25.0
			s.damage = 5.0
		&"bin":
			s.min_speed = 3.0
			s.resistance = 0.15
			s.mass = 8.0
			s.damage = 2.0
		&"cone":
			s.min_speed = 1.2
			s.resistance = 0.03
			s.mass = 1.5
			s.damage = 0.3
		&"barrier":   # (the red and white road barricade: light, it goes over and skids)
			s.min_speed = 2.5
			s.resistance = 0.08
			s.mass = 14.0
			s.tip = true
			s.damage = 1.5
		&"bush":
			s.min_speed = 2.2
			s.resistance = 0.1
			s.mass = 4.0
			s.damage = 0.8
		_:
			pass
	return s


## Makes `shape_node` (a solid shape) belong to this thing.
func attach(shape_node: CollisionShape3D) -> void:
	collision_nodes.append(shape_node)
	shape_node.set_meta(&"smash", self)
