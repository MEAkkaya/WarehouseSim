class_name BubbleArt
extends RefCounted
## Draws a dialogue bubble's body and everything that moves on it (see DialogueSkin for the looks, DialogueBox for the use).
## `draw(canvas, skin, time, arrow)` is called every frame from the bubble's draw signal; all the motion is a function of
## `time` (seconds), so nothing here keeps state.
##   standard: a soft, lopsided outline that slowly breathes, the arrow bobs.
##   red     : the jagged outline "boils" (its points jitter about 9 times a second), the lightning flickers.
##   glitch  : the outline wobbles, an offset copy of it fringes it, bright bars flash across now and then, scan lines
##             crawl, the silhouette's slices slip sideways and a few specks of noise flicker.

const PORTRAIT_WIDTH := 110.0


static func draw(canvas: Control, skin: DialogueSkin, time: float, arrow: bool) -> void:
	var rect := Rect2(Vector2.ZERO, canvas.size)
	match skin.shape:
		DialogueSkin.Shape.WOBBLY:
			_draw_wobbly(canvas, skin, rect, time)
		DialogueSkin.Shape.JAGGED:
			_draw_jagged(canvas, skin, rect, time)
		DialogueSkin.Shape.GLITCH:
			_draw_glitch(canvas, skin, rect, time)
		_:
			canvas.draw_style_box(skin.get_box(), rect)
	match skin.sparks:
		DialogueSkin.Sparks.STROKES:
			_draw_strokes(canvas, skin, time)
		DialogueSkin.Sparks.LIGHTNING:
			_draw_lightning(canvas, skin, time)
	if arrow:
		_draw_arrow(canvas, skin, rect, time)


## The bubble's outline as points, clockwise: along every edge a point every `step` pixels pushed out or in by up to `amp`.
## `spiky` alternates out and in (jagged); otherwise the push is a small random wobble. The amounts are fixed by `base_seed`,
## and `jitter_step` (a counter that goes up a few times a second) adds the shaking.
static func _perimeter(rect: Rect2, step: float, amp: float, base_seed: int, jitter_step: int, spiky: bool) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	var out := PackedVector2Array()
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	var middle := rect.get_center()
	for e in 4:
		var a: Vector2 = corners[e]
		var b: Vector2 = corners[(e + 1) % 4]
		var along := b - a
		var length := along.length()
		var dir := along / length
		var normal := Vector2(dir.y, -dir.x)   # (out of the bubble: the corners go clockwise on the screen)
		out.append(a + (a - middle).normalized() * (amp * 1.3 if spiky else 0.0))
		var count := maxi(int(length / step), 1)
		for i in range(1, count):
			rng.seed = base_seed * 1000 + e * 100 + i
			var strength := rng.randf_range(0.35, 1.0)
			rng.seed = jitter_step * 7919 + e * 131 + i
			var shake := rng.randf_range(-1.6, 1.6) if spiky else rng.randf_range(-amp, amp)
			var push := shake
			if spiky:
				push += amp * strength * (1.0 if i % 2 == 0 else -0.7)
			out.append(a + dir * (length * float(i) / float(count)) + normal * push)
	return out


## The standard bubble: a rounded rectangle that is NOT symmetric: every corner has its own radius, the edges swell and
## dip a few pixels (two slow waves each, with fixed phases), and the whole outline drifts a little over time.
static func _draw_wobbly(canvas: Control, skin: DialogueSkin, rect: Rect2, time: float) -> void:
	var points := _wobbly_outline(rect, time)
	var shadow := PackedVector2Array()
	for p in points:
		shadow.append(p + Vector2(0.0, 5.0))
	canvas.draw_colored_polygon(shadow, Color(0.0, 0.0, 0.0, 0.26))
	canvas.draw_colored_polygon(points, skin.fill)
	var line := points.duplicate()
	line.append(points[0])
	canvas.draw_polyline(line, skin.outline, skin.outline_width, true)


## Corner radii (top left, top right, bottom right, bottom left) and wave phases: fixed numbers, so it is always the same blob.
const _WOBBLE_RADII: Array[float] = [34.0, 22.0, 30.0, 18.0]
const _WOBBLE_PHASES: Array[float] = [0.7, 2.3, 4.1, 5.5, 1.4, 3.6]


