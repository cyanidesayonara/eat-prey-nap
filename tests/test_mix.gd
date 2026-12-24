extends "res://tests/prey_check.gd"

# Mix: who comes out next, and each of them on the floor they share.

const Mix := preload("res://src/sim/mix.gd")
const Mouse := preload("res://src/sim/mouse_brain.gd")
const Bug := preload("res://src/sim/bug_brain.gd")
const Fish := preload("res://src/sim/fish_brain.gd")


func _initialize() -> void:
	var mix := Mix.new(4)
	var count := [0, 0, 0]
	var last := -1
	var again := 0

	for i in range(3000):
		var k := mix.next(3)
		count[k] += 1
		again += 1 if k == last else 0
		last = k
	check(count.min() > 850, "all three come out about as often %s" % [count])
	check(again > 600 and again < 900, "now and then the same one again (%d of 3000)" % again)
	check(Mix.new(9).next(3) == Mix.new(9).next(3), "a seed repeats")

	common = true
	for k: GDScript in [Bug, Fish]:
		kind = k
		names = k.NAMES
		check(make(1).mounds == _mouse().mounds, "%s: the mouse's mounds" % names[4])
		check(make(1).crumbs.size() == Prey.CRUMBS, "and crumbs")
		never_stuck()
		stays_in([Bug.STOP, Bug.DEAD] if k == Bug else [Fish.HOVER])
		last_one(Bug.STOP if k == Bug else Fish.GLIDE)
	_hand_over()
	finish()


func _mouse() -> Prey:
	var b := Mouse.new()
	b.setup(AREA, 40.0, 1)
	return b


# what a cat has done, and what the human chose, goes with the next one
func _hand_over() -> void:
	kind = Mouse
	var a := make(3)
	a.tired = true
	a.watch = true
	a.difficulty.record(true)
	a._go(Prey.HIDDEN, 3.0)
	a.step(DT)
	var b := Fish.new()
	b.follow(a)
	check(b.difficulty.catches == 1 and b.tired and b.watch and b.length == a.length, "the record and the choices")
	check(b.state == Prey.HIDDEN and b.dur == 3.0 and b.t == a.t and b.pos == a.pos, "the wait and the place")
	check(b.mounds == a.mounds and b.crumbs == a.crumbs, "the floor")
	b.resize(Rect2(0, 0, 200, 120), 40.0)
	a.resize(Rect2(0, 0, 200, 120), 40.0)
	check(b.mounds == a.mounds, "also after the screen changes")
