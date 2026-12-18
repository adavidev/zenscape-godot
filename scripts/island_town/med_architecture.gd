extends RefCounted
## The island town's buildings: a Mediterranean house, workshop, farmhouse,
## chapel or harbour shed laid out on one plot, as plain data (the town's
## contract, docs/design/island-town/wfc-buildings.md). Safe on a worker;
## the same plot, type and seed always give the same building.
##
## `build(plot, type)` runs the passes in order:
##   1. site     the plot's ground read cell by cell and stepped into whole
##               storeys (STOREY), so a house on a hillside steps down it as
##               the Cycladic and Amalfi towns do: the uphill rooms sit on the
##               ground, the downhill ones over a storey the hill hides on its
##               uphill side. What a step cannot take, the plinth does.
##   2. massing  which cells are rooms and how many storeys each stands: the
##               type's footprint, a front yard kept or a courtyard cut out
##               (on the entrance side or a corner), the top storey set back from the downhill or
##               sea side so the storey below gets a roof terrace.
##   3. facade   every wall face open to the air gets an opening, by wave
##               function collapse (scripts/island_town/town_wfc.gd): blank,
##               window, a pair, door, arched window, loggia bay, balcony,
##               blind niche, boat arch. The face nearest the road on the
##               entrance side is set to the door first; party walls (a
##               neighbour plot) stay blank; the sea and cliff sides lean to
##               loggias, arches and balconies; a loggia stands on a loggia or
##               a wall, never on a window.
##   4. roof     every column's top gets a roof by the same solver: terrace,
##               flat, barrel vault (either way), dome, pergola, chimney.
##               Pitched tile roofs (Liguria, Hydra) too. Vaults and ridges
##               run on into each other and never cross; a chapel's
##               dome is set first; a pergola only on a terrace an upper
##               storey opens onto.
##   5. dress    what follows from the rest: parapets round the terraces,
##               the courtyard's paving or garden, steps where the court
##               climbs a storey, walls and gate, one outside stair up to a
##               terrace, arches bridging the lanes named in `plot.links`,
##               the chapel's bell gable, the plinths.
##
## Facing out of the hill: the downhill (or sea) side gets the terraces,
## the loggias and the wide windows; the uphill side, built into the hill,
## keeps to blank wall and small openings. A house three cells wide may
## give up a side strip as a stepped walkway from lane to lane, and one
## three rooms each way an inner garden open to the sky.
##
## A building: {plotId, type, style, footprintCells [{x,y}], floors (the
## most storeys a column stands), doorCell {x,y}, doorEdge, doorLevel,
## capacity {residents, workers}, modules [{moduleId, x, y, level, rotation,
## (height)}], foundation (row-major, plot.rect.w by h: the floor's height in
## m each cell is levelled to, NAN where it is left alone), cellSize,
## storey, originHeight, fallback (true when the solver gave up and the
## plain walls stood in), stats}.
##
## Plot-local cells: x east, y south (world +z). Directions and rotations
## share their index: 0 S (+y), 1 E (+x), 2 N (-y), 3 W (-x); a module's
## front faces its local +Z, turned `rotation` quarter turns about up
## (Basis(UP, rotation*PI/2)). A module at level L stands on
## originHeight + L*storey.

const Wfc = preload("res://scripts/island_town/town_wfc.gd")

const TYPES := ["house","workshop","farmhouse","chapel","harbor_shed","market"]
const STYLES := ["greek_cycladic","italian_amalfi","italian_ligurian","hydra_stone","dalmatian_stone"]
## One storey (m) and the default cell (m), when the plot gives none.
const STOREY := 3.2
const CELL := 4.0
## A column stands at most this many levels over the plot's lowest ground.
const MAX_LEVEL := 4
## A cell's ground rounds up to the next step past this much of a storey.
const STEP_BIAS := 0.35
## Plinths sink this far into the ground (m).
const PLINTH_SINK := 0.3

const DIRS: Array[Vector2i] = [Vector2i(0,1),Vector2i(1,0),Vector2i(0,-1),Vector2i(-1,0)]
const EDGE_NAMES := ["S","E","N","W"]

enum Face {BLANK, WINDOW, WINDOW_PAIR, DOOR, ARCH_WINDOW, LOGGIA, BALCONY, NICHE, BOAT_ARCH}
const FACE_IDS := ["wall_blank","wall_window","wall_window_pair","wall_door","wall_arch_window","wall_loggia","wall_balcony","wall_niche","wall_boat_arch"]
enum Roof {TERRACE, FLAT, VAULT_X, VAULT_Y, DOME, PERGOLA, CHIMNEY, PITCHED_X, PITCHED_Y}
const ROOF_IDS := ["roof_terrace","roof_flat","roof_vault","roof_vault","roof_dome","roof_pergola","roof_chimney","roof_pitched","roof_pitched"]

## The faces' weights by style, before the side and the storey shift them.
const FACE_WEIGHTS := {
	"greek_cycladic": [3.0,2.2,0.6,0.0,0.5,0.25,0.1,0.5,0.0],
	"italian_amalfi": [1.6,2.0,1.0,0.0,0.8,0.5,1.2,0.2,0.0],
	"italian_ligurian": [0.8,3.0,1.2,0.0,0.3,0.1,0.8,0.1,0.0],
	"hydra_stone": [1.4,2.6,0.8,0.0,0.5,0.15,0.4,0.1,0.0],
	# Dalmatia (Hvar, Korcula, Trogir): shuttered windows, Venetian arched
	# windows and balconies, now and then a loggia.
	"dalmatian_stone": [1.2,2.6,0.9,0.0,0.9,0.25,0.5,0.1,0.0],
}
const ROOF_WEIGHTS := {
	"greek_cycladic": [3.0,1.0,0.25,0.25,0.0,0.5,0.4,0.0,0.0],
	"italian_amalfi": [1.6,0.4,1.4,1.4,0.0,1.0,0.3,0.15,0.15],
	"italian_ligurian": [0.5,0.1,0.1,0.1,0.0,0.4,0.2,3.0,3.0],
	"hydra_stone": [0.4,0.1,0.0,0.0,0.0,0.2,0.3,3.0,3.0],
	"dalmatian_stone": [0.3,0.1,0.0,0.0,0.0,0.2,0.3,3.0,3.0],
}

## What a courtyard cell holds, by the same solver: bare paving, a well, a
## cistern, a bread oven, a washing line, a hen house, vegetable rows, an
## olive, a vine pergola over a table, a built-in bench, a lean-to shed,
## pots, fishing nets and a boat, lemon trees, or the planted bed.
enum Yard {PAVE, WELL, CISTERN, OVEN, LAUNDRY, COOP, VEG, OLIVE, VINE, BENCH, SHED, POTS, NETS, CITRUS, GARDEN}
const YARD_IDS := ["court","yard_well","yard_cistern","yard_oven","yard_laundry","yard_coop","yard_veg","yard_olive",
	"yard_vine","yard_bench","yard_shed","yard_pots","yard_nets","yard_citrus","garden"]
