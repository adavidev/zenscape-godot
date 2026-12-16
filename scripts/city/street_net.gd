extends RefCounted
## Streets drawn as splines over the island: the player clicks points, the
## street runs a Catmull-Rom curve through them, follows the ground, turns to
## stairs where it climbs steeper than STAIR_GRADE, and carries lamps every
## LAMP_SPACING m. Each street paints the island cells under it as road in the
## city sim (city_sim.gd `roads`), so buildings take their doors from it as
## from any road. No scene, renderer or input dependencies.
##
## The street and lamp data is what the villagers read (lamps to light, paths
## to walk), so its shape is a contract:
##   street  {id, points: PackedVector3Array (the clicked points),
##            path: PackedVector3Array (samples every SAMPLE m on the ground),
##            stairs: PackedByteArray (1 where the sample's segment is a stair),
##            length: float m, cells: Array[Vector2i], style: String (the
##            island style it is paved in, street_styles.gd)}
##   lamp    {id, cell: Vector2i (the road cell it stands by), pos: Vector3
##            (the post's foot), street, side: -1|1, lit: bool}
## Lamps live in `sim.lamps` (an Array of those) with `sim.lamps_changed`, and
## stair cells in `sim.stairs` (`sim.stairs_at(c)`), for the villagers.

const SAMPLE := 1.5
const WIDTH := 3.0
## Rise over run past which a segment becomes stairs (about 17 degrees).
const STAIR_GRADE := 0.3
## A stair step's rise (m).
const STEP_RISE := 0.2
const LAMP_SPACING := 14.0
## Rise over run past which a street can't be built at all (cliffs).
const MAX_GRADE := 1.2
## Stone per metre of street, and per metre of stairs on top.
const STONE_PER_M := 0.25
const STAIR_STONE_PER_M := 0.5

signal changed
## The cells the last change touched (island_cover.gd syncs only round them).
var last_cells: Array = []

var sim: RefCounted
var map: RefCounted
var streets: Dictionary = {}
var _next_street := 1
var _next_lamp := 1

func _init(city: RefCounted) -> void:
	sim = city
	map = city.map

## The curve through `points` (world XZ; Y ignored), sampled every SAMPLE m
## on the ground.
func sample(points: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	if points.size() < 2: return out
	for i in points.size() - 1:
		var p0: Vector3 = points[maxi(i - 1, 0)]
		var p1: Vector3 = points[i]
		var p2: Vector3 = points[i + 1]
		var p3: Vector3 = points[mini(i + 2, points.size() - 1)]
		var span := Vector2(p2.x - p1.x, p2.z - p1.z).length()
		var n := maxi(1, ceili(span / SAMPLE))
		for k in n:
			var t := float(k) / n
			var p := _catmull(p0, p1, p2, p3, t)
			p.y = map.ground_y(p.x, p.z)
			out.append(p)
	var last: Vector3 = points[points.size() - 1]
	last.y = map.ground_y(last.x, last.z)
	out.append(last)
	return out

static func _catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)

