extends RefCounted

# Mix: which prey comes out next. Mostly another one than last time, but not
# always, so that a cat cannot count on it. No nodes and no drawing.

const SAME := 0.25           # how often it is the same one again

var rng := RandomNumberGenerator.new()
var now := -1


func _init(seed_value := -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()


func next(count: int) -> int:
	if now < 0:
		now = rng.randi() % count
	elif rng.randf() >= SAME:
		now = (now + 1 + rng.randi() % (count - 1)) % count
	return now