## The yard's weights by building type, before the style and a planted
## court shift them.
const YARD_WEIGHTS := {
	#             pave well cist oven laun coop veg  oliv vine bench shed pots nets citr gard
	"house":      [0.7, 0.3, 0.4, 0.3, 1.2, 0.2, 0.3, 0.4, 1.1, 0.7, 0.2, 1.0, 0.0, 0.3, 0.0],
	"farmhouse":  [0.3, 0.7, 0.5, 0.8, 0.8, 1.2, 1.4, 1.0, 1.0, 0.2, 0.6, 0.3, 0.0, 0.4, 0.0],
	"workshop":   [1.4, 0.3, 0.3, 0.3, 0.2, 0.0, 0.0, 0.2, 0.3, 0.3, 1.2, 0.5, 0.0, 0.0, 0.0],
	"harbor_shed":[1.0, 0.0, 0.2, 0.0, 0.2, 0.0, 0.0, 0.0, 0.1, 0.3, 0.6, 0.3, 1.6, 0.0, 0.0],
	"chapel":     [2.0, 0.3, 0.6, 0.0, 0.0, 0.0, 0.0, 0.8, 0.3, 0.6, 0.0, 0.6, 0.0, 0.2, 0.0],
	"market":     [2.0, 0.4, 0.2, 0.2, 0.0, 0.0, 0.0, 0.3, 1.0, 0.8, 0.2, 0.8, 0.0, 0.2, 0.0],
}
## What runs along a courtyard's edge on the plot line: nothing, the
## whitewashed wall, its gate, a dry-stone wall, a painted picket fence, a
## hedge, a low wall under an iron rail, or a brick wall.
enum Bound {OPEN, WALL, GATE, DRYSTONE, FENCE, HEDGE, RAIL, BRICK}
const BOUND_IDS := ["","court_wall","court_gate","edge_drystone","edge_fence","edge_hedge","edge_rail","edge_brick"]
const BOUND_STYLE := {
	#                  open wall gate dry  fence hedge rail brick
	"greek_cycladic":  [1.0, 2.0, 1.0, 1.2, 0.6, 0.6, 0.5, 0.3],
	"italian_amalfi":  [1.0, 1.0, 1.0, 0.6, 0.9, 1.0, 2.0, 1.4],
	"italian_ligurian":[1.0, 0.8, 1.0, 0.9, 1.3, 1.0, 1.5, 1.4],
	"hydra_stone":     [1.0, 1.0, 1.0, 2.0, 0.7, 0.6, 1.0, 0.6],
	"dalmatian_stone": [1.0, 1.0, 1.0, 2.2, 0.4, 0.5, 0.8, 0.2],
}
## Climbing vines on a ground-floor blank wall, by style (Italy's grapes
## and wisteria, Greece's bougainvillea); a court wall gets one half as often.
const VINE_CHANCE := {"greek_cycladic":0.25,"italian_amalfi":0.4,"italian_ligurian":0.35,"hydra_stone":0.25,"dalmatian_stone":0.3}

enum Cell {AIR, ROOM, EARTH}

static var _face_lateral: PackedInt32Array
static var _face_vertical: PackedInt32Array
static var _roof_east: PackedInt32Array
static var _roof_south: PackedInt32Array
static var _yard_next: PackedInt32Array
static var _bound_next: PackedInt32Array

## The building `type` on `plot` (the contract's plot: id, rect {x,y,w,h},
## entranceEdge, roadCell {x,y} (world cells, as rect), baseHeight, maxSlope,
## style, seed, edgeHints {N,E,S,W}; and optionally heights (row-major, w by
## h, the ground's height a cell in m) and cellSize).
static func build(plot: Dictionary, type: String) -> Dictionary:
	_tables()
	var t0 := Time.get_ticks_usec()
	var b := _Site.new(plot,type)
	_massing(b)
	_carve(b)
	var faces_ok := _facade(b)
	var roofs_ok := _roofs(b)
	_dress(b)
	var out := b.result()
	out.fallback = not (faces_ok and roofs_ok)
	out.stats = {"usec":Time.get_ticks_usec()-t0,"faces":b.face_slots.size(),"roofs":b.roof_slots.size(),"modules":out.modules.size()}
	return out

# --- 1. site ---------------------------------------------------------------

