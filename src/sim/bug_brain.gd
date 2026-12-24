extends "res://src/sim/prey_brain.gd"

# One bug: how it hides, moves and runs. How a paw lands on it is in
# prey_brain.gd. src/view/ only reads it.
#
#   hidden > tell > poke > run ~ stop > bolt > tuck
#
# TELL waves two feelers at a leaf's edge. Out on the floor it goes in short
# straight runs with dead stops and sharp turns between them, and likes to
# follow an edge. A near miss makes it bolt, play DEAD first, or HOP: a short
# buzz through the air.

enum { POKE = OWN, RUN, STOP, DEAD, BOLT, HOP, TUCK }
const NAMES: Array[String] = ["hidden", "pinned", "caught", "tell", "poke", "run",
	"stop", "dead", "bolt", "hop", "tuck"]

# mm and seconds
const BODY := 0.44               # of its length, each way from the middle
const RUN_SPEED := [110.0, 210.0]
const RUN_FAR := [18.0, 85.0]
const RUN_MAX := 1.2
const PIVOT := 24.0              # rad/s: it turns on the spot, then goes
const SHARP := [0.7, 2.3]        # rad, a turn at a stop
const EDGE_SHARE := 0.45         # of the runs along an edge, or to one
const CRUMB_SHARE := 0.25
const BOLT_SPEED := 360.0
const BOLT_RAMP := 0.06
const BOLT_MAX := 3.0
const ZIG := [0.3, 0.75]         # rad, off the straight line home
const ZIG_TIME := [0.09, 0.22]
const HOP_SPEED := 330.0
const HOP_FAR := [65.0, 120.0]
const HOP_LEAST := 45.0          # a wall in the way: it tries another direction
const DEAD_CHANCE := 0.45        # after a near miss
const HOP_CHANCE := 0.25
const FEINT_HOP := [0.03, 0.10]  # at a stop, shy and bold
const MAX_LEGS := [5.0, 10.0]    # runs before it goes home, shy and bold

var air := 0.0                   # 0 on the floor, 1 at the top of a hop

var _target := Vector2.ZERO
var _to_mound := false
var _run_speed := 0.0
var _legs := 0
var _along := 1.0                # which way round the edge it is going
var _zig := 0.0
var _zig_t := 0.0
var _hop := 1.0                  # how far this hop goes


func _places() -> Array[Vector2]:
	return [Vector2(0.0, 0.30), Vector2(0.26, 0.92), Vector2(0.66, 0.0), Vector2(1.0, 0.72)]


func is_out() -> bool:
	return state in [POKE, RUN, STOP, DEAD, BOLT, HOP, TUCK]


func _fleeing() -> bool:
	return state in [BOLT, HOP, TUCK]


func spine() -> PackedVector2Array:
	return PackedVector2Array([pos - dir() * length * BODY, pos + dir() * length * BODY])


# --- paws -------------------------------------------------------------------

func _notice() -> void:
	if state == RUN and not _under(pos):
		_enter_stop()


func _bolt() -> void:
	match state:
		POKE:
			_enter_tuck()
		DEAD:
			_flee()              # it did not work
		RUN, STOP:
			var roll := rng.randf()
			if roll < DEAD_CHANCE and not _under(pos):
				_enter_dead()
			elif roll < DEAD_CHANCE + HOP_CHANCE:
				_hop_off((pos - _threat).angle() + rng.randf_range(-0.6, 0.6))
				_legs = 99       # enough excitement: home after this
			else:
				_flee()


func _flee() -> void:
	_bolt_to(_refuge())


# --- time -------------------------------------------------------------------

func _step_own(dt: float) -> void:
	match state:
		HIDDEN:
			if t >= dur and not done:
				_enter_tell()
		TELL:
			if t >= dur:
				_go(POKE, _irregular(lerpf(0.7, 0.4, boldness), 0.25, 2.0))
		POKE:
			_step_poke(dt)
		RUN:
			_step_run(dt)
		STOP:
			if t >= dur:
				_after_stop()
		DEAD:
			if t >= dur:
				_flee()
		BOLT:
			_step_bolt(dt)
		HOP:
			_step_hop(dt)
		TUCK:
			_move(mounds[mound], 240.0, dt)
			if t >= dur and pos.distance_to(mounds[mound]) < 1.0:
				_enter_hidden()


func _enter_tell() -> void:
	_look_out()
	_legs = 0
	_along = 1.0 if rng.randf() < 0.5 else -1.0
	events.append("rustle")
	_go(TELL, _irregular(0.9, 0.45, 2.4))


func _step_poke(dt: float) -> void:
	_move(mounds[mound] + out_dir * (mound_r - length * 0.15), 80.0, dt)
	if t < dur:
		return
	# a shy one often goes back in
	if done or rng.randf() < lerpf(0.28, 0.05, boldness):
		_enter_tuck()
	else:
		# clear of the leaf in one go
		_run_to(mounds[mound] + out_dir * (mound_r + length * 0.8))


