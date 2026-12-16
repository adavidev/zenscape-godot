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
	# A building or road changes only its own cells: look at those, not the
	# whole island (sync's pass is ~40 ms, and a battle brings houses down).
	sim.placed.connect(_sync_of)
	sim.removed.connect(_sync_of)
	if streets != null and streets.has_signal("changed"): streets.changed.connect(sync)
	sync()

## One frame: the grass round the camera.
func step(eye: Camera3D) -> void:
	if grass != null: grass.step(eye.global_position, -eye.global_basis.z)

## The bare cells (roads, streets, buildings) told to the stamp, and the grass
## over any that changed grown again.
func sync() -> void:
	var n: int = map.width * map.height
	var now := PackedByteArray()
	now.resize(n)
	var roads: PackedByteArray = sim.roads
	var occupied: PackedInt32Array = sim.occupied
	var lo := Vector2i(map.width, map.height)
	var hi := Vector2i(-1, -1)
	for i in n:
		var b := 1 if (i < roads.size() and roads[i] != 0) or (i < occupied.size() and occupied[i] != 0) or (i < extra.size() and extra[i] != 0) else 0
		now[i] = b
		if b != _bare[i]:
			var x: int = i % map.width
			var y: int = i / map.width
			lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
			hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
			if b == 1: flora.clear_rect(Rect2i(x, y, 1, 1))
	_bare = now
	MedIsland.set_bare(now.duplicate())
	if hi.x < 0 or grass == null: return
	var cs: float = map.cell_size
	var p: Vector2 = map.origin + Vector2(lo) * cs - Vector2.ONE * cs
	grass.regrow(Rect2(p, Vector2(hi - lo + Vector2i(3, 3)) * cs))

func _sync_of(b: Dictionary) -> void:
	if b.has("rect") and b.rect is Rect2i and _bare.size() == map.width * map.height: sync_rect(b.rect)
	else: sync()

## sync() for the cells of `rect` only.
func sync_rect(rect: Rect2i) -> void:
	rect = rect.intersection(Rect2i(0, 0, map.width, map.height))
	var roads: PackedByteArray = sim.roads
	var occupied: PackedInt32Array = sim.occupied
	var lo := Vector2i(map.width, map.height)
	var hi := Vector2i(-1, -1)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var i: int = y * map.width + x
			var b := 1 if (i < roads.size() and roads[i] != 0) or (i < occupied.size() and occupied[i] != 0) or (i < extra.size() and extra[i] != 0) else 0
			if b == _bare[i]: continue
			_bare[i] = b
			lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
			hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
			if b == 1: flora.clear_rect(Rect2i(x, y, 1, 1))
	if hi.x < 0: return
	MedIsland.set_bare(_bare.duplicate())
	if grass == null: return
	var cs: float = map.cell_size
	var p: Vector2 = map.origin + Vector2(lo) * cs - Vector2.ONE * cs
	grass.regrow(Rect2(p, Vector2(hi - lo + Vector2i(3, 3)) * cs))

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