class _Site:
	var plot: Dictionary
	var type: String
	var style: String
	var w: int
	var h: int
	var cell: float
	var rng := RandomNumberGenerator.new()
	var ground: PackedFloat32Array  # the ground's height a cell (m)
	var origin: float               # the lowest ground (m): level 0
	var step: PackedInt32Array      # a cell's ground, in whole storeys
	var top: PackedInt32Array       # a room column's top level (exclusive); 0 not a room
	var room: PackedByteArray       # 1 where the cell is a room column
	var court: PackedByteArray      # 1 where the cell is the courtyard
	var garden: PackedByteArray     # 1 where the court is planted
	var walk: PackedByteArray       # 1 where the court is the side walkway
	var links: Array = []           # the plot's edges (indices) to bridge to a neighbour
	var downhill := 0               # the direction the ground falls (or the view)
	var entrance := 0
	var road := Vector2i.ZERO       # the road cell, plot-local (may lie outside)
	var hints := ["open","open","open","open"]
	var face_slots: Array = []      # [x, y, level, dir]
	var face_choice: PackedInt32Array
	var roof_slots: Array = []      # [x, y, top]
	var roof_choice: PackedInt32Array
	var stair_cell := Vector2i(-1,-1)
	var tower_cell := Vector2i(-1,-1)  # a Dalmatian chapel's campanile
	var stepped := {}                # court cells that are steps
	var door := [-1,-1,0,0]         # x, y, level, dir
	var modules: Array = []

	func _init(p: Dictionary, kind: String) -> void:
		plot = p
		type = kind if kind in TYPES else "house"
		style = str(p.get("style","greek_cycladic"))
		if not style in STYLES: style = "greek_cycladic"
		var rect: Dictionary = p.get("rect",{"x":0,"y":0,"w":2,"h":2})
		w = clampi(int(rect.get("w",2)),1,12)
		h = clampi(int(rect.get("h",2)),1,12)
		cell = float(p.get("cellSize",CELL))
		rng.seed = hash([int(p.get("seed",0)),str(p.get("id","")),type])
		var rc: Dictionary = p.get("roadCell",{})
		road = Vector2i(int(rc.get("x",rect.get("x",0)))-int(rect.get("x",0)),int(rc.get("y",rect.get("y",0)))-int(rect.get("y",0)))
		var hint_in: Dictionary = p.get("edgeHints",{})
		for d in range(4): hints[d] = str(hint_in.get(EDGE_NAMES[d],"open"))
		entrance = maxi(0,EDGE_NAMES.find(str(p.get("entranceEdge","S"))))
		for e in p.get("links",[]):
			var k := EDGE_NAMES.find(str(e))
			if k >= 0 and not k in links: links.append(k)
		_ground()

	func _ground() -> void:
		var base := float(plot.get("baseHeight",0.0))
		var hs: Array = plot.get("heights",[])
		ground.resize(w*h)
		for i in range(w*h): ground[i] = float(hs[i]) if i < hs.size() else base
		origin = INF
		for g in ground: origin = minf(origin,g)
		step.resize(w*h)
		for i in range(w*h): step[i] = clampi(int(floor((ground[i]-origin)/STOREY+STEP_BIAS)),0,MAX_LEVEL-1)
		# Neighbours a step apart at most; a cliff in one cell is the plinth's.
		for _pass in range(2):
			for y in range(h):
				for x in range(w):
					for d in range(4):
						var n := Vector2i(x,y)+DIRS[d]
						if inside(n) and step[at(x,y)] > step[at(n.x,n.y)]+1: step[at(x,y)] = step[at(n.x,n.y)]+1
		# Downhill: the way the ground falls most across the plot; level, the
		# sea's or a cliff's side (the view), else away from the entrance.
		var fall := Vector2.ZERO
		for y in range(h):
			for x in range(w):
				fall -= Vector2(x-(w-1)*0.5,y-(h-1)*0.5)*(ground[at(x,y)]-origin)
		if fall.length() > 0.2*cell:
			var best := -1.0
			for d in range(4):
				var dot := fall.normalized().dot(Vector2(DIRS[d]))
				if dot > best:
					best = dot
					downhill = d
		else:
			downhill = (entrance+2)%4
			for d in range(4):
				if hints[d] == "sea" or hints[d] == "cliff": downhill = d
		top.resize(w*h)
		room.resize(w*h)
		court.resize(w*h)
		garden.resize(w*h)
		walk.resize(w*h)

	func at(x: int, y: int) -> int: return y*w+x
	func inside(c: Vector2i) -> bool: return c.x >= 0 and c.y >= 0 and c.x < w and c.y < h

	## What fills cell c at level: a room, the hill, or air. Past the plot the
	## ground is taken as the nearest edge cell's.
	func fill(c: Vector2i, level: int) -> int:
		var k := Vector2i(clampi(c.x,0,w-1),clampi(c.y,0,h-1))
		var i := at(k.x,k.y)
		if level < step[i]: return Cell.EARTH
		if inside(c) and room[i] == 1 and level < top[i]: return Cell.ROOM
		return Cell.AIR

	## The side of the plot cell c's face d looks out of, or -1 inside it.
	func edge_of(c: Vector2i, d: int) -> int:
		return d if not inside(c+DIRS[d]) else -1

	func add(id: String, x: int, y: int, level: int, rotation: int, extra: Dictionary = {}) -> void:
		var m := {"moduleId":id,"x":x,"y":y,"level":level,"rotation":rotation}
		m.merge(extra)
		modules.append(m)

	func result() -> Dictionary:
		var cells := []
		var most := 0
		var rooms := 0
		for y in range(h):
			for x in range(w):
				var i := at(x,y)
				if room[i] == 1:
					cells.append({"x":x,"y":y})
					most = maxi(most,top[i]-step[i])
					rooms += top[i]-step[i]
		var foundation := PackedFloat32Array()
		foundation.resize(w*h)
		for i in range(w*h): foundation[i] = origin+step[i]*STOREY if room[i] == 1 or court[i] == 1 else NAN
		var cap := {"residents":0,"workers":0}
		match type:
			"house": cap.residents = clampi(rooms*2,2,10)
			"farmhouse":
				cap.residents = clampi(rooms*2,2,8)
				cap.workers = 2
			"workshop": cap.workers = clampi(rooms*2,1,8)
			"market": cap.workers = clampi(rooms,2,6)
			"harbor_shed": cap.workers = clampi(rooms,1,6)
			"chapel": cap.workers = 1
		return {"plotId":plot.get("id",""),"type":type,"style":style,"footprintCells":cells,"floors":most,
			"doorCell":{"x":door[0],"y":door[1]},"doorEdge":EDGE_NAMES[door[3]],"doorLevel":door[2],
			"capacity":cap,"modules":modules,"foundation":foundation,"cellSize":cell,"storey":STOREY,"originHeight":origin,
			"yaw":float(plot.get("yaw",0.0)),"downhillEdge":EDGE_NAMES[downhill]}

# --- 2. massing --------------------------------------------------------------

## The type's footprint and storeys.
static func _massing(b: _Site) -> void:
	var r := b.rng
	var lo := Vector2i.ZERO
	var hi := Vector2i(b.w,b.h)
	# Small buildings keep to part of a big plot: the chapel a cell or two,
	# the rest at most 4 x 3 cells, toward the plot's back (off the entrance).
	var most := Vector2i(4,4)
	match b.type:
		"chapel": most = Vector2i(1,2) if b.entrance%2 == 0 else Vector2i(2,1)
		"workshop","harbor_shed": most = Vector2i(3,2) if b.w >= b.h else Vector2i(2,3)
		"market": most = Vector2i(3,3)
		"farmhouse": most = Vector2i(3,3)
	var size := Vector2i(mini(b.w,most.x),mini(b.h,most.y))
	var spare := Vector2i(b.w,b.h)-size
	lo = Vector2i(spare.x/2,spare.y/2)
	if spare.x > 0 and b.entrance == 1: lo.x = 0
	if spare.x > 0 and b.entrance == 3: lo.x = spare.x
	if spare.y > 0 and b.entrance == 0: lo.y = 0
	if spare.y > 0 and b.entrance == 2: lo.y = spare.y
	hi = lo+size
	# A front yard: a home three rooms deep may keep its entrance row as a
	# yard (the Cycladic avli, the farm's threshing court) behind its gate.
	var deep := size.y if b.entrance%2 == 0 else size.x
	var keep := 0.0
	match b.type:
		"house": keep = 0.25 if b.style == "italian_ligurian" else 0.4
		"farmhouse": keep = 0.6
	if deep >= 3 and r.randf() < keep:
		match b.entrance:
			0: hi.y -= 1
			1: hi.x -= 1
			2: lo.y += 1
			3: lo.x += 1
		size = hi-lo
	var storeys := 1
	match b.type:
		"house": storeys = 2 if r.randf() < (0.6 if b.style == "greek_cycladic" else 0.85) else 1
		"farmhouse": storeys = 2 if r.randf() < 0.4 else 1
		"workshop","harbor_shed","chapel","market": storeys = 1
	if b.type == "house" and b.style == "italian_amalfi" and size.x*size.y >= 4 and r.randf() < 0.35: storeys = 3
	# Liguria's tall narrow houses; Hydra's two-storey mansions.
	if b.type == "house" and b.style == "italian_ligurian": storeys = 3 if r.randf() < 0.75 else 4
	if b.type == "house" and b.style == "hydra_stone": storeys = 2
	if b.type == "house" and b.style == "dalmatian_stone": storeys = 3 if r.randf() < 0.5 else 2
	# Storeys the villagers have raised since (city_sim.gd raise_storey).
	if b.type == "house": storeys = mini(storeys+int(b.plot.get("extraStoreys",0)),MAX_LEVEL-1)
	for y in range(lo.y,hi.y):
		for x in range(lo.x,hi.x):
			var i := b.at(x,y)
			b.room[i] = 1
			b.top[i] = mini(b.step[i]+storeys,MAX_LEVEL)
	# The setback: the top storey steps back off the downhill (or sea) row,
	# which keeps a roof terrace, unless that would leave nothing up top.
	# Liguria and Hydra build straight up: no setback terrace.
	if storeys >= 2 and b.style in ["greek_cycladic","italian_amalfi"]:
		var d := b.downhill
		var row: Array[Vector2i] = []
		var rest := 0
		for y in range(lo.y,hi.y):
			for x in range(lo.x,hi.x):
				var n := Vector2i(x,y)+DIRS[d]
				if n.x < lo.x or n.y < lo.y or n.x >= hi.x or n.y >= hi.y: row.append(Vector2i(x,y))
				else: rest += 1
		if rest > 0:
			for c in row:
				var i := b.at(c.x,c.y)
				b.top[i] -= 1
		# Amalfi's third storey is a single loggia room, set back once more.
		if storeys == 3 and b.style == "italian_amalfi":
			for y in range(lo.y,hi.y):
				for x in range(lo.x,hi.x):
					var i := b.at(x,y)
					if b.top[i]-b.step[i] == 3 and r.randf() < 0.5: b.top[i] -= 1

