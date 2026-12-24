extends RefCounted

# What every prey shares, in millimetres of real screen: how a paw lands on it,
# pinned, caught, the fright before it runs, boldness and difficulty. How it
# moves and hides is its own: each prey extends this and fills in the functions
# under "its own". No nodes and no drawing, so the tests run it headless.

const Difficulty := preload("res://src/sim/difficulty.gd")

# a prey numbers its own states from OWN
enum { HIDDEN, PINNED, CAUGHT, OWN }

# mm and seconds
const MAX_LEN_SHARE := 0.30      # prey length is capped at this share of the short side
const HIT_BODY := 0.22           # of a body length, round the spine
const HIT_PAD := 10.0            # plus half a cat's paw
const REACT_NEAR := 45.0         # a press this close to the body: run
const REACT_FAR := 95.0          # a press this close: take notice
const REACT_DELAY := [0.07, 0.20]
const SLIP_GRACE := 0.35         # cannot be hit right after getting away
const PIN_CHANCE := 0.7          # a good try that is no catch still pins this often
const PIN_FREE := [0.5, 1.3]
const PIN_CATCH := [0.4, 0.9]
const CAUGHT_TIME := 2.6
const FIRST_HIDE := 1.2          # at the start of play
const CAUGHT_REST := [2.5, 4.5]  # hidden for this long after a catch
const IGNORED_START := 6.0       # seconds without a paw before it gets bolder
const IGNORED_FULL := 40.0
const WATCH_BOLDNESS := 0.55
const TIRED_BOLDNESS := 0.9      # the last one of a session: out more, further ...
const TIRED_PACE := 0.6          # ... slower on its feet ...
const TIRED_REACT := 0.4         # ... and it lets a paw come closer

var rng := RandomNumberGenerator.new()
var difficulty := Difficulty.new()
var area := Rect2(0, 0, 270, 170)
var length := 40.0               # body without the tail
var watch := false               # watch mode: no touch at all
var tired := false               # the last one: the next good try is a catch
var done := false                # goes home when it can, and stays there

var state := HIDDEN
var t := 0.0                     # time in this state
var dur := 1.5                   # when it ends by itself
var pos := Vector2.ZERO
var heading := 0.0
var speed := 0.0                 # this step's, for the view and the tests
var boldness := 0.0
var ignored := 0.0

# what happened, for sound and statistics; the owner empties it
var events: Array[String] = []

var _react := -1.0               # countdown to a startled dash
var _threat := Vector2.ZERO      # where the paw was
var _grace := 0.0
var _will_catch := false


func setup(area_mm: Rect2, len_mm: float, seed_value := -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	resize(area_mm, len_mm)
	_enter_hidden()
	dur = FIRST_HIDE


func resize(area_mm: Rect2, len_mm: float) -> void:
	area = area_mm
	length = minf(len_mm, minf(area.size.x, area.size.y) * MAX_LEN_SHARE)
	_lay_out()
	if state != HIDDEN:
		_enter_hidden()


# --- its own ----------------------------------------------------------------

# the hiding places, for a new area or length
func _lay_out() -> void:
	pass


# out where a paw can land on it
func is_out() -> bool:
	return false


# under cover: a paw cannot land on it, only on what covers it
func _covered() -> bool:
	return state == HIDDEN


# getting away already: nothing more can startle it
func _fleeing() -> bool:
	return false


# the line a paw has to land near, tail end to nose
func spine() -> PackedVector2Array:
	return PackedVector2Array([pos, pos])


func _enter_hidden() -> void:
	_go(HIDDEN, 1.0)


# a paw came down while it was covered; returns what press() should
func _press_cover(_p: Vector2) -> String:
	return "far"


# a paw came down not far off, or is stalking
func _notice() -> void:
	pass


# the fright is over: it goes, if it still has to
func _bolt() -> void:
	pass


# away from _threat, at once
func _flee() -> void:
	pass


# its own states, and whatever it does in every state
func _step_own(_dt: float) -> void:
	pass


# --- what others ask --------------------------------------------------------

# under cover, with nothing showing
func is_home() -> bool:
	return state == HIDDEN


func dir() -> Vector2:
	return Vector2.from_angle(heading)


func distance_to(p: Vector2) -> float:
	var s := spine()
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, s[0], s[1]))


