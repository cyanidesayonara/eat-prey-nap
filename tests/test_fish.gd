extends "res://tests/prey_check.gd"

# The fish: pushed by its tail and braked by the water, turning in curves.

const Fish := preload("res://src/sim/fish_brain.gd")


func _initialize() -> void:
	kind = Fish
	names = Fish.NAMES
	order({
		Fish.HIDDEN: [Fish.TELL], Fish.TELL: [Fish.RISE, Fish.SINK], Fish.RISE: [Fish.GLIDE],
		Fish.GLIDE: [Fish.HOVER, Fish.DASH, Fish.SINK, Fish.GLIDE],
		Fish.HOVER: [Fish.GLIDE, Fish.DASH], Fish.DASH: [Fish.HOVER, Fish.GLIDE, Fish.SINK],
		Fish.SINK: [Fish.HIDDEN],
	})
	irregular()
	never_stuck()
	stays_in([Fish.HOVER])
	paws(Fish.GLIDE)
	cat()
	watched(7)
	frame_rates()
	last_one(Fish.GLIDE)
	_water()
	_depth()
	_flight()
	finish()


# never one speed for long, and no corners
func _water() -> void:
	var b := make(4)
	var steady := 0.0
	var worst := 0.0
	var sharpest := 0.0
	var still := 0.0
	var out := 0.0
	var last := 0.0
	var wall := 0.0
	for i in range(60 * 600):
		var was := b.heading
		var prev := b.state
		b.step(DT)
		if b.state in [Fish.GLIDE, Fish.HOVER]:
			out += DT
			still += DT if b.speed < 1.0 else 0.0
			wall += 0.0 if AREA.grow(-3.0).has_point(b.pos) else DT
			if prev == Fish.GLIDE and not b._home_now:
				sharpest = maxf(sharpest, absf(angle_difference(was, b.heading)) / DT)
		steady = steady + DT if b.state == Fish.GLIDE and absf(b.speed - last) < last * 0.01 else 0.0
		worst = maxf(worst, steady)
		last = b.speed
	check(worst < 0.4, "a glide always speeds up or slows down (%.2f s)" % worst)
	check(sharpest < 12.0, "it turns in curves (%.1f rad/s)" % sharpest)
	check(wall / out < 0.01, "it does not rub along the side of the screen (%.3f)" % (wall / out))
	check(still / out < 0.15, "rarely quite still (%.2f)" % (still / out))


# a shadow, then the whole fish, then out of sight before it counts as hidden
func _depth() -> void:
	var b := make(5)
	var ok := true
	var faint := true
	var clear := true
	var jump := 0.0
	var n := 0
	for i in range(60 * 600):
		var was := b.state
		var d: float = b.depth
		b.step(DT)
		if was == b.state:
			jump = maxf(jump, absf(b.depth - d))
		if was == Fish.SINK and b.state == Fish.HIDDEN:
			n += 1
			ok = ok and d > 0.9
		if b.state == Fish.TELL:
			faint = faint and b.depth >= Fish.SHADOW
		if b.state in [Fish.GLIDE, Fish.HOVER, Fish.DASH]:
			clear = clear and b.depth <= 0.001
	check(ok and n > 10, "it has faded before it is hidden (%d times)" % n)
	check(faint, "a tell is only a shadow")
	check(clear, "out in the open it is all there")
	check(jump < 0.08, "it never flickers (%.3f a frame)" % jump)


func _flight() -> void:
	var away := 0
	var fast := 0.0
	var near := 0
	for s in range(40):
		var b := make(300 + s)
		run_to(b, Fish.HOVER)
		var paw: Vector2 = b.pos + b.dir() * (b.length * 0.46 + b.hit_radius() + 12.0)
		var r := b.press(paw)
		near += 1 if r == "near" else 0
		var top := 0.0
		var from := b.pos.distance_to(paw)
		for i in range(40):
			b.step(DT)
			top = maxf(top, b.speed)
		fast += top / 40.0
		away += 1 if b.pos.distance_to(paw) > from else 0
	check(near == 40, "a paw at its nose is a near miss (%d of 40)" % near)
	check(away > 30, "from a paw at its nose it turns and flees (%d of 40)" % away)
	check(fast > 300.0, "fast (%.0f mm/s)" % fast)
	var b := make(6)
	# not where it would hang half under a pad
	while not (b.state == Fish.GLIDE and b._can_stop()):
		b.step(DT)
	b.stalk(b.pos + b.dir() * 40.0)
	check(b.state == Fish.HOVER, "a stalking paw makes it hang still")