## The courtyard: plot cells left out of the footprint, and for a house or a
## farmhouse that fills its plot, a corner cut back on the entrance side.
static func _carve(b: _Site) -> void:
	var r := b.rng
	var rooms := 0
	for i in range(b.w*b.h): rooms += b.room[i]
	var homes := b.type in ["house","farmhouse"]
	var lo := Vector2i(b.w,b.h)
	var hi := Vector2i(-1,-1)
	for y in range(b.h):
		for x in range(b.w):
			if b.room[b.at(x,y)] == 1:
				lo = Vector2i(mini(lo.x,x),mini(lo.y,y))
				hi = Vector2i(maxi(hi.x,x),maxi(hi.y,y))
	var size := hi-lo+Vector2i.ONE
	var carved := false
	# The side walkway: a strip down one side of the house, from the uphill
	# lane to the downhill one, stepping with the hill (stepped where its
	# cells differ by a storey; scripts/island_town/med_kit.gd court_steps).
	var across := 0 if b.downhill%2 == 0 else 1   # 0: the strip runs along y
	var width := size.x if across == 0 else size.y
	if homes and rooms == b.w*b.h and width >= 3 and r.randf() < 0.45:
		var side := (b.downhill+1)%4 if r.randf() < 0.5 else (b.downhill+3)%4
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				if not b.inside(Vector2i(x,y)+DIRS[side]):
					var i := b.at(x,y)
					b.room[i] = 0
					b.top[i] = 0
					b.walk[i] = 1
					rooms -= 1
		carved = true
	# The inner garden: a planted court in the middle of a house three
	# rooms or more each way, open to the sky, the rooms round it.
	if homes and size.x >= 3 and size.y >= 3 and rooms >= 8 and r.randf() < (0.4 if b.style == "greek_cycladic" else 0.65):
		var mid := lo+Vector2i(size.x/2,size.y/2)
		var i := b.at(mid.x,mid.y)
		if b.room[i] == 1:
			b.room[i] = 0
			b.top[i] = 0
			b.garden[i] = 1
			rooms -= 1
			carved = true
	if homes and not carved and rooms >= 4 and rooms == b.w*b.h:
		# A corner on the entrance side, away from the road.
		var d := b.entrance
		var corner := Vector2i.ZERO
		var row := []
		for y in range(b.h):
			for x in range(b.w):
				if not b.inside(Vector2i(x,y)+DIRS[d]): row.append(Vector2i(x,y))
		row.sort_custom(func(a,c): return Vector2(a-b.road).length() > Vector2(c-b.road).length())
		corner = row[0]
		var cut := [corner]
		if b.type == "farmhouse" and row.size() > 2: cut.append(row[1])
		if r.randf() < 0.5 and b.inside(corner-DIRS[d]) and rooms >= 6: cut.append(corner-DIRS[d])
		var planted := r.randf() < (0.35 if b.style == "greek_cycladic" else 0.6)
		for c in cut:
			var i := b.at(c.x,c.y)
			b.room[i] = 0
			b.top[i] = 0
			if planted: b.garden[i] = 1
	for i in range(b.w*b.h):
		if b.room[i] == 0: b.court[i] = 1

# --- 3. facade ---------------------------------------------------------------

static func _facade(b: _Site) -> bool:
	# Slots: every room face open to the air.
	var index := {}
	for y in range(b.h):
		for x in range(b.w):
			var i := b.at(x,y)
			if b.room[i] == 0: continue
			for level in range(b.step[i],b.top[i]):
				for d in range(4):
					var n := Vector2i(x,y)+DIRS[d]
					if b.fill(n,level) != Cell.AIR: continue
					index[Vector4i(x,y,level,d)] = b.face_slots.size()
					b.face_slots.append([x,y,level,d])
	var n_slots := b.face_slots.size()
	var domains := PackedInt32Array()
	domains.resize(n_slots)
	var weights := []
	var base: Array = FACE_WEIGHTS[b.style]
	# The door: the entrance side's face nearest the road, at the ground.
	var door_slot := -1
	var best := INF
	for s in range(n_slots):
		var f: Array = b.face_slots[s]
		var c := Vector2i(f[0],f[1])
		if f[3] != b.entrance or not _walkable(b,c+DIRS[f[3]],f[2]): continue
		var dist: float = Vector2(c-b.road).length()+f[2]*0.01
		if dist < best:
			best = dist
			door_slot = s
	if door_slot < 0:
		for s in range(n_slots):
			var f: Array = b.face_slots[s]
			if _walkable(b,Vector2i(f[0],f[1])+DIRS[f[3]],f[2]):
				door_slot = s
				break
	for s in range(n_slots):
		var f: Array = b.face_slots[s]
		var c := Vector2i(f[0],f[1])
		var d: int = f[3]
		var level: int = f[2]
		var w := PackedFloat32Array(base)
		var walk := _walkable(b,c+DIRS[d],level)
		var edge := b.edge_of(c,d)
		var hint: String = b.hints[edge] if edge >= 0 else "court"
		var ground_floor := level == b.step[b.at(c.x,c.y)]
		if hint == "plot":
			w = PackedFloat32Array([1,0,0,0,0,0,0,0,0])
		else:
			if hint == "sea" or hint == "cliff" or d == b.downhill:
				w[Face.LOGGIA] *= 3.0
				w[Face.ARCH_WINDOW] *= 2.0
				w[Face.BALCONY] *= 2.0
			if hint == "road": w[Face.LOGGIA] *= 0.3
			# Built into the hill and looking out from it: the uphill side
			# keeps to small openings and blank wall, the view side opens up.
			if d == (b.downhill+2)%4:
				w[Face.BLANK] *= 2.5
				w[Face.WINDOW_PAIR] *= 0.3
				w[Face.LOGGIA] = 0.0
				w[Face.BALCONY] *= 0.2
			elif d == b.downhill:
				w[Face.WINDOW_PAIR] *= 1.6
				w[Face.BLANK] *= 0.5
			if walk:
				w[Face.BALCONY] = 0.0
				w[Face.DOOR] = 0.0 if d == b.entrance else 0.2
			else:
				w[Face.DOOR] = 0.0
				if ground_floor: w[Face.BALCONY] = 0.0
			if not ground_floor: w[Face.NICHE] *= 0.3
		match b.type:
			"chapel":
				w = PackedFloat32Array([4,0,0,0,0.6,0,0,0.8,0])
			"workshop":
				w[Face.ARCH_WINDOW] *= 3.0
				w[Face.BALCONY] = 0.0
				if walk: w[Face.DOOR] = 0.4
			"market":
				# An arcade on the street and the square.
				w[Face.BALCONY] = 0.0
				if ground_floor and (hint == "road" or d == b.entrance or hint == "open"): w[Face.LOGGIA] = 8.0
			"harbor_shed":
				w = PackedFloat32Array([2,0.4,0,0,0.8,0,0,0,0])
				if ground_floor and (hint == "sea" or d == b.downhill): w[Face.BOAT_ARCH] = 6.0
		if s == door_slot:
			w = PackedFloat32Array([0,0,0,1,0,0,0,0,0])
			if b.type == "harbor_shed" and (hint == "sea" or d == b.downhill): w = PackedFloat32Array([0,0,0,0,0,0,0,0,1])
		domains[s] = (1 << Face.size())-1
		weights.append(w)
	var edges := []
	for s in range(n_slots):
		var f: Array = b.face_slots[s]
		var d: int = f[3]
		var along := DIRS[(d+1)%4]
		var side = index.get(Vector4i(f[0]+along.x,f[1]+along.y,f[2],d))
		if side != null: edges.append([s,side,0])
		var up = index.get(Vector4i(f[0],f[1],f[2]+1,d))
		if up != null: edges.append([s,up,1])
	var solved := Wfc.solve(Face.size(),domains,weights,edges,[_face_lateral,_face_vertical],b.rng.randi())
	b.face_choice = solved.choice
	if not solved.ok:
		b.face_choice.fill(Face.BLANK)
		if door_slot >= 0: b.face_choice[door_slot] = Face.DOOR
	if door_slot >= 0:
		var f: Array = b.face_slots[door_slot]
		b.door = [f[0],f[1],f[2],f[3]]
	for s in range(n_slots):
		var f: Array = b.face_slots[s]
		b.add(FACE_IDS[b.face_choice[s]],f[0],f[1],f[2],f[3])
	return solved.ok

