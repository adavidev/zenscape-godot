extends RefCounted
## The test island as the city sees it: island.json (the world/WFC/core
## contract, /mnt/project-files/contracts/island-contract.md) read into packed
## layers, with the cell and world lookups the city sim, placement and view use.
## No scene, renderer or input dependencies.
##
## Grid: `width` x `height` cells of `cell_size` m, row-major, x east, y south.
## Cell (i, j)'s centre is at world (origin.x + i*cell_size, origin.y + j*cell_size)
## and its ground at world Y = height + sea_y (LandField SEA_Y, -40).

const DEFAULT_PATH := "res://assets/islands/test_island/island.json"
const EDGES := ["N", "E", "S", "W"]
const STEPS := {"N": Vector2i(0, -1), "E": Vector2i(1, 0), "S": Vector2i(0, 1), "W": Vector2i(-1, 0)}

var width := 0
var height := 0
var cell_size := 3.0
var origin := Vector2.ZERO
var sea_y := -40.0
var seed := 0
var heights := PackedFloat32Array()
var slopes := PackedFloat32Array()
var terrain := PackedByteArray()
var vegetation := PackedByteArray()
var style := PackedByteArray()
var road := PackedByteArray()
var terrain_names: Array = []
var vegetation_names: Array = []
var style_names: Array = []
## The world thread's suggested plots, as in the contract.
var plots: Array = []
var harbor: Variant = null
## The bake's village seeds: {x, y (cells), style}; on a world map also its nation.
var villages: Array = []
## A world map's island nations (tools/islandgen/worldgen.js): {id, name, bloc,
## colour, centre {x, y}, radius, tile {x, y, size}, harbor, villages [i]};
## empty on a single island. Nation 0 is the player's.
var nations: Array = []

static func load_file(path := DEFAULT_PATH) -> RefCounted:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_warning("island map: no island at %s" % path)
		return null
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		push_warning("island map: %s is not an island.json" % path)
		return null
	return from_dict(data)

static func from_dict(d: Dictionary) -> RefCounted:
	var m := new()
	var g: Dictionary = d.get("grid", {})
	m.width = int(g.get("width", 0))
	m.height = int(g.get("height", 0))
	m.cell_size = float(g.get("cellSize", 3.0))
	var e: Dictionary = g.get("engine", {})
	m.origin = Vector2(float(e.get("worldOriginX", -(m.width - 1) * m.cell_size * 0.5)), float(e.get("worldOriginZ", -(m.height - 1) * m.cell_size * 0.5)))
	m.sea_y = float(e.get("seaY", -40.0))
	m.seed = int(d.get("seed", 0)) if d.get("seed") is float or d.get("seed") is int else 0
	var legend: Dictionary = d.get("legend", {})
	m.terrain_names = legend.get("terrain", [])
	m.vegetation_names = legend.get("vegetation", [])
	m.style_names = legend.get("style", [])
	var layers: Dictionary = d.get("layers", {})
	var n: int = m.width * m.height
	m.heights = PackedFloat32Array(layers.get("height", []))
	m.slopes = PackedFloat32Array(layers.get("slope", []))
	m.terrain = PackedByteArray(layers.get("terrain", []))
	m.vegetation = PackedByteArray(layers.get("vegetation", []))
	m.style = PackedByteArray(layers.get("style", []))
	m.road = PackedByteArray(layers.get("road", []))
	if m.heights.size() != n: m.heights.resize(n)
	if m.slopes.size() != n: m.slopes.resize(n)
	if m.terrain.size() != n: m.terrain.resize(n)
	if m.vegetation.size() != n: m.vegetation.resize(n)
	if m.style.size() != n: m.style.resize(n)
	if m.road.size() != n: m.road.resize(n)
	m.plots = d.get("plots", [])
	m.harbor = d.get("harbor", null)
	m.villages = d.get("villages", [])
	m.nations = d.get("nations", [])
	return m

## The nation a cell belongs to (its cluster's, by the nearest centre for its
## reach), -1 in the open sea between them or on a single island.
func nation_at(c: Vector2i) -> int:
	var best := -1
	var bd := INF
	for q: Dictionary in nations:
		var d := Vector2(c).distance_to(Vector2(float(q.centre.x), float(q.centre.y))) / float(q.radius)
		if d < bd:
			bd = d
			best = int(q.id)
	return best if bd < 1.25 else -1

