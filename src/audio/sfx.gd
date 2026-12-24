extends Node

# Quiet, short, high sounds, synthesized at startup: no audio assets. The
# noise comes from a local generator and never touches the global seed.

const RATE := 44100
const POOL := 6

var players: Array[AudioStreamPlayer] = []
var lib := {}
var enabled := true
var rng := RandomNumberGenerator.new()
var _next := 0


func _ready() -> void:
	rng.seed = 0xCA7
	if DisplayServer.get_name() == "headless":
		return
	for i in range(POOL):
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	build()


func build() -> void:
	lib["rustle"] = wav(_rustle(0.22, 5))
	lib["dart"] = wav(_rustle(0.30, 9))
	lib["hide"] = wav(_rustle(0.12, 2))
	lib["sniff"] = wav(_rustle(0.10, 3), 0.4)
	lib["pin"] = wav(_squeak(0.10, 4200.0, 6200.0))
	lib["free"] = wav(_squeak(0.14, 5200.0, 7400.0))
	lib["slip"] = wav(_squeak(0.07, 5600.0, 6800.0))
	# the bug: a dry patter, a buzz in the air, a clicking when it is held
	lib["bug_run"] = wav(_rustle(0.07, 3), 0.35)
	lib["bug_buzz"] = wav(_buzz(0.34, 170.0, 215.0))
	lib["bug_pin"] = wav(_clicks(0.16, 6))
	lib["bug_free"] = wav(_clicks(0.10, 5))
	lib["bug_slip"] = wav(_clicks(0.06, 3))
	lib["bug_caught"] = wav(_clicks(0.40, 5))
	# the fish: drops and splashes
	lib["fish_rustle"] = wav(_drop(0.16, 900.0, 1700.0), 0.7)
	lib["fish_dart"] = wav(_splash(0.30, 0.30))
	lib["fish_hide"] = wav(_drop(0.14, 1300.0, 700.0), 0.5)
	lib["fish_pin"] = wav(_splash(0.24, 0.55))
	lib["fish_free"] = wav(_splash(0.34, 0.45))
	lib["fish_slip"] = wav(_splash(0.20, 0.45))
	lib["fish_caught"] = wav(_drop(0.26, 1500.0, 600.0))
	# for the human, across the room: low, where the prey is high
	lib["treat"] = wav(_chime([523.25, 659.25, 783.99], 0.16, 0.9))
	lib["caught"] = wav(_squeak(0.22, 5200.0, 3000.0))


func play(sound: String, vol_db := -14.0) -> void:
	if not enabled or players.is_empty() or not lib.has(sound):
		return
	var p := players[_next]
	_next = (_next + 1) % players.size()
	p.stream = lib[sound]
	p.volume_db = vol_db
	p.pitch_scale = rng.randf_range(0.92, 1.08)
	p.play()


# what happened to a prey, in its own voice if it has one for it
func prey(kind: String, event: String) -> void:
	var own := kind + "_" + event
	play(own if lib.has(own) else event)


# dry little scratches: bursts of brightened noise with soft edges
func _rustle(sec: float, scratches: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sec * RATE))
	for _s in range(scratches):
		var at := rng.randi_range(0, int(out.size() * 0.75))
		var n := mini(int(RATE * rng.randf_range(0.012, 0.035)), out.size() - at)
		var amp := rng.randf_range(0.3, 0.8)
		var last := 0.0
		for i in range(n):
			var noise := rng.randf_range(-1.0, 1.0)
			out[at + i] += (noise - last) * 0.5 * amp * sin(PI * float(i) / n)
			last = noise
	return out


func _squeak(sec: float, from_hz: float, to_hz: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sec * RATE))
	var phase := 0.0
	for i in range(out.size()):
		var f := float(i) / out.size()
		phase += TAU * lerpf(from_hz, to_hz, f) / RATE
		out[i] = sin(phase) * sin(PI * f) * 0.6
	return out


# wings: a low rough hum that swells and fades
func _buzz(sec: float, from_hz: float, to_hz: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sec * RATE))
	var phase := 0.0
	for i in range(out.size()):
		var f := float(i) / out.size()
		phase += TAU * lerpf(from_hz, to_hz, f) / RATE
		var s := 0.0
		for h in range(1, 9):
			s += sin(phase * h) / h
		out[i] = s * sin(PI * f) * 0.3
	return out


# hard little ticks, not quite evenly apart
func _clicks(sec: float, count: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sec * RATE) + 400)
	for c in range(count):
		var at := int((c + rng.randf_range(0.0, 0.5)) / count * sec * RATE)
		for i in range(400):
			var s := float(i) / RATE
			if at + i < out.size():
				out[at + i] += sin(TAU * 5200.0 * s) * exp(-s * 900.0) * minf(s * 9000.0, 1.0) * 0.6
	return out


# a drop: one round note that slides and rings out
func _drop(sec: float, from_hz: float, to_hz: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sec * RATE))
	var phase := 0.0
	for i in range(out.size()):
		var f := float(i) / out.size()
		phase += TAU * lerpf(from_hz, to_hz, sqrt(f)) / RATE
		out[i] = sin(phase) * minf(f * 25.0, 1.0) * exp(-f * 4.0) * (1.0 - f) * 0.7
	return out


# water: noise that starts bright and gets duller as it dies
func _splash(sec: float, gain: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(sec * RATE))
	var low := 0.0
	for i in range(out.size()):
		var f := float(i) / out.size()
		low += (rng.randf_range(-1.0, 1.0) - low) * lerpf(0.55, 0.08, sqrt(f))
		out[i] = low * minf(f * 30.0, 1.0) * exp(-f * 3.0) * (1.0 - f) * gain * 1.6
	return out


# soft notes one after another, each ringing on under the next
func _chime(notes: Array[float], gap: float, ring: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int((gap * (notes.size() - 1) + ring) * RATE))
	for n in range(notes.size()):
		var at := int(gap * n * RATE)
		for i in range(int(ring * RATE)):
			var s := float(i) / RATE
			out[at + i] += sin(TAU * notes[n] * s) * minf(s / 0.02, 1.0) * exp(-s * 5.0) * (1.0 - s / ring) * 0.3
	return out


static func wav(samples: PackedFloat32Array, gain := 1.0) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		data.encode_s16(i * 2, int(clampf(samples[i] * gain, -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	return s