## Whether one can stand outside at level in cell c: on the ground (the
## hill's at that level) or on a roof terrace (a room's top just below).
static func _walkable(b: _Site, c: Vector2i, level: int) -> bool:
	if b.fill(c,level) != Cell.AIR: return false
	if level == 0: return true
	return b.fill(c,level-1) != Cell.AIR

# --- 4. roofs ----------------------------------------------------------------

static func _roofs(b: _Site) -> bool:
	var index := {}
	for y in range(b.h):
		for x in range(b.w):
			var i := b.at(x,y)
			if b.room[i] == 0: continue
			index[Vector2i(x,y)] = b.roof_slots.size()
			b.roof_slots.append([x,y,b.top[i]])
	var n_slots := b.roof_slots.size()
	var domains := PackedInt32Array()
	domains.resize(n_slots)
	var weights := []
	var base: Array = ROOF_WEIGHTS[b.style]
	# The chapel's dome: on its cell furthest from the entrance.
	var dome_slot := -1
	# A Dalmatian church has a tiled roof and a campanile, no dome.
	var dalmatian := b.style == "dalmatian_stone"
	if b.type == "chapel" and not dalmatian:
		var far := -INF
		for s in range(n_slots):
			var c := Vector2i(b.roof_slots[s][0],b.roof_slots[s][1])
			var k := Vector2(c).dot(-Vector2(DIRS[b.entrance]))
			if k > far:
				far = k
				dome_slot = s
	# Long buildings vault along their length.
	var long_x := b.w >= b.h
	for s in range(n_slots):
		var r: Array = b.roof_slots[s]
		var c := Vector2i(r[0],r[1])
		var w := PackedFloat32Array(base)
		var overlooked := false
		var lower_side := false
		for d in range(4):
			var n := c+DIRS[d]
			if b.fill(n,r[2]) == Cell.ROOM: overlooked = true
			elif b.inside(n) and b.room[b.at(n.x,n.y)] == 1 and b.top[b.at(n.x,n.y)] < r[2]: lower_side = true
		# A pergola or a chimney on a terrace someone steps out onto.
		if not overlooked: w[Roof.PERGOLA] *= 0.25
		else: w[Roof.TERRACE] *= 1.5
		if not overlooked and not lower_side and r[2] <= 1: w[Roof.FLAT] *= 1.5
		match b.type:
			"chapel":
				w = PackedFloat32Array([0,0,1 if long_x else 0,0 if long_x else 1,0,0,0,0,0])
				if dalmatian: w = PackedFloat32Array([0,0,0,0,0,0,0,1 if long_x else 0,0 if long_x else 1])
			"workshop","harbor_shed":
				var pitched := b.style in ["italian_ligurian","hydra_stone","dalmatian_stone"]
				var along := 3.0
				w = PackedFloat32Array([0.3,0.3,0 if pitched or not long_x else along,0 if pitched or long_x else along,0,0,0.2 if b.type == "workshop" else 0.0,
					along if pitched and long_x else 0.0,along if pitched and not long_x else 0.0])
			"farmhouse": w[Roof.CHIMNEY] *= 2.0
		if s == dome_slot: w = PackedFloat32Array([0,0,0,0,1,0,0,0,0])
		domains[s] = (1 << Roof.size())-1
		weights.append(w)
	var edges := []
	for s in range(n_slots):
		var r: Array = b.roof_slots[s]
		var east = index.get(Vector2i(r[0]+1,r[1]))
		if east != null and b.roof_slots[east][2] == r[2]: edges.append([s,east,0])
		var south = index.get(Vector2i(r[0],r[1]+1))
		if south != null and b.roof_slots[south][2] == r[2]: edges.append([s,south,1])
	var solved := Wfc.solve(Roof.size(),domains,weights,edges,[_roof_east,_roof_south],b.rng.randi())
	b.roof_choice = solved.choice
	if not solved.ok:
		b.roof_choice.fill(Roof.FLAT)
		if dome_slot >= 0: b.roof_choice[dome_slot] = Roof.DOME
	for s in range(n_slots):
		var r: Array = b.roof_slots[s]
		var k := b.roof_choice[s]
		b.add(ROOF_IDS[k],r[0],r[1],r[2],1 if k in [Roof.VAULT_Y,Roof.PITCHED_Y] else 0)
	return solved.ok

# --- 5. dress ----------------------------------------------------------------

