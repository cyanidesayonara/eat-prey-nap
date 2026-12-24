extends Node2D

# What every prey's view shares. Works in millimetres and scales as it draws:
# a scaled node would blow up the one-pixel antialias feather into a blur.

const Prey := preload("res://src/sim/prey_brain.gd")

var brain: Prey
var ppm := 4.0
var color := Color.BLACK
var field := Color.WHITE

var _clock := 0.0
var _roll := 0.0             # 0 as it should be, 1 caught


func step(dt: float) -> void:
	_clock += dt
	_roll = move_toward(_roll, 1.0 if brain.state == Prey.CAUGHT else 0.0, dt * 5.0)
	queue_redraw()


# the screen changed under it
func reset() -> void:
	pass


# paler than the prey, still of its colour: 0 the prey, 1 the field
func _pale(f: float) -> Color:
	return color.lerp(field, f)


func _dot(c: Vector2, r: float, col: Color) -> void:
	draw_circle(c, r, col, true, -1.0, true)


# a line with round ends
func _limb(a: Vector2, b: Vector2, w: float, col: Color) -> void:
	draw_line(a, b, col, w, true)
	_dot(a, w * 0.5, col)
	_dot(b, w * 0.5, col)


# a soft closed shape through control points (Chaikin corner cutting)
func _blob(ctrl: Array, k: float, col: Color) -> void:
	var p := PackedVector2Array()
	for v: Vector2 in ctrl:
		p.append(v * k * 1.06)
	for _r in range(3):
		var q := PackedVector2Array()
		for i in range(p.size()):
			var b := p[(i + 1) % p.size()]
			q.append(p[i].lerp(b, 0.25))
			q.append(p[i].lerp(b, 0.75))
		p = q
	draw_colored_polygon(p, col)
	p.append(p[0])
	draw_polyline(p, col, k * 0.02, true)
