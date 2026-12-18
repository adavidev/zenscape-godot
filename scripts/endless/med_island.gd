extends RefCounted
## The Mediterranean test island (--world=mediterranean): one baked island
## stamped over a land field that is open sea everywhere else, for the city
## builder's performance test bed. A stamp like the coast's isles
## (coast_isles.gd), with the same members LandField calls on them
## (`reaches`, `clear`, `meets`, `apply`, `open_at`, `apply_chunk`,
## `apply_grid`, `last_lift`), so the ground, its paint, grass, collision,
## the horizon and the landing all come with it. CoastIsles.make hands this
## out for the mediterranean world.
##
## The island is baked, not grown here: the generator in
## tools/islandgen/ (node tools/islandgen/run.mjs <seed> <dir>) writes
## island.json, the world contract the city builder and the WFC buildings
## read too (heights, slope, terrain / vegetation / style tags, mule paths,
## building plots). The grid is centred on world (0, 0): cell (i, j)'s centre
## is (origin_x + i*cell, origin_z + j*cell), +z south, and its height is m
## over the sea (world y = height + SEA_Y).
##
## What it looks like, from the reference islands (tools/islandgen/README.md):
## a Santorini caldera rim of banded volcanic cliff on one side, Cinque Terre
## terraces with dry-stone risers on the flanks, a Procida harbour cove with a
## quay on the other side, pebble coves, mule paths, and limestone scogli
## round the rest of the shore.

const LaunchArgs = preload("res://scripts/launch_args.gd")
const Patch = preload("res://scripts/endless/endless_patch.gd")
## How much of the open turf goes bare between the grass patches (_patch_bare).
const PATCH_BARE := 0.44

## LandField.SEA_Y.
const SEA_Y := -40.0
## The island baked for the test bed (--island=<dir under res://assets/islands/>).
const DEFAULT := "test_island"
const ROOT := "res://assets/islands/"
## The grid's outer cells ease into the field's own sea bed over this many m.
const FADE := 60.0

## island.json's terrain tags (its legend.terrain, in order).
enum T { SEA, BEACH, CLIFF, TERRACE, BUILDABLE, ROCK, HARBOR }
## Its style regions (legend.style).
enum S { CYCLADIC, AMALFI, LIGURIAN, HYDRA }

## The paint per tag, lerped over the field's own colour.
const SAND := Color(0.86,0.80,0.66)
const QUAY := Color(0.72,0.69,0.62)
const PATH := Color(0.82,0.77,0.66)
const TERRACE_SOIL := Color(0.55,0.44,0.30)
const DRY_WALL := Color(0.70,0.64,0.52)
const LIMESTONE := Color(0.70,0.67,0.60)
const MAQUIS := Color(0.42,0.46,0.27)
const VOLCANIC := [Color(0.36,0.23,0.19),Color(0.17,0.15,0.14),Color(0.55,0.35,0.27)]

# The baked grid, parsed once and shared by every field (each worker makes
# its own LandField, and each gets its own stamp: `last_lift` is per stamp).
static var _cache := {}
static var _lock := Mutex.new()

var name := DEFAULT
var w := 0
var h := 0
var cell := 3.0
var ox := 0.0
var oz := 0.0
var heights := PackedFloat32Array()
var terrain := PackedByteArray()
var style := PackedByteArray()
var vegetation := PackedByteArray()
var road := PackedByteArray()
var terrace_level := PackedInt32Array()
## The plots, villages and harbour as island.json has them (world-space rects
## in each plot's `world`).
var plots: Array = []
var villages: Array = []
var harbor: Dictionary = {}
## The grid's world box (x0, z0, x1, z1) and the stamp's reach (the box).
var box := Vector4.ZERO

## What the last `apply` moved: the rise over the land it was on.
var last_lift := 0.0

## The island for this world, or null if its file is missing.
static func make(_land_seed: int) -> RefCounted:
	var want := DEFAULT
	for a: String in LaunchArgs.user_args():
		if a.begins_with("--island="): want = a.get_slice("=",1)
	_lock.lock()
	var parsed: RefCounted = _cache.get(want)
	if parsed == null:
		parsed = new()
		if parsed._load(want): _cache[want] = parsed
		else: parsed = null
	_lock.unlock()
	if parsed == null: return null
	var got: RefCounted = new()
	got._share(parsed)
	return got

