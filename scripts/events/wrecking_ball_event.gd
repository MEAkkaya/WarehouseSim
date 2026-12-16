extends WarehouseEvent
## Demolition Inspection: several giant wrecking balls swing over the walkways and the pack hall to test the building's
## structure. They hang from the roof on chains long enough to sweep just above the floor (the ball's
## bottom is about 30 cm up), so you cannot slip under them: time your movements between swings, or you are
## smashed - the ball hits your real hitbox, throws you across the floor, leaves you with a few hit points
## and you wake up outside.

## Where the balls hang (x, z) and the way they swing: true = along X, false = along Z.
const BALLS: Array = [
	[-12.0, -20.0, true], [18.0, -20.0, true], [40.0, -20.0, true],   # the main walkway (clear of the tote conveyor)
	[12.0, -10.5, true], [38.0, 2.0, false], [20.0, -37.6, true],     # the pack lane, shipping, the back walkway
]
## Height of the middle of a ball at the bottom of its swing, in metres.
const BALL_HEIGHT := 1.3
## Where the chains are fixed (m above the floor). The roof is much higher now (13 m), so each ball hangs from a steel rod from
## the roof down to this pivot: the swing is the same as when the roof was at 8.5 m.
const PIVOT_HEIGHT := 8.45


func _start() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for entry: Array in BALLS:
		var ball := Pendulum.new()
		ball.arm_length = PIVOT_HEIGHT - BALL_HEIGHT
		ball.ball_radius = rng.randf_range(0.9, 1.1)
		ball.amplitude = rng.randf_range(0.8, 1.0)
		ball.period = rng.randf_range(3.6, 4.6)
		ball.phase = rng.randf_range(0.0, TAU)
		ball.hit_mode = Pendulum.Hit.KNOCK_OUT
		ball.swing_about_z = entry[2]
		ball.position = Vector3(entry[0], PIVOT_HEIGHT, entry[1])
		var rod := (load(PropModel.DIR + "crane_rod.glb") as PackedScene).instantiate() as Node3D
		rod.scale.y = WarehouseLayout.CEILING - PIVOT_HEIGHT
		rod.position = Vector3(entry[0], (PIVOT_HEIGHT + WarehouseLayout.CEILING) * 0.5, entry[1])
		add_to_interior(rod)
		ball.build()
		add_to_interior(ball)
