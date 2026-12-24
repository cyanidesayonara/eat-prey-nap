extends "res://tests/check.gd"

# The whole scene: start screen, play through real input events, the exit,
# Back, pausing, safe area, and what the export promises.

const Screen := preload("res://src/screen.gd")
const Session := preload("res://src/sim/session.gd")
const Brain := preload("res://src/sim/mouse_brain.gd")

var m: Node2D


func _initialize() -> void:
	call_deferred("_run")


func _touch(i: int, px: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = px
	e.pressed = down
	m._input(e)


func _click(button: int, px: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.position = px
	e.pressed = down
	m._input(e)


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = down
	m._input(e)


func _tap_button(id: String) -> void:
	for b: Dictionary in m.start.buttons:
		if b["id"] == id:
			_touch(0, (b["rect"] as Rect2).get_center(), true)
			_touch(0, Vector2.ZERO, false)
			return
	check(false, "button %s exists" % id)


func _run() -> void:
	root.size = Vector2i(1280, 800)
	m = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	await process_frame
	m.set_process(false)
	m.paused = false
	check(not quit_on_go_back, "Back does not quit by itself")
	check(m.start.visible and not m.playing, "opens on the start screen")
	var screen := Rect2(Vector2.ZERO, m.get_viewport_rect().size)
	for b: Dictionary in m.start.buttons:
		check(screen.encloses(b["rect"]), "button %s is on screen" % b["id"])
		check(not (b["rect"] as Rect2).intersects(Rect2(m.start.logo.position - Vector2.ONE * m.start.logo.width * 0.5, Vector2.ONE * m.start.logo.width)), "the logo is clear of button %s" % b["id"])

	_tap_button("palette1")
	_tap_button("size2")
	check(m.settings.palette == 1 and m.settings.size == 2, "palette and size are chosen")
	check(is_equal_approx(m.brain.length, 55.0), "the prey takes that size in mm (%.1f)" % m.brain.length)
	m.seed_value = 3
	_tap_button("play")
	check(m.playing and not m.start.visible, "plays")

	# a touch acts during its own event
	_run_until_sniff()
	_touch(0, m.brain.pos * m.ppm, true)
	check(m.brain.difficulty.good_tries == 1, "a touch on the mouse is a good try at once")
	_touch(0, Vector2.ZERO, false)

	m.on_back()
	check(m.playing, "Back does nothing during play")

	# a tap on Esc is a cat on the keyboard; holding it is a human
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	for i in range(150):
		m._process(1.0 / 60.0)
	check(m.playing, "a tap on Esc does nothing")
	_key(KEY_ESCAPE, true)
	for i in range(100):
		m._process(1.0 / 60.0)
	check(m.playing, "nor does holding it for less than 2 seconds")
	for i in range(30):
		m._process(1.0 / 60.0)
	check(not m.playing, "holding Esc for 2 seconds leaves")
	_key(KEY_ESCAPE, false)
	_tap_button("play")
	m.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(not m.playing and not auto_accept_quit, "closing the window in play only leaves play")
	_tap_button("play")

	# the pinning switch, where there is pinning
	m.start.can_pin = true
	m.to_start()
	_tap_button("pin")
	check(not m.settings.pin, "pinning can be turned off")
	_tap_button("pin")
	m.start.can_pin = false
	_tap_button("play")

	# pausing drops paws and stops time
	_touch(3, Vector2(300, 300), true)
	m.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var t: float = m.play_t
	m._process(0.5)
	check(m.paused and m.paws.touches.is_empty() and m.play_t == t, "pauses in the background")
	m.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	m._process(0.016)
	check(m.play_t > t, "and goes on")

	# a tablet that slept wakes with the whole night in one frame
	var hunted: float = m.session.hunted
	m._process(3600.0)
	check(m.session.hunting() and m.session.hunted - hunted < 1.0, "a long sleep does not use up the hunt (%.0f s)" % (m.session.hunted - hunted))
	_touch(0, Vector2(8, 8), true)
	_touch(1, Vector2(m.get_viewport_rect().size) - Vector2(8, 8), true)
	m._process(5.0)
	check(m.playing, "nor does one slow frame count as holding the corners")
	_touch(0, Vector2.ZERO, false)
	_touch(1, Vector2.ZERO, false)

	# the corners, through real touches
	var win: Vector2 = m.get_viewport_rect().size
	_touch(0, Vector2(8, 8), true)
	_touch(1, win - Vector2(8, 8), true)
	for i in range(125):
		m._process(1.0 / 60.0)
	check(not m.playing and m.start.visible, "two corners leave to the start screen")

	# and on a PC: right click leaves a paw in one corner, left holds the other
	m.paws.clear()
	_tap_button("play")
	_click(MOUSE_BUTTON_RIGHT, Vector2(8, 8), true)
	_click(MOUSE_BUTTON_RIGHT, Vector2(8, 8), false)
	_click(MOUSE_BUTTON_LEFT, win - Vector2(8, 8), true)
	for i in range(125):
		m._process(1.0 / 60.0)
	check(not m.playing, "the corners work with a mouse too")

	_tap_button("play")
	_run_until_sniff()
	_click(MOUSE_BUTTON_LEFT, m.brain.pos * m.ppm, true)
	check(m.brain.difficulty.good_tries == 1, "a click on the mouse is a good try")
	_click(MOUSE_BUTTON_LEFT, Vector2.ZERO, false)

	_whole_session()
	_other_prey()
	_mix()

	# safe area
	Screen.test_insets = Vector4(60, 30, 40, 20)
	m.relayout()
	check(m.brain.area.position.is_equal_approx(Vector2(60, 30) / m.ppm), "prey keeps inside the safe area")
	check(m.paws.bounds == m.brain.area, "and so do the exit corners")
	Screen.test_insets = Vector4(-1, -1, -1, -1)

	_export_promises()
	m.free()
	await process_frame
	finish()


# prey, eat, nap: from the first mouse to the dark, and out again
func _whole_session() -> void:
	m.to_start()
	_tap_button("hunt0")
	check(m.settings.hunt == 0, "the length of the hunt is chosen")
	_tap_button("play")
	check(is_equal_approx(m.session.hunt, 180.0), "and used")
	m.session.hunt = 5.0
	for i in range(60 * 6):
		m._process(1.0 / 60.0)
	check(m.brain.tired, "the last mouse is tired")
	for i in range(60 * 120):
		m._process(1.0 / 60.0)
		if m.brain.state == Brain.SNIFF:
			break
	_touch(0, m.brain.pos * m.ppm, true)
	_touch(0, Vector2.ZERO, false)
	check(m.brain.difficulty.catches == 1, "one good try catches it")
	for i in range(60 * 10):
		m._process(1.0 / 60.0)
	check(m.session.phase == Session.EAT, "then it is time for a treat")
	var numbers: String = m.start.report
	_touch(0, m.brain.pos * m.ppm, true)
	_touch(0, Vector2.ZERO, false)
	check(m.brain.state == Brain.HIDDEN, "a paw brings nothing back")
	for i in range(60 * 70):
		m._process(1.0 / 60.0)
	check(m.session.phase == Session.DARK, "then it is dark")
	var win: Vector2 = m.get_viewport_rect().size
	_touch(0, Vector2(8, 8), true)
	_touch(1, win - Vector2(8, 8), true)
	for i in range(125):
		m._process(1.0 / 60.0)
	check(not m.playing and m.start.visible, "the corners lead out of the dark")
	check(m.start.report == numbers and "1 catches" in numbers, "the report is the hunt's: " + m.start.report)


# the bug and the fish, through the same screen
func _other_prey() -> void:
	for k in range(1, 3):
		m.to_start()
		_tap_button("prey%d" % k)
		var kind: String = m.Settings.PREY[k]
		check(m.settings.prey == k, "%s is chosen" % kind)
		_tap_button("play")
		check(m.brain.get_script() == m.BRAINS[k] and m.prey == m.views[k], "%s plays" % kind)
		check(m.prey.visible and not m.views[0].visible, "and the mouse does not show")
		for i in range(60 * 60):
			m._process(1.0 / 60.0)
			if m.brain.is_out() and m.brain.t > 0.2:
				break
		_touch(0, m.brain.pos * m.ppm, true)
		_touch(0, Vector2.ZERO, false)
		check(m.brain.difficulty.good_tries == 1, "a touch on the %s is a good try" % kind)
		m.session.hunt = 1.0
		for i in range(60 * 200):
			m._process(1.0 / 60.0)
			if m.session.phase == Session.EAT:
				break
		check(m.session.phase == Session.EAT and m.brain.is_home(), "the %s goes home for the treat" % kind)
	m.to_start()
	_tap_button("prey0")
	_tap_button("play")
	check(m.prey == m.views[0] and m.views[0].visible, "and back to the mouse")


# another prey each time, on a floor that stays as it is
func _mix() -> void:
	m.to_start()
	_tap_button("prey3")
	_tap_button("play")
	check(m.mix != null, "a mix plays")
	var seen := {}
	var swaps := 0
	var moved := 0
	var shown := 0
	var crumbs_gone := 0
	var lost := 0
	var unseen := 0
	var mounds: Array = m.brain.mounds.duplicate()
	var tried := 0
	for i in range(60 * 60 * 12):
		var before: RefCounted = m.brain
		var crumbs: int = m.brain.crumbs.size()
		m._process(1.0 / 60.0)
		seen[m.kind] = true
		moved += 0 if m.brain.mounds == mounds else 1
		lost += 0 if m.brain.difficulty.good_tries == tried else 1
		if m.brain != before:
			swaps += 1
			shown += 0 if before.is_home() and m.brain.state == Brain.HIDDEN else 1
			crumbs_gone += 0 if m.brain.crumbs.size() >= crumbs else 1
			unseen += 0 if m.prey == m.views[m.kind] and m.prey.visible and m.prey.brain == m.brain else 1
		elif m.brain.is_out() and i % 200 == 0:
			_touch(0, m.brain.pos * m.ppm, true)
			_touch(0, Vector2.ZERO, false)
			tried = m.brain.difficulty.good_tries
	check(seen.size() == 3 and swaps > 15, "all three come out (%d swaps in 12 minutes)" % swaps)
	check(moved == 0 and crumbs_gone == 0 and m.mounds.kind == "mouse", "the mounds and the crumbs stay as they were")
	check(shown == 0, "a swap is never seen")
	check(unseen == 0, "and the right one is drawn")
	check(lost == 0 and tried > 5, "the cat's record goes on from one to the next (%d good tries)" % tried)
	m.to_start()
	check(m.tries[0] + m.tries[1] + m.tries[2] == tried and "the mix" in m.start.report, "the report counts them apart: " + m.start.report)
	_tap_button("play")
	m.session.hunt = 1.0
	for i in range(60 * 200):
		m._process(1.0 / 60.0)
		if m.session.phase == Session.EAT:
			break
	check(m.session.phase == Session.EAT and m.brain.is_home(), "a mix ends with the treat too")
	m.to_start()
	_tap_button("prey0")
	_tap_button("play")
	check(m.mix == null and m.kind == 0, "and the mouse alone again")


func _run_until_sniff() -> void:
	for i in range(60 * 60):
		m._process(1.0 / 60.0)
		if m.brain.state == Brain.SNIFF:
			return
	check(false, "reached a sniff")


func _export_promises() -> void:
	var cfg := FileAccess.get_file_as_string("res://export_presets.cfg")
	check("permissions/internet=false" in cfg, "no internet permission")
	var granted := RegEx.create_from_string("permissions/\\w+=true")
	check(granted.search(cfg) == null, "no permissions at all")
	check('platform="Web"' in cfg and 'platform="Windows Desktop"' in cfg, "itch's web and Windows presets")
	check("variant/thread_support=false" in cfg, "the web build needs no special headers")
	check('min_sdk="24"' in cfg and 'target_sdk="36"' in cfg, "minSdk 24, targetSdk 36")
	check(int(ProjectSettings.get_setting("display/window/handheld/orientation")) == 4, "landscape, either way up")
	check(int(ProjectSettings.get_setting("application/run/max_fps")) == 0, "no frame cap")
	check(bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc")), "Android textures")
	for f: String in ["icon_foreground.png", "icon_background.png"]:
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://store/android/" + f))
		check(img != null and img.get_size() == Vector2i(432, 432), f + " is 432x432")