## This stamp reading `from`'s grid (the packed arrays are shared, not copied).
func _share(from: RefCounted) -> void:
	for k: String in ["name","w","h","cell","ox","oz","heights","terrain","style","vegetation","road","terrace_level","plots","villages","harbor","box"]:
		set(k,from.get(k))

func _load(island: String) -> bool:
	var path := ROOT+island+"/island.json"
	var f := FileAccess.open(path,FileAccess.READ)
	if f == null:
		push_error("med_island: no %s (bake it: node tools/islandgen/run.mjs <seed> assets/islands/%s)" % [path,island])
		return false
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not d is Dictionary:
		push_error("med_island: %s is not an island.json" % path)
		return false
	name = island
	var g: Dictionary = d.grid
	w = int(g.width)
	h = int(g.height)
	cell = float(g.cellSize)
	var e: Dictionary = g.get("engine",{})
	ox = float(e.get("worldOriginX",-(w-1)*cell*0.5))
	oz = float(e.get("worldOriginZ",-(h-1)*cell*0.5))
	var L: Dictionary = d.layers
	heights = PackedFloat32Array(L.height)
	terrain = PackedByteArray(L.terrain)
	style = PackedByteArray(L["style"])
	vegetation = PackedByteArray(L.vegetation)
	road = PackedByteArray(L.road)
	terrace_level = PackedInt32Array(L.terraceLevel)
	plots = d.get("plots",[])
	villages = d.get("villages",[])
	harbor = d.get("harbor",{}) if d.get("harbor") is Dictionary else {}
	box = Vector4(ox,oz,ox+(w-1)*cell,oz+(h-1)*cell)
	return heights.size() == w*h

# --- Reading the grid ---------------------------------------------------------------

