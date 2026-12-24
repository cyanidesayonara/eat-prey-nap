extends "res://src/sim/prey_brain.gd"

# One fish: how it hides, swims and flees. How a paw lands on it is in
# prey_brain.gd. src/view/ only reads it.
#
#   hidden > tell > rise > glide ~ hover > dash > sink
#
# TELL is a faint shadow sliding out from under a lily pad, and one ripple.
# It comes up darker, then swims by flicks of the tail: each one pushes, the
# water brakes, and it turns in curves. A near miss bends it round on the spot
# and shoots it off. It sinks under a pad and fades.

enum { RISE = OWN, GLIDE, HOVER, DASH, SINK }
const NAMES: Array[String] = ["hidden", "pinned", "caught", "tell", "rise", "glide",
	"hover", "dash", "sink"]

# mm and seconds
const NOSE := 0.46               # of its length, ahead of the middle
const TAIL := 0.40               # behind it; the fin is longer
const SHADOW := 0.72             # how faint it is in a tell, and until it rises
const DRAG := 1.3                # the water, 1/s
const BRAKE := 7.0               # its fins, when it stops to hang still
const DRIFT := 14.0              # mm/s, too slow to brake
const FLICK := [55.0, 125.0]     # mm/s that one flick adds
const FLICK_MAX := 170.0
const FLICK_GAP := 0.8
const TURN := 1.7                # rad/s while gliding
const HOME_TURN := 3.0
const WALL_TURN := 5.0         # close to the side of the screen, or soon to be
const WALL_AHEAD := 0.4          # s: how soon
const WALL := 0.55               # of its length: this close
const FLICK_AHEAD := 1.3         # rad: further round than this it turns first, then pushes
const SPOTS := 5                 # places it weighs up; it likes one ahead
const TURN_MAX := [7.0, 16.0]    # to arrive at a spot, or in time under a pad
const RISE_TIME := [0.7, 2.0]    # and at most, if it comes up beside another pad
const DASH_BEND := 0.09          # s it takes to bend round before the push
const DASH_TURN := 24.0
const DASH_SPEED := 540.0
const DASH_AGAIN := 230.0        # slower than this and still far: another flick
const DASH_MAX := 3.0
const SINK_TIME := 0.5
const MAX_LEGS := [3.0, 7.0]     # glides before it goes home, shy and bold
const RING_TIME := 1.6

var depth := 1.0                 # 0 at the surface, 1 out of sight
var bend := 0.0                  # -1 to 1: the turn its body is in
var kick := 0.0                  # 1 at a flick of the tail, then dying away
var rings: Array[Vector3] = []   # ripples: x, y and age

var _v := 0.0
var _target := Vector2.ZERO
var _home_now := false           # this glide or dash ends under a pad
var _flick_in := 0.0
var _legs := 0


func _places() -> Array[Vector2]:
	return [Vector2(0.06, 0.82), Vector2(0.28, 0.06), Vector2(0.70, 0.94), Vector2(0.98, 0.22)]


# nothing floats in the pond but the pads
func _crumbs() -> int:
	return 0


func is_out() -> bool:
	return state in [RISE, GLIDE, HOVER, DASH, SINK]


# its last ripple has to go too
func is_home() -> bool:
	return state == HIDDEN and rings.is_empty()


func _fleeing() -> bool:
	return state in [DASH, SINK]


func spine() -> PackedVector2Array:
	return PackedVector2Array([pos - dir() * length * TAIL, pos + dir() * length * NOSE])


# --- paws -------------------------------------------------------------------

func _notice() -> void:
	if state == GLIDE and _can_stop():
		_enter_hover()


func _bolt() -> void:
	if state in [RISE, GLIDE, HOVER]:
		_flee()


func _flee() -> void:
	mound = _refuge()
	_dash_to(mounds[mound], true)


func _hit(p: Vector2) -> String:
	_v = 0.0
	depth = 0.0
	var did := super(p)
	if did == "pin":
		_ring()
	return did


# --- time -------------------------------------------------------------------

