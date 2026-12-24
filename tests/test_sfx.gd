extends "res://tests/check.gd"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var s := root.get_node("Sfx")
	s.build()
	for k: String in ["rustle", "dart", "hide", "sniff", "pin", "free", "slip", "caught", "treat",
			"bug_run", "bug_buzz", "bug_pin", "bug_free", "bug_slip", "bug_caught", "fish_rustle", "fish_dart",
			"fish_hide", "fish_pin", "fish_free", "fish_slip", "fish_caught"]:
		var w: AudioStreamWAV = s.lib.get(k)
		check(w != null and w.data.size() > 1000, "%s is synthesized" % k)
		var loudest := 0
		for i in range(0, w.data.size(), 2):
			loudest = maxi(loudest, absi(w.data.decode_s16(i)))
		check(loudest > 1500 and loudest < 32000, "%s is heard, and not clipped (%d)" % [k, loudest])
	finish()
