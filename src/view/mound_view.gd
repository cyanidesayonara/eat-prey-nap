extends Node2D

# The hiding places, drawn over the prey so that it really goes underneath:
# plain soft mounds for the mouse, leaves for the bug, lily pads for the fish.

const Prey := preload("res://src/sim/prey_brain.gd")

const LEAF_LONG := 1.5       # of the cover's radius, half its length
const LEAF_WIDE := 1.08      # and half its width: it covers the whole circle
const NOTCH := 0.26          # rad, half a lily pad's cut

var brain: Prey
var kind := "mouse"
var pal: Dictionary
var ppm := 4.0


func _draw() -> void:
	if pal.is_empty():
		return
	for i in range(brain.mounds.size()):
		var c := brain.mounds[i] * ppm
		var r := brain.mound_r * ppm
		# which way is out: towards the middle of the floor
		var out := (brain.area.get_center() - brain.mounds[i]).angle()
		match kind:
			"bug":
				_leaf(c, r, out + PI * 0.5 + [0.18, -0.22, 0.12, -0.15][i % 4])
			"fish":
				_pad(c, r, out + PI + [0.5, -0.6, 0.4, -0.5][i % 4])
			_:
				draw_circle(c, r, pal["mound"], true, -1.0, true)
				_ring(c, r)


func _ring(c: Vector2, r: float) -> void:
	draw_circle(c, r - 0.6 * ppm, pal["lip"], false, 1.2 * ppm, true)


# two arcs that meet in points, a rib and a stalk
func _leaf(c: Vector2, r: float, turn: float) -> void:
	var a := LEAF_LONG * r
	var w := LEAF_WIDE * r
	var arc := (a * a + w * w) / (2.0 * w)
	var half := asin(a / arc)
	var pts := PackedVector2Array()
	for s: float in [1.0, -1.0]:
		for k in range(24):
			var f := lerpf(-half, half, float(k) / 24.0) * s
			pts.append(c + Vector2(sin(f) * arc, (cos(f) * arc - (arc - w)) * s).rotated(turn))
	draw_colored_polygon(pts, pal["mound"])
	pts.append(pts[0])
	draw_polyline(pts, pal["lip"], 1.2 * ppm, true)
	var along := Vector2.from_angle(turn)
	draw_line(c - along * a, c + along * (a + r * 0.28), pal["lip"], 1.2 * ppm, true)


func _pad(c: Vector2, r: float, cut: float) -> void:
	var pts := PackedVector2Array([c + Vector2.from_angle(cut) * r * 0.62])
	for k in range(49):
		pts.append(c + Vector2.from_angle(cut + NOTCH + (TAU - 2.0 * NOTCH) * float(k) / 48.0) * r)
	draw_colored_polygon(pts, pal["mound"])
	pts.append(pts[0])
	draw_polyline(pts, pal["lip"], 1.2 * ppm, true)
