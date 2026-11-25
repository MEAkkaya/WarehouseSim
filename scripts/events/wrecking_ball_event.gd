extends WarehouseEvent
## Demolition Inspection: several giant wrecking balls swing in the corridor to test the building's
## structure. They hang from the roof on chains long enough to sweep just above the floor (the ball's
## bottom is about 30 cm up), so you cannot slip under them: time your movements between swings, or you are
## smashed - the ball hits your real hitbox, throws you across the floor, leaves you with a few hit points
## and you wake up outside.

## Where the balls hang (x, z) and the way they swing: true = along X, false = along Z.
const BALLS: Array = [
	[16.0, 7.2, true], [30.0, 2.0, false], [44.0, 7.0, true],
	[23.0, -1.5, true], [37.0, -1.2, false], [50.0, 4.5, false],
]
## Height of the middle of a ball at the bottom of its swing, in metres.
const BALL_HEIGHT := 1.3


func _start() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for entry: Array in BALLS:
		var ball := Pendulum.new()
		ball.arm_length = WarehouseLayout.CEILING - 0.05 - BALL_HEIGHT
		ball.ball_radius = rng.randf_range(0.9, 1.1)
		ball.amplitude = rng.randf_range(0.8, 1.0)
		ball.period = rng.randf_range(3.6, 4.6)
		ball.phase = rng.randf_range(0.0, TAU)
		ball.hit_mode = Pendulum.Hit.KNOCK_OUT
		ball.swing_about_z = entry[2]
		ball.position = Vector3(entry[0], WarehouseLayout.CEILING - 0.05, entry[1])
		ball.build()
		add_to_interior(ball)
