extends "res://src/view/prey_view.gd"

# Draws the bug the brain describes: an oval back with a seam, a small head,
# six jointed legs and two long feelers.

const Brain := preload("res://src/sim/bug_brain.gd")

const LEG := 0.050           # widths, of a body length
const FEELER := 0.040
const HIPS := [0.17, 0.0, -0.17]
const FEET := [0.34, -0.02, -0.38]

var _gait := 0.0
var _flat := 0.0             # 0 on its feet, 1 on its back


func step(dt: float) -> void:
	super(dt)
	_gait += brain.speed * dt / maxf(brain.length, 1.0) * 14.0
	var back := brain.state in [Brain.PINNED, Brain.CAUGHT]
	_flat = move_toward(_flat, 1.0 if back else 0.0, dt * 9.0)


func _draw() -> void:
	if brain == null or brain.state == Brain.HIDDEN:
		return
	var l := brain.length * ppm
	if brain.state == Brain.TELL:
		_draw_tell(l)
		return
	var bug: Brain = brain
	var rock := 0.0
	if brain.state == Brain.PINNED:
		rock = sin(_clock * 31.0) * 0.22
	elif brain.state == Brain.CAUGHT:
		rock = sin(_clock * 7.0) * 0.05
	# off the floor it is nearer to the eye
	draw_set_transform(brain.pos * ppm, brain.heading + rock, Vector2.ONE * (1.0 + bug.air * 0.16))
	if bug.air > 0.02:
		_draw_wings(l, bug.air)
	_draw_legs(l)
	_draw_feelers(l)
	_blob([Vector2(0.20, 0.0), Vector2(0.19, 0.15), Vector2(0.0, 0.225), Vector2(-0.26, 0.19),
		Vector2(-0.45, 0.0), Vector2(-0.26, -0.19), Vector2(0.0, -0.225), Vector2(0.19, -0.15)], l, color)
	_dot(Vector2(0.24, 0.0) * l, l * 0.125, color)
	_dot(Vector2(0.37, 0.0) * l, l * 0.075, color)
	if _flat < 0.5:
		var seam := _pale(0.45)
		draw_line(Vector2(0.13, 0.0) * l, Vector2(-0.39, 0.0) * l, seam, l * 0.022, true)
		draw_line(Vector2(0.135, -0.135) * l, Vector2(0.135, 0.135) * l, seam, l * 0.022, true)
	else:
		# belly up: paler, in rings
		_blob([Vector2(0.14, 0.0), Vector2(0.10, 0.11), Vector2(-0.10, 0.14), Vector2(-0.34, 0.0),
			Vector2(-0.10, -0.14), Vector2(0.10, -0.11)], l, _pale(0.42))
		for x: float in [0.02, -0.08, -0.18]:
			draw_line(Vector2(x, -0.09) * l, Vector2(x, 0.09) * l, color, l * 0.018, true)
	draw_set_transform(Vector2.ZERO)


func _draw_legs(l: float) -> void:
	var dead := brain.state == Brain.DEAD
	for i in range(6):
		var s := 1.0 if i % 2 == 0 else -1.0
		var k := i / 2
		# three on the floor, three in the air, in turn
		var phase := _gait + (0.0 if (k + (i % 2)) % 2 == 0 else PI)
		var swing := 0.0
		var reach := 1.0
		if _flat > 0.5:
			# on its back they grab at nothing, quick at first, then hardly
			swing = sin(_clock * (27.0 if brain.state == Brain.PINNED else 4.0) + i * 1.9) * 0.10
			reach = 0.86
		elif dead:
			reach = 0.62
		elif brain.speed > 1.0:
			swing = sin(phase) * 0.09
		var hip := Vector2(HIPS[k], 0.12 * s)
		var foot := Vector2(lerpf(HIPS[k], FEET[k], reach) + swing, (0.17 + 0.24 * reach) * s)
		var knee := Vector2(lerpf(hip.x, foot.x, 0.35), lerpf(hip.y, foot.y, 0.68))
		_limb(hip * l, knee * l, l * LEG, color)
		_limb(knee * l, foot * l, l * LEG * 0.8, color)


func _draw_feelers(l: float) -> void:
	var dead := brain.state == Brain.DEAD
	for s: float in [-1.0, 1.0]:
		var a := 0.42
		if dead:
			a = 1.9              # folded back, and quite still
		elif brain.state in [Brain.STOP, Brain.POKE]:
			a += _wave(s)
		elif brain.speed > 1.0:
			a = 0.62
		var base := Vector2(0.41, 0.035 * s)
		var mid := base + Vector2.from_angle(a * s) * 0.19
		var tip := mid + Vector2.from_angle((a + 0.35) * s) * 0.20
		_limb(base * l, mid * l, l * FEELER, color)
		_limb(mid * l, tip * l, l * FEELER * 0.8, color)


# each feeler tests the air on its own, in fits and starts
func _wave(s: float) -> float:
	return sin(_clock * 5.3 + s * 1.7) * 0.22 + maxf(0.0, sin(_clock * 2.1 + s)) * sin(_clock * 15.0 + s) * 0.14


func _draw_wings(l: float, air: float) -> void:
	for s: float in [-1.0, 1.0]:
		var a := (2.05 + sin(_clock * 90.0) * 0.10) * s
		var way := Vector2.from_angle(a)
		var side := way.orthogonal()
		var root := Vector2(0.10, 0.08 * s)
		var span := 0.62 * minf(1.0, air * 3.0)
		_blob([root, root + (way * 0.45 + side * 0.13) * span, root + way * span,
			root + (way * 0.55 - side * 0.13) * span], l, _pale(0.55))


# only two feelers, over a leaf's edge
func _draw_tell(l: float) -> void:
	var rise := smoothstep(0.0, 0.3, brain.t)
	draw_set_transform((brain.mounds[brain.mound] + brain.out_dir * brain.mound_r) * ppm, brain.out_dir.angle())
	for s: float in [-1.0, 1.0]:
		var a := 0.35 + _wave(s) * 1.3
		var base := Vector2(-0.30 + 0.18 * rise, 0.05 * s)
		var mid := base + Vector2.from_angle(a * s) * 0.24
		var tip := mid + Vector2.from_angle((a + 0.3) * s) * 0.22 * rise
		_limb(base * l, mid * l, l * FEELER * 1.25, color)
		_limb(mid * l, tip * l, l * FEELER, color)
	draw_set_transform(Vector2.ZERO)
