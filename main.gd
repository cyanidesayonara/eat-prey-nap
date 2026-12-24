extends Node2D

# Wires the parts: start screen <-> play. The simulation is in
# millimetres; input divides by ppm (pixels per mm) and the views multiply.
#
# On a PC: left button is a paw. Right click leaves a second paw resting
# where it is (right click again lifts it). Holding Esc for 2 seconds goes back to the
# start screen, as two held corners do.
#
# Options after a "--": --play --watch --palette=N --size=N --dpi=N --seed=N
# --minutes=N (the hunt, 0 for no end) --prey=mouse|bug|fish|mix

const Prey := preload("res://src/sim/prey_brain.gd")
const MouseBrain := preload("res://src/sim/mouse_brain.gd")
const BugBrain := preload("res://src/sim/bug_brain.gd")
const FishBrain := preload("res://src/sim/fish_brain.gd")
const Mix := preload("res://src/sim/mix.gd")
const Session := preload("res://src/sim/session.gd")
const Paws := preload("res://src/input/paws.gd")
const Guard := preload("res://src/guard.gd")
const Screen := preload("res://src/screen.gd")
const Settings := preload("res://src/settings.gd")
const Palette := preload("res://src/view/palette.gd")
const PreyView := preload("res://src/view/prey_view.gd")
const MouseView := preload("res://src/view/mouse_view.gd")
const BugView := preload("res://src/view/bug_view.gd")
const FishView := preload("res://src/view/fish_view.gd")
const FieldView := preload("res://src/view/field_view.gd")
const MoundView := preload("res://src/view/mound_view.gd")
const RestView := preload("res://src/view/rest_view.gd")
const StartView := preload("res://src/view/start_view.gd")

const MOUSE_LEFT := 1000     # touch indexes for the PC's mouse buttons
const MOUSE_RIGHT := 1001
const DPI_STEP := 2.0
const MAX_FRAME := 0.1       # s: a longer one is a hitch, or a tablet that slept
# in the order of Settings.PREY; its last one, the mix, is any of them
const BRAINS: Array[GDScript] = [MouseBrain, BugBrain, FishBrain]

var settings := Settings.new()
var brain: Prey
var kind := 0                  # which of BRAINS is out; in a mix it changes
var mix: Mix
var tries: Array[int] = []     # good tries at each kind
var session := Session.new()
var paws := Paws.new()
var world := Node2D.new()
var field := FieldView.new()
var views: Array[PreyView] = [MouseView.new(), BugView.new(), FishView.new()]
var prey := views[0]         # the one in play
var mounds := MoundView.new()
var rest := RestView.new()
var start := StartView.new()

var playing := false
var paused := false
var ppm := 4.0
var play_t := 0.0
var seed_value := -1
var minutes := -1.0            # --minutes: instead of the setting
var windowed := false          # --windowed: no fullscreen while developing
var _esc := false
var _esc_t := 0.0
var _crumb_count := -1
var _went_home := false        # since the last one came out
var _tries_seen := 0


func _ready() -> void:
	get_tree().quit_on_go_back = false
	get_tree().auto_accept_quit = false
	# a press acts on its own event, not bundled with the frame's others
	Input.use_accumulated_input = false
	add_child(world)
	world.add_child(field)
	for v in views:
		world.add_child(v)
	world.add_child(mounds)
	world.add_child(rest)
	add_child(start)
	start.settings = settings
	start.can_pin = Guard.can_pin()
	start.chosen.connect(choose)
	if DisplayServer.get_name() == "headless":
		settings.path = ""
	else:
		settings.load_file()
	var go := ""
	for a in OS.get_cmdline_user_args():
		if a == "--play" or a == "--watch":
			go = a.substr(2)
		elif a.begins_with("--palette="):
			settings.palette = clampi(int(a.get_slice("=", 1)), 0, Palette.ALL.size() - 1)
		elif a.begins_with("--prey="):
			settings.prey = maxi(0, Settings.PREY.find(a.get_slice("=", 1)))
		elif a.begins_with("--size="):
			settings.size = clampi(int(a.get_slice("=", 1)), 0, Settings.SIZES_MM.size() - 1)
		elif a.begins_with("--dpi="):
			settings.dpi = float(a.get_slice("=", 1))
		elif a.begins_with("--minutes="):
			minutes = maxf(0.0, float(a.get_slice("=", 1)))
		elif a == "--windowed":
			windowed = true
		elif a.begins_with("--seed="):
			seed_value = int(a.get_slice("=", 1))
	_use_prey()
	get_tree().root.size_changed.connect(relayout)
	relayout()
	to_start()
	if go != "":
		choose(go)


