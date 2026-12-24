extends RefCounted

# The human's choices, kept on the device only.

const PREY: Array[String] = ["mouse", "bug", "fish"]
const SIZES_MM: Array[float] = [28.0, 40.0, 55.0]   # body without tail
const HUNTS_MIN: Array[float] = [3.0, 5.0, 10.0, 0.0]   # 0: until the human ends it

var path := "user://settings.cfg"
var prey := 0                # which of PREY
var palette := 0
var size := 1
var hunt := 1                # which of HUNTS_MIN
var dpi := 0.0               # 0: what the device says
var sound := true
var pin := true              # Android: pin the screen while the cat plays


func load_file() -> void:
	var c := ConfigFile.new()
	if c.load(path) != OK:
		return
	prey = clampi(int(c.get_value("play", "prey", 0)), 0, PREY.size() - 1)
	palette = clampi(int(c.get_value("play", "palette", 0)), 0, 2)
	size = clampi(int(c.get_value("play", "size", 1)), 0, SIZES_MM.size() - 1)
	hunt = clampi(int(c.get_value("play", "hunt", 1)), 0, HUNTS_MIN.size() - 1)
	sound = bool(c.get_value("play", "sound", true))
	pin = bool(c.get_value("play", "pin", true))
	dpi = clampf(float(c.get_value("screen", "dpi", 0.0)), 0.0, 900.0)


func save_file() -> void:
	if path == "":
		return
	var c := ConfigFile.new()
	c.set_value("play", "prey", prey)
	c.set_value("play", "palette", palette)
	c.set_value("play", "size", size)
	c.set_value("play", "hunt", hunt)
	c.set_value("play", "sound", sound)
	c.set_value("play", "pin", pin)
	c.set_value("screen", "dpi", dpi)
	c.save(path)