## A nation's cells (its tile on the world map), the whole grid on a single island.
func nation_rect(id: int) -> Rect2i:
	for q: Dictionary in nations:
		if int(q.id) == id: return Rect2i(int(q.tile.x), int(q.tile.y), int(q.tile.size), int(q.tile.size)).intersection(Rect2i(0, 0, width, height))
	return Rect2i(0, 0, width, height)

## A nation's village cells (all of them on a single island).
func villages_of(id: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for v: Dictionary in villages:
		if nations.is_empty() or int(v.get("nation", -1)) == id: out.append(Vector2i(int(v.x), int(v.y)))
	return out

## A nation's harbour cell, else (-1, -1).
func harbor_of(id: int) -> Vector2i:
	if nations.is_empty():
		return Vector2i(int(harbor.center.x), int(harbor.center.y)) if harbor is Dictionary and harbor.has("center") else Vector2i(-1, -1)
	for q: Dictionary in nations:
		if int(q.id) == id and q.get("harbor") is Dictionary: return Vector2i(int(q.harbor.x), int(q.harbor.y))
	return Vector2i(-1, -1)

func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height

func index(c: Vector2i) -> int:
	return c.y * width + c.x

func terrain_at(c: Vector2i) -> String:
	if not inside(c): return "sea"
	var t := terrain[index(c)]
	return terrain_names[t] if t < terrain_names.size() else ""

func vegetation_at(c: Vector2i) -> String:
	if not inside(c): return "none"
	var v := vegetation[index(c)]
	return vegetation_names[v] if v < vegetation_names.size() else "none"

func style_at(c: Vector2i) -> String:
	if not inside(c) or style_names.is_empty(): return ""
	var s := style[index(c)]
	return style_names[s] if s < style_names.size() else ""

func height_at(c: Vector2i) -> float:
	return heights[index(c)] if inside(c) else -30.0

func slope_at(c: Vector2i) -> float:
	return slopes[index(c)] if inside(c) else 90.0

func is_road(c: Vector2i) -> bool:
	return inside(c) and road[index(c)] != 0

## Ground cells a building can stand on (contract terrain tags).
func buildable(c: Vector2i) -> bool:
	var t := terrain_at(c)
	return t == "buildable" or t == "terrace" or t == "beach" or t == "harbor"

## A cell's centre on the ground, in world space.
func world_at(c: Vector2i) -> Vector3:
	return Vector3(origin.x + c.x * cell_size, height_at(c) + sea_y, origin.y + c.y * cell_size)

## The cell under a world point (x, z), unclamped.
func cell_at(p: Vector3) -> Vector2i:
	return Vector2i(roundi((p.x - origin.x) / cell_size), roundi((p.z - origin.y) / cell_size))

## World Y of the ground at a world point, bilinear over cell centres.
func ground_y(x: float, z: float) -> float:
	var g := Vector2((x - origin.x) / cell_size, (z - origin.y) / cell_size)
	var i := floori(g.x)
	var j := floori(g.y)
	var u := g.x - i
	var v := g.y - j
	var a := height_at(Vector2i(i, j))
	var b := height_at(Vector2i(i + 1, j))
	var c := height_at(Vector2i(i, j + 1))
	var d := height_at(Vector2i(i + 1, j + 1))
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v) + sea_y

## Bounds of the island in world space (x, z, w, d).
func world_rect() -> Rect2:
	return Rect2(origin - Vector2.ONE * cell_size * 0.5, Vector2(width, height) * cell_size)

## The cells along one outside edge of a rect, just past it.
func edge_cells(rect: Rect2i, edge: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	match edge:
		"N":
			for x in range(rect.position.x, rect.end.x): out.append(Vector2i(x, rect.position.y - 1))
		"S":
			for x in range(rect.position.x, rect.end.x): out.append(Vector2i(x, rect.end.y))
		"W":
			for y in range(rect.position.y, rect.end.y): out.append(Vector2i(rect.position.x - 1, y))
		"E":
			for y in range(rect.position.y, rect.end.y): out.append(Vector2i(rect.end.x, y))
	return out
