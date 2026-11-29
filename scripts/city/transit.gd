extends RefCounted
## The ways off an island the villagers can take, as one: the airships
## (airships.gd, docks) and the seaplanes (seaplanes.gd, slipways). The
## villagers (villagers.gd `_fleet`) see one fleet: a "dock" is either a
## mooring mast or a slipway, the nearest of them on an island is theirs, and
## a booking goes to the fleet whose dock the villager waits at (a ride to an
## island whose nearest dock is of the other kind is booked to that fleet's
## dock there instead). Hooked as sim meta "transit".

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

func book(i: int, from: int, to: int) -> bool:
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
	return f.book(i, from, t)

func unbook(i: int) -> void:
	for f: RefCounted in fleets: f.unbook(i)

func is_aboard(i: int) -> bool:
	for f: RefCounted in fleets:
		if f.is_aboard(i): return true
	return false

func forget(i: int) -> void:
	for f: RefCounted in fleets: f.forget(i)