## Per segment of a sampled path: 1 where it is stairs.
static func stairs_of(path: PackedVector3Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(path.size())
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var run := Vector2(b.x - a.x, b.z - a.z).length()
		out[i] = 1 if run > 0.0 and absf(b.y - a.y) / run > STAIR_GRADE else 0
	# A lone flat sample between stairs is stairs too, so flights don't flicker.
	for i in range(1, path.size() - 2):
		if out[i] == 0 and out[i - 1] == 1 and out[i + 1] == 1: out[i] = 1
	return out

## What a street through `points` would be: {path, stairs, cells, length,
## cost: {stone}, why}. `why` is "" when it can be built.
func plan(points: PackedVector3Array) -> Dictionary:
	var path := sample(points)
	var out := {"path": path, "stairs": PackedByteArray(), "cells": [], "length": 0.0, "cost": {}, "why": ""}
	if path.size() < 2:
		out.why = "draw at least two points"
		return out
	var stairs := stairs_of(path)
	out.stairs = stairs
	var length := 0.0
	var stair_len := 0.0
	var seen := {}
	var cells: Array[Vector2i] = []
	for i in path.size():
		var p := path[i]
		if i > 0:
			var a := path[i - 1]
			var run := Vector2(p.x - a.x, p.z - a.z).length()
			length += run
			if stairs[i - 1] == 1: stair_len += run
			if run > 0.0 and absf(p.y - a.y) / run > MAX_GRADE and out.why == "": out.why = "too steep, even for stairs"
		var c: Vector2i = map.cell_at(p)
		if seen.has(c): continue
		seen[c] = true
		if not map.inside(c) or map.terrain_at(c) == "sea":
			if out.why == "": out.why = "runs into the sea"
			continue
		if not sim.building_at(c).is_empty():
			if out.why == "": out.why = "runs through a building"
			continue
		cells.append(c)
	out.cells = cells
	out.length = length
	out.cost = {"stone": ceilf(length * STONE_PER_M + stair_len * STAIR_STONE_PER_M)}
	if out.why == "" and float(sim.goods.get("stone", 0.0)) < float(out.cost.stone): out.why = "too dear"
	return out

## Builds a street through `points` if it can be built; returns it or {}.
func add(points: PackedVector3Array) -> Dictionary:
	var p := plan(points)
	if p.why != "": return {}
	sim.goods.stone = float(sim.goods.get("stone", 0.0)) - float(p.cost.stone)
	var id := _next_street
	_next_street += 1
	var s := {"id": id, "points": points, "path": p.path, "stairs": p.stairs, "length": p.length, "cells": p.cells,
		"style": preload("res://scripts/city/street_styles.gd").style_for(map, p.cells)}
	streets[id] = s
	# 2: a street's cell (city_view draws its own road blocks only under 1).
	for c: Vector2i in p.cells: sim.roads[map.index(c)] = 2
	_mark_stairs(s, 1)
	_place_lamps(s)
	sim.lamps_changed.emit()
	last_cells = p.cells
	changed.emit()
	return s

## Takes down the street with a cell at `c`, and its lamps; half its stone back.
func remove_at(c: Vector2i) -> bool:
	for id: int in streets.keys():
		var s: Dictionary = streets[id]
		if not (s.cells as Array).has(c): continue
		streets.erase(id)
		# Cells another street still covers stay road.
		var keep := {}
		for o: Dictionary in streets.values():
			for k: Vector2i in o.cells: keep[k] = true
		for k: Vector2i in s.cells:
			if not keep.has(k): sim.roads[map.index(k)] = 0
		_mark_stairs(s, 0)
		for o: Dictionary in streets.values(): _mark_stairs(o, 1)
		sim.lamps = sim.lamps.filter(func(l: Dictionary) -> bool: return int(l.street) != id)
		sim.lamps_changed.emit()
		sim.goods.stone = float(sim.goods.get("stone", 0.0)) + floorf(float(s.length) * STONE_PER_M * 0.5)
		last_cells = s.cells
		changed.emit()
		return true
	return false

## Lamps every LAMP_SPACING m, alternating sides, a little off the street's
## edge, never on a stair (they go on its landings).
func _place_lamps(s: Dictionary) -> void:
	var path: PackedVector3Array = s.path
	var stairs: PackedByteArray = s.stairs
	var run := LAMP_SPACING * 0.5
	var side := 1
	for i in range(1, path.size()):
		run += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
		if run < LAMP_SPACING or stairs[i - 1] == 1: continue
		var dir := Vector3(path[i].x - path[i - 1].x, 0.0, path[i].z - path[i - 1].z).normalized()
		var across := Vector3(-dir.z, 0.0, dir.x) * side
		var at := path[i] + across * (WIDTH * 0.5 + 0.4)
		at.y = map.ground_y(at.x, at.z)
		var id := _next_lamp
		_next_lamp += 1
		sim.lamps.append({"id": id, "cell": map.cell_at(path[i]), "pos": at, "street": s.id, "side": side, "lit": false})
		side = -side
		run = 0.0

## Marks (1) or clears (0) the cells under a street's stair segments.
func _mark_stairs(s: Dictionary, v: int) -> void:
	var path: PackedVector3Array = s.path
	var stairs: PackedByteArray = s.stairs
	for i in path.size() - 1:
		if stairs[i] == 0: continue
		for c: Vector2i in [map.cell_at(path[i]), map.cell_at(path[i + 1])]:
			if map.inside(c): sim.stairs[map.index(c)] = v
