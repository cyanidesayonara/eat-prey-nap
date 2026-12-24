extends RefCounted

# The human's choices, kept on the device only.

const PALETTES := 3          # Palette.ALL
const DPI: Array[float] = [60.0, 900.0]      # as far as the ruler goes
const PREY: Array[String] = ["mouse", "bug", "fish", "mix"]
const MIX := 3               # any of the ones before it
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
	prey = _choice(c, "prey", prey, PREY.size())
	palette = _choice(c, "palette", palette, PALETTES)
	size = _choice(c, "size", size, SIZES_MM.size())
	hunt = _choice(c, "hunt", hunt, HUNTS_MIN.size())
	sound = _switch(c, "sound", sound)
	pin = _switch(c, "pin", pin)
	var d: Variant = c.get_value("screen", "dpi", 0.0)
	# under half the least is no ruler anybody set
	if (d is float or d is int) and is_finite(d) and d >= DPI[0] * 0.5:
		dpi = clampf(d, DPI[0], DPI[1])


# A file cut short, or from another version, may hold anything: whatever is
# not a choice leaves the default.
func _choice(c: ConfigFile, key: String, otherwise: int, count: int) -> int:
	var v: Variant = c.get_value("play", key, otherwise)
	return clampi(v, 0, count - 1) if v is int else otherwise


func _switch(c: ConfigFile, key: String, otherwise: bool) -> bool:
	var v: Variant = c.get_value("play", key, otherwise)
	return v if v is bool else otherwise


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