func _enter_stop() -> void:
	_go(STOP, _irregular(0.45, 0.12, 2.6))


func _enter_dead() -> void:
	events.append("dead")
	_go(DEAD, _irregular(1.2, 0.6, 2.8))


func _enter_tuck() -> void:
	_react = -1.0
	air = 0.0
	events.append("hide")
	_go(TUCK, 0.3)


func _after_stop() -> void:
	_eat()
	_legs += 1
	if done or _legs > lerpf(MAX_LEGS[0], MAX_LEGS[1], boldness):
		_bolt_to(_other_mound(mound) if rng.randf() < 0.7 else mound)
	elif rng.randf() < lerpf(FEINT_HOP[0], FEINT_HOP[1], boldness):
		_hop_off(rng.randf() * TAU)
	else:
		_run_to(_ahead())


func _run_to(p: Vector2) -> void:
	_target = p
	_run_speed = _range(RUN_SPEED) * lerpf(1.0, 1.25, boldness)
	events.append("run")
	_go(RUN, RUN_MAX)


func _step_run(dt: float) -> void:
	var to := _target - pos
	if to.length() < 1.0 or t >= dur:
		# never a stop where nobody sees it
		if _under(pos):
			_bolt_to(mound)
		else:
			_enter_stop()
		return
	# a sharp turn on the spot, then straight
	var off := angle_difference(heading, to.angle())
	heading += clampf(off, -PIVOT * dt, PIVOT * dt)
	if absf(off) < 0.25:
		_move(_target, _run_speed, dt)


func _bolt_to(m: int) -> void:
	mound = m
	_target = mounds[m]
	_react = -1.0
	air = 0.0
	_zig_t = 0.0
	_zig = _range(ZIG) * (1.0 if rng.randf() < 0.5 else -1.0)
	events.append("dart")
	_go(BOLT, BOLT_MAX)


func _step_bolt(dt: float) -> void:
	_zig_t -= dt
	if _zig_t <= 0.0:
		_zig = -signf(_zig) * _range(ZIG)
		_zig_t = _range(ZIG_TIME)
	var to := _target - pos
	# hard corners, and straight at the end
	var way := to.rotated(_zig * clampf(to.length() / 70.0 - 0.4, 0.0, 1.0))
	heading += angle_difference(heading, way.angle()) * (1.0 - exp(-dt * 45.0))
	_move(pos + way, BOLT_SPEED * _pace() * clampf(t / BOLT_RAMP, 0.2, 1.0), dt)
	var edge := area.grow(-2.0)
	pos = pos.clamp(edge.position, edge.end)
	if pos.distance_to(_target) < mound_r * 0.5 or t >= dur:
		_enter_tuck()


# this way, or as near to it as there is room for a real hop
func _hop_off(way: float) -> void:
	var far := _range(HOP_FAR)
	for turn: float in [0.0, 0.7, -0.7, 1.4, -1.4, 2.1, -2.1, PI]:
		var p := _open(pos + Vector2.from_angle(way + turn) * far)
		if p.distance_to(pos) >= HOP_LEAST and not _under(p):
			_hop_to(p)
			return
	_flee()


func _hop_to(p: Vector2) -> void:
	_target = p
	_hop = maxf(pos.distance_to(_target), 1.0)
	heading = (_target - pos).angle()
	_react = -1.0
	events.append("buzz")
	_go(HOP, _hop / HOP_SPEED)


func _step_hop(dt: float) -> void:
	_move(_target, HOP_SPEED, dt)
	air = sin(PI * clampf(t / dur, 0.0, 1.0))
	if pos.distance_to(_target) < 0.5:
		air = 0.0
		_enter_stop()


# a paw can catch it in the air
func _hit(p: Vector2) -> String:
	air = 0.0
	return super(p)


# --- choosing ---------------------------------------------------------------

# the end of the next straight run
func _ahead() -> Vector2:
	var far := _range(RUN_FAR) * lerpf(1.0, 1.25, boldness)
	var inner := area.grow(-length * 0.6)
	var roll := rng.randf()
	if roll < EDGE_SHARE:
		# the nearest edge, and which way lies along it
		var gaps := [pos.x - inner.position.x, pos.y - inner.position.y, inner.end.x - pos.x, inner.end.y - pos.y]
		var side := gaps.find(gaps.min())
		var out: Vector2 = [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN][side]
		if gaps[side] > length * 0.3:
			return _open(pos + out.rotated(rng.randf_range(-0.5, 0.5)) * far)
		var next := pos + out.orthogonal() * _along * far
		if not inner.grow(1.0).has_point(next):
			_along = -_along     # a corner: back the way it came
			next = pos + out.orthogonal() * _along * far
		return _open(next)
	if roll < EDGE_SHARE + CRUMB_SHARE and not crumbs.is_empty():
		var c: Vector2 = crumbs[rng.randi() % crumbs.size()]
		return _open(pos + (c - pos).limit_length(far))
	return _open(pos + dir().rotated(_range(SHARP) * (1.0 if rng.randf() < 0.5 else -1.0)) * far)
