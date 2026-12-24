extends "res://tests/check.gd"

# The saved choices: kept, and never able to break the game. A file can be
# cut short by a flat battery, or come from another version.

const Settings := preload("res://src/settings.gd")
const PATH := "user://test_settings.cfg"


func _initialize() -> void:
	var s := Settings.new()
	s.path = PATH
	s.prey = 2
	s.palette = 1
	s.size = 0
	s.hunt = 3
	s.sound = false
	s.pin = false
	s.dpi = 264.0
	s.save_file()
	check(_same(_load(), s), "what is saved comes back")

	var fresh := Settings.new()
	for text: String in ["", "garbage [[ =", "[play\nsize=", "[play]\nprey=\"cat\"\npalette={}\nsize=[1]\nhunt=null\nsound=3\npin=\"no\"\n[screen]\ndpi=\"wide\"\n",
			"[screen]\ndpi=nan\n", "[screen]\ndpi=5.0\n", "[screen]\ndpi=-90.0\n"]:
		_write(text)
		check(_same(_load(), fresh), "nonsense is ignored: " + text.replace("\n", " "))
	_write("[play]\nprey=9\npalette=-4\nsize=2\n[screen]\ndpi=99999.0\n")
	var odd := _load()
	check(odd.prey == Settings.PREY.size() - 1 and odd.palette == 0 and odd.size == 2, "numbers out of range are brought in, the rest kept")
	check(odd.dpi == Settings.DPI[1], "and so is the ruler (%.0f)" % odd.dpi)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	check(_same(_load(), fresh), "no file: the defaults")
	finish()


func _write(text: String) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _load() -> Settings:
	var s := Settings.new()
	s.path = PATH
	s.load_file()
	return s


func _same(a: Settings, b: Settings) -> bool:
	return [a.prey, a.palette, a.size, a.hunt, a.sound, a.pin, a.dpi] == [b.prey, b.palette, b.size, b.hunt, b.sound, b.pin, b.dpi]