# a new one of the chosen kind
func _use_prey() -> void:
	mix = Mix.new(seed_value) if settings.prey == Settings.MIX else null
	kind = mix.next(BRAINS.size()) if mix else settings.prey
	tries = [0, 0, 0]
	_tries_seen = 0
	_went_home = false
	brain = BRAINS[kind].new()
	brain.common = mix != null
	brain.setup(Rect2(0, 0, 270, 170), Settings.SIZES_MM[settings.size], seed_value)
	# plain mounds in a mix, whoever is under them: a floor that changed would
	# move, and a cat could not lie in wait
	mounds.kind = Settings.PREY[0 if mix else kind]
	_show_prey()


func _show_prey() -> void:
	prey = views[kind]
	for v in views:
		v.visible = v == prey
	field.brain = brain
	prey.brain = brain
	mounds.brain = brain
	var pal: Dictionary = Palette.ALL[settings.palette]
	prey.ppm = ppm
	prey.color = pal["prey"]
	prey.field = pal["field"]
	prey.reset()


# in a mix: once one is home, with nothing of it showing, another may take its
# place. One that a paw chased from its mound is still the same one.
func _step_mix(was: int) -> void:
	if brain.state != Prey.HIDDEN:
		_went_home = false
		return
	_went_home = _went_home or not was in [Prey.HIDDEN, Prey.TELL]
	if not _went_home or not brain.is_home() or brain.done:
		return
	_went_home = false
	var next := mix.next(BRAINS.size())
	if next == kind:
		return
	_count_tries()
	kind = next
	var b: Prey = BRAINS[kind].new()
	b.follow(brain)
	brain = b
	_show_prey()


func _count_tries() -> void:
	tries[kind] += brain.difficulty.good_tries - _tries_seen
	_tries_seen = brain.difficulty.good_tries


# --- layout -----------------------------------------------------------------

func relayout() -> void:
	ppm = Screen.px_per_mm(settings.dpi)
	var win := get_viewport_rect().size
	var ins := Screen.insets(get_window())
	var safe := Rect2(Vector2(ins.x, ins.y), win - Vector2(ins.x + ins.z, ins.y + ins.w))
	if safe.size.x < 1.0 or safe.size.y < 1.0:
		return               # a minimised window
	var safe_mm := Rect2(safe.position / ppm, safe.size / ppm)
	field.ppm = ppm
	mounds.ppm = ppm
	# a size change that changes nothing must not whisk the mouse away
	if brain.area != safe_mm or brain.length != Settings.SIZES_MM[settings.size]:
		brain.resize(safe_mm, Settings.SIZES_MM[settings.size])
	paws.bounds = safe_mm
	paws.clear()
	Sfx.enabled = settings.sound
	var pal: Dictionary = Palette.ALL[settings.palette]
	RenderingServer.set_default_clear_color(pal["field"])
	field.bounds = Rect2(Vector2.ZERO, win / ppm)
	field.pal = pal
	mounds.pal = pal
	_show_prey()
	rest.pal = pal
	rest.ppm = ppm
	rest.bounds = Rect2(Vector2.ZERO, win)
	field.queue_redraw()
	mounds.queue_redraw()
	rest.queue_redraw()
	start.ppm = ppm
	start.area = safe
	start.layout()


func to_start() -> void:
	# once the hunt is over the numbers are in: paws on a dark screen are not play
	if playing and session.hunting():
		_report()
	if playing and not windowed:
		Guard.leave()
	_keep_on(true)
	playing = false
	_esc = false
	paws.clear()
	start.visible = true
	world.visible = false
	start.layout()


func _report() -> void:
	_count_tries()
	var each := " (%d mouse, %d bug, %d fish)" % tries if mix else ""
	start.report = "Last time, the %s: %d:%02d, %d paws, %d good tries%s, %d catches, paws busy %d s." % [
		Settings.PREY[Settings.MIX if mix else kind], int(session.hunted / 60.0), int(session.hunted) % 60, paws.swats,
		brain.difficulty.good_tries, each, brain.difficulty.catches, int(paws.active_t)]


func to_play(watch: bool) -> void:
	_use_prey()
	brain.watch = watch
	session = Session.new()
	session.hunt = (minutes if minutes >= 0.0 else Settings.HUNTS_MIN[settings.hunt]) * 60.0
	rest.session = session
	rest.way_out = "To wake it, hold two opposite corners for 2 seconds%s" % ("" if OS.has_feature("mobile") else ", or hold Esc")
	paws = Paws.new()
	play_t = 0.0
	playing = true
	_esc = false
	if not windowed:
		Guard.enter(settings.pin)
	relayout()
	start.visible = false
	world.visible = true