static func _dress(b: _Site) -> void:
	# Parapets: a terrace's edges over a drop (not against a taller room).
	for s in range(b.roof_slots.size()):
		var k := b.roof_choice[s]
		if not k in [Roof.TERRACE,Roof.PERGOLA,Roof.CHIMNEY]: continue
		var r: Array = b.roof_slots[s]
		for d in range(4):
			var n := Vector2i(r[0],r[1])+DIRS[d]
			if b.fill(n,r[2]) == Cell.AIR: b.add("parapet",r[0],r[1],r[2],d)
	# One outside stair up the wall from the courtyard (or the ground) to a
	# terrace a storey up: the Cycladic house's signature.
	if b.type in ["house","farmhouse"]:
		_stair(b)
	# The courtyard: what each cell holds, and what runs along the plot line.
	_yard(b)
	_bounds(b)
	# Washing lines across the yards, vines up the walls.
	_lines(b)
	_vines(b)
	# Bridges to the neighbours: an arch over the lane from a room two
	# storeys tall on that edge (the middle one), carrying a room across.
	for e in b.links:
		var best := -1
		var best_k := INF
		for y in range(b.h):
			for x in range(b.w):
				var i := b.at(x,y)
				if b.room[i] == 0 or b.top[i]-b.step[i] < 2 or b.inside(Vector2i(x,y)+DIRS[e]): continue
				var k := absf(x-(b.w-1)*0.5)+absf(y-(b.h-1)*0.5)
				if k < best_k:
					best_k = k
					best = i
		if best >= 0: b.add("link_arch",best%b.w,best/b.w,b.step[best],e)
	# The chapel's bell gable over its door; in Dalmatia a campanile
	# beside it where the court has room.
	if b.tower_cell.x >= 0:
		b.add("bell_tower",b.tower_cell.x,b.tower_cell.y,b.step[b.at(b.tower_cell.x,b.tower_cell.y)],b.door[3])
	elif b.type == "chapel" and b.door[0] >= 0:
		var i := b.at(b.door[0],b.door[1])
		b.add("bell_gable",b.door[0],b.door[1],b.top[i],b.door[3])
	# Plinths: every built cell's floor down into the ground.
	for y in range(b.h):
		for x in range(b.w):
			var i := b.at(x,y)
			if b.room[i] == 0 and b.court[i] == 0: continue
			var floor_y := b.origin+b.step[i]*STOREY
			var rise := floor_y-b.ground[i]
			if rise > -0.05: b.add("plinth",x,y,b.step[i],0,{"height":rise+PLINTH_SINK,"scaleY":rise+PLINTH_SINK})

## The courtyard's cells: steps where the court climbs a storey, else a yard
## piece by the solver. The cell before the door, the gate's, the stair's and
## the walkway's stay clear (paving or pots by the walls); a well, cistern,
## oven, hen house, shed, bench or nets never stand next to their like. A
## piece turns its back to the house where it can, so a shed or a bench
## leans on the wall.
static func _yard(b: _Site) -> void:
	var cells: Array[Vector2i] = []
	var index := {}
	var clear := {}
	if b.door[0] >= 0: clear[Vector2i(b.door[0],b.door[1])+DIRS[b.door[3]]] = true
	clear[b.stair_cell] = true
	var gate := _gate_slot(b)
	if gate.x >= 0: clear[Vector2i(gate.x,gate.y)] = true
	_tower_site(b,clear)
	for y in range(b.h):
		for x in range(b.w):
			var i := b.at(x,y)
			if b.court[i] == 0: continue
			var up := -1
			for d in range(4):
				var n := Vector2i(x,y)+DIRS[d]
				if b.inside(n) and b.court[b.at(n.x,n.y)] == 1 and b.step[b.at(n.x,n.y)] == b.step[i]+1: up = d
			if up >= 0:
				b.add("court_steps",x,y,b.step[i],(up+2)%4)
				b.stepped[Vector2i(x,y)] = true
				continue
			index[Vector2i(x,y)] = cells.size()
			cells.append(Vector2i(x,y))
	if cells.is_empty(): return
	var base: Array = YARD_WEIGHTS.get(b.type,YARD_WEIGHTS["house"])
	var domains := PackedInt32Array()
	var weights := []
	var edges := []
	var all := (1 << Yard.size())-1
	for c in cells:
		var i := b.at(c.x,c.y)
		var w := PackedFloat32Array(base)
		if b.garden[i] == 1:
			# A planted court: the bed, vegetables, an olive, lemons, a vine.
			for k in range(Yard.size()): w[k] *= 0.15
			w[Yard.PAVE] = 0.0
			w[Yard.GARDEN] = 2.0
			w[Yard.VEG] += 0.6
			w[Yard.OLIVE] += 0.6
			w[Yard.CITRUS] += 0.6
			w[Yard.VINE] += 0.5
		match b.style:
			"italian_amalfi","italian_ligurian":
				w[Yard.CITRUS] *= 2.5
				w[Yard.VINE] *= 1.5
			"greek_cycladic":
				w[Yard.OVEN] *= 1.6
				w[Yard.CISTERN] *= 1.5
				w[Yard.CITRUS] *= 0.4
			"hydra_stone":
				w[Yard.WELL] *= 1.5
				w[Yard.CISTERN] *= 1.8
				w[Yard.CITRUS] *= 0.5
			"dalmatian_stone":
				w[Yard.WELL] *= 1.2
				w[Yard.CISTERN] *= 1.8
				w[Yard.OLIVE] *= 1.5
				w[Yard.VINE] *= 1.3
				w[Yard.CITRUS] *= 0.5
		var dom := all
		if clear.has(c) or b.walk[i] == 1: dom = _mask([Yard.PAVE,Yard.POTS]) if b.garden[i] == 0 else _mask([Yard.GARDEN,Yard.POTS])
		if c == b.stair_cell or c == b.tower_cell: dom = _mask([Yard.PAVE])
		if b.walk[i] == 1 and b.garden[i] == 0: dom = _mask([Yard.PAVE,Yard.POTS])
		if dom & (1 << Yard.PAVE) and w[Yard.PAVE] <= 0.0: w[Yard.PAVE] = 0.5
		if dom & (1 << Yard.GARDEN) and w[Yard.GARDEN] <= 0.0: w[Yard.GARDEN] = 0.5
		if dom & (1 << Yard.POTS) and w[Yard.POTS] <= 0.0: w[Yard.POTS] = 0.5
		domains.append(dom)
		weights.append(w)
		for d in [0,1]:
			var n := c+DIRS[d]
			if index.has(n): edges.append([index[c],index[n],0])
	var solved := Wfc.solve(Yard.size(),domains,weights,edges,[_yard_next],b.rng.randi())
	for k in range(cells.size()):
		var c := cells[k]
		var i := b.at(c.x,c.y)
		var pick: int = solved.choice[k] if solved.ok else (Yard.GARDEN if b.garden[i] == 1 else Yard.PAVE)
		# Back to the house where there is one; else any way round.
		var rot := b.rng.randi()%4
		var backs: Array[int] = []
		for d in range(4):
			var n := c+DIRS[d]
			if b.inside(n) and b.room[b.at(n.x,n.y)] == 1: backs.append(d)
		if not backs.is_empty(): rot = (backs[b.rng.randi()%backs.size()]+2)%4
		if pick == Yard.PAVE: rot = 0
		b.add(YARD_IDS[pick],c.x,c.y,b.step[i],rot)

