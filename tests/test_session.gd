extends "res://tests/check.gd"

# The order and timing of a sitting: prey, last, eat, nap, dark.

const Session := preload("res://src/sim/session.gd")
const DT := 1.0 / 60.0


func _initialize() -> void:
	var s := Session.new()
	_run(s, 3600.0, 0, true)
	check(s.phase == Session.PREY, "with no end set, the hunt goes on")

	s = Session.new()
	s.hunt = 60.0
	_run(s, 61.0, 4, false)
	check(s.phase == Session.LAST and not s.over(), "the hunt ends with a last mouse")
	_run(s, 10.0, 4, true)
	check(s.phase == Session.LAST, "earlier catches do not count for it")
	_run(s, 1.0, 5, false)
	check(s.over() and s.phase == Session.LAST, "caught, but not home yet")
	_run(s, 0.1, 5, true)
	check(s.phase == Session.EAT and not s.hunting(), "home: time to eat")
	check(absf(s.hunted - 72.1) < 0.2, "only the hunt is counted (%.1f s)" % s.hunted)
	_run(s, Session.EAT_TIME, 5, true)
	check(s.phase == Session.NAP, "then the nap")
	var last := -1.0
	var biggest := 0.0
	while s.phase == Session.NAP:
		var d := s.dusk()
		if last >= 0.0:
			biggest = maxf(biggest, absf(d - last))
		last = d
		s.step(DT, 5, true)
	check(biggest < 0.005, "with no jump in brightness (%.4f a frame)" % biggest)
	check(s.phase == Session.DARK and s.dusk() == 1.0, "and dark")
	_run(s, 600.0, 5, true)
	check(s.phase == Session.DARK, "which it stays")

	s = Session.new()
	s.hunt = 60.0
	_run(s, 61.0 + Session.LAST_MAX, 0, true)
	check(s.phase == Session.EAT, "a cat that does not want it still gets a treat")
	finish()


func _run(s: Session, seconds: float, catches: int, home: bool) -> void:
	for i in range(int(round(seconds / DT))):
		s.step(DT, catches, home)
