extends RefCounted
## The ways off an island the villagers can take, as one: the airships
## (airships.gd, docks), the seaplanes (seaplanes.gd, slipways) and the
## ferries (ferries.gd, landing stages). The villagers (villagers.gd
## `_fleet`) see one fleet: a "dock" is a mooring mast, a slipway or a
## landing stage, the nearest of them on an island is theirs, and
## a booking goes to the fleet whose dock the villager waits at (a ride to an
## island whose nearest dock is of the other kind is booked to that fleet's
## dock there instead). Hooked as sim meta "transit".
##
## Getting people away (from fighting, a fire): `ways_off(island)` lists the
## docks on an island with the seats there and coming, `book(i, from, to,
## true)` books an urgent rider (first aboard, and a craft goes for them at
## once, with hired hands if no crew are at work), and `evacuate(i, island,
## to_island)` does both for one villager: the dock on their island with the
## most seats for the queue there, to the nearest dock of that fleet on the
## other island.

var fleets: Array = []

func _init(list: Array) -> void:
	for f: RefCounted in list:
		if f != null: fleets.append(f)

func fleet_of(dock: int) -> RefCounted:
	for f: RefCounted in fleets:
		if f.docks().has(dock): return f
	return null

func docks() -> Array[int]:
	var out: Array[int] = []
	for f: RefCounted in fleets: out.append_array(f.docks())
	return out

func has_dock_on(island: int) -> bool:
	for f: RefCounted in fleets:
		if f.has_dock_on(island): return true
	return false

## The dock (of any fleet) on `island` nearest cell `c`, 0 none.
func dock_on(island: int, c: Vector2i) -> int:
	var best := 0
	var bd := INF
	for f: RefCounted in fleets:
		var d: int = f.dock_on(island, c)
		if d == 0: continue
		var dd := Vector2(f.sim.buildings[d].door - c).length_squared()
		if dd < bd:
			bd = dd
			best = d
	return best

func book(i: int, from: int, to: int, urgent := false) -> bool:
	var f := fleet_of(from)
	if f == null: return false
	var t := to
	if fleet_of(to) != f:
		# The nearest dock there is the other kind: this fleet's dock on that island.
		var b: Dictionary = f.sim.buildings.get(to, {})
		if b.is_empty(): return false
		var isl: int = -1
		for g: RefCounted in fleets:
			if g.docks().has(to): isl = g.island_of_dock(to)
		t = f.dock_on(isl, b.door) if isl >= 0 else 0
	return f.book(i, from, t, urgent)

## The docks on `island`, each {dock, kind, seats (in craft there or
## coming), waiting, capacity (a craft's)}, most seats first.
func ways_off(island: int) -> Array:
	var out: Array = []
	for f: RefCounted in fleets:
		for d: int in f.docks():
			if f.island_of_dock(d) != island: continue
			out.append({"dock": d, "kind": String(f.dock_kind), "seats": f.seats_at(d),
				"waiting": f.waiting_at(d), "capacity": int(f.capacity)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.seats) - int(a.waiting) > int(b.seats) - int(b.waiting))
	return out

## Villager `i` (standing at cell `c` of `island`) gets away to `to_island`:
## booked urgent from the dock with the most room, the ferries' landings
## first (a ferry takes dozens). False when there is no way off.
func evacuate(i: int, island: int, to_island: int, c: Vector2i) -> bool:
	var best: Array = []
	for f: RefCounted in fleets:
		var from: int = f.dock_on(island, c)
		var to: int = f.dock_on(to_island, c)
		if from == 0 or to == 0: continue
		var room: int = f.seats_at(from) - f.waiting_at(from) + int(f.capacity)
		var dist: float = Vector2(f.sim.buildings[from].door - c).length()
		# Seats count for more than the walk, up to a long walk.
		var score := float(room) * 6.0 - dist
		if best.is_empty() or score > float(best[0]): best = [score, f, from, to]
	if best.is_empty(): return false
	return (best[1] as RefCounted).book(i, best[2], best[3], true)

func unbook(i: int) -> void:
	for f: RefCounted in fleets: f.unbook(i)

func is_aboard(i: int) -> bool:
	for f: RefCounted in fleets:
		if f.is_aboard(i): return true
	return false

func forget(i: int) -> void:
	for f: RefCounted in fleets: f.forget(i)