## The courtyard cell and side the gate stands on, toward the entrance:
## Vector3i(x, y, dir), x -1 for none.
## A Dalmatian chapel's campanile: a court cell beside the church (not the
## gate's, nor before the door), nearest the door; none where there is none.
static func _tower_site(b: _Site, clear: Dictionary) -> void:
	if b.type != "chapel" or b.style != "dalmatian_stone" or b.door[0] < 0: return
	var door := Vector2i(b.door[0],b.door[1])
	var best := INF
	for y in range(b.h):
		for x in range(b.w):
			var c := Vector2i(x,y)
			var i := b.at(x,y)
			if b.court[i] == 0 or clear.has(c): continue
			var beside := false
			for d in range(4):
				var n := c+DIRS[d]
				if b.inside(n) and b.room[b.at(n.x,n.y)] == 1: beside = true
			if not beside: continue
			var k := Vector2(c-door).length()
			if k < best:
				best = k
				b.tower_cell = c

static func _gate_slot(b: _Site) -> Vector3i:
	if b.type == "chapel": return Vector3i(-1,-1,-1)
	for y in range(b.h):
		for x in range(b.w):
			var i := b.at(x,y)
			if b.court[i] == 0: continue
			var d := b.entrance
			if b.inside(Vector2i(x,y)+DIRS[d]): continue
			if b.walk[i] == 1 and d%2 == b.downhill%2: continue
			if b.hints[d] == "plot" and b.type != "farmhouse": continue
			return Vector3i(x,y,d)
	return Vector3i(-1,-1,-1)

## The plot line round the courtyard, by the solver: whitewashed walls, dry
## stone, fences, hedges and railed walls run on along the line, meeting
## only their kin (a wall and a railed wall, a hedge and a fence or dry
## stone) or an opening. A plot keeps the line it shares with a neighbour
## on its south and east sides only, so two neighbours never both build it;
## a farmhouse closes all its lines. The road side of anything but a home
## stays open, and the walkway's ends stay open to the lanes they join.
static func _bounds(b: _Site) -> void:
	var slots: Array[Vector3i] = []
	var index := {}
	var domains := PackedInt32Array()
	var weights := []
	var gate := _gate_slot(b)
	var homes := b.type in ["house","farmhouse"]
	var sw: Array = BOUND_STYLE[b.style]
	for y in range(b.h):
		for x in range(b.w):
			var i := b.at(x,y)
			if b.court[i] == 0: continue
			for d in range(4):
				var c := Vector2i(x,y)
				if b.inside(c+DIRS[d]): continue
				if b.walk[i] == 1 and d%2 == b.downhill%2: continue
				var hint: String = b.hints[d]
				var w := PackedFloat32Array([0,0,0,0,0,0,0,0])
				var slot := Vector3i(x,y,d)
				if slot == gate:
					w[Bound.GATE] = 1.0
				elif b.type == "chapel":
					w[Bound.WALL] = 1.0
				elif hint == "plot":
					if d >= 2 and b.type != "farmhouse": continue
					w = PackedFloat32Array([1.2,0.5,0,0.6,1.1,1.0,0.3,0.6])
					if b.type == "farmhouse": w[Bound.OPEN] = 0.0
				elif hint == "road":
					if not homes: continue
					w = PackedFloat32Array([0,1.0,0,0.6,0.8,0.7,0.8,0.7])
				elif hint == "sea" or hint == "cliff":
					w = PackedFloat32Array([0,1.0,0,0.4,0,0,2.0,0.3])
				else:
					w = PackedFloat32Array([0.4,1.0,0,0.8,1.0,0.8,0.6,0.7])
				if b.type == "farmhouse":
					w[Bound.DRYSTONE] *= 3.0
					w[Bound.FENCE] *= 1.5
					w[Bound.WALL] *= 0.5
				for k in range(Bound.size()):
					if k != Bound.GATE: w[k] *= sw[k]
				var dom := 0
				for k in range(Bound.size()):
					if w[k] > 0.0: dom |= 1 << k
				index[slot] = slots.size()
				slots.append(slot)
				domains.append(dom)
				weights.append(w)
	if slots.is_empty(): return
	var edges := []
	for s in slots:
		var c := Vector2i(s.x,s.y)
		var along := c+DIRS[(s.z+1)%4]
		var next := Vector3i(along.x,along.y,s.z)
		if index.has(next): edges.append([index[s],index[next],0])
		var corner := Vector3i(s.x,s.y,(s.z+1)%4)
		if index.has(corner): edges.append([index[s],index[corner],0])
	var solved := Wfc.solve(Bound.size(),domains,weights,edges,[_bound_next],b.rng.randi())
	for k in range(slots.size()):
		var s := slots[k]
		var pick: int = solved.choice[k] if solved.ok else (Bound.GATE if s == gate else Bound.WALL)
		if pick == Bound.OPEN: continue
		b.add(BOUND_IDS[pick],s.x,s.y,b.step[b.at(s.x,s.y)],s.z)

## A washing line strung a storey up across a court cell, from wall to
## wall where rooms two storeys tall stand either side (an inner garden, a
## court between wings), or from the house across the walkway or yard to
## the neighbour beyond the plot line now and then.
static func _lines(b: _Site) -> void:
	for y in range(b.h):
		for x in range(b.w):
			var i := b.at(x,y)
			var c := Vector2i(x,y)
			if b.court[i] == 0 or b.stepped.has(c) or c == b.stair_cell: continue
			for d in [0,1]:
				var a := c+DIRS[d]
				var o := c-DIRS[d]
				var tall_a := _tall_beside(b,a,b.step[i])
				var tall_o := _tall_beside(b,o,b.step[i])
				var p := 0.0
				if tall_a and tall_o: p = 0.6
				elif tall_a and not b.inside(o) and b.hints[(d+2)%4] in ["plot","road"]: p = 0.3
				elif tall_o and not b.inside(a) and b.hints[d] in ["plot","road"]: p = 0.3
				if p > 0.0 and b.rng.randf() < p:
					b.add("line_across",x,y,b.step[i]+1,1 if d == 0 else 0)
					break

static func _tall_beside(b: _Site, c: Vector2i, floor_step: int) -> bool:
	if not b.inside(c): return false
	var j := b.at(c.x,c.y)
	return b.room[j] == 1 and b.top[j] >= floor_step+2 and b.step[j] <= floor_step+1

## Vines: up a ground-floor blank (or niche) wall onto a court, a lane or
## open ground; and over the plot line's walls, half as high.
static func _vines(b: _Site) -> void:
	var p: float = VINE_CHANCE[b.style]
	for s in range(b.face_slots.size()):
		var f: Array = b.face_slots[s]
		if f[2] != b.step[b.at(f[0],f[1])]: continue
		if not b.face_choice[s] in [Face.BLANK,Face.NICHE]: continue
		var n := Vector2i(f[0],f[1])+DIRS[f[3]]
		if b.inside(n):
			if b.court[b.at(n.x,n.y)] == 0: continue
		elif b.hints[f[3]] == "plot": continue
		if b.rng.randf() < p: b.add("wall_vine",f[0],f[1],f[2],f[3])
	for m in b.modules.duplicate():
		if m.moduleId in ["court_wall","edge_brick","edge_drystone"] and b.rng.randf() < p*0.5:
			b.add("wall_vine",m.x,m.y,m.level,m.rotation,{"scaleY":0.55})