## The island's height (m over the sea) at world (x, z), bilinear over the
## cell centres; the edge cells hold outside.
func height_at(x: float, z: float) -> float:
	var fx := clampf((x-ox)/cell,0.0,w-1.001)
	var fz := clampf((z-oz)/cell,0.0,h-1.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx-i
	var v := fz-j
	var k := j*w+i
	var a := heights[k]+(heights[k+1]-heights[k])*u
	var b := heights[k+w]+(heights[k+w+1]-heights[k+w])*u
	return a+(b-a)*v

## The nearest cell's index at world (x, z), -1 off the grid.
func cell_at(x: float, z: float) -> int:
	var i := roundi((x-ox)/cell)
	var j := roundi((z-oz)/cell)
	if i < 0 or j < 0 or i >= w or j >= h: return -1
	return j*w+i

## The terrain tag at world (x, z) (T.SEA off the grid).
func terrain_at(x: float, z: float) -> int:
	var k := cell_at(x,z)
	return T.SEA if k < 0 else terrain[k]

## How far inside the grid's box (x, z) lies, 0 at its edge .. 1 FADE in.
func _inside(x: float, z: float) -> float:
	var d := minf(minf(x-box.x,box.z-x),minf(z-box.y,box.w-z))
	return clampf(d/FADE,0.0,1.0)

# --- The stamp's members (LandField's isles calls) ----------------------------------

func reaches(x: float, z: float) -> bool:
	return x > box.x and x < box.z and z > box.y and z < box.w

func clear(x: float, z: float, r := 0.0) -> bool:
	return x+r <= box.x or x-r >= box.z or z+r <= box.y or z-r >= box.w

func meets(x0: float, z0: float, x1: float, z1: float) -> bool:
	return x1 > box.x and x0 < box.z and z1 > box.y and z0 < box.w

## Vector2(world height, meadow) `got` with the island on it at (x, z): only
## ever raises, eased into the field's sea bed round the grid's edge.
func apply(got: Vector2, x: float, z: float) -> Vector2:
	last_lift = 0.0
	if not reaches(x,z): return got
	var y := height_at(x,z)+SEA_Y
	var f := _inside(x,z)
	if f < 1.0: y = lerpf(got.x,y,f*f*(3.0-2.0*f))
	if y <= got.x: return got
	last_lift = y-got.x
	var k := cell_at(x,z)
	var t := T.SEA if k < 0 else terrain[k]
	# Meadow: the flat land to put a plane (or a house) down on.
	var meadow := 0.0
	if t == T.BUILDABLE: meadow = 1.0
	elif t == T.HARBOR or t == T.BEACH: meadow = 0.6
	elif t == T.TERRACE: meadow = 0.3
	return Vector2(y,meadow)

## Whether (x, z) stays open (no tree stands there): plots, paths, the quay
## and the beaches.
func open_at(x: float, z: float) -> bool:
	var k := cell_at(x,z)
	if k < 0: return false
	if road[k] != 0: return true
	var t := terrain[k]
	return t == T.HARBOR or t == T.BEACH or _on_plot(x,z)

## Cells the city has built on or paved (island cells, row-major; 1 bare): set
## whole by the city (`set_bare`), read by the grass's workers.
static var bare := PackedByteArray()

static func set_bare(cells: PackedByteArray) -> void:
	bare = cells

## Whether (x, z) grows no grass: the paths, the quay, the sand, the cliffs and
## what the city has built.
func bare_at(x: float, z: float) -> bool:
	var k := cell_at(x,z)
	if k < 0: return false
	if road[k] != 0: return true
	var t := terrain[k]
	if t == T.HARBOR or t == T.BEACH or t == T.CLIFF or t == T.SEA: return true
	var b := bare
	if k < b.size() and b[k] != 0: return true
	return _patch_bare(x,z)

## The grass in patches over the whole island, not a carpet: bare ground in
## clumps a few to some tens of metres across (two octaves of
## EndlessPatch.noise, about a third of the turf), the rest grass.
static func _patch_bare(x: float, z: float) -> bool:
	var n := Patch.noise(x/34.0+71.0,z/34.0+13.0)*0.6+Patch.noise(x/9.0+3.0,z/9.0+29.0)*0.4
	return n < PATCH_BARE

func _on_plot(x: float, z: float) -> bool:
	for p: Dictionary in plots:
		var r: Dictionary = p.world
		if x >= float(r.x) and x < float(r.x)+float(r.w) and z >= float(r.z) and z < float(r.z)+float(r.d): return true
	return false

## The paint of the island at (x, z, world y) over the field's colour `c`.
func paint(c: Color, up: float, x: float, y: float, z: float) -> Color:
	var k := cell_at(x,z)
	if k < 0: return c
	var t := terrain[k]
	var over := y-SEA_Y
	if road[k] != 0 and up > 0.8: return c.lerp(PATH,0.85)
	match t:
		T.SEA, T.BEACH:
			return c.lerp(SAND,0.85 if over > -1.5 else 0.5)
		T.HARBOR:
			return c.lerp(QUAY,0.9)
		T.CLIFF:
			if style[k] == S.CYCLADIC:
				# Santorini's caldera wall: red, black and rust beds.
				var band := posmod(floori((over+_wobble(x,z)*4.0)/9.0),3)
				return c.lerp(VOLCANIC[band],0.9)
			return c.lerp(LIMESTONE,0.8)
		T.ROCK:
			return c.lerp(LIMESTONE,0.55).lerp(MAQUIS,0.25*_wobble(x*1.7,z*1.7))
		T.TERRACE:
			# The tread's soil, the riser a dry-stone wall.
			var riser := 1.0-smoothstep(0.75,0.95,up)
			return c.lerp(TERRACE_SOIL,0.45).lerp(DRY_WALL,riser*0.9)
	# Buildable / maquis: the field's turf dried toward Mediterranean scrub.
	return c.lerp(MAQUIS,0.35)

static func _wobble(x: float, z: float) -> float:
	return 0.5+0.25*sin(x*0.031+z*0.017)+0.25*sin(x*0.013-z*0.029)

## The island's pass over a chunk's arrays (LandField.build_chunk's), as
## CoastIsles.apply_chunk: heights, then the normals and colours round what
## moved, the skirt's copies.
func apply_chunk(field: Object, impl: Object, made: Dictionary, x0: float, z0: float, step: float, cells: int, skirt_drop: float) -> void:
	var n := cells+1
	var ww := n+2
	var hts: PackedFloat32Array = made.heights
	var hs := PackedFloat32Array()
	var ms := PackedFloat32Array()
	var mv := PackedByteArray()
	hs.resize(ww*ww)
	ms.resize(ww*ww)
	mv.resize(ww*ww)
	var any := false
	for j in ww:
		for i in ww:
			var x := x0+(i-1)*step
			var z := z0+(j-1)*step
			var k := j*ww+i
			var inner := i >= 1 and i <= n and j >= 1 and j <= n
			var base := hts[(j-1)*n+i-1] if inner else float(impl.height(x,z))
			if not reaches(x,z):
				hs[k] = base
				continue
			var got := apply(Vector2(base,0.0),x,z)
			hs[k] = got.x
			ms[k] = got.y
			if last_lift > 0.0:
				mv[k] = 1
				any = any or inner
	if not any: return
	var verts: PackedVector3Array = made.verts
	var normals: PackedVector3Array = made.normals
	var colours: PackedColorArray = made.colours
	var carved: PackedByteArray = made.carved
	var river: PackedFloat32Array = made.river
	var xs := PackedFloat64Array()
	var zs := PackedFloat64Array()
	var ys := PackedFloat32Array()
	var ups := PackedFloat32Array()
	var mds := PackedFloat32Array()
	var ids := PackedInt32Array()
	for j in n:
		for i in n:
			var k := (j+1)*ww+i+1
			if mv[k]+mv[k-1]+mv[k+1]+mv[k-ww]+mv[k+ww] == 0: continue
			var v := j*n+i
			var y := hs[k]
			var nrm := Vector3(hs[k-1]-hs[k+1],2.0*step,hs[k-ww]-hs[k+ww]).normalized()
			normals[v] = nrm
			if mv[k] == 0: continue
			hts[v] = y
			verts[v] = Vector3(i*step,y,j*step)
			xs.append(x0+i*step)
			zs.append(z0+j*step)
			ys.append(y)
			ups.append(nrm.y)
			mds.append(ms[k])
			ids.append(v)
			river[v*3] = 1000.0
			river[v*3+1] = 0.0
			river[v*3+2] = SEA_Y-100.0
			var rough := _wobble((x0+i*step)*2.3,(z0+j*step)*2.3)
			carved[v*4] = int(clampf(rough*1.4-0.2,0.0,1.0)*255.0)
			carved[v*4+1] = int(clampf(1.2-rough*1.4,0.0,1.0)*255.0)
	if not ids.is_empty():
		var cs: PackedColorArray = field.colours(xs,zs,ys,ups,mds)
		for q in ids.size():
			var c := paint(cs[q],ups[q],xs[q],ys[q],zs[q])
			c.a = mds[q]
			colours[ids[q]] = c
	for e in 4:
		for t in n:
			var from: int = t if e == 0 else (t*n+cells if e == 1 else (cells*n+t if e == 2 else t*n))
			var k := ((from/n)+1)*ww+(from%n)+1
			if mv[k]+mv[k-1]+mv[k+1]+mv[k-ww]+mv[k+ww] == 0: continue
			var sv := n*n+e*n+t
			verts[sv] = verts[from]-Vector3(0.0,skirt_drop,0.0)
			normals[sv] = normals[from]
			colours[sv] = colours[from]
			for q in 4: carved[sv*4+q] = carved[from*4+q]
			river[sv*3] = river[from*3]
			river[sv*3+1] = -river[from*3+1]
			river[sv*3+2] = river[from*3+2]
	made.heights = hts
	made.verts = verts
	made.normals = normals
	made.colours = colours
	made.carved = carved
	made.river = river

## The island's pass over LandField.grid's arrays (the grass's, the horizon's).
func apply_grid(got: Dictionary, x0: float, z0: float, step: float, nx: int, nz: int, pad: int) -> void:
	var hs: PackedFloat32Array = got.heights
	var ms: PackedFloat32Array = got.get("meadows",PackedFloat32Array())
	var rs: PackedFloat32Array = got.get("river",PackedFloat32Array())
	for j in nz:
		for i in nx:
			var x := x0+(i-pad)*step
			var z := z0+(j-pad)*step
			if not reaches(x,z): continue
			var k := j*nx+i
			var y := apply(Vector2(hs[k],ms[k] if not ms.is_empty() else 0.0),x,z)
			if last_lift <= 0.0: continue
			hs[k] = y.x
			if not ms.is_empty(): ms[k] = y.y
			if not rs.is_empty(): rs[k] = -1.0 if bare_at(x,z) else 1000.0
	got.heights = hs
	if not ms.is_empty(): got.meadows = ms
	if not rs.is_empty(): got.river = rs

# --- CoastIsles' handles (coast_sites.gd asks them; the island has none) ------------

func centre(_handle: String) -> Vector2:
	return Vector2.INF

func world(_handle: String, _u: float, _v := 0.0) -> Vector2:
	return Vector2.INF

func yaw(_handle: String) -> float:
	return 0.0
