extends RefCounted
## Which rooms in town are lit, building by building (scripts/city/building_
## hours.gd has the rules). The view (city_view.gd `apply_lights`) lights
## that share of a building's windows at that brightness.
##
## The hour is the one on screen: `hour` (set from the sky's sun, island_
## city.gd) so the town lights at dusk under a dark sky. The town's own day
## is a ten-second time-lapse, too quick to light rooms by; who lives and
## works where comes from the sim. With no sky the town's clock stands in.
##
## A building's light is [share of its windows lit (0..1), level 1 dim to
## 3 bright]; [0, 0] is dark. Worked out when the hour moves on by STEP or
## the town changes; only the buildings whose light changed go to the view.

const Hours = preload("res://scripts/city/building_hours.gd")
const Defs = preload("res://scripts/city/villagers/villager_defs.gd")
const Types = preload("res://scripts/city/building_types.gd")

## Hour shares between looks (a sky day of 15 minutes: every ~2 s).
const STEP := 0.002
## Homes that keep a candle burning through the night (by the house's hash).
const NIGHT_CANDLE := 0.35

var sim: RefCounted
## The hour now (0..1, 0 midnight, 0.25 dawn); a Callable returning it.
var hour: Callable
## Building id -> Vector2(share, level).
var lights: Dictionary = {}
## Building ids whose light changed in the last update.
var changed: Array[int] = []
var _last_h := -1.0
var _last_n := -1

func _init(city: RefCounted) -> void:
	sim = city

func now() -> float:
	return fposmod(float(hour.call()), 1.0) if hour.is_valid() else Defs.hour(float(sim.day))

## Works out the lights when the hour has moved on (or the town changed, or
## `force`); true when any building's light changed (see `changed`).
func update(force := false) -> bool:
	changed.clear()
	var h := now()
	var n: int = sim.buildings.size()
	if not force and n == _last_n and absf(h - _last_h) < STEP: return false
	_last_h = h
	_last_n = n
	var v: RefCounted = sim.get("villagers")
	for b: Dictionary in sim.buildings.values():
		var id := int(b.id)
		var want := light_of(b, h, v)
		if lights.get(id, Vector2.ZERO) != want:
			lights[id] = want
			changed.append(id)
	for id: int in lights.keys():
		if not sim.buildings.has(id):
			lights.erase(id)
	return not changed.is_empty()

## One building's light at hour `h`.
func light_of(b: Dictionary, h: float, v: RefCounted) -> Vector2:
	if b.kind == Types.ROAD or (int(b.get("stage", Types.FINISHED)) < Types.FINISHED and not bool(b.get("done", true))):
		return Vector2.ZERO
	var lamps := Hours.lamp_at(h)
	var night := h >= Defs.BED or h < Defs.DAWN
	var k := _hash(b)
	match Hours.rule(String(b.kind)):
		"home":
			var room := maxi(int(sim.residents_of(b)), 1)
			var folk: int = room if v == null else int(v.residents(int(b.id)))
			if folk <= 0: return Vector2.ZERO
			# The evening: a room a soul at home.
			if lamps and not night: return Vector2(clampf(0.4 + 0.6 * float(folk) / room, 0.0, 1.0), 2)
			# Bedtime's last lamps, the early risers' before dawn, and a
			# candle in a few houses through the night.
			if night and h >= Defs.BED and h < Defs.BED + 0.05 and k < 0.7: return Vector2(0.45, 1)
			if lamps and h < Defs.DAWN + 0.05 and h > Defs.DAWN - 0.05 and k < 0.6: return Vector2(0.35, 1)
			if night and k < NIGHT_CANDLE: return Vector2(0.15, 1)
			return Vector2.ZERO
		"market":
			if not lamps: return Vector2.ZERO
			if Hours.on_shift_at("market", h): return Vector2(0.9, 3)
			if h >= Hours.shift("market").y and h < Defs.BED: return Vector2(0.35, 1)
			return Vector2.ZERO
		"chapel":
			if h >= Hours.VESPERS.x and h < Hours.VESPERS.y: return Vector2(1.0, 2)
			if h >= Hours.MATINS.x and h < Hours.MATINS.y: return Vector2(0.7, 1)
			if lamps: return Vector2(0.2, 1)
			return Vector2.ZERO
		"watch":
			return Vector2(0.5, 2) if lamps else Vector2.ZERO
		"kiln":
			return Vector2(0.6, 3)
	# Workshops, sheds and the fishery: lit while at work in the lamp hours
	# (the fishery before dawn, the rest into the dusk), if anyone works there.
	if lamps and int(sim.jobs_of(b)) > 0 and Hours.on_shift_at(String(b.kind), h, 0.06): return Vector2(0.6, 2)
	return Vector2.ZERO

## How many buildings are lit now (the HUD).
func lit_count() -> int:
	var n := 0
	for l: Vector2 in lights.values():
		if l.y > 0.0: n += 1
	return n

static func _hash(b: Dictionary) -> float:
	return float(hash([int(b.id), "candle"]) & 0xffff) / 65535.0