static func _stair(b: _Site) -> void:
	for y in range(b.h):
		for x in range(b.w):
			var i := b.at(x,y)
			if b.court[i] == 0: continue
			for d in range(4):
				var n := Vector2i(x,y)+DIRS[d]
				if not b.inside(n): continue
				var j := b.at(n.x,n.y)
				if b.room[j] == 1 and b.top[j]-b.step[i] == 1:
					var s := -1
					for k in range(b.roof_slots.size()):
						if b.roof_slots[k][0] == n.x and b.roof_slots[k][1] == n.y: s = k
					if s >= 0 and b.roof_choice[s] in [Roof.TERRACE,Roof.PERGOLA,Roof.CHIMNEY]:
						# Its back against the wall, its front into the court.
						b.add("stair",x,y,b.step[i],(d+2)%4)
						b.stair_cell = Vector2i(x,y)
						return

# --- the tables --------------------------------------------------------------

static func _tables() -> void:
	if not _face_lateral.is_empty(): return
	var nf := Face.size()
	var all_f := (1 << nf)-1
	_face_lateral = PackedInt32Array()
	_face_lateral.resize(nf)
	_face_lateral.fill(all_f)
	_ban(_face_lateral,Face.DOOR,Face.DOOR)
	_ban(_face_lateral,Face.WINDOW_PAIR,Face.WINDOW_PAIR)
	for f in [Face.WINDOW,Face.WINDOW_PAIR,Face.DOOR,Face.BALCONY,Face.BOAT_ARCH]:
		_ban(_face_lateral,Face.LOGGIA,f)
		_ban(_face_lateral,f,Face.LOGGIA)
	_face_vertical = PackedInt32Array()
	_face_vertical.resize(nf)
	_face_vertical.fill(all_f)
	for below in range(nf):
		if not below in [Face.LOGGIA,Face.BLANK,Face.ARCH_WINDOW,Face.NICHE]: _ban(_face_vertical,below,Face.LOGGIA)
		_ban(_face_vertical,below,Face.BOAT_ARCH)
	_face_vertical[Face.LOGGIA] = _mask([Face.LOGGIA,Face.BLANK,Face.WINDOW,Face.BALCONY,Face.ARCH_WINDOW])
	_face_vertical[Face.BOAT_ARCH] = _mask([Face.BLANK,Face.WINDOW,Face.NICHE])
	_ban(_face_vertical,Face.DOOR,Face.DOOR)
	var nr := Roof.size()
	var all_r := (1 << nr)-1
	_roof_east = PackedInt32Array()
	_roof_east.resize(nr)
	_roof_east.fill(all_r)
	_roof_south = _roof_east.duplicate()
	for t in [_roof_east,_roof_south]:
		_ban(t,Roof.VAULT_X,Roof.VAULT_Y)
		_ban(t,Roof.VAULT_Y,Roof.VAULT_X)
		# Pitched roofs run on into each other along their ridge, never cross one another or a vault.
		_ban(t,Roof.PITCHED_X,Roof.PITCHED_Y)
		_ban(t,Roof.PITCHED_Y,Roof.PITCHED_X)
		for v in [Roof.VAULT_X,Roof.VAULT_Y]:
			_ban(t,Roof.PITCHED_X,v)
			_ban(t,v,Roof.PITCHED_X)
			_ban(t,Roof.PITCHED_Y,v)
			_ban(t,v,Roof.PITCHED_Y)
		_ban(t,Roof.DOME,Roof.DOME)
		_ban(t,Roof.CHIMNEY,Roof.CHIMNEY)
	# The yard: the one-off pieces never side by side, nor a well by a cistern.
	_yard_next = PackedInt32Array()
	_yard_next.resize(Yard.size())
	_yard_next.fill((1 << Yard.size())-1)
	for k in [Yard.WELL,Yard.CISTERN,Yard.OVEN,Yard.COOP,Yard.SHED,Yard.BENCH,Yard.NETS,Yard.LAUNDRY]:
		_ban(_yard_next,k,k)
	_ban(_yard_next,Yard.WELL,Yard.CISTERN)
	_ban(_yard_next,Yard.CISTERN,Yard.WELL)
	# The plot line: a run meets its own kind, its kin, an opening or the gate.
	_bound_next = PackedInt32Array()
	_bound_next.resize(Bound.size())
	for k in range(Bound.size()): _bound_next[k] = _mask([k,Bound.OPEN,Bound.GATE])
	_bound_next[Bound.OPEN] = (1 << Bound.size())-1
	_bound_next[Bound.GATE] = (1 << Bound.size())-1
	for pair in [[Bound.WALL,Bound.RAIL],[Bound.HEDGE,Bound.FENCE],[Bound.HEDGE,Bound.DRYSTONE],[Bound.BRICK,Bound.WALL],[Bound.BRICK,Bound.RAIL]]:
		_bound_next[pair[0]] |= 1 << pair[1]
		_bound_next[pair[1]] |= 1 << pair[0]

static func _ban(t: PackedInt32Array, a: int, b: int) -> void:
	t[a] &= ~(1 << b)

static func _mask(list: Array) -> int:
	var m := 0
	for i in list: m |= 1 << i
	return m

## Whether every face and roof of `building` keeps the tables (for tests).
static func check(building: Dictionary) -> Array:
	_tables()
	var problems := []
	var faces := {}
	var roofs := {}
	for m in building.modules:
		var f := FACE_IDS.find(m.moduleId)
		if f >= 0: faces[Vector4i(m.x,m.y,m.level,m.rotation)] = f
		var r := ROOF_IDS.find(m.moduleId)
		if r >= 0:
			if r == Roof.VAULT_X and m.rotation == 1: r = Roof.VAULT_Y
			if r == Roof.PITCHED_X and m.rotation == 1: r = Roof.PITCHED_Y
			roofs[Vector2i(m.x,m.y)] = [r,m.level]
	for k: Vector4i in faces:
		var a: int = faces[k]
		var along := DIRS[(k.w+1)%4]
		var side = faces.get(Vector4i(k.x+along.x,k.y+along.y,k.z,k.w))
		if side != null and not (_face_lateral[a] & (1 << side)): problems.append("faces %s and its side: %s by %s" % [k,FACE_IDS[a],FACE_IDS[side]])
		var up = faces.get(Vector4i(k.x,k.y,k.z+1,k.w))
		if up != null and not (_face_vertical[a] & (1 << up)): problems.append("face %s: %s under %s" % [k,FACE_IDS[a],FACE_IDS[up]])
	for c: Vector2i in roofs:
		var a: Array = roofs[c]
		for pair in [[Vector2i(1,0),_roof_east],[Vector2i(0,1),_roof_south]]:
			var o = roofs.get(c+pair[0])
			if o != null and o[1] == a[1] and not (pair[1][a[0]] & (1 << o[0])): problems.append("roofs %s and %s" % [c,c+pair[0]])
	return problems
