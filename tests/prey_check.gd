extends "res://tests/check.gd"

# What every prey has to do, whatever it is: the tests for each one run these
# with its brain.

const Prey := preload("res://src/sim/prey_brain.gd")
const DT := 1.0 / 60.0
const AREA := Rect2(0, 0, 270, 170)

var kind: GDScript           # the brain under test
var names: Array[String]
var common := false         # on the mix's floor instead of its own


func make(s: int, length := 40.0) -> Prey:
	var b: Prey = kind.new()
	b.common = common
	b.setup(AREA, length, s)
	return b


func run_to(b: Prey, want: int, limit := 120.0) -> bool:
	var t := 0.0
	while t < limit:
		if b.state == want:
			return true
		b.step(DT)
		t += DT
	return false


# every state it gets to untouched, and only by the ways allowed
func order(allowed: Dictionary) -> void:
	var seen := {}
	var bad := ""
	for s in range(4):
		var b := make(s)
		var prev := b.state
		for i in range(60 * 300):
			b.step(DT)
			seen[b.state] = true
			if b.state != prev:
				if not b.state in allowed.get(prev, []):
					bad = "%s > %s" % [names[prev], names[b.state]]
				prev = b.state
	check(bad == "", "only allowed transitions, got " + bad)
	for k: int in allowed:
		check(seen.has(k), "%s occurs" % names[k])


func irregular() -> void:
	var spells: Array[float] = []
	var b := make(2)
	var t_in := 0.0
	var out := 0.0
	for i in range(60 * 900):
		var was := b.state
		b.step(DT)
		t_in += DT
		out += DT if b.is_out() else 0.0
		if was == Prey.HIDDEN and b.state != was:
			spells.append(t_in)
		if b.state == Prey.HIDDEN and b.state != was:
			t_in = 0.0
	var mean := 0.0
	for s in spells:
		mean += s / spells.size()
	var sd := 0.0
	for s in spells:
		sd += (s - mean) * (s - mean) / spells.size()
	check(spells.size() > 20 and sqrt(sd) / mean > 0.3, "hidden spells are irregular (%d, cv %.2f)" % [spells.size(), sqrt(sd) / mean])
	check(out / 900.0 > 0.35 and out / 900.0 < 0.9, "out for a good share of the time (%.2f)" % (out / 900.0))


# still: the states a cat pounces on, which must be in plain sight
func stays_in(still: Array) -> void:
	for size: float in [28.0, 40.0, 55.0]:
		var b := make(int(size), size)
		var escaped := false
		var covered := 0
		var jump := 0.0
		for i in range(60 * 300):
			var was := b.pos
			var was_out := b.is_out()
			b.step(DT)
			escaped = escaped or not AREA.grow(0.5).has_point(b.pos)
			if was_out and b.is_out():
				jump = maxf(jump, was.distance_to(b.pos))
			if b.state in still:
				for m in b.mounds:
					if b.pos.distance_to(m) < b.mound_r * 0.6:
						covered += 1
		check(not escaped, "%d mm: stays on the screen" % int(size))
		check(covered == 0, "%d mm: is still where a cat can see it (%d)" % [int(size), covered])
		check(jump < 14.0, "%d mm: never jumps (%.1f mm in a frame)" % [int(size), jump])
	# a phone: the prey shrinks, and every state still ends
	var phone: Prey = kind.new()
	phone.common = common
	phone.setup(Rect2(0, 0, 140, 65), 55.0, 3)
	check(phone.length <= 65.0 * 0.3 + 0.01, "shrinks to fit a small screen")
	var homes := 0
	for i in range(60 * 300):
		var was := phone.state
		phone.step(DT)
		homes += 1 if phone.state == Prey.HIDDEN and was != Prey.HIDDEN else 0
	check(homes > 8, "and gets home there too (%d times)" % homes)


# no state may last for ever, in any size or on any screen
func never_stuck() -> void:
	var longest := 0.0
	var where := ""
	var most := 0.0
	for s in range(24):
		var b := make(500 + s, [28.0, 40.0, 55.0][s % 3])
		if s % 4 == 3:
			b.resize(Rect2(0, 0, 150, 70), 55.0)
		var away := 0.0
		for i in range(60 * 240):
			b.step(DT)
			b.events.clear()
			if b.t > longest:
				longest = b.t
				where = names[b.state]
			away = 0.0 if b.state == Prey.HIDDEN else away + DT
			most = maxf(most, away)
	check(longest < 9.0, "no state lasts for ever (%.1f s of %s)" % [longest, where])
	check(most < 75.0, "nor does an outing (%.0f s)" % most)


