extends SceneTree

# Photographs the start screen, and each prey in each state of its chase, in
# each palette and size, into shots/ (gitignored). Needs a display:
#   godot --path . --script res://tools/shots.gd [-- --prey=bug]

const Prey := preload("res://src/sim/prey_brain.gd")
const Mouse := preload("res://src/sim/mouse_brain.gd")

# out in the open: these get every palette and size
const OPEN := ["creep", "freeze", "run", "stop", "glide", "hover"]

var m: Node2D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	# or Godot would import them, and pack them into the game
	FileAccess.open("res://shots/.gdignore", FileAccess.WRITE).close()
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--prey="):
			only = a.get_slice("=", 1)
	m = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	m.settings.path = ""     # leave the human's settings alone
	m.settings.dpi = 120.0
	m.windowed = true
	m.seed_value = 6
	m.set_process(false)
	for k in range(m.Settings.PREY.size()):
		if only != "" and m.Settings.PREY[k] != only:
			continue
		m.settings.prey = k
		m.to_start()
		m.relayout()
		await _shot("start_%s" % m.Settings.PREY[k])
		for pal in range(3):
			for size in range(3):
				await _chase(k, pal, size)
	quit()


# one hunt: a picture of every new state. Late in it, a near miss and a pin.
func _chase(k: int, pal: int, size: int) -> void:
	m.settings.palette = pal
	m.settings.size = size
	m.to_play(false)
	var got := {}
	for i in range(60 * 90):
		m.paused = false
		m._process(1.0 / 60.0)
		var b: Prey = m.brain
		var state: String = b.get_script().NAMES[b.state]
		var key := state
		if k == 0 and b.state == Prey.TELL:
			key += "_tail" if (b as Mouse).tell_tail else "_ears"
		if not got.has(key) and b.t > (0.06 if state in ["dash", "hop", "bolt", "dart"] else 0.2) and (size == 1 or state in OPEN):
			got[key] = true
			if pal == 0 or state in OPEN:
				await _shot("%s_p%d_s%d_%s" % [m.Settings.PREY[k], pal, size, key])
		if size != 1 or not state in OPEN or b.t < 0.3:
			continue
		if i > 60 * 40 and not got.has("pinned"):
			b._will_catch = true
			b._go(Prey.PINNED, 0.4)
		elif i > 60 * 15 and i % 40 == 0:
			b.press(b.pos + b.dir().orthogonal() * (b.hit_radius() + 12.0))


func _shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("res://shots/%s.png" % shot_name)