static func _wobbly_outline(rect: Rect2, time: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	var centres: Array[Vector2] = []
	var start_angles: Array[float] = [PI, -PI * 0.5, 0.0, PI * 0.5]
	for i in 4:
		var r: float = _WOBBLE_RADII[i]
		var inward := Vector2(1.0 if i == 0 or i == 3 else -1.0, 1.0 if i < 2 else -1.0)
		centres.append(corners[i] + inward * r)
	var travelled := 0.0
	var previous := Vector2.ZERO
	for i in 4:
		var r: float = _WOBBLE_RADII[i]
		for k in 9:   # the corner's arc
			var angle := start_angles[i] + (PI * 0.5) * float(k) / 8.0
			var base: Vector2 = centres[i] + Vector2(cos(angle), sin(angle)) * r
			out.append(_wobble(base, Vector2(cos(angle), sin(angle)), rect, time, travelled))
			if out.size() > 1:
				travelled += base.distance_to(previous)
			previous = base
		# a few points along the straight edge to the next corner
		var next: int = (i + 1) % 4
		var from_p: Vector2 = centres[i] + Vector2(cos(start_angles[i] + PI * 0.5), sin(start_angles[i] + PI * 0.5)) * r
		var to_p: Vector2 = centres[next] + Vector2(cos(start_angles[next]), sin(start_angles[next])) * float(_WOBBLE_RADII[next])
		var length := from_p.distance_to(to_p)
		var count := int(length / 40.0)
		var normal := Vector2(cos(start_angles[i] + PI * 0.5), sin(start_angles[i] + PI * 0.5))
		for k in range(1, count):
			var base: Vector2 = from_p.lerp(to_p, float(k) / float(count))
			out.append(_wobble(base, normal, rect, time, travelled + length * float(k) / float(count)))
		travelled += length
		previous = to_p
	return out


## `base` pushed along its outward `normal` by the two slow waves at `along` (the distance travelled round the outline).
static func _wobble(base: Vector2, normal: Vector2, _rect: Rect2, time: float, along: float) -> Vector2:
	var push := 4.5 * sin(along * 0.021 + _WOBBLE_PHASES[0] + time * 0.55) + 3.0 * sin(along * 0.049 + _WOBBLE_PHASES[1] - time * 0.4) + 1.5 * sin(along * 0.11 + _WOBBLE_PHASES[2] + time * 0.8)
	return base + normal * push


static func _draw_jagged(canvas: Control, skin: DialogueSkin, rect: Rect2, time: float) -> void:
	var points := _perimeter(rect, 26.0, 9.0, 3, int(time * 9.0), true)
	canvas.draw_colored_polygon(points, skin.fill)
	var line := points.duplicate()
	line.append(points[0])
	canvas.draw_polyline(line, skin.outline, skin.outline_width, true)


static func _draw_glitch(canvas: Control, skin: DialogueSkin, rect: Rect2, time: float) -> void:
	var step := int(time * 14.0)
	var points := _perimeter(rect, 20.0, 1.6, 5, step, false)
	var line := points.duplicate()
	line.append(points[0])
	canvas.draw_colored_polygon(points, skin.fill)
	# the fringe: the same outline twice, pushed left and right, in cyan and pink
	canvas.draw_set_transform(Vector2(-3.0, 0.0))
	canvas.draw_polyline(line, Color(0.4, 0.95, 1.0, 0.35), 1.5, true)
	canvas.draw_set_transform(Vector2(3.0, 0.0))
	canvas.draw_polyline(line, Color(1.0, 0.4, 0.8, 0.35), 1.5, true)
	canvas.draw_set_transform(Vector2.ZERO)
	canvas.draw_polyline(line, skin.outline, skin.outline_width, true)
	# scan lines, crawling down
	var crawl := fmod(time * 18.0, 4.0)
	var y := 6.0 + crawl
	while y < rect.size.y - 6.0:
		canvas.draw_line(Vector2(8.0, y), Vector2(rect.size.x - 8.0, y), Color(1.0, 1.0, 1.0, 0.045), 1.0)
		y += 4.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(time * 30.0) * 104729
	# bright bars flash for a moment about every 1.6 seconds (and a quick one in between)
	if fmod(time, 1.6) < 0.18 or fmod(time + 0.5, 0.9) < 0.05:
		for i in 4:
			var bar_w := rng.randf_range(60.0, 260.0)
			var bar := Rect2(rng.randf_range(10.0, maxf(rect.size.x - bar_w - 10.0, 11.0)), rng.randf_range(8.0, maxf(rect.size.y - 14.0, 9.0)), bar_w, rng.randf_range(2.0, 7.0))
			canvas.draw_rect(bar, Color(1.0, 0.5, 0.82, 0.42) if i % 2 == 0 else Color(0.4, 1.0, 1.0, 0.34))
	# specks of noise
	for i in 14:
		var speck := Vector2(rng.randf_range(10.0, rect.size.x - 10.0), rng.randf_range(8.0, rect.size.y - 8.0))
		if rng.randf() < 0.45:
			canvas.draw_rect(Rect2(speck, Vector2(rng.randf_range(2.0, 6.0), 2.0)), Color(1.0, 0.85, 1.0, 0.3))
	if skin.portrait:
		_draw_portrait(canvas, skin, rect, time)


## A hooded figure with no face on the left, cut into strips that slip sideways when the picture glitches.
static func _draw_portrait(canvas: Control, skin: DialogueSkin, rect: Rect2, time: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(time * 12.0) * 7717
	var size := Vector2(PORTRAIT_WIDTH - 24.0, minf(rect.size.y - 24.0, 118.0))
	var base := Vector2(14.0, (rect.size.y - size.y) * 0.5)
	var centre_x := base.x + size.x * 0.5
	var hood := PackedVector2Array()
	for i in 25:   # the hood and shoulders: a half ellipse
		var angle := PI + PI * float(i) / 24.0
		hood.append(Vector2(centre_x + cos(angle) * size.x * 0.5, base.y + size.y + sin(angle) * size.y))
	canvas.draw_colored_polygon(hood, Color(0.5, 0.4, 0.72, 0.5))
	# the dark face
	var face := PackedVector2Array()
	var face_centre := Vector2(centre_x, base.y + size.y * 0.42)
	for i in 20:
		var angle := TAU * float(i) / 20.0
		face.append(face_centre + Vector2(cos(angle) * size.x * 0.27, sin(angle) * size.y * 0.3))
	canvas.draw_colored_polygon(face, Color(0.04, 0.02, 0.08, 0.95))
	# strips slipping sideways (most of the time they sit still)
	var glitching := fmod(time, 1.3) < 0.22
	for i in 3 if glitching else 1:
		var strip_y := base.y + rng.randf_range(0.1, 0.9) * size.y
		var shift := rng.randf_range(-9.0, 9.0)
		canvas.draw_rect(Rect2(base.x + shift, strip_y, size.x, rng.randf_range(2.0, 6.0)), Color(0.9, 0.7, 1.0, 0.4))
	canvas.draw_polyline(hood, Color(skin.outline.r, skin.outline.g, skin.outline.b, 0.5), 1.5, true)


## Three little strokes fanning out at the top left (beside the name tag); they pulse one after another.
static func _draw_strokes(canvas: Control, skin: DialogueSkin, time: float) -> void:
	var origin := Vector2(6.0, -6.0)
	for i in 3:
		var angle := deg_to_rad(212.0 + 36.0 * float(i))
		var pulse := 0.5 + 0.5 * sin(time * 6.0 - float(i) * 0.9)
		var dir := Vector2(cos(angle), sin(angle))
		var from := origin + dir * (12.0 + pulse * 3.0)
		var to := origin + dir * (30.0 + pulse * 9.0)
		canvas.draw_line(from, to, skin.spark_color, 6.0, true)
		canvas.draw_circle(from, 3.0, skin.spark_color)
		canvas.draw_circle(to, 3.0, skin.spark_color)


## Zig-zag bolts at the top left that flicker on and off.
static func _draw_lightning(canvas: Control, skin: DialogueSkin, time: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(time * 11.0) * 6151
	for i in 3:
		if rng.randf() < 0.25:
			continue   # (this bolt is dark this moment)
		var start := Vector2(-4.0 - float(i) * 9.0, -2.0 + float(i) * 3.0)
		var bolt := PackedVector2Array([start])
		var cursor := start
		for k in 4:
			cursor += Vector2(-rng.randf_range(4.0, 10.0) * (1.0 if k % 2 == 0 else -0.5), rng.randf_range(10.0, 16.0))
			bolt.append(cursor)
		canvas.draw_polyline(bolt, skin.spark_color, 3.0, true)


## The little triangle at the bottom right that bobs while the line is finished ("click to go on").
static func _draw_arrow(canvas: Control, skin: DialogueSkin, rect: Rect2, time: float) -> void:
	var bob := sin(time * 6.0) * 3.0
	var tip := Vector2(rect.size.x - 40.0, rect.size.y - 18.0 + bob)
	var points := PackedVector2Array([tip + Vector2(-9.0, -12.0), tip + Vector2(9.0, -12.0), tip])
	canvas.draw_colored_polygon(points, skin.accent)