func _step_own(dt: float) -> void:
	kick *= exp(-dt * 3.5)
	for i in range(rings.size() - 1, -1, -1):
		rings[i].z += dt
		if rings[i].z >= RING_TIME:
			rings.remove_at(i)
	match state:
		HIDDEN:
			if t >= dur and not done:
				_enter_tell()
		TELL:
			_move(mounds[mound] + out_dir * (mound_r - length * 0.12), 32.0, dt)
			if t >= dur:
				_after_tell()
		RISE:
			depth = SHADOW * (1.0 - smoothstep(0.0, dur, t))
			_swim(dt, TURN)
			if t >= dur and (not _under(pos) or t >= RISE_TIME[1]):
				_enter_glide(_spot())
		GLIDE:
			_step_glide(dt)
		HOVER:
			if _v > DRIFT:
				_v *= exp(-BRAKE * dt)
			_swim(dt, 0.0)
			if t >= dur:
				_after_hover()
		DASH:
			_step_dash(dt)
		SINK:
			depth = maxf(depth, smoothstep(0.0, dur, t))
			_move(mounds[mound], 200.0, dt)
			bend = lerpf(bend, 0.0, 1.0 - exp(-dt * 8.0))
			if t >= dur and pos.distance_to(mounds[mound]) < 1.0:
				_enter_hidden()


func _enter_hidden() -> void:
	super()
	depth = 1.0
	bend = 0.0
	kick = 0.0
	_v = 0.0


func _enter_tell() -> void:
	_look_out()
	_legs = 0
	depth = SHADOW
	rings.append(Vector3(pos.x + out_dir.x * mound_r, pos.y + out_dir.y * mound_r, 0.0))
	events.append("rustle")
	_go(TELL, _irregular(1.0, 0.6, 2.4))


func _after_tell() -> void:
	# a shy one often thinks better of it
	if done or rng.randf() < lerpf(0.25, 0.05, boldness):
		_enter_sink()
		return
	_target = mounds[mound] + out_dir * (mound_r + length * 1.2)
	_go(RISE, RISE_TIME[0])
	_flick()


func _enter_glide(p: Vector2, home := false) -> void:
	_target = p
	_home_now = home
	_go(GLIDE, INF if home else _irregular(2.4, 1.2, 5.0))
	_flick_in = 0.0          # as soon as it faces the right way


func _step_glide(dt: float) -> void:
	_swim(dt, HOME_TURN if _home_now else TURN)
	if _home_now:
		if pos.distance_to(_target) < mound_r * 0.8:
			_enter_sink()
	elif _there() or t >= dur:
		if _can_stop():
			_after_glide()
		else:
			_enter_glide(_spot())        # not here: swim on


func _after_glide() -> void:
	_legs += 1
	if done or _legs > lerpf(MAX_LEGS[0], MAX_LEGS[1], boldness):
		_go_home()
	elif rng.randf() < 0.55:
		_enter_hover()
	else:
		_enter_glide(_spot())


func _enter_hover() -> void:
	events.append("hover")
	_go(HOVER, _irregular(0.9, 0.35, 3.0))


func _after_hover() -> void:
	_legs += 1
	if done or _legs > lerpf(MAX_LEGS[0], MAX_LEGS[1], boldness):
		_go_home()
	elif rng.randf() < lerpf(0.25, 0.45, boldness):
		# a dash for no reason, and it is still out
		_dash_to(_spot(), false)
	else:
		_enter_glide(_spot())


# often another pad: the long way across is the best part
func _go_home() -> void:
	if rng.randf() < 0.7:
		mound = _other_mound(mound)
	if rng.randf() < 0.5:
		_dash_to(mounds[mound], true)
	else:
		_enter_glide(mounds[mound], true)


func _dash_to(p: Vector2, home: bool) -> void:
	_target = p
	_home_now = home
	_react = -1.0
	_v = 0.0
	depth = 0.0
	events.append("dart")
	_ring()
	_go(DASH, DASH_MAX)


