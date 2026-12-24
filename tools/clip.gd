extends SceneTree

# A minute of a hunt for a store page or a trailer, with its sound: a pretend
# cat that sometimes misses. Nothing is drawn that the game does not draw.
#   godot --path . --resolution 1280x800 --fixed-fps 60 --write-movie clip.avi \
#     --script res://tools/clip.gd -- --prey=fish --seconds=40 --seed=5

const Prey := preload("res://src/sim/prey_brain.gd")

var m: Node2D
var rng := RandomNumberGenerator.new()
var left := 40.0
var wait := 6.0              # it watches first


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	m = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	m.settings.path = ""
	m.settings.dpi = 120.0
	m.settings.sound = true
	m.windowed = true
	m.minutes = 0.0
	rng.seed = 5
	m.seed_value = 5
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="):
			left = float(a.get_slice("=", 1))
		elif a.begins_with("--seed="):
			rng.seed = int(a.get_slice("=", 1))
			m.seed_value = rng.seed
	m.to_play(false)
	m.paused = false
	while left > 0.0:
		await process_frame
		m.paused = false         # whatever the window's focus does
		_cat(1.0 / 60.0)
		left -= 1.0 / 60.0
	quit()


# every few seconds a paw, near it or on it
func _cat(dt: float) -> void:
	var b: Prey = m.brain
	wait -= dt
	if wait > 0.0 or not b.is_out() or b.t < 0.25:
		return
	wait = rng.randf_range(2.5, 6.0)
	var off := b.dir().orthogonal() * (1.0 if rng.randf() < 0.5 else -1.0)
	var px: Vector2 = (b.pos + off * (b.hit_radius() + 10.0 if rng.randf() < 0.6 else 0.0)) * m.ppm
	m.paw_down(0, px)
	m.paws.release(0)
