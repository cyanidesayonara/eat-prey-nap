extends RefCounted

# What every prey shares, in millimetres of real screen: its fixed hiding
# places, how a paw lands on it, pinned, caught, the fright before it runs,
# boldness and difficulty. How it moves is its own: each prey extends this and
# fills in the functions under "its own". No nodes and no drawing, so the tests run it headless.

const Difficulty := preload("res://src/sim/difficulty.gd")

# TELL shows a little of it at the edge of its cover before it comes out. A prey
# numbers its own states from OWN.
enum { HIDDEN, PINNED, CAUGHT, TELL, OWN }

# mm and seconds
const MAX_LEN_SHARE := 0.30      # prey length is capped at this share of the short side
const MOUND_R := 0.58            # of a body length; hides the body
const CRUMBS := 5
# where its cover lies, as shares of the area, unless it has places of its own
const PLACES: Array[Vector2] = [Vector2(0.0, 0.66), Vector2(1.0, 0.36), Vector2(0.56, 1.0), Vector2(0.34, 0.0)]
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
const RUMMAGE_WAIT := [0.5, 1.3]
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
var common := false              # Mix: one floor, whoever comes out; set before setup()
var tired := false               # the last one: the next good try is a catch
var done := false                # goes home when it can, and stays there

var mounds: Array[Vector2] = []  # its cover: mounds, leaves or lily pads
var mound_r := 30.0
var mound := 0                   # the one it is under, or came from
var out_dir := Vector2.RIGHT     # which way it looks out of it
var crumbs: Array[Vector2] = []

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

var _home := -1                  # the mound it must use next (after a rummage)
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
	mound_r = length * MOUND_R
	mounds.clear()
	var inner := area.grow(-mound_r * 0.45)
	for f in (PLACES if common else _places()):
		mounds.append(inner.position + inner.size * f)
	pos = mounds[mound]
	crumbs.clear()
	_scatter()
	if state != HIDDEN:
		_enter_hidden()


# Mix: comes out in place of another that has just gone home. The floor, the
# cat's record and the wait stay as they were.
func follow(b: RefCounted) -> void:
	common = b.common
	rng = b.rng
	difficulty = b.difficulty
	area = b.area
	length = b.length
	mounds = b.mounds
	mound_r = b.mound_r
	crumbs = b.crumbs
	mound = b.mound
	pos = b.pos
	watch = b.watch
	tired = b.tired
	done = b.done
	boldness = b.boldness
	ignored = b.ignored
	_home = b._home
	_go(HIDDEN, b.dur)
	t = b.t


# --- its own ----------------------------------------------------------------

# where its cover lies: shares of the area
func _places() -> Array[Vector2]:
	return PLACES


# crumbs on the floor, for a prey that eats them
func _crumbs() -> int:
	return CRUMBS


# out where a paw can land on it
func is_out() -> bool:
	return false


# under cover: a paw cannot land on it, only on what covers it
func _covered() -> bool:
	return state in [HIDDEN, TELL]


# getting away already: nothing more can startle it
func _fleeing() -> bool:
	return false


# the line a paw has to land near, tail end to nose
func spine() -> PackedVector2Array:
	return PackedVector2Array([pos, pos])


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
# ignored, far, near, rummage, slip, pin
func press(p: Vector2) -> String:
	if watch:
		return "ignored"
	ignored = 0.0
	if state in [PINNED, CAUGHT] or (done and state == HIDDEN):
		return "ignored"
	if _covered():
		return _rummage() if p.distance_to(mounds[mound]) < mound_r + HIT_PAD else "far"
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


# pawing at the mound it is under: it slips out of another one, soon
func _rummage() -> String:
	_home = _other_mound(mound)
	mound = _home
	pos = mounds[mound]
	events.append("rustle")
	_go(HIDDEN, _range(RUMMAGE_WAIT))
	return "rummage"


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


func _enter_hidden() -> void:
	mound = rng.randi() % mounds.size() if rng.randf() < 0.6 else mound
	pos = mounds[mound]
	_react = -1.0
	_scatter()
	_go(HIDDEN, _irregular(lerpf(2.2, 1.0, boldness), 0.5, 6.0))


# at the start of a tell: from which mound, and which way
func _look_out() -> void:
	if _home >= 0:
		mound = _home
		_home = -1
	pos = mounds[mound]
	out_dir = (area.get_center() - pos).normalized().rotated(rng.randf_range(-0.6, 0.6))
	heading = out_dir.angle()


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


# --- choosing ---------------------------------------------------------------

# whether something here would be under cover, or half under it
func _under(p: Vector2) -> bool:
	for m in mounds:
		if p.distance_to(m) < mound_r + length * 0.3:
			return true
	return false


func _other_mound(m: int) -> int:
	return (m + 1 + rng.randi() % (mounds.size() - 1)) % mounds.size()


# the mound that takes it furthest from the paw for the least running
func _refuge() -> int:
	var best := 0
	var best_score := INF
	for i in range(mounds.size()):
		var towards := (mounds[i] - pos).normalized().dot((_threat - pos).normalized())
		var score := pos.distance_to(mounds[i]) * (1.0 + 0.9 * towards) * rng.randf_range(0.8, 1.2)
		if score < best_score:
			best_score = score
			best = i
	return best


# kept on the open floor: off the edges and out from under the mounds
func _open(p: Vector2) -> Vector2:
	var inner := area.grow(-length * 0.6)
	p = p.clamp(inner.position, inner.end)
	for m in mounds:
		var need := mound_r + length * 0.5
		if p.distance_to(m) < need:
			var away := (p - m).normalized() if p.distance_to(m) > 0.1 else (area.get_center() - m).normalized()
			p = (m + away * need).clamp(inner.position, inner.end)
	return p


func _scatter() -> void:
	if crumbs.size() >= 2:
		return
	while crumbs.size() < (CRUMBS if common else _crumbs()):
		crumbs.append(_open(area.position + area.size * Vector2(rng.randf(), rng.randf())))


# the crumb under its nose, if there is one
func _eat() -> void:
	for i in range(crumbs.size()):
		if crumbs[i].distance_to(pos) < length * 0.7:
			crumbs.remove_at(i)
			return


func _range(r: Array) -> float:
	return rng.randf_range(r[0], r[1])


# log-normal: mostly near mid, sometimes much longer, never regular
func _irregular(mid: float, lo: float, hi: float) -> float:
	return clampf(mid * exp(rng.randfn(0.0, 0.55)), lo, hi)