func paws(out: int) -> void:
	var b := make(7)
	check(run_to(b, out), "comes out")
	var r := b.press(b.pos)
	check(r in ["pin", "slip"] and b.state != out, "a press acts at once: " + r)
	check(b.difficulty.good_tries == 1, "and is one good try")
	b.press(b.pos)
	check(b.difficulty.good_tries == 1, "the paw's second pad is not another")
	b = make(8)
	run_to(b, out)
	r = b.press(b.pos + b.dir().orthogonal() * (b.length * 0.2 + 8.0))
	check(r in ["pin", "slip"], "8 mm beside the body is a hit: " + r)
	b = make(12)
	run_to(b, out)
	var side := b.dir().orthogonal() * 60.0
	check(b.swipe(b.pos - side, b.pos + side) in ["pin", "slip"], "a swipe across it hits")
	b = make(11)
	var m := b.mound
	check(b.press(b.mounds[m]) == "rummage", "pawing at its cover is noticed")
	run_to(b, Prey.TELL)
	check(b.mound != m, "it comes out from under another after a rummage")

	var caught := 0
	var free := 0
	for s in range(80):
		b = make(100 + s)
		run_to(b, out)
		if b.press(b.pos) != "pin":
			continue
		for i in range(60 * 2):
			b.step(DT)
			if b.state != Prey.PINNED:
				caught += 1 if b.state == Prey.CAUGHT else 0
				free += 1 if b.is_out() else 0
				break
	check(caught > 5 and free > 5, "pins end in catches (%d) and escapes (%d)" % [caught, free])


# a simulated cat: sees it, waits about a third of a second, swats where it was
func cat() -> void:
	var tries := 0
	var catches := 0
	for s in range(3):
		var b := make(77 + s)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5 + s
		var wait := 0.0
		var aim := Vector2.ZERO
		for i in range(60 * 900):
			b.step(DT)
			b.events.clear()
			if not b.is_out():
				wait = 0.0
				continue
			if wait <= 0.0:
				wait = rng.randf_range(0.25, 0.7)
				aim = b.pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 25.0)
			wait -= DT
			if wait <= 0.0:
				b.press(aim)
		tries += b.difficulty.good_tries
		catches += b.difficulty.catches
	var rate := float(catches) / maxf(1.0, tries)
	check(tries > 150, "a simulated cat gets good tries (%d in 45 minutes)" % tries)
	check(rate > 0.25 and rate < 0.45, "and catches about one in three (%.2f)" % rate)


func watched(untouched: int) -> void:
	var b := make(30)
	b.watch = true
	var seen := {}
	for i in range(60 * 600):
		b.step(DT)
		seen[b.state] = true
		if b.is_out():
			b.press(b.pos)
			b.swipe(b.pos - Vector2(20, 0), b.pos + Vector2(20, 0))
	check(not seen.has(Prey.PINNED) and b.difficulty.good_tries == 0, "watch mode needs and takes no touch")
	check(seen.size() == untouched, "watch mode runs the whole chase (%d)" % seen.size())


func frame_rates() -> void:
	var share: Array[float] = []
	for hz: float in [60.0, 90.0, 120.0, 144.0]:
		var out := 0.0
		for s in range(4):
			var b := make(40 + s)
			for i in range(int(hz * 400)):
				b.step(1.0 / hz)
				b.events.clear()
				out += 1.0 / hz if b.is_out() else 0.0
		share.append(out / 1600.0)
	check(share.max() - share.min() < 0.08, "plays alike at every refresh rate %s" % [share])


# the end of a session: easy to catch, then home for good
func last_one(out: int) -> void:
	var caught := 0
	var slowest := 0.0
	var stayed := 0
	for s in range(20):
		var b := make(s)
		b.tired = true
		run_to(b, out)
		b.press(b.pos)
		caught += 1 if run_to(b, Prey.CAUGHT, 2.0) else 0
		b = make(s)
		run_to(b, out)
		b.done = true
		var t := 0.0
		while not b.is_home() and t < 60.0:
			b.step(DT)
			t += DT
		slowest = maxf(slowest, t)
		for i in range(60 * 30):
			b.step(DT)
		stayed += 1 if b.is_home() and b.press(b.mounds[b.mound]) == "ignored" else 0
	check(caught == 20, "a tired one is caught at the first good try (%d of 20)" % caught)
	check(stayed == 20, "done: it stays home (%d of 20)" % stayed)
	check(slowest < 30.0, "and it gets there soon (%.1f s)" % slowest)
