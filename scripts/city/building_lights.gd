extends RefCounted
## Which rooms in town are lit, building by building, from the town's clock
## and who is inside (scripts/city/building_hours.gd has the rules). The
## view (city_view.gd `apply_lights`) lights that share of a building's
## windows at that brightness; the sky's dark (island_city.gd) says how much
## of it shows.
##
## A building's light is [share of its windows lit (0..1), level 1 dim to
## 3 bright]; [0, 0] is dark. Worked out every STEP of a day, and only the
## buildings whose light changed go to the view.

const Hours = preload("res://scripts/city/building_hours.gd")
const Defs = preload("res://scripts/city/villagers/villager_defs.gd")
const Types = preload("res://scripts/city/building_types.gd")

## Days between looks (the town's day is 10 s at x1: a look every 0.1 s).
const STEP := 0.01
## Houses that keep a candle burning through the night (by the house's hash).
const NIGHT_CANDLE := 0.35

var sim: RefCounted
## Building id -> Vector2(share, level).
var lights: Dictionary = {}
## Building ids whose light changed in the last update.
var changed: Array[int] = []
var _next := -1.0

func _init(city: RefCounted) -> void:
	sim = city

## Works out the lights when a STEP has gone by (or `force`); true when any
## building's light changed (see `changed`).
func update(force := false) -> bool:
	var day := float(sim.day)
	changed.clear()
	if not force and day < _next: return false
	_next = day + STEP
	var awake: Dictionary = {}
	var home_in: Dictionary = {}
	var v: RefCounted = sim.get("villagers")
	if v != null:
		for i in v.alive.size():
			if v.alive[i] == 0: continue
			var b := int(v.inside[i])
			if b == 0: continue
			home_in[b] = int(home_in.get(b, 0)) + 1
			var a := int(v.act[i])
			if a != Defs.SLEEP and a != Defs.SLEEP_ROUGH: awake[b] = int(awake.get(b, 0)) + 1
	for b: Dictionary in sim.buildings.values():
		var id := int(b.id)
		var want := light_of(b, day, v != null, int(awake.get(id, 0)), int(home_in.get(id, 0)))
		if lights.get(id, Vector2.ZERO) != want:
			lights[id] = want
			changed.append(id)
	for id: int in lights.keys():
		if not sim.buildings.has(id):
			lights.erase(id)
	return not changed.is_empty()

## One building's light now: `awake` and `inside` are who is in it, awake
## and at all (with no villagers, the schedule alone says).
func light_of(b: Dictionary, day: float, people: bool, awake: int, inside: int) -> Vector2:
	if b.kind == Types.ROAD or int(b.get("stage", Types.FINISHED)) < Types.FINISHED and not bool(b.get("done", true)):
		return Vector2.ZERO
	var h := Defs.hour(day)
	var lamps := Hours.lamp_hours(day)
	var night := Defs.is_night(day)
	var crew := int(b.get("crew", 0))
	match Hours.rule(String(b.kind)):
		"home":
			var room := maxi(int(sim.residents_of(b)), 1)
			var lived := not people or int(sim.villagers.residents(int(b.id))) > 0
			if not lived: return Vector2.ZERO
			if lamps and not night:
				# The evening: a room a waking soul at home, and a lamp left
				# in the window for those still out.
				if not people: return Vector2(0.6, 2)
				if awake > 0: return Vector2(clampf(0.5 + 0.5 * float(awake) / room, 0.0, 1.0), 2)
				return Vector2(0.35, 1)
			# Bedtime's last lamps, then the early risers' before dawn.
			if night and h >= Defs.BED and h < Defs.BED + 0.05 and (awake > 0 or inside > 0): return Vector2(0.45, 1)
			if lamps and h < Defs.DAWN + 0.05 and h > Defs.DAWN - 0.04 and (inside > 0 or not people):
				return Vector2(0.35, 1)
			# Through the night, a candle in a few houses.
			if night and (inside > 0 or not people) and _hash(b) < NIGHT_CANDLE:
				return Vector2(0.15, 1)
			return Vector2.ZERO
		"market":
			if not lamps: return Vector2.ZERO
			if Hours.on_shift("market", day): return Vector2(0.9, 3)
			if h >= Hours.shift("market").y and h < Defs.BED: return Vector2(0.35, 1)
			return Vector2.ZERO
		"chapel":
			var h2 := Hours.VESPERS
			if h >= h2.x and h < h2.y: return Vector2(1.0, 2)
			if h >= Hours.MATINS.x and h < Hours.MATINS.y: return Vector2(0.7, 1)
			if lamps: return Vector2(0.2, 1)
			return Vector2.ZERO
		"watch":
			return Vector2(0.5, 2) if lamps else Vector2.ZERO
		"kiln":
			return Vector2(0.6, 3)
	# Workshops, sheds and the fishery: lit while the crew is in.
	if lamps and (crew > 0 or (not people and Hours.on_shift(String(b.kind), day))): return Vector2(0.6, 2)
	return Vector2.ZERO

## How many buildings are lit now (the HUD).
func lit_count() -> int:
	var n := 0
	for l: Vector2 in lights.values():
		if l.y > 0.0: n += 1
	return n

static func _hash(b: Dictionary) -> float:
	return float(hash([int(b.id), "candle"]) & 0xffff) / 65535.0
