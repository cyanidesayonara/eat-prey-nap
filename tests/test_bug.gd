extends "res://tests/prey_check.gd"

# The bug: short straight runs, dead stops, playing dead and hopping.

const Bug := preload("res://src/sim/bug_brain.gd")


func _initialize() -> void:
	kind = Bug
	names = Bug.NAMES
	order({
		Bug.HIDDEN: [Bug.TELL], Bug.TELL: [Bug.POKE], Bug.POKE: [Bug.RUN, Bug.TUCK],
		Bug.RUN: [Bug.STOP, Bug.BOLT], Bug.STOP: [Bug.RUN, Bug.HOP, Bug.BOLT],
		Bug.HOP: [Bug.STOP], Bug.BOLT: [Bug.TUCK], Bug.TUCK: [Bug.HIDDEN],
	})
	irregular()
	never_stuck()
	stays_in([Bug.STOP, Bug.DEAD])
	paws(Bug.STOP)
	cat()
	watched(8)
	frame_rates()
	last_one(Bug.STOP)
	_runs()
	_near_miss()
	finish()


# runs are short and dead straight; the turns between them are sharp
func _runs() -> void:
	var b := make(4)
	var longest := 0.0
	var run := 0.0
	var turned := 0.0
	var moving := false
	var way := Vector2.ZERO
	var sharp := 0
	var edge := 0
	var stops := 0
	var crept := 0
	var inner := AREA.grow(-b.length)
	for i in range(60 * 600):
		var was := b.pos
		var prev := b.state
		b.step(DT)
		if b.state == Bug.RUN and b.speed > 1.0:
			var d := (b.pos - was).normalized()
			if moving:
				turned = maxf(turned, absf(way.angle_to(d)))
			elif way != Vector2.ZERO and absf(way.angle_to(d)) > 0.6:
				sharp += 1
			way = d
			moving = true
			run += DT
			longest = maxf(longest, run)
		else:
			moving = false
			run = 0.0
		if b.state == Bug.STOP:
			if prev == Bug.STOP:
				crept += 1 if b.speed != 0.0 else 0
			else:
				stops += 1
				edge += 0 if inner.has_point(b.pos) else 1
	check(crept == 0, "a stop is a dead stop (%d)" % crept)
	check(longest < 1.1, "no run is long (%.2f s)" % longest)
	check(turned < 0.02, "a run is straight (%.3f rad)" % turned)
	check(sharp > 30, "with sharp turns between (%d)" % sharp)
	check(float(edge) / stops > 0.35, "it keeps to the edges (%.2f of %d stops)" % [float(edge) / stops, stops])


func _near_miss() -> void:
	var did := {}
	var shortest := INF
	var shook := 0.0
	var after := {}
	var near := 0
	for s in range(120):
		var b := make(200 + s)
		run_to(b, Bug.STOP)
		var r := b.press(b.pos + b.dir().orthogonal() * (b.hit_radius() + 12.0))
		near += 1 if r == "near" else 0
		for i in range(16):
			b.step(DT)
			if b.state in [Bug.DEAD, Bug.HOP, Bug.BOLT]:
				break
		did[b.state] = did.get(b.state, 0) + 1
		if b.state == Bug.HOP:
			shortest = minf(shortest, b._hop)
		if b.state == Bug.DEAD:
			var at := b.pos
			while b.state == Bug.DEAD:
				shook = maxf(shook, at.distance_to(b.pos))
				b.step(DT)
			after[b.state] = true
	check(near == 120, "a paw beside it is a near miss (%d of 120)" % near)
	check(after.keys() == [Bug.BOLT], "after playing dead it bolts")
	check(did.size() == 3 and did.get(Bug.DEAD, 0) > 25 and did.get(Bug.HOP, 0) > 12 and did.get(Bug.BOLT, 0) > 12,
		"a near miss: it plays dead, hops or bolts %s" % [did])
	check(shortest >= Bug.HOP_LEAST, "every hop goes somewhere, walls or not (%.0f mm)" % shortest)
	check(shook == 0.0, "playing dead it does not stir")
	var b := make(9)
	run_to(b, Bug.STOP)
	b._enter_dead()
	check(b.press(b.pos) in ["pin", "slip"], "and playing dead does not save it from a paw")
	b = make(10)
	run_to(b, Bug.STOP)
	b._hop_off(0.0)
	for i in range(6):
		b.step(DT)
	check(b.air > 0.3 and b.press(b.pos) in ["pin", "slip"] and b.air == 0.0, "a paw catches it in the air")