func _step_dash(dt: float) -> void:
	if t < DASH_BEND:
		var off := angle_difference(heading, (_target - pos).angle())
		heading += clampf(off, -DASH_TURN * dt, DASH_TURN * dt)
		bend = lerpf(bend, clampf(off, -1.0, 1.0), 1.0 - exp(-dt * 40.0))
		return
	var far := pos.distance_to(_target)
	if _v < 1.0 or (_v < DASH_AGAIN and far > length * 2.0):
		_v = DASH_SPEED * _pace()
		kick = 1.0
	_swim(dt, TURN_MAX[0], false)
	if _home_now:
		if far < mound_r * 0.8 or t >= dur:
			_enter_sink()
	elif _there() or t >= dur:
		if _can_stop():
			_enter_hover()
		else:
			_enter_glide(_spot())


func _enter_sink() -> void:
	_react = -1.0
	_v = 0.0
	events.append("hide")
	_go(SINK, SINK_TIME)


# --- the water --------------------------------------------------------------

func _flick() -> void:
	_v = minf(_v + _range(FLICK) * lerpf(1.0, 1.3, boldness), FLICK_MAX)
	kick = clampf(_v / FLICK_MAX, 0.4, 1.0)
	_flick_in = _irregular(FLICK_GAP, 0.35, 2.2)


# forward, braked by the water, turning towards the target in a curve
func _swim(dt: float, turn: float, flicks := true) -> void:
	var to := _target - pos
	var open := area.grow(-length * WALL)
	if turn > 0.0 and not _home_now and not (open.has_point(pos) and open.has_point(pos + dir() * _v * WALL_AHEAD)):
		turn = maxf(turn, WALL_TURN)
		if dir().dot(area.get_center() - pos) < 0.0:
			to = area.get_center() - pos
	if flicks and turn > 0.0:
		_flick_in -= dt
		if _flick_in <= 0.0 and absf(angle_difference(heading, to.angle())) < FLICK_AHEAD:
			_flick()
	var turned := 0.0
	if turn > 0.0:
		# tight enough to arrive, rather than circle it for ever
		var most: float = TURN_MAX[1] if _home_now else TURN_MAX[0]
		var rate := clampf(2.5 * _v / maxf(to.length(), 1.0), turn, most)
		turned = clampf(angle_difference(heading, to.angle()), -rate * dt, rate * dt)
		heading += turned
	bend = lerpf(bend, clampf(turned / dt / 5.0, -1.0, 1.0), 1.0 - exp(-dt * 9.0))
	_v *= exp(-DRAG * dt)
	var was := pos
	pos += dir() * _v * dt
	var edge := area.grow(-2.0)
	pos = pos.clamp(edge.position, edge.end)
	speed = was.distance_to(pos) / dt


func _ring() -> void:
	rings.append(Vector3(pos.x, pos.y, 0.0))


# --- choosing ---------------------------------------------------------------

# close enough to brake now
func _there() -> bool:
	return pos.distance_to(_target) < maxf(length * 0.35, _v / BRAKE)


# braking now, it would come to rest in plain sight, clear of the side of the
# screen, and not pass under a pad
func _can_stop() -> bool:
	var rest := pos + dir() * (_v / BRAKE + DRIFT / DRAG)
	if not area.grow(-length * WALL * 0.6).has_point(rest):
		return false
	for m in mounds:
		if _under(Geometry2D.get_closest_point_to_segment(m, pos, rest)):
			return false
	return true


# open water, further out when bold: the easiest to turn to of a few
func _spot() -> Vector2:
	var best := pos
	var best_score := INF
	for i in range(SPOTS):
		var p := _water()
		var way := p - pos
		var score := absf(angle_difference(heading, way.angle())) + maxf(0.0, 1.5 - way.length() / length) * 2.0
		if score < best_score:
			best_score = score
			best = p
	return best


func _water() -> Vector2:
	var reach := lerpf(0.45, 0.9, boldness)
	var p := mounds[mound].lerp(area.get_center(), rng.randf_range(0.5, 1.0) * reach + 0.2)
	return _open(p + Vector2.from_angle(rng.randf() * TAU) * length * rng.randf_range(0.4, 2.0))