func hit_radius() -> float:
	return length * HIT_BODY + HIT_PAD


# --- paws -------------------------------------------------------------------

# A paw came down. Acts at once. Returns what it did:
# ignored, far, near, slip, pin, or what _press_cover() says
func press(p: Vector2) -> String:
	if watch:
		return "ignored"
	ignored = 0.0
	if state in [PINNED, CAUGHT] or (done and state == HIDDEN):
		return "ignored"
	if _covered():
		return _press_cover(p)
	if _grace > 0.0:
		return "ignored"
	var d := distance_to(p)
	if d <= hit_radius():
		return _hit(p)
	if d <= hit_radius() + REACT_NEAR * (TIRED_REACT if tired else lerpf(1.0, 0.7, boldness)):
		_startle(p)
		return "near"
	if d <= REACT_FAR:
		_notice()
	return "far"


# A paw swept across the screen from a to b (fast drags only).
func swipe(a: Vector2, b: Vector2) -> String:
	if watch:
		return "ignored"
	ignored = 0.0
	if not is_out() or _grace > 0.0:
		return "ignored"
	var s := spine()
	var pts := Geometry2D.get_closest_points_between_segments(a, b, s[0], s[1])
	var crosses: bool = Geometry2D.segment_intersects_segment(a, b, s[0], s[1]) != null
	if crosses or pts[0].distance_to(pts[1]) <= hit_radius():
		return _hit(pts[0])
	return "far"


# A paw is sliding about near here, slowly: stalking. It is noticed.
func stalk(p: Vector2) -> void:
	if watch:
		return
	ignored = 0.0
	if distance_to(p) < hit_radius() + REACT_NEAR:
		_notice()


func _hit(p: Vector2) -> String:
	var caught := tired or rng.randf() < difficulty.chance()
	difficulty.record(caught)
	_react = -1.0
	_threat = p
	if caught or rng.randf() < PIN_CHANCE:
		_will_catch = caught
		events.append("pin")
		_go(PINNED, _range(PIN_CATCH) if caught else _range(PIN_FREE))
		return "pin"
	_grace = SLIP_GRACE
	events.append("slip")
	_flee()
	return "slip"


func _startle(p: Vector2) -> void:
	if _fleeing() or _react >= 0.0:
		return
	_threat = p
	_react = _range(REACT_DELAY) / _pace()


# --- time -------------------------------------------------------------------

func step(dt: float) -> void:
	# substeps keep a slow frame from jumping a dart past its target
	var left := minf(dt, 0.1)
	while left > 0.00001:
		var h := minf(left, 1.0 / 60.0)
		_step(h)
		left -= h


func _step(dt: float) -> void:
	t += dt
	_grace = maxf(0.0, _grace - dt)
	ignored += dt
	boldness = WATCH_BOLDNESS if watch else smoothstep(IGNORED_START, IGNORED_FULL, ignored)
	if tired:
		boldness = maxf(boldness, TIRED_BOLDNESS)
	speed = 0.0
	if _react >= 0.0:
		_react -= dt
		if _react < 0.0:
			_bolt()
			return
	if state == PINNED and t >= dur:
		if _will_catch:
			events.append("caught")
			_go(CAUGHT, CAUGHT_TIME)
		else:
			_grace = SLIP_GRACE
			events.append("free")
			_flee()
	elif state == CAUGHT and t >= dur:
		_enter_hidden()
		dur = _range(CAUGHT_REST)
	else:
		_step_own(dt)


func _go(s: int, d: float) -> void:
	state = s
	t = 0.0
	dur = d


func _pace() -> float:
	return difficulty.pace() * (TIRED_PACE if tired else 1.0)


# straight towards a point, not past it; false when it is there already
func _move(to: Vector2, v: float, dt: float) -> bool:
	var d := to - pos
	var n := minf(d.length(), v * dt)
	if n < 0.001:
		return false
	pos += d.normalized() * n
	speed = n / dt
	return true


func _range(r: Array) -> float:
	return rng.randf_range(r[0], r[1])


# log-normal: mostly near mid, sometimes much longer, never regular
func _irregular(mid: float, lo: float, hi: float) -> float:
	return clampf(mid * exp(rng.randfn(0.0, 0.55)), lo, hi)
