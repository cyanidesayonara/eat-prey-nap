extends Node2D

# After the hunt: a word to the human about the treat, then the dark. It lies
# over the floor, and there is nothing on it for a cat to chase.

const Session := preload("res://src/sim/session.gd")

const DARKEST := 0.97        # the way out stays just readable
const TITLE := 11.0          # mm
const LINE := 4.5

var session: Session
var pal: Dictionary
var ppm := 4.0
var bounds := Rect2()        # the whole window, px
var way_out := ""


func _draw() -> void:
	if session == null or session.hunting() or pal.is_empty():
		return
	var c := bounds.get_center()
	if session.phase == Session.EAT:
		# clear of the mounds, which stay where they were
		_centred(c, "Time for a treat", TITLE, pal["prey"])
		_centred(c + Vector2(0.0, LINE * 2.0 * ppm), "A real one, for your cat. The screen will go dark by itself.", LINE, pal["prey"])
		return
	var dusk := session.dusk()
	draw_rect(bounds.grow(5.0), Color(0.0, 0.0, 0.0, dusk * DARKEST))
	_centred(c, way_out, LINE, Color(0.42, 0.40, 0.34, dusk))


func _centred(at: Vector2, s: String, mm: float, col: Color) -> void:
	var font := ThemeDB.fallback_font
	var fs := maxi(int(mm * ppm), 6)
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var room := bounds.size.x * 0.86
	if w > room:
		fs = maxi(int(fs * room / w), 6)
		w = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, at - Vector2(w * 0.5, 0.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
