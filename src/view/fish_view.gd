extends "res://src/view/prey_view.gd"

# Draws the fish the brain describes, from above: a body that bends from the
# head back, two side fins and a tail fin. Deeper down it is fainter, down to
# the field's own colour. Its ripples are faint rings.

const Brain := preload("res://src/sim/fish_brain.gd")

const JOINTS := 31
const WIDE := 0.150          # half its width, of its length, at its widest ...
const WIDEST := 0.36         # ... this far down the backbone
const NOSE_R := 0.076
const NARROW := 0.034        # and where the tail fin begins
# places along the backbone
const EYE := 4
const FIN_ROOT := 9
const MARK := [6, 23]
const SPAN := 0.80           # nose to the root of the tail fin
const FIN := 0.26
const RING_R := [3.0, 26.0]  # mm, from first to last

var _swim := 0.0
var _joints := PackedVector2Array()


func step(dt: float) -> void:
	super(dt)
	var fish: Brain = brain
	var beat := 2.6 + fish.kick * 15.0 + brain.speed * 0.02
	if brain.state == Brain.PINNED:
		beat = 40.0
	_swim += beat * dt


func _draw() -> void:
	if brain == null:
		return
	var fish: Brain = brain
	for r in fish.rings:
		var f := r.z / Brain.RING_TIME
		draw_circle(Vector2(r.x, r.y) * ppm, lerpf(RING_R[0], RING_R[1], sqrt(f)) * ppm,
			_pale(lerpf(0.72, 1.0, f)), false, lerpf(1.3, 0.5, f) * ppm, true)
	if brain.state == Brain.HIDDEN:
		return
	var l := brain.length * ppm * (1.0 - 0.10 * fish.depth)
	var col := _pale(fish.depth)
	_bend(fish, l)
	_draw_fins(l, col)
	var widths := PackedFloat32Array()
	for i in range(JOINTS):
		widths.append(_width(float(i) / float(JOINTS - 1)) * l)
	_strip(0, JOINTS - 1, widths, col)
	# the strip's first steps are coarse: a round nose over them
	_dot(_joints[0].lerp(_joints[3], NOSE_R / (SPAN * 3.0 / float(JOINTS - 1))), l * NOSE_R, col)
	# a paler line down the back, and an eye on each side; caught, it rolls
	# over and the line is a belly
	var mark := col.lerp(field, 0.42)
	for i in range(JOINTS):
		var f := clampf(float(i - MARK[0]) / float(MARK[1] - MARK[0]), 0.0, 1.0)
		widths[i] = l * (0.012 + sin(PI * sqrt(f)) * lerpf(0.016, 0.085, _roll))
	_strip(MARK[0], MARK[1], widths, mark)
	var side := (_joints[EYE - 1] - _joints[EYE + 1]).normalized().orthogonal()
	for s: float in [-1.0, 1.0]:
		_dot(_joints[EYE] + side * s * l * 0.078, l * 0.022 * (1.0 - _roll), mark)


# half the body's width, from the nose (0) to the tail fin (1): a round head,
# then a long taper
func _width(f: float) -> float:
	if f < WIDEST:
		return WIDE * sqrt(1.0 - pow(1.0 - f / WIDEST, 2.0))
	return lerpf(NARROW, WIDE, 0.5 + 0.5 * cos(PI * (f - WIDEST) / (1.0 - WIDEST)))


# the backbone in pixels, nose first: a wave that grows towards the tail, on
# top of the turn it is in
func _bend(fish: Brain, l: float) -> void:
	_joints.resize(JOINTS)
	var amp := 0.10 + fish.kick * 0.42
	if brain.state == Brain.PINNED:
		amp = 0.75
	elif brain.state == Brain.CAUGHT:
		amp = 0.16
	var seg := l * SPAN / float(JOINTS - 1)
	var at := brain.pos * ppm + brain.dir() * l * Brain.NOSE
	for i in range(JOINTS):
		_joints[i] = at
		var f := float(i) / float(JOINTS - 1)
		var a := sin(_swim - f * 3.4) * amp * f - fish.bend * f * 1.1
		at -= Vector2.from_angle(brain.heading + a) * seg


func _draw_fins(l: float, col: Color) -> void:
	# the side fins fan slowly while it hangs still
	var root := _joints[FIN_ROOT]
	var back := (_joints[FIN_ROOT + 2] - _joints[FIN_ROOT - 2]).normalized()
	var fan := sin(_clock * 4.6) * 0.22 if brain.state == Brain.HOVER else 0.0
	for s: float in [-1.0, 1.0]:
		var a := root + back.orthogonal() * s * l * 0.11
		var way := back.rotated((-0.85 + fan * s) * s)
		var tip := a + way * l * 0.20
		_fill([a - back * l * 0.05, a.lerp(tip, 0.6) - back * l * 0.02, tip, tip + back * l * 0.04,
			a.lerp(tip, 0.5) + back * l * 0.09, a + back * l * 0.10], col, l)
	# the tail fin trails a little behind the tail's own swing
	var end := _joints[JOINTS - 2]
	var along := (end - _joints[JOINTS - 8]).normalized().rotated(sin(_swim - 4.6) * 0.22)
	var side := along.orthogonal()
	var fin := [Vector2(0.0, 0.030), Vector2(0.09, 0.055), Vector2(FIN, 0.150), Vector2(FIN * 0.80, 0.060),
		Vector2(FIN * 0.68, 0.0)]
	var pts := []
	for v: Vector2 in fin:
		pts.append(end + (along * v.x + side * v.y) * l)
	for i in range(fin.size() - 2, -1, -1):
		pts.append(end + (along * fin[i].x - side * fin[i].y) * l)
	_fill(pts, col, l)


# a piece of the body: down one side of the backbone and up the other
func _strip(from: int, to: int, widths: PackedFloat32Array, col: Color) -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in range(from, to + 1):
		var n := (_joints[maxi(i - 1, 0)] - _joints[mini(i + 1, JOINTS - 1)]).normalized().orthogonal()
		left.append(_joints[i] + n * widths[i])
		right.append(_joints[i] - n * widths[i])
	for i in range(to - from):
		for tri: Array in [[left[i], left[i + 1], right[i]], [left[i + 1], right[i + 1], right[i]]]:
			var p := PackedVector2Array(tri)
			# a point is no triangle
			if absf((p[1] - p[0]).cross(p[2] - p[0])) > 0.01:
				draw_colored_polygon(p, col)
	# soft edges, over the seams
	right.reverse()
	left.append_array(right)
	left.append(left[0])
	draw_polyline(left, col, 1.5, true)


func _fill(pts: Array, col: Color, l: float) -> void:
	var p := PackedVector2Array(pts)
	draw_colored_polygon(p, col)
	p.append(p[0])
	draw_polyline(p, col, l * 0.025, true)
