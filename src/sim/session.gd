extends RefCounted

# One sitting: prey > last > eat > nap > dark. Seconds only: no nodes and no
# drawing, so the tests run it headless.
#
# PREY is the hunt. LAST is its end: the mouse tires, and the next good try
# is a catch. When it is caught, or nobody wanted it, it stays home and EAT
# asks the human for a real treat. NAP lets the screen go dark, slowly.

enum { PREY, LAST, EAT, NAP, DARK }
const NAMES: Array[String] = ["prey", "last", "eat", "nap", "dark"]

const LAST_MAX := 90.0       # nobody takes the easy one: the hunt ends anyway
const EAT_TIME := 45.0       # long enough to fetch the treat
const NAP_TIME := 20.0       # to go dark: never a flash, nor a sudden cut

var hunt := 0.0              # seconds of PREY; 0 never ends
var phase := PREY
var t := 0.0                 # time in this phase
var hunted := 0.0            # seconds of PREY and LAST together

var _catches := 0            # how many there were when LAST began
var _over := false           # LAST is decided, and the mouse is going home


# A mouse has to be home before the treat, or it would vanish off the floor.
# True when the phase changed.
func step(dt: float, catches: int, prey_home: bool) -> bool:
	t += dt
	if phase <= LAST:
		hunted += dt
	match phase:
		PREY:
			if hunt > 0.0 and t >= hunt:
				_catches = catches
				return _go(LAST)
		LAST:
			_over = _over or catches > _catches or t >= LAST_MAX
			if _over and prey_home:
				return _go(EAT)
		EAT:
			if t >= EAT_TIME:
				return _go(NAP)
		NAP:
			if t >= NAP_TIME:
				return _go(DARK)
	return false


func hunting() -> bool:
	return phase <= LAST


# the last mouse is caught or given up on: it is not to come out again
func over() -> bool:
	return _over


# 0 in the light, 1 dark
func dusk() -> float:
	if phase == DARK:
		return 1.0
	return smoothstep(0.0, 1.0, t / NAP_TIME) if phase == NAP else 0.0


func _go(p: int) -> bool:
	phase = p
	t = 0.0
	return true
