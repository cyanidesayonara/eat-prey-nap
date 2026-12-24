extends SceneTree

# Pictures for the store pages, drawn by the game's own views, into build/art/
# (gitignored: they are uploaded by hand, not committed). Needs a display:
#   godot --path . --script res://tools/store_art.gd

const Prey := preload("res://src/sim/prey_brain.gd")
const Mouse := preload("res://src/sim/mouse_brain.gd")
const Bug := preload("res://src/sim/bug_brain.gd")
const Fish := preload("res://src/sim/fish_brain.gd")
const Session := preload("res://src/sim/session.gd")
const FieldView := preload("res://src/view/field_view.gd")
const MoundView := preload("res://src/view/mound_view.gd")
const Palette := preload("res://src/view/palette.gd")

const LogoView := preload("res://src/view/logo_view.gd")

const OUT := "res://build/art/"
const SHOT := Vector2i(2560, 1600)       # a tablet's screen, 16:10
const SHOT_DPI := 260.0

var m: Node2D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	# or Godot would import them, and pack them into the game
	FileAccess.open(OUT + ".gdignore", FileAccess.WRITE).close()
	m = (load("res://main.tscn") as PackedScene).instantiate()
	m.set_process(false)

	await _art("itch_cover_630x500", Vector2i(630, 500), 5.0, 92,
		[[0, Vector2(88, 52), -0.5, 44.0]], [["mouse", Vector2(126, 100), 27.0]])
	await _art("play_feature_1024x500", Vector2i(1024, 500), 5.0, 92,
		[[0, Vector2(96, 36), -0.45, 40.0], [1, Vector2(128, 78), 0.35, 34.0], [2, Vector2(168, 36), 0.5, 44.0]],
		[["mouse", Vector2(66, 100), 22.0], ["bug", Vector2(202, 88), 20.0]])

	await _icon("play_icon_512", 512)
	await _screens()
	print("in ", ProjectSettings.globalize_path(OUT))
	quit()


# title on the left, one word a line and all of one size; prey on the right.
# prey: [kind, mm, heading, length]; cover: [kind, mm, radius]
func _art(file: String, size: Vector2i, ppm: float, title: int, prey: Array, cover: Array) -> void:
	var pal: Dictionary = Palette.ALL[0]
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var area := Rect2(Vector2.ZERO, Vector2(size) / ppm)
	var none := Mouse.new()
	none.setup(area, 20.0, 1)
	none.crumbs.clear()
	var field := FieldView.new()
	field.brain = none
	field.pal = pal
	field.ppm = ppm
	field.bounds = area
	vp.add_child(field)
	for c: Array in cover:
		var b := Mouse.new()
		b.setup(area, 20.0, 1)
		b.mounds.assign([c[1]])
		b.mound_r = c[2]
		var v := MoundView.new()
		v.brain = b
		v.kind = c[0]
		v.pal = pal
		v.ppm = ppm
		vp.add_child(v)
	for p: Array in prey:
		var b: Prey = m.BRAINS[p[0]].new()
		b.setup(Rect2(0, 0, 1000, 1000), p[3], 1)
		b.mounds.assign([Vector2(-500, -500)])
		b.state = [Mouse.SNIFF, Bug.STOP, Fish.GLIDE][p[0]]
		b.pos = p[1]
		b.heading = p[2]
		var v: Node2D = m.views[p[0]].get_script().new()
		v.brain = b
		v.ppm = ppm
		v.color = pal["prey"]
		v.field = pal["field"]
		if b is Mouse:
			_curl(v, b)
		elif b is Fish:
			b.depth = 0.0
			b.kick = 0.5
			b.bend = 0.4
		vp.add_child(v)
	var words := Label.new()
	words.text = "Eat\nPrey\nNap"
	words.add_theme_font_size_override("font_size", title)
	words.add_theme_constant_override("line_spacing", -int(title * 0.30))
	words.add_theme_color_override("font_color", pal["prey"])
	vp.add_child(words)
	words.position = Vector2(size.y * 0.13, (size.y - words.get_minimum_size().y) * 0.5)
	for i in range(3):
		await process_frame
	_save(vp.get_texture().get_image(), file)
	vp.queue_free()


# the app's icon as in make_icon.gd, square: Google Play rounds it itself
func _icon(file: String, px: int) -> void:
	var pal: Dictionary = Palette.ALL[0]
	var vp := SubViewport.new()
	vp.size = Vector2i(px, px) * 2
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var bg := ColorRect.new()
	bg.color = pal["prey"]
	bg.size = Vector2(vp.size)
	vp.add_child(bg)
	var v := LogoView.new()
	v.curled = true
	v.ink = pal["prey"]
	v.field = pal["field"]
	v.width = vp.size.x * 1.32
	v.position = Vector2(vp.size) * 0.5
	vp.add_child(v)
	for i in range(3):
		await process_frame
	var img := vp.get_texture().get_image()
	img.resize(px, px, Image.INTERPOLATE_LANCZOS)
	_save(img, file)
	vp.queue_free()


# the icon's tail
func _curl(v: Node2D, b: Prey) -> void:
	b.tail_out = 1.0
	v.tail.resize(v.TAIL_N)
	var p := b.pos - b.dir() * b.length * Mouse.RUMP
	for i in range(v.TAIL_N):
		v.tail[i] = p
		p += (-b.dir()).rotated(-0.14 * i) * b.length * Mouse.TAIL_LEN / (v.TAIL_N - 1)


# the game as it is, on a tablet
func _screens() -> void:
	var vp := SubViewport.new()
	vp.size = SHOT
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	vp.add_child(m)
	m.set_process(false)
	m.settings.path = ""
	m.settings.dpi = SHOT_DPI
	m.windowed = true
	m.seed_value = 6
	# [name, prey, palette, state to wait for]
	for s: Array in [["1_mouse", 0, 0, Mouse.SNIFF], ["2_bug", 1, 0, Bug.STOP], ["3_fish", 2, 0, Fish.GLIDE],
			["4_mouse_night", 0, 1, Mouse.FREEZE], ["5_fish_grey", 2, 2, Fish.GLIDE]]:
		m.settings.prey = s[1]
		m.settings.palette = s[2]
		m.to_play(false)
		for i in range(60 * 120):
			m.paused = false
			m._process(1.0 / 60.0)
			var b: Prey = m.brain
			# well out on the floor
			if b.state == s[3] and b.t > 0.3 and b.pos.distance_to(b.area.get_center()) < b.area.size.y * 0.25:
				break
		await _screen(vp, s[0])
	m.settings.palette = 0
	m.settings.prey = 0
	m.to_play(false)
	m.session.phase = Session.EAT
	m.rest.queue_redraw()
	await _screen(vp, "6_treat")


func _screen(vp: SubViewport, file: String) -> void:
	for i in range(3):
		await process_frame
	_save(vp.get_texture().get_image(), "screen_" + file)


func _save(img: Image, file: String) -> void:
	img.convert(Image.FORMAT_RGB8)       # Google Play takes no transparency
	img.save_png(OUT + file + ".png")