func choose(id: String) -> void:
	match id:
		"play":
			to_play(false)
			return
		"watch":
			to_play(true)
			return
		"quit":
			get_tree().quit()
			return
		"sound":
			settings.sound = not settings.sound
		"pin":
			settings.pin = not settings.pin
		"dpi-", "dpi+":
			var now := ppm * Screen.MM_PER_INCH
			settings.dpi = clampf(now + (DPI_STEP if id == "dpi+" else -DPI_STEP), Settings.DPI[0], Settings.DPI[1])
		_:
			if id.begins_with("prey"):
				settings.prey = int(id.trim_prefix("prey"))
			elif id.begins_with("palette"):
				settings.palette = int(id.trim_prefix("palette"))
			elif id.begins_with("size"):
				settings.size = int(id.trim_prefix("size"))
			elif id.begins_with("hunt"):
				settings.hunt = int(id.trim_prefix("hunt"))
	relayout()
	settings.save_file()


# --- input ------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			paw_down(event.index, event.position)
		else:
			paws.release(event.index)      # a cancelled touch is a lifted one
	elif event is InputEventScreenDrag:
		paw_drag(event.index, event.position, event.relative, event.velocity)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				paw_down(MOUSE_LEFT, event.position)
			else:
				paws.release(MOUSE_LEFT)
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and playing:
			if paws.touches.has(MOUSE_RIGHT):
				paws.release(MOUSE_RIGHT)
			else:
				paw_down(MOUSE_RIGHT, event.position)
	elif event is InputEventMouseMotion:
		paw_drag(MOUSE_LEFT, event.position, event.relative, event.velocity)
	elif event is InputEventKey and event.keycode == KEY_ESCAPE and not event.echo:
		# held, not tapped: cats walk over keyboards
		_esc = event.pressed and playing
		_esc_t = 0.0


func paw_down(index: int, px: Vector2) -> void:
	if not playing:
		start.press(px)
		return
	if paused:
		return
	var p := px / ppm
	paws.press(index, p)
	if not session.hunting():
		return               # it is asleep; only the corners still work
	brain.press(p)
	_play_events()


func paw_drag(index: int, px: Vector2, relative: Vector2, velocity: Vector2) -> void:
	if not playing or paused:
		return
	var p := px / ppm
	var what := paws.drag(index, p, velocity / ppm)
	if not session.hunting():
		return
	match what:
		"swipe":
			if brain.swipe(p - relative / ppm, p) in ["pin", "slip"]:
				(paws.touches[index] as Paws.Touch).swiped = true
		"stalk":
			brain.stalk(p)
	_play_events()


# --- time -------------------------------------------------------------------

func _process(delta: float) -> void:
	if not playing:
		start.fps = Engine.get_frames_per_second()
		start.step(delta)
		return
	if paused:
		return
	delta = minf(delta, MAX_FRAME)
	play_t += delta
	paws.step(delta)
	if _esc:
		_esc_t += delta
	if paws.exit_wanted() or (_esc and _esc_t >= Paws.EXIT_HOLD):
		to_start()
		return
	if session.step(delta, brain.difficulty.catches, brain.is_home()):
		_enter_phase()
	brain.done = session.over()
	if not session.hunting():
		if session.phase == Session.NAP:
			rest.queue_redraw()
		return
	var was := brain.state
	brain.step(delta)
	prey.step(delta)
	_play_events()
	if mix:
		_step_mix(was)
	if brain.crumbs.size() != _crumb_count:
		_crumb_count = brain.crumbs.size()
		field.queue_redraw()


func _enter_phase() -> void:
	match session.phase:
		Session.LAST:
			brain.tired = true
		Session.EAT:
			_report()
			Sfx.play("treat", -8.0)
		Session.DARK:
			_keep_on(false)      # now the tablet may sleep
			Guard.rest()
	prey.queue_redraw()
	rest.queue_redraw()


func _keep_on(on: bool) -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.screen_set_keep_on(on)


func _play_events() -> void:
	for e in brain.events:
		Sfx.prey(Settings.PREY[kind], e)
	brain.events.clear()


# --- the system -------------------------------------------------------------

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			on_back()
		NOTIFICATION_WM_CLOSE_REQUEST:
			on_close()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			on_pause()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_WM_WINDOW_FOCUS_IN:
			paused = false


# A cat swipes in from the edge all the time: Back does nothing during play.
func on_back() -> void:
	if not playing:
		choose("quit")


# Alt+F4 or the window's cross: out of play first, and only then out
func on_close() -> void:
	if playing:
		to_start()
	else:
		choose("quit")


func on_pause() -> void:
	paused = true
	_esc = false
	paws.clear()         # their releases may never arrive
