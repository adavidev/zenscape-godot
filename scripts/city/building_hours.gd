extends RefCounted
## Each building kind's day: when its people work there, and how its rooms
## are lit (scripts/city/building_lights.gd reads this). Hours are shares of
## the sim day (villager_defs.gd: dawn 0.25, dusk 0.72, bed 0.88).
##
## Shifts keep the default length (WORK_START..WORK_END), so a full crew
## still makes a day's goods; only when the work happens moves.

const Defs = preload("res://scripts/city/villagers/villager_defs.gd")

## Work hours [start, end) by kind; any other kind keeps the default.
const SHIFTS := {
	# Out with the first light, home in the afternoon.
	"fishery": Vector2(0.26, 0.70),
	# Opens late and trades on into the lamplight.
	"market": Vector2(0.33, 0.77),
}

## How a kind's rooms are lit:
##   home    lit while someone home is awake in the lamp hours; a candle
##           left burning in a few houses through the night
##   open    lit while its crew is in during the lamp hours
##   market  lit bright while it trades in the lamp hours, a few lamps on
##           after it shuts while the stalls are put away
##   chapel  candles for matins and vespers, a sanctuary lamp all night
##   watch   the harbour master's lamp in the window all night
##   kiln    the kiln's fire, banked but glowing day and night
const LIGHT := {
	"house": "home",
	"market": "market",
	"chapel": "chapel",
	"harbour": "watch",
	"lime_kiln": "kiln",
}

## The lamp hours: rooms want a lamp from late afternoon till after dawn.
const LAMPS_FROM := 0.68
const LAMPS_TO := 0.30
## Matins and vespers at the chapel.
const MATINS := Vector2(0.24, 0.30)
const VESPERS := Vector2(0.70, 0.80)

static func shift(kind: String) -> Vector2:
	return SHIFTS.get(kind, Vector2(Defs.WORK_START, Defs.WORK_END))

static func on_shift(kind: String, day: float) -> bool:
	var s := shift(kind)
	var h := Defs.hour(day)
	return h >= s.x and h < s.y

static func lamp_hours(day: float) -> bool:
	var h := Defs.hour(day)
	return h >= LAMPS_FROM or h < LAMPS_TO

static func rule(kind: String) -> String:
	return LIGHT.get(kind, "open")

## Whether `kind` is open now, for the HUD and the light rules: in its shift
## (the chapel at its services, the harbour and kiln always).
static func is_open(kind: String, day: float) -> bool:
	var h := Defs.hour(day)
	match rule(kind):
		"home": return false
		"chapel": return _in(h, MATINS) or _in(h, VESPERS)
		"watch", "kiln": return true
	return on_shift(kind, day)

static func _in(h: float, span: Vector2) -> bool:
	return h >= span.x and h < span.y
