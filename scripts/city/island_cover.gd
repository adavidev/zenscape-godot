extends Node3D
## What grows on the island city's ground: the island's trees, scrub and crops
## (scripts/city/island_flora.gd) and, on the engine's land, its tall golden
## grass (scripts/endless/endless_grass.gd, in the Mediterranean world's
## straw colours: scripts/endless/world/profiles/mediterranean.gd).
##
## Keeps both off what the city builds: a placed building or a laid road
## clears its cells' plants, and every road, street and building cell is told
## to the island stamp as bare (MedIsland.set_bare) so the grass grows round
## it; the grass cells over a change are grown again.
##
## Flags: --no-flora, --flora=X (island_flora.gd), --no-grass and the grass's
## own (endless_grass.gd).

const IslandFlora = preload("res://scripts/city/island_flora.gd")
const EndlessGrass = preload("res://scripts/endless/endless_grass.gd")
const MedIsland = preload("res://scripts/endless/med_island.gd")

var map: RefCounted
var sim: RefCounted
var flora: Node3D
var grass: Node3D
var _bare := PackedByteArray()
## Every town whose roads and buildings keep the cover off (the player's
## `sim` first; on a world map the rival nations' too, `watch_town`).
var towns: Array = []
## More cells kept bare (the army's trenches, scripts/walkers/trenches.gd).
var extra := PackedByteArray()

## `look` is the EndlessLook (null on the plain look); `on_land` whether the
## ground is the engine's LandStream (the grass grows only there).
func setup(island: RefCounted, city: RefCounted, streets: Object, look: Node, on_land: bool) -> void:
	name = "Cover"
	map = island
	sim = city
	flora = IslandFlora.new()
	add_child(flora)
	flora.setup(map)
	flora.watch(sim)
	sim.set_meta("flora", flora)
	_bare.resize(map.width * map.height)
	MedIsland.set_bare(_bare.duplicate())
	if on_land and look != null and EndlessGrass.wanted():
		grass = EndlessGrass.new()
		grass.setup(map.seed, look.ground)
		add_child(grass)
		grass.set_enabled(true)
	print("island cover: %d plants, grass %s" % [flora.count_all(), "on" if grass != null else "off"])
	watch_town(sim, streets)

## Keeps the plants and grass off another town's roads and buildings too.
## A change syncs only the cells round it (a world map is millions of cells).
func watch_town(town: RefCounted, streets: Object) -> void:
	towns.append(town)
	town.placed.connect(func(b: Dictionary) -> void: sync((b.rect as Rect2i).grow(1)))
	town.removed.connect(func(b: Dictionary) -> void: sync((b.rect as Rect2i).grow(1)))
	if streets != null and streets.has_signal("changed"):
		streets.changed.connect(func() -> void: sync(_cells_box(streets.get("last_cells"))))
	sync(town.region if "region" in town else Rect2i())

func _cells_box(cells: Variant) -> Rect2i:
	if not cells is Array or (cells as Array).is_empty(): return Rect2i()
	var box := Rect2i(cells[0], Vector2i.ONE)
	for c: Vector2i in cells: box = box.expand(c)
	return box.grow(1)

## One frame: the grass round the camera.
func step(eye: Camera3D) -> void:
	if grass != null: grass.step(eye.global_position, -eye.global_basis.z)

## The bare cells (roads, streets, buildings) told to the stamp, and the grass
## over any that changed grown again.
func sync(rect := Rect2i()) -> void:
	var full := Rect2i(0, 0, map.width, map.height)
	var box := full if not rect.has_area() else rect.intersection(full)
	var w: int = map.width
	var lo := Vector2i(map.width, map.height)
	var hi := Vector2i(-1, -1)
	var changed := false
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var i: int = y * w + x
			var b := 1 if i < extra.size() and extra[i] != 0 else 0
			if b == 0:
				for t: RefCounted in towns:
					if t.roads[i] != 0 or t.occupied[i] != 0:
						b = 1
						break
			if b != _bare[i]:
				_bare[i] = b
				changed = true
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
				if b == 1: flora.clear_rect(Rect2i(x, y, 1, 1))
	if not changed: return
	MedIsland.set_bare(_bare.duplicate())
	if hi.x < 0 or grass == null: return
	var cs: float = map.cell_size
	var p: Vector2 = map.origin + Vector2(lo) * cs - Vector2.ONE * cs
	grass.regrow(Rect2(p, Vector2(hi - lo + Vector2i(3, 3)) * cs))

## sync() for the cells of `rect` only.
func sync_rect(rect: Rect2i) -> void:
	if rect.has_area(): sync(rect)

## A few cells made bare at once (a trench dug), without sync's whole-island
## pass: their plants cleared, the stamp told, the grass over them regrown.
func clear_cells(cells: Array[Vector2i]) -> void:
	if cells.is_empty(): return
	if extra.size() != _bare.size(): extra.resize(_bare.size())
	var lo := Vector2i(map.width, map.height)
	var hi := Vector2i(-1, -1)
	for c in cells:
		if not map.inside(c): continue
		var i: int = map.index(c)
		extra[i] = 1
		if _bare[i] == 1: continue
		_bare[i] = 1
		flora.clear_rect(Rect2i(c.x, c.y, 1, 1))
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	if hi.x < 0: return
	MedIsland.set_bare(_bare.duplicate())
	if grass == null: return
	var cs: float = map.cell_size
	var p: Vector2 = map.origin + Vector2(lo) * cs - Vector2.ONE * cs
	grass.regrow(Rect2(p, Vector2(hi - lo + Vector2i(3, 3)) * cs))
