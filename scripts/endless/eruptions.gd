extends Node3D
## Erupting ruins (--eruptions, docs/design/endless-flight/spec-erupting-ruins.md):
## the land cut into CELL m cells, each hashed with the world seed to at most
## one ruin site and its recipe (scripts/endless/eruptions/recipes.gd), so a
## spot always grows the same ruin. A ruin (called a gate here) is built from a baked kit's pieces (a piece's `kit`: the isle kit, scripts/isle_kit.gd, as Nahanni's placed ruins draw it, or the temple kit, scripts/temple_kit.gd), each
## piece in its own holder (so it can move on its own), with a box body on the
## arches' layer for the clearance rays and a loose record in `game.arches`
## for the flight's solid.
##
## A gate is built asleep (hidden, no solid) once the plane is near, and wakes
## when the plane comes in low and heading at it, far enough out that the
## rise ends LEAD s before it arrives: the opening turned to the approach, a
## tremble and dust, then the pieces rising one after another out of the
## ground in the recipe's order (a long ruin as a wave from its near end),
## a little over and settling, each solid and seen from when its top breaks the ground.
## That first approach fixes the opening. Stream the pieces back in standing
## on later visits, with the same angle, group heights and clear flight paths.

const TempleKit = preload("res://scripts/temple_kit.gd")
const IsleKit = preload("res://scripts/isle_kit.gd")
const IsleBoxes = preload("res://scripts/endless/eruptions/isle_boxes.gd")
const BoxSolid = preload("res://scripts/endless/box_solid.gd")
const PlacedList = preload("res://scripts/endless/placed_list.gd")
const Recipes = preload("res://scripts/endless/eruptions/recipes.gd")

## A site cell's side, m (about 5 s of low boosted flight).
const CELL := 260.0
## Share of cells that hold a site.
const SITE_CHANCE := 0.95
## Spots tried in a cell before it holds none.
const TRIES := 32
## Least gap between two ruins' reaches, m. A site keeps its reach plus half
## this inside its own cell, so two sites never overlap whatever they turn to.
const GAP := 16.0
## Cheap out: most the ground may fall across the ruin's width, m (each
## group's own limit is rise_most, _fit_more).
const STEEP := 6.0
## Most it may rise across a whole ruin (its groups step with the ground), m.
const RISE_MOST := 30.0
## Keep-out from a placed site's clear, m past the gate's own reach.
const PLACED_PAD := 80.0
## Ruins are built asleep up to STAND_AT m ahead of the plane, within
## CORRIDOR m (past their reach) of its line; an asleep one goes once behind
## or twice that far off the line or past FREE_AT. Discovered sites load
## in all directions within RETURN_AT and unload beyond FREE_BEHIND if out
## of sight, or at FREE_AT even if still visible.
const STAND_AT := 900.0
const CORRIDOR := 220.0
const RETURN_AT := 600.0
const FREE_BEHIND := 700.0
const FREE_AT := 1500.0
## Most ruins built at once.
const MOST := 16
## Seconds between scans for sites.
const SCAN_EVERY := 0.25
## Time a frame may spend working out new cells' sites, usec (a spot tried
## is about 15 to 100 ground reads of 15 to 30 usec; one may run over).
const SITE_BUDGET := 1200
## Pieces made per frame while a ruin is built asleep.
const BUILD_PER_FRAME := 4
## ... and no more once a frame's building has taken this long (usec).
const BUILD_USEC := 2500
## A ruin reaching past this (m) keeps its site yaw, along the contour, and
## only flips end for end to the approach; a smaller one turns to face it.
const TURN_REACH := 30.0
## A piece whose underside is this high over the base rests on others, m.
const RIDE := 1.0
## How deep a base sinks under the lowest ground under it, m.
const SINK := 0.4

var game: Node3D
var world_seed := 1
## Cell -> placement on first wake. Sites and pieces still come from the seed.
var _discovered := {}
var _path := ""
## Cell -> its site ({} when it has none).
var _sites := {}
## Cells whose sites are being worked out, a spot a step: cell -> {rng, plan, ...}.
var _work := {}
## Gates standing: {cell, site, root, pieces: [{holder, record}]}.
var gates: Array = []
var _scan := 0.0
## Why spots were refused: {placed, wet, steep, big} -> count (a tuning read).
var refused := {}
## The kit loaded ahead of need (TempleKit.warm, a few pieces a frame).
var _warm := false
## Each wake: {pos, recipe, yaw, msec} (a tuning read).
var wakes: Array = []
## The most a step took, usec, by what it did: build, wake, scan (a tuning read).
var worst := {}
## --erupt-recipe=NAME (a RECIPES name, or a recipe script's res:// path):
## every site grows that recipe.
static var _force: Array = []

static func wanted() -> bool:
	return "--eruptions" in preload("res://scripts/launch_args.gd").user_args()

func setup(g: Node3D, s: int) -> void:
	game = g
	world_seed = s
	_force = []
	var folder := "user://eruptions"
	for a: String in preload("res://scripts/launch_args.gd").user_args():
		if a.begins_with("--erupt-dir="): folder = a.get_slice("=",1)
		if not a.begins_with("--erupt-recipe="): continue
		var name := a.get_slice("=",1)
		if name.contains("/"):
			_force = [StringName(name.get_file().get_basename()),load(name),1.0]
		else:
			for r: Array in Recipes.RECIPES+Recipes.TEMPLE:
				if r[0] == StringName(name): _force = r
		if _force.is_empty(): push_warning("eruptions: no recipe %s" % name)

	var world := str(game.world.id) if game.world != null else "wilderness"
	var suffix := "" if _force.is_empty() else "-"+str(_force[0])
	_path = folder.path_join("%s-%d%s.v1" % [world,s,suffix])
	if FileAccess.file_exists(_path):
		var file := FileAccess.open(_path,FileAccess.READ)
		var saved: Variant = file.get_var() if file else null
		if saved is Dictionary: _discovered = saved
		else: push_warning("Could not read ruin discoveries at "+_path)

func _remember(gate: Dictionary) -> void:
	_discovered[gate.cell] = {"pos":gate.site.pos,"recipe":gate.site.plan.recipe,
		"yaw":gate.yaw,"lows":gate.try.lows}
	if not _save(): push_warning("Could not save ruin discoveries at "+_path)

func _save() -> bool:
	if DirAccess.make_dir_recursive_absolute(_path.get_base_dir()) != OK: return false
	var file := FileAccess.open(_path+".tmp",FileAccess.WRITE)
	if file == null: return false
	file.store_var(_discovered)
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	return ok and DirAccess.rename_absolute(_path+".tmp",_path) == OK

func step(_delta: float) -> void:
	if not _warm:
		# Both kits' meshes and materials (a few a frame) and the isle
		# pieces' boxes (on workers), all before the first site is planned.
		var temple := TempleKit.warm(1000)
		var isle := IsleKit.warm(1000)
		_warm = IsleBoxes.ready() and temple and isle
		if _warm: _warm_dust()
		return
	_wake_step(_delta)
	_site_work(SITE_BUDGET)
	_scan -= _delta
	if _scan > 0.0: return
	_scan = SCAN_EVERY
	var u := Time.get_ticks_usec()
	var at: Vector3 = game.plane.position
	var v: Vector3 = game.plane.velocity
	var fwd := Vector2(v.x,v.z).normalized()
	for i in range(gates.size()-1,-1,-1):
		var gate: Dictionary = gates[i]
		var site: Dictionary = gate.site
		var to := Vector2(site.pos.x-at.x,site.pos.z-at.z)
		var reach := float(site.plan.reach)
		var along := fwd.dot(to)
		var go := false
		if _discovered.has(gate.cell):
			var d := to.length()-reach
			go = d > FREE_AT or (d > FREE_BEHIND and _off_screen(gate))
		else:
			go = to.length() > FREE_AT or along < -reach-50.0 or absf(fwd.cross(to)) > 2.0*CORRIDOR+reach
		if go:
			_free(gate)
			gates.remove_at(i)
	var c := Vector2i(floori(at.x/CELL),floori(at.z/CELL))
	var near: Array = []
	for o: Vector2i in _rings():
		var cell := c+o
		# Cells still being worked out (_site_work) wait.
		if not _sites.has(cell): continue
		var site: Dictionary = _sites[cell]
		if site.is_empty(): continue
		var to := Vector2(site.pos.x-at.x,site.pos.z-at.z)
		var reach := float(site.plan.reach)
		var along := fwd.dot(to)
		if _discovered.has(cell):
			if to.length()-reach > RETURN_AT: continue
		elif along < -reach or along > STAND_AT or absf(fwd.cross(to)) > CORRIDOR+reach:
			continue
		if _standing(cell): continue
		near.append([to.length()-reach,cell,site])
	near.sort_custom(func(a: Array,b: Array) -> bool: return float(a[0]) < float(b[0]))
	# One new ruin per scan; its pieces are made a few a frame.
	if not near.is_empty():
		if gates.size() >= MOST:
			# In a well explored area, make room for an approaching gate
			# rather than leaving it absent while distant ones fill the cap.
			var far := float(near[0][0])+CELL*0.5
			var drop := -1
			for i in gates.size():
				var g: Dictionary = gates[i]
				if g.state == &"rising": continue
				var dist := _flat(g.site.pos,at)-float(g.site.plan.reach)
				if dist > far:
					far = dist
					drop = i
			if drop >= 0:
				_free(gates[drop])
				gates.remove_at(drop)
		if gates.size() < MOST: gates.append(_build(near[0][1],near[0][2]))
	_took(&"scan",u)

static var _ring_cells: Array = []

## Cell offsets within STAND_AT, nearest first.
static func _rings() -> Array:
	if _ring_cells.is_empty():
		var r := ceili(STAND_AT/CELL)
		for dz in range(-r,r+1):
			for dx in range(-r,r+1): _ring_cells.append(Vector2i(dx,dz))
		_ring_cells.sort_custom(func(a: Vector2i,b: Vector2i) -> bool: return a.length_squared() < b.length_squared())
	return _ring_cells

func _took(what: StringName, since: int) -> void:
	worst[what] = maxi(int(worst.get(what,0)),Time.get_ticks_usec()-since)

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x-b.x,a.z-b.z).length()

func _standing(cell: Vector2i) -> bool:
	for gate: Dictionary in gates:
		if gate.cell == cell: return true
	return false

# --- Sites ------------------------------------------------------------------

## The site in `cell`, or {}: {pos (base on the ground), yaw, plan}.
func site_of(cell: Vector2i) -> Dictionary:
	while true:
		var got: Variant = _site_step(cell)
		if got != null: return got
	return {}

## One step at `cell`'s site (its plan, or one spot tried): the site ({}
## for none) once settled, else null. The game takes these a few a frame
## (_site_work); the rng draws are the same either way.
func _site_step(cell: Vector2i) -> Variant:
	if _sites.has(cell): return _sites[cell]
	var w: Dictionary = _work.get(cell,{})
	if w.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([world_seed,cell.x,cell.y,"erupt"])
		if rng.randf() >= SITE_CHANCE: return _settle(cell,{})
		var plan := _plan(rng)
		var flip := rng.randf() < 0.5
		# The site stays its reach plus half the gap inside its cell, so no
		# two sites overlap without looking at the neighbours.
		var margin := float(plan.reach)+GAP*0.5
		var room := CELL-2.0*margin
		if room <= 0.0:
			_refuse(&"big")
			return _settle(cell,{})
		_work[cell] = {"rng":rng,"plan":plan,"flip":flip,"margin":margin,"room":room,"left":TRIES}
		return null
	var rng: RandomNumberGenerator = w.rng
	var plan: Dictionary = w.plan
	var fit: Dictionary = w.get("fit",{})
	if fit.is_empty():
		# A new spot: its slope and footprint now, its groups the next steps.
		w.left = int(w.left)-1
		var x := cell.x*CELL+float(w.margin)+rng.randf()*float(w.room)
		var z := cell.y*CELL+float(w.margin)+rng.randf()*float(w.room)
		var yaw := rng.randf()*TAU
		var g := _gradient(x,z,plan)
		# Cheap out: the ground falls more than STEEP across the ruin's width.
		if g.length()*(plan.box as AABB).size.x > STEEP:
			_refuse(&"steep")
		else:
			if g.length() > 0.02: yaw = atan2(-g.y,g.x)+(PI if w.flip else 0.0)
			fit = _fit_start(x,z,yaw,plan)
	else:
		_fit_more(fit,plan)
	w.fit = fit
	if not fit.is_empty() and fit.has("base"):
		w.fit = {}
		if fit.base != null:
			return _settle(cell,{"pos":Vector3(fit.x,float(fit.base),fit.z),"yaw":fit.yaw,"plan":plan})
	if (w.fit as Dictionary).is_empty() and int(w.left) <= 0:
		# No spot fits this recipe: the cell draws one more (the bigger ones
		# need flatter ground, so a steep cell often ends with a smaller one).
		if bool(w.get("again",false)) or not _force.is_empty(): return _settle(cell,{})
		var again := _plan(rng)
		var m := float(again.reach)+GAP*0.5
		if CELL-2.0*m <= 0.0: return _settle(cell,{})
		_work[cell] = {"rng":rng,"plan":again,"flip":rng.randf() < 0.5,"margin":m,"room":CELL-2.0*m,"left":TRIES,"again":true}
	return null

func _settle(cell: Vector2i, site: Dictionary) -> Dictionary:
	_work.erase(cell)
	# Ignore a stale discovery if a map or recipe edit moved the site.
	if _discovered.has(cell):
		var d: Variant = _discovered[cell]
		if site.is_empty() or not d is Dictionary or d.get("pos") != site.pos \
				or d.get("recipe") != site.plan.recipe or not d.get("yaw") is float \
				or not d.get("lows") is Array or d.lows.size() != site.plan.groups.size():
			_discovered.erase(cell)
	_sites[cell] = site
	return site

## Site steps for the unsettled cells nearest the plane, until `budget` usec go.
func _site_work(budget: int) -> void:
	var u := Time.get_ticks_usec()
	var at: Vector3 = game.plane.position
	var c := Vector2i(floori(at.x/CELL),floori(at.z/CELL))
	if c == _all_settled: return
	for o: Vector2i in _rings():
		var cell := c+o
		while not _sites.has(cell):
			var s := Time.get_ticks_usec()
			_site_step(cell)
			_took(&"site_step",s)
			if Time.get_ticks_usec()-s > 2000: worst[&"site_steps_over_2ms"] = int(worst.get(&"site_steps_over_2ms",0))+1
			if Time.get_ticks_usec()-u > budget:
				_took(&"sites",u)
				return
	_all_settled = c
	_took(&"sites",u)

## The plane's cell when every cell round it last had its site.
var _all_settled := Vector2i(1 << 30,0)

## The ground's slope (x, z) at (x, z), read across the ruin's width. The
## yaw laying its z along the contour is atan2(-g.z, g.x) (+z is
## (sin yaw, cos yaw), across the slope).
func _gradient(x: float, z: float, plan: Dictionary) -> Vector2:
	var l := clampf((plan.box as AABB).size.x*0.5,6.0,40.0)
	var gx: float = (game.field.height(x+l,z)-game.field.height(x-l,z))/(2.0*l)
	var gz: float = (game.field.height(x,z+l)-game.field.height(x,z-l))/(2.0*l)
	return Vector2(gx,gz)

## A ruin's plan from the recipe table (scripts/endless/eruptions/recipes.gd
## has the interface), with the shared fields added: box (the main pieces'
## footprint), all (every piece's), foots (each piece's), groups, reach,
## turn, recipe.
static func _plan(rng: RandomNumberGenerator) -> Dictionary:
	var r: Array = Recipes.pick(rng)
	if not _force.is_empty(): r = _force
	var plan: Dictionary = (r[1] as Script).call(&"plan",rng)
	var pieces: Array = plan.pieces
	var all := _box_of(pieces,true)
	var reach := 0.0
	for k in 8: reach = maxf(reach,Vector2(all.get_endpoint(k).x,all.get_endpoint(k).z).length())
	plan.box = _box_of(pieces)
	if plan.box.size == Vector3.ZERO: plan.box = all
	plan.all = all
	plan.reach = reach
	plan.recipe = r[0]
	if not plan.has("turn"): plan.turn = reach <= TURN_REACH
	var foots: Array = []
	for p: Dictionary in pieces: foots.append(_box_of([p],true))
	plan.foots = foots
	plan.groups = _groups(pieces,foots)
	return plan

## The pieces that share a base: a piece whose underside is RIDE m over the
## base rests on the lower pieces under it (a lintel on its columns), and
## those all go together. Ground pieces stand alone. Each {ids, box, ground}.
static func _groups(pieces: Array, foots: Array) -> Array:
	var n := pieces.size()
	var up: Array = range(n)
	var find := func(i: int) -> int:
		while int(up[i]) != i: i = up[i]
		return i
	for i in n:
		if pieces[i].get("ground",false): continue
		var fi: AABB = foots[i]
		if fi.position.y < RIDE: continue
		for j in n:
			if j == i or pieces[j].get("ground",false): continue
			var fj: AABB = foots[j]
			if fj.position.y > fi.position.y-0.5: continue
			if fi.position.x > fj.end.x+0.3 or fj.position.x > fi.end.x+0.3: continue
			if fi.position.z > fj.end.z+0.3 or fj.position.z > fi.end.z+0.3: continue
			up[find.call(i)] = find.call(j)
	# A recipe's own groups (optional `group` key): those share a base too.
	var named := {}
	for i in n:
		if not pieces[i].has("group"): continue
		var key: Variant = pieces[i].group
		if named.has(key): up[find.call(i)] = find.call(int(named[key]))
		else: named[key] = i
	var by := {}
	for i in n:
		var k: int = find.call(i)
		if not by.has(k): by[k] = {"ids":[],"box":foots[i],"ground":bool(pieces[i].get("ground",false))}
		var g: Dictionary = by[k]
		(g.ids as Array).append(i)
		g.box = (g.box as AABB).merge(foots[i])
	return by.values()

## The pieces' solids merged in the gate's frame (the main ones only unless `extras`).
static func _box_of(pieces: Array, extras := false) -> AABB:
	var out := AABB()
	var first := true
	for p: Dictionary in pieces:
		if p.get("ground",false) and not extras: continue
		for b: AABB in kit_boxes(p):
			var w: AABB = (p.xf as Transform3D)*b
			out = w if first else out.merge(w)
			first = false
	return out

## A piece's collision boxes in its kit's units and frame: the temple kit's
## (<id>.boxes.json) or the isle kit's hulls joined into boxes (isle_boxes.gd).
static func kit_boxes(p: Dictionary) -> Array[AABB]:
	if p.get("kit",&"temple") == &"isle": return IsleBoxes.boxes(p.id)
	return TempleKit.boxes(p.id)

## A piece's model in its kit's units: the isle kit's as Nahanni's placed
## ruins draw it (IsleKit.piece: the baked stone in Nahanni's fill and tint,
## its ivy, near and far meshes), else the temple kit's.
static func kit_piece(p: Dictionary) -> Node3D:
	if p.get("kit",&"temple") == &"isle": return IsleKit.piece(p.id)
	return TempleKit.piece(p.id)

## The base height for a ruin at (x, z), or null when the spot won't do:
## wet, near a placed site, rising more than RISE_MOST across the ruin, or
## more than STEEP across one group (its pieces step with the ground).
## Done over a few steps: _fit_start reads the whole footprint, then each
## _fit_more a few groups and, last, the water. The result is the fit's
## `base` key: the base height, or null.
func _fit_start(x: float, z: float, yaw: float, plan: Dictionary) -> Dictionary:
	var fit := {"x":x,"z":z,"yaw":yaw,"gi":0}
	if not PlacedList.clear_of(game.world,x,z,float(plan.reach)+PLACED_PAD):
		fit.base = _refuse(&"placed")
		return fit
	var lo := INF
	var hi := -INF
	var foot := _footprint(Vector3(x,0.0,z),yaw,plan.box,4.0)
	var hs: Array = []
	for p: Vector3 in foot:
		var h: float = game.field.height(p.x,p.z)
		hs.append(h)
		lo = minf(lo,h)
		hi = maxf(hi,h)
	if hi-lo > RISE_MOST:
		fit.base = _refuse(&"steep")
		return fit
	fit.lo = lo
	fit.foot = foot
	fit.hs = hs
	return fit

## Groups a step on a spot being tried.
const GROUPS_PER_STEP := 3
## Rise past rise_most a group may have at the site's own yaws, m (the
## wake allows WAKE_SLACK at the yaw it really takes).
const FIT_SLACK := 2.0

func _fit_more(fit: Dictionary, plan: Dictionary) -> void:
	var groups: Array = plan.groups
	var at := Vector3(fit.x,0.0,fit.z)
	var gi: int = fit.gi
	for g: Dictionary in groups.slice(gi,gi+GROUPS_PER_STEP):
		var glo := INF
		var ghi := -INF
		for p: Vector3 in _grid(at,fit.yaw,g.box,1.0):
			var h: float = game.field.height(p.x,p.z)
			glo = minf(glo,h)
			ghi = maxf(ghi,h)
		fit.lo = minf(fit.lo,glo)
		if g.ground: continue
		# Each group must stand without burying its uphill side past BURY_MOST
		# (stand_on), at the site yaw and, for a ruin that turns to any
		# approach, across it too (on even slopes the other yaws lie between).
		var most := rise_most(g.box)+FIT_SLACK
		if ghi-glo > most:
			fit.base = _refuse(&"steep")
			return
		if bool(plan.turn):
			glo = INF
			ghi = -INF
			for p: Vector3 in _grid(at,float(fit.yaw)+PI*0.5,g.box,1.0):
				var h: float = game.field.height(p.x,p.z)
				glo = minf(glo,h)
				ghi = maxf(ghi,h)
			if ghi-glo > most:
				fit.base = _refuse(&"steep_across")
				return
	fit.gi = gi+GROUPS_PER_STEP
	if int(fit.gi) < groups.size(): return
	# Water last (the dearest read): the footprint's corners, middle and edges.
	if not fit.has("wet"):
		var foot: Array = fit.foot
		var hs: Array = fit.hs
		for k in foot.size():
			var p: Vector3 = foot[k]
			if game.water_at(Vector3(p.x,hs[k],p.z),hs[k]) > float(hs[k])-0.5:
				fit.base = _refuse(&"wet")
				return
		fit.wet = _wet_points(at,float(fit.yaw),plan)
		fit.wi = 0
		return
	# Then every piece's ground, WET_EVERY m apart, at any yaw it may wake at
	# (a river between the 5 x 3 footprint points stood a tower in it).
	var pts: Array = fit.wet
	var wi: int = fit.wi
	for p: Vector3 in pts.slice(wi,wi+WET_PER_STEP):
		var h: float = game.field.height(p.x,p.z)
		if game.water_at(Vector3(p.x,h,p.z),h) > h-0.5:
			fit.base = _refuse(&"wet")
			return
	fit.wi = wi+WET_PER_STEP
	if int(fit.wi) < pts.size(): return
	fit.base = float(fit.lo)-SINK

## Water points: about WET_EVERY m apart over every piece (plan.all) at `yaw`
## and turned end for end; a plan that turns to the approach, over the disc
## its pieces sweep.
const WET_EVERY := 8.0
const WET_PER_STEP := 40
static func _wet_points(at: Vector3, yaw: float, plan: Dictionary) -> Array:
	var all: AABB = plan.all
	if not bool(plan.turn):
		return _grid(at,yaw,all,2.0,WET_EVERY,40)+_grid(at,yaw+PI,all,2.0,WET_EVERY,40)
	var r := 0.0
	for k in 8:
		var e := all.get_endpoint(k)
		r = maxf(r,Vector2(e.x,e.z).length())
	r += 2.0
	var out: Array = []
	var n := ceili(r/WET_EVERY)
	for i in range(-n,n+1):
		for j in range(-n,n+1):
			var o := Vector2(i,j)*WET_EVERY
			if o.length() <= r: out.append(Vector3(at.x+o.x,0.0,at.z+o.y))
	return out

## World points over `box` (the ruin's frame) grown `pad` m, about every
## `every` m (at most `most` a side).
static func _grid(at: Vector3, yaw: float, box: AABB, pad: float, every := 12.0, most := 14) -> Array:
	var out: Array = []
	var c := cos(yaw)
	var s := sin(yaw)
	var nx := clampi(ceili((box.size.x+2.0*pad)/every)+1,2,most)
	var nz := clampi(ceili((box.size.z+2.0*pad)/every)+1,2,most)
	for i in nx:
		for j in nz:
			var lx := lerpf(box.position.x-pad,box.end.x+pad,i/float(nx-1))
			var lz := lerpf(box.position.z-pad,box.end.z+pad,j/float(nz-1))
			out.append(Vector3(at.x+lx*c+lz*s,0.0,at.z-lx*s+lz*c))
	return out

func _refuse(why: StringName) -> Variant:
	refused[why] = int(refused.get(why,0))+1
	return null

## World points over `box` (the gate's frame) grown `pad` m, a 5 x 3 grid.
static func _footprint(at: Vector3, yaw: float, box: AABB, pad: float) -> Array:
	var out: Array = []
	var c := cos(yaw)
	var s := sin(yaw)
	for i in 5:
		for j in 3:
			var lx := lerpf(box.position.x-pad,box.end.x+pad,i/4.0)
			var lz := lerpf(box.position.z-pad,box.end.z+pad,j/2.0)
			out.append(Vector3(at.x+lx*c+lz*s,0.0,at.z-lx*s+lz*c))
	return out

# --- Gates ------------------------------------------------------------------

## A gate to be built asleep: its pieces are made BUILD_PER_FRAME a frame
## (hidden, bodies off, no records) so the wake costs no loading; it is
## placed and turned when it wakes.
func _build(cell: Vector2i, site: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "Gate%d_%d" % [cell.x,cell.y]
	add_child(root)
	root.transform = Transform3D(Basis(Vector3.UP,float(site.yaw)),site.pos)
	return {"cell":cell,"site":site,"root":root,"pieces":[],"state":&"building","t":0.0,"grit":[]}

## The next few pieces of a gate being built; asleep once all are made.
func _build_more(gate: Dictionary) -> void:
	var u := Time.get_ticks_usec()
	var cell: Vector2i = gate.cell
	var root: Node3D = gate.root
	var all: Array = (gate.site as Dictionary).plan.pieces
	var n: int = (gate.pieces as Array).size()
	for p: Dictionary in all.slice(n,n+BUILD_PER_FRAME):
		# An isle piece's solid is dearer (more boxes): past BUILD_USEC the rest wait.
		if Time.get_ticks_usec()-u > BUILD_USEC: break
		var xf: Transform3D = p.xf
		var holder := Node3D.new()
		holder.name = "%s%d" % [p.id,n]
		holder.visible = false
		root.add_child(holder)
		var model := kit_piece(p)
		model.transform = Transform3D(xf.basis,Vector3.ZERO)
		holder.add_child(model)
		var boxes: Array = []
		var reach := 0.0
		var top := 0.0
		var foot := AABB()
		for b: AABB in kit_boxes(p):
			var w: AABB = Transform3D(xf.basis,Vector3.ZERO)*b
			foot = w if boxes.is_empty() else foot.merge(w)
			boxes.append(w)
			top = maxf(top,w.end.y)
			for k in 8: reach = maxf(reach,Vector2(w.get_endpoint(k).x,w.get_endpoint(k).z).length())
		var body := StaticBody3D.new()
		body.name = "Body"
		body.collision_layer = 0
		body.collision_mask = 0
		for w: AABB in boxes:
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = w.size
			cs.shape = shape
			cs.position = w.get_center()
			body.add_child(cs)
		holder.add_child(body)
		var record := {"name":"erupt/%d,%d/%d" % [cell.x,cell.y,n],"kind":"way","node":holder,
			"pos":Vector3.ZERO,"cos":1.0,"sin":0.0,"solid":BoxSolid.build(boxes),
			"reach":reach+BoxSolid.grow_most()+10.0,"spec":{},"no_break":true}
		(gate.pieces as Array).append({"holder":holder,"body":body,"record":record,"plan":p,
			"top":top,"foot":foot,"rest":xf.origin,"depth":top+1.0,"start":0.0,"phase":0,"puff":0.0})
		n += 1
	if n >= all.size():
		if _discovered.has(cell): _place(gate,_discovered[cell],true)
		else: gate.state = &"asleep"
	_took(&"build",u)

func _free(gate: Dictionary) -> void:
	for g: Dictionary in gate.grit: (g.node as Node).queue_free()
	# Records are only in the flight's solids from the wake on.
	if not gate.state in [&"building",&"asleep"]:
		for p: Dictionary in gate.pieces: game.arches.loose.erase(p.record)
		GroundNative.bump_loose()
	if is_instance_valid(gate.root): (gate.root as Node).queue_free()

# --- The wake -----------------------------------------------------------------

## The ground's tremble before the first stone, s.
const TREMBLE := 0.6
## Between one piece's start and the next's, s.
const STAGGER := 0.35
## A piece's rise from under the ground to a little over its rest, s.
const RISE := 1.4
## Its settle back down onto its rest, s.
const SETTLE := 0.35
## How far over its rest a piece rises before it settles, m.
const OVER := 0.6
## Wakes only below this over the ground, m, and no higher than this over the site's base.
const WAKE_AGL := 70.0
const WAKE_OVER_SITE := 90.0
## The flight's line ahead must pass within LANE m of the ruin's main footprint.
const LANE := 90.0
## The least time between two wakes, s (a ruin that misses its window for it stays asleep).
const WAKE_GAP := 8.0
## Between ruins at least WAKE_APART m apart the gap is only WAKE_GAP_APART s.
const WAKE_APART := 200.0
const WAKE_GAP_APART := 3.0
## Points round a woken ruin whose trees are knocked, per frame.
const TREES_PER_FRAME := 12
## The rise ends at least LEAD s before the plane arrives; it wakes no
## earlier than WINDOW s past that.
const LEAD := 2.0
const WINDOW := 1.5
## The slowest flight that wakes a gate, m/s.
const WAKE_SPEED := 15.0
## The opening's skew left after turning to the approach, rad.
const SKEW := deg_to_rad(10.0)
## The tremble's camera shake (rad) at the plane, gone by SHAKE_FAR m.
const SHAKE := 0.006
const SHAKE_FAR := 700.0

## Seconds from the wake until a piece of `order` has settled (orders count from the plan's first).
static func done_at(plan: Dictionary, order: float) -> float:
	return TREMBLE+(order-first_order(plan))*STAGGER+RISE+SETTLE

static func first_order(plan: Dictionary) -> float:
	var lo := INF
	for p: Dictionary in plan.pieces: lo = minf(lo,float(p.get("order",0.0)))
	return lo

## Seconds a ruin's whole eruption takes.
static func span(gate: Dictionary) -> float:
	var hi := -INF
	for p: Dictionary in (gate.site as Dictionary).plan.pieces: hi = maxf(hi,float(p.get("order",0.0)))
	return done_at((gate.site as Dictionary).plan,hi)

## The least time the plane would have at any piece after it settles, s, if
## the ruin woke now: the plane at `pl` heading `hl` (unit), both in the
## ruin's frame (x, z), and each piece reached when the plane comes level
## with its near edge.
static func slack(plan: Dictionary, pl: Vector2, hl: Vector2, speed: float) -> float:
	var out := INF
	var pieces: Array = plan.pieces
	for i in pieces.size():
		var f: AABB = plan.foots[i]
		var c := Vector2(f.get_center().x,f.get_center().z)
		var r := Vector2(f.size.x,f.size.z).length()*0.5
		out = minf(out,((c-pl).dot(hl)-r)/speed-done_at(plan,float(pieces[i].get("order",0.0))))
	return out

## The yaw a ruin wakes to for a plane flying along `vh`: its +z with the
## flight. A small ruin turns to it (left SKEW off its site yaw's line); one
## with turn false keeps its site yaw along the contour and only flips end for
## end, so its wave still starts at the end nearest the plane.
static func wake_yaw(site: Dictionary, vh: Vector2) -> float:
	var face := atan2(vh.x,vh.y)
	var s := float(site.yaw)
	if absf(wrapf(s-face,-PI,PI)) > PI*0.5: s += PI
	if not bool(site.plan.turn): return s
	var most := float(site.plan.get("skew",SKEW))
	return face+clampf(wrapf(s-face,-PI,PI),-most,most)

## `w` (world x, z, relative to the ruin) in the ruin's frame at `yaw`.
static func _local(w: Vector2, yaw: float) -> Vector2:
	var c := cos(yaw)
	var s := sin(yaw)
	return Vector2(w.x*c-w.y*s,w.x*s+w.y*c)

## The wake test and the risings, every frame.
## Game seconds since start, and at the last wake.
var _clock := 0.0
var _last_wake := -INF
var _last_wake_at := Vector3.INF

## The gap kept before `gate` may wake: WAKE_GAP after a ruin near it, only
## WAKE_GAP_APART after one WAKE_APART m or more away. (A ruin beside the line
## woke first and its 8 s gap kept the one flown straight at asleep.)
func _gap_to(gate: Dictionary) -> float:
	if _last_wake_at == Vector3.INF: return 0.0
	return WAKE_GAP_APART if _flat(_last_wake_at,gate.site.pos) >= WAKE_APART else WAKE_GAP

func _wake_step(delta: float) -> void:
	_clock += delta
	var p: Vector3 = game.plane.position
	var built := false
	for gate: Dictionary in gates:
		match gate.state:
			&"building":
				# One gate's pieces a frame.
				if not built:
					built = true
					_build_more(gate)
			&"asleep":
				var lows: Dictionary = gate.get("lows",{})
				if not built and not bool(gate.site.plan.turn) and lows.size() < 2:
					# A ruin that only flips: its grounds for both ends, one a frame, ahead of the wake.
					built = true
					var out := {}
					var gl := _lows(gate.site,float(gate.site.yaw)+PI*lows.size(),out)
					var ok: bool = float(out.over) <= WAKE_SLACK and float(out.bank) <= 0.0
					if float(out.over) <= WAKE_SLACK and not ok: refused[&"wake_bank"] = int(refused.get(&"wake_bank",0))+1
					lows[lows.size()] = {"lows":gl,"ok":ok}
					gate.lows = lows
				elif _clock-_last_wake >= _gap_to(gate) and _wants_wake(gate,p):
					_last_wake = _clock
					_last_wake_at = gate.site.pos
					var u := Time.get_ticks_usec()
					_place(gate,gate.try,false)
					_remember(gate)
					_took(&"wake",u)
			&"rising":
				var u := Time.get_ticks_usec()
				_rise(gate,delta)
				_took(&"rise",u)
		_grit_step(gate,delta)
		if not (gate.get("dust",[]) as Array).is_empty():
			var ud := Time.get_ticks_usec()
			_dust_some(gate)
			_took(&"dust_frame",ud)
		if not (gate.get("trees",[]) as Array).is_empty(): _knock_some(gate)

func _wants_wake(gate: Dictionary, p: Vector3) -> bool:
	var site: Dictionary = gate.site
	var v: Vector3 = game.plane.velocity
	var vh := Vector2(v.x,v.z)
	var speed := vh.length()
	if speed < WAKE_SPEED: return false
	var sp: Vector3 = site.pos
	var to := Vector2(sp.x-p.x,sp.z-p.z)
	# Cheap outs first: behind, or too far to matter yet.
	if vh.dot(to) <= 0.0 and to.length() > float(site.plan.reach): return false
	# (SEARCH_AHEAD s more, so the yaw search below is done before the window opens.)
	if to.length()-float(site.plan.reach) > speed*(span_plan(site.plan)+LEAD+WINDOW+SEARCH_AHEAD): return false
	# Nowhere near the flight's line.
	if absf(to.cross(vh/speed)) > float(site.plan.reach)+LANE: return false
	if game.hand_landing != null and game.hand_landing.on_ground(): return false
	if p.y-maxf(game.field.height(p.x,p.z),sp.y) > WAKE_AGL or p.y-sp.y > WAKE_OVER_SITE: return false
	var yaw := _stand_yaw(gate,vh)
	if is_nan(yaw): return false
	var pl := _local(-to,yaw)
	var hl := _local(vh/speed,yaw)
	# The flight's line passes within LANE of the main footprint, ahead.
	var box: AABB = site.plan.box
	if not _ray_hits(pl,hl,Vector2(box.position.x,box.position.z)-Vector2.ONE*LANE,Vector2(box.end.x,box.end.z)+Vector2.ONE*LANE): return false
	var spare := slack(site.plan,pl,hl,speed)-LEAD
	return spare >= 0.0 and spare <= WINDOW

## Whether the ray from `o` along `d` meets the box lo..hi (2D slabs).
static func _ray_hits(o: Vector2, d: Vector2, lo: Vector2, hi: Vector2) -> bool:
	var t0 := 0.0
	var t1 := INF
	for k in 2:
		if absf(d[k]) < 1e-6:
			if o[k] < lo[k] or o[k] > hi[k]: return false
			continue
		var a := (lo[k]-o[k])/d[k]
		var b := (hi[k]-o[k])/d[k]
		t0 = maxf(t0,minf(a,b))
		t1 = minf(t1,maxf(a,b))
	return t0 <= t1

static func span_plan(plan: Dictionary) -> float:
	var hi := -INF
	for p: Dictionary in plan.pieces: hi = maxf(hi,float(p.get("order",0.0)))
	return done_at(plan,hi)

## Both paths share the exact stone and collider transforms. A return
## bypasses the approach test, animation, camera shake and dust.
func _place(gate: Dictionary, c: Dictionary, returning: bool) -> void:
	var site: Dictionary = gate.site
	var plan: Dictionary = site.plan
	# Each group (pieces resting on each other) on the lowest ground under it;
	# the root on the lowest of those.
	var ug := Time.get_ticks_usec()
	var yaw := float(c.yaw)
	var lows: Array = c.lows
	var lo := INF
	for glo: float in lows: lo = minf(lo,glo)
	_took(&"wake_ground",ug)
	var base := lo-SINK
	var root: Node3D = gate.root
	root.transform = Transform3D(Basis(Vector3.UP,yaw),Vector3(site.pos.x,base,site.pos.z))
	var gi := 0
	for g: Dictionary in plan.groups:
		for i: int in g.ids:
			var rest: Vector3 = (plan.pieces[i] as Dictionary).xf.origin
			rest.y += float(lows[gi])-lo
			(gate.pieces[i] as Dictionary).rest = rest
		gi += 1
	var up := Time.get_ticks_usec()
	for piece: Dictionary in gate.pieces:
		piece.start = done_at(plan,float(piece.plan.get("order",0.0)))-RISE-SETTLE
		piece.phase = 0
		var rec: Dictionary = piece.record
		rec.cos = cos(yaw)
		rec.sin = sin(yaw)
		if returning:
			piece.phase = 2
			(piece.holder as Node3D).visible = true
			(piece.body as StaticBody3D).collision_layer = game.arches.LAYER
		_set_off(gate,piece,0.0 if returning else -float(piece.depth))
		game.arches.loose.append(rec)
	_took(&"wake_pieces",up)
	up = Time.get_ticks_usec()
	GroundNative.bump_loose()
	_took(&"wake_bump",up)
	up = Time.get_ticks_usec()
	gate.state = &"standing" if returning else &"rising"
	gate.t = 0.0
	gate.yaw = yaw
	# Trees in its footprint go a few points a frame, during the tremble.
	# Points every 4 m: a tree is knocked only where a point falls in its crown's
	# cone (a few metres across), so the old 12 m grid left most standing.
	if game.trees != null:
		var tp := _grid(site.pos,yaw,plan.all,8.0,4.0,48)
		# Then each opening's flown line (knocked first: popped from the back).
		tp.append_array(_line_points(site.pos,yaw,plan))
		gate.trees = tp
	if returning: return
	wakes.append({"pos":site.pos,"recipe":plan.recipe,"yaw":yaw,"t":_clock,"try":int(c.k)-1,"face":float(c.face)})
	var d := _flat(game.plane.position,site.pos)
	game.feel_hit(SHAKE*clampf(1.0-d/SHAKE_FAR,0.0,1.0),0.0)
	# First dust along the whole footprint, sized with the ruin, so the ground
	# reads as breaking from the chase camera 300 m out.
	var all: AABB = plan.all
	var dust := clampf(sqrt(all.size.x*all.size.z)*0.16,6.0,14.0)
	var pts := _grid(site.pos,yaw,all,2.0,dust*1.6,8)
	var every := maxi(1,ceili(pts.size()/12.0))
	# Made DUST_PER_FRAME a frame from here (later frames 0.23 ms rendered).
	var queue: Array = []
	for k in range(0,pts.size(),every): queue.append(pts[k])
	gate.dust = queue
	gate.dust_size = dust
	_dust_some(gate)
	_took(&"wake_dust",up)

## Plumes a frame from a woken ruin's first dust.
const DUST_PER_FRAME := 3

func _dust_some(gate: Dictionary) -> void:
	var queue: Array = gate.dust
	for i in mini(DUST_PER_FRAME,queue.size()):
		var q: Vector3 = queue.pop_back()
		BodyDust.plume(self,Vector3(q.x,game.field.height(q.x,q.z)+0.5,q.z),float(gate.dust_size))


## The ground each of a ruin's groups stands on at `yaw` (its base is SINK
## under it): the lowest ground under it, raised on a slope until its uphill
## side is buried no more than BURY_MOST, but never so far that its downhill
## foot shows more than its plinth (less PLINTH_KEEP).
## `out.over`: the most any (non-ground) group's ground rises past rise_most, m.
## `out.bank`: the most the land in front of the main opening, flown along `hl`
## (the flight in the ruin's frame), stands over its approach (`bank`), m.
func _lows(site: Dictionary, yaw: float, out := {}, hl := Vector2(0.0,1.0)) -> Array:
	var lows: Array = []
	var over := -INF
	for g: Dictionary in site.plan.groups:
		var glo := INF
		var ghi := -INF
		for q: Vector3 in _grid(site.pos,yaw,g.box,0.5):
			var h: float = game.field.height(q.x,q.z)
			glo = minf(glo,h)
			ghi = maxf(ghi,h)
		lows.append(stand_on(glo,ghi,g.box))
		if not g.ground: over = maxf(over,ghi-glo-rise_most(g.box))
	out.over = over
	var lo := INF
	for glo: float in lows: lo = minf(lo,glo)
	out.bank = bank(game.field,site,yaw,lo-SINK,hl)
	return lows

## The land before the main opening must leave a way down into it: at s m
## before it (BANK_STEP to BANK_LOOK) along the flight, no higher than the
## opening's top less BANK_CLEAR plus s * tan(BANK_DIVE). A ruin standing in a
## hollow past a steep bank would hide its opening under the bank's lip (a
## court on a slope, woken from uphill, was flown into over its gate's head).
const BANK_LOOK := 80.0
const BANK_STEP := 8.0
const BANK_CLEAR := 2.0
const BANK_DIVE := deg_to_rad(15.0)

## How far the land before the main opening stands over that way down (over 0:
## refused), at `yaw` with the base at `base`; -INF with no opening.
static func bank(field: RefCounted, site: Dictionary, yaw: float, base: float, hl: Vector2) -> float:
	var ops: Array = site.plan.get("openings",[])
	if ops.is_empty() or hl.length() < 0.1: return -INF
	var op: Dictionary = ops[0]
	var at: Vector3 = op.at
	var top := base+at.y+float((op.size as Vector2).y)*0.5-BANK_CLEAR
	var d := hl.normalized()
	var c := cos(yaw)
	var sn := sin(yaw)
	var most := -INF
	var s := BANK_STEP
	while s <= BANK_LOOK+0.01:
		var l := Vector2(at.x,at.z)-d*s
		var wx: float = site.pos.x+l.x*c+l.y*sn
		var wz: float = site.pos.z-l.x*sn+l.y*c
		most = maxf(most,float(field.height(wx,wz))-(top+s*tan(BANK_DIVE)))
		s += BANK_STEP
	return most

## A ruin wakes only to a yaw its groups can stand at (the ground under each
## rising no more than rise_most plus this, m). The search for one (yaw_tries,
## one ground test a frame) is kept until the approach turns YAW_AGAIN rad.
const WAKE_SLACK := 2.0
const YAW_AGAIN := 0.15
## When the approach's own yaw can't stand, a turning ruin may wake up to
## WAKE_TURN_MOST off the heading (tried every WAKE_TURN_STEP, nearest first),
## if the skewed line through its main opening still keeps the opening's half
## width less SKEW_DRIFT m clear of every stone at the opening's height
## (line_clear); then it may flip end for end.
const WAKE_TURN_MOST := deg_to_rad(25.0)
const WAKE_TURN_STEP := deg_to_rad(5.0)
const SKEW_DRIFT := 3.0
## Seconds of flight before the wake window the search starts.
const SEARCH_AHEAD := 1.0

## The yaws a ruin may wake to for a plane flying along `vh`, best first:
## wake_yaw's; for a turning ruin, others within WAKE_TURN_MOST of the heading
## whose line still clears (nearest first); then end for end (its wave then
## starts at the far end, which slack allows for).
static func yaw_tries(site: Dictionary, vh: Vector2) -> Array:
	var y0 := wake_yaw(site,vh)
	var out: Array = [y0]
	var plan: Dictionary = site.plan
	if bool(plan.turn) and not (plan.get("openings",[]) as Array).is_empty():
		var face := atan2(vh.x,vh.y)
		var k := 1
		while k*WAKE_TURN_STEP <= WAKE_TURN_MOST+1e-4:
			for sgn: float in [1.0,-1.0]:
				var y := y0+sgn*k*WAKE_TURN_STEP
				if absf(wrapf(y-face,-PI,PI)) > WAKE_TURN_MOST+1e-4: continue
				if line_clear(plan,_local(vh.normalized(),y)): out.append(y)
			k += 1
	out.append(y0+PI)
	return out

## Whether the line through the main opening's middle along `hl` (the flight
## in the ruin's frame) keeps its half width less SKEW_DRIFT clear of every
## main stone at the opening's height.
static func line_clear(plan: Dictionary, hl: Vector2) -> bool:
	var op: Dictionary = plan.openings[0]
	var at: Vector3 = op.at
	var h := float((op.size as Vector2).x)*0.5-SKEW_DRIFT
	if absf(hl.y) < 0.2: return false
	var t := hl.x/hl.y
	for w: AABB in line_boxes(plan):
		var xa := at.x+(w.position.z-at.z)*t
		var xb := at.x+(w.end.z-at.z)*t
		if w.end.x > minf(xa,xb)-h and w.position.x < maxf(xa,xb)+h: return false
	return true

## The main stones (boxes in the ruin's frame) at the main opening's height,
## within 30 m across of its line. Cached in the plan.
static func line_boxes(plan: Dictionary) -> Array:
	if plan.has("line_boxes"): return plan.line_boxes
	var out: Array = []
	var op: Dictionary = plan.openings[0]
	var at: Vector3 = op.at
	var sz: Vector2 = op.size
	for p: Dictionary in plan.pieces:
		if p.get("ground",false): continue
		var xf: Transform3D = p.xf
		for b: AABB in kit_boxes(p):
			var w: AABB = xf*b
			if w.end.y < at.y-sz.y*0.5 or w.position.y > at.y+sz.y*0.5: continue
			if w.end.x < at.x-30.0 or w.position.x > at.x+30.0: continue
			out.append(w)
	plan.line_boxes = out
	return out

## The yaw `gate` wakes to for a flight along `vh`, NAN while the search runs
## or when no yaw it may take stands. Keeps the search and the grounds found in
## gate.try ({face, tries, k, yaw, lows}) for the wake.
func _stand_yaw(gate: Dictionary, vh: Vector2) -> float:
	var face := atan2(vh.x,vh.y)
	var c: Dictionary = gate.get("try",{})
	if c.is_empty() or absf(wrapf(face-float(c.face),-PI,PI)) > YAW_AGAIN:
		var u := Time.get_ticks_usec()
		c = {"face":face,"tries":yaw_tries(gate.site,vh),"k":0,"yaw":NAN,"lows":[]}
		gate.try = c
		_took(&"wake_tries",u)
		# (The first one, with the plan's line boxes, is its own frame.)
		return NAN
	var tries: Array = c.tries
	while is_nan(float(c.yaw)) and int(c.k) < tries.size():
		var y: float = tries[c.k]
		c.k = int(c.k)+1
		var u := Time.get_ticks_usec()
		var r := _stands_at(gate,y,vh)
		_took(&"wake_search",u)
		if bool(r.ok):
			c.yaw = y
			c.lows = r.lows
			if int(c.k) > 1: refused[&"wake_alt"] = int(refused.get(&"wake_alt",0))+1
		else: refused[&"wake_slope"] = int(refused.get(&"wake_slope",0))+1
		if bool(r.cost): break
	return float(c.yaw)

## Whether `gate` can stand at `yaw`: {ok, lows (each group's ground), cost
## (a ground test ran)}.
func _stands_at(gate: Dictionary, yaw: float, vh := Vector2.ZERO) -> Dictionary:
	if not bool(gate.site.plan.turn):
		# A ruin that only flips: its two ends worked out while it slept.
		var end := 0 if absf(wrapf(yaw-float(gate.site.yaw),-PI,PI)) < 0.1 else 1
		var both: Dictionary = gate.get("lows",{})
		if both.has(end): return {"ok":both[end].ok,"lows":both[end].lows,"cost":false}
	var u := Time.get_ticks_usec()
	var out := {}
	var hl := _local(vh.normalized(),yaw) if vh.length() > 0.1 else Vector2(0.0,1.0)
	var lows := _lows(gate.site,yaw,out,hl)
	_took(&"wake_try",u)
	var ok: bool = float(out.over) <= WAKE_SLACK and float(out.bank) <= 0.0
	if float(out.over) <= WAKE_SLACK and not ok: refused[&"wake_bank"] = int(refused.get(&"wake_bank",0))+1
	return {"ok":ok,"lows":lows,"cost":true}

## Most a group's uphill side is buried (its base under the ground), m.
const BURY_MOST := 2.5
## Plinth kept under the ground at a group's downhill foot, m.
const PLINTH_KEEP := 0.3

## The ground height a group stands on (base SINK under it), the ground under
## it running glo..ghi; `box` is its solids in the ruin's frame (y under 0: its plinth).
static func stand_on(glo: float, ghi: float, box: AABB) -> float:
	var plinth := maxf(-box.position.y-PLINTH_KEEP,0.0)
	return maxf(glo,minf(ghi-BURY_MOST+SINK,glo+SINK+plinth))

## The most the ground may rise across a group before a piece is buried past
## BURY_MOST or its downhill foot shows past its plinth, m.
static func rise_most(box: AABB) -> float:
	return BURY_MOST+maxf(-box.position.y-PLINTH_KEEP,0.0)

## A piece `off` m from its rest, its record and body with it.
func _set_off(gate: Dictionary, piece: Dictionary, off: float) -> void:
	var holder: Node3D = piece.holder
	holder.position = (piece.rest as Vector3)+Vector3(0.0,off,0.0)
	piece.record.pos = (gate.root as Node3D).transform*holder.position

func _rise(gate: Dictionary, delta: float) -> void:
	gate.t = float(gate.t)+delta
	var t: float = gate.t
	var root: Node3D = gate.root
	var moved := false
	var done := true
	for piece: Dictionary in gate.pieces:
		var u := (t-float(piece.start))/RISE
		if u < 0.0:
			done = false
			continue
		var holder: Node3D = piece.holder
		var off := 0.0
		if u < 1.0:
			done = false
			var e := 1.0-pow(1.0-u,3.0)
			off = lerpf(-float(piece.depth),OVER,e)
		elif u < 1.0+SETTLE/RISE:
			done = false
			var w := (u-1.0)*RISE/SETTLE
			off = OVER*(1.0-smoothstep(0.0,1.0,w))
		if int(piece.phase) == 2: continue
		_set_off(gate,piece,off)
		moved = true
		var base_y := float(piece.rest.y)
		var at: Vector3 = root.transform*Vector3(piece.rest.x,base_y,piece.rest.z)
		if int(piece.phase) == 0 and off+float(piece.top) > -0.5:
			# Its top breaks the ground: seen and solid from here, a burst of dust and grit.
			piece.phase = 1
			holder.visible = true
			(piece.body as StaticBody3D).collision_layer = game.arches.LAYER
			_burst(gate,piece,at,1.0)
		if int(piece.phase) == 1:
			piece.puff = float(piece.puff)-delta
			if piece.puff <= 0.0 and u < 1.0:
				piece.puff = 0.18
				_burst(gate,piece,at,0.5)
			if u >= 1.0+SETTLE/RISE:
				piece.phase = 2
				_set_off(gate,piece,0.0)
				BodyDust.plume(self,at+Vector3(0.0,0.3,0.0),clampf(maxf(_size(piece),float(piece.top)*0.3),4.0,11.0)*0.8)
	if moved: GroundNative.bump_loose()
	if done:
		gate.state = &"standing"

# --- Leaving --------------------------------------------------------------------

## Whether none of the ruin's stone is in the camera's view.
func _off_screen(gate: Dictionary) -> bool:
	var cam: Camera3D = game.camera
	if cam == null or not is_instance_valid(cam): return true
	var root: Node3D = gate.root
	var box: AABB = root.global_transform*((gate.site as Dictionary).plan.all as AABB)
	for pl: Plane in cam.get_frustum():
		var out := true
		for k in 8:
			if not pl.is_point_over(box.get_endpoint(k)):
				out = false
				break
		if out: return true
	return false

## Dust round a piece's foot (`k` 1 a breach, less a trail).
func _burst(gate: Dictionary, piece: Dictionary, at: Vector3, k: float) -> void:
	var size := _size(piece)
	# Tall pieces throw more: the puff grows with the piece's height too, so a
	# 30 m column's breach reads from 150 to 300 m, a low stump's stays small.
	var puff := clampf(maxf(size,float(piece.top)*0.35),4.0,13.0)
	var n := 3 if k >= 1.0 else 1
	for j in n:
		var a := randf()*TAU
		var r := size*0.5
		var q := at+Vector3(cos(a)*r,0.0,sin(a)*r)
		q.y = game.field.height(q.x,q.z)+0.4
		var u := Time.get_ticks_usec()
		BodyDust.plume(self,q,puff*(0.55+0.35*k))
		_took(&"burst_plume",u)
	if k >= 1.0:
		var u := Time.get_ticks_usec()
		_throw_grit(gate,at,size,10)
		_took(&"burst_grit",u)

## A piece's footprint size across, m.
static func _size(piece: Dictionary) -> float:
	var f: AABB = piece.foot
	return clampf(maxf(f.size.x,f.size.z),3.0,12.0)

# --- Grit ---------------------------------------------------------------------

const GritMesh = preload("res://scripts/burrower/grit_mesh.gd")
const BodyDust = preload("res://scripts/breaks/body_dust.gd")
const GRIT_G := 18.0
static var _grit_mesh: Mesh = null

static func _grit() -> Mesh:
	if _grit_mesh == null:
		_grit_mesh = GritMesh.lump(7,0.45,1)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.36,0.30,0.22)
		m.roughness = 1.0
		m.emission_enabled = true
		m.emission = Color(0.16,0.13,0.10)
		_grit_mesh.surface_set_material(0,m)
	return _grit_mesh

## The first plume and clod a run makes cost 10-15 ms of script time in a
## window (the renderer readying their materials), so one of each is made at
## the warm, small and deep under the ground ahead of the camera: drawn (in
## the view, behind the ground) but never seen.
func _warm_dust() -> void:
	var u := Time.get_ticks_usec()
	var cam: Camera3D = game.camera
	var at: Vector3 = game.plane.position
	if cam != null and is_instance_valid(cam): at = cam.global_position-cam.global_transform.basis.z*60.0
	at.y = minf(at.y,float(game.field.height(at.x,at.z)))-25.0
	BodyDust.plume(self,at,0.5)
	var mi := MeshInstance3D.new()
	mi.mesh = _grit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = at
	get_tree().create_timer(1.0).timeout.connect(mi.queue_free)
	_took(&"warm_dust",u)

## `n` clods thrown up and out from `at`, falling back into the ground.
func _throw_grit(gate: Dictionary, at: Vector3, size: float, n: int) -> void:
	for j in n:
		var mi := MeshInstance3D.new()
		mi.mesh = _grit()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := randf()*TAU
		var out := Vector3(cos(a),0.0,sin(a))
		var s := randf_range(0.25,0.7)
		add_child(mi)
		mi.global_transform = Transform3D(Basis.from_euler(Vector3(randf()*TAU,randf()*TAU,0.0)).scaled(Vector3.ONE*s),at+out*size*0.4+Vector3(0.0,0.5,0.0))
		(gate.grit as Array).append({"node":mi,"v":out*randf_range(2.0,6.0)+Vector3(0.0,randf_range(7.0,14.0),0.0),"spin":Vector3(randf()-0.5,randf()-0.5,randf()-0.5)*8.0})

func _grit_step(gate: Dictionary, delta: float) -> void:
	var grit: Array = gate.grit
	for i in range(grit.size()-1,-1,-1):
		var g: Dictionary = grit[i]
		var mi: MeshInstance3D = g.node
		g.v = (g.v as Vector3)+Vector3(0.0,-GRIT_G*delta,0.0)
		var p := mi.global_position+(g.v as Vector3)*delta
		mi.global_position = p
		mi.rotate((g.spin as Vector3).normalized(),(g.spin as Vector3).length()*delta)
		if (g.v as Vector3).y < 0.0 and p.y < game.field.height(p.x,p.z)-0.5:
			mi.queue_free()
			grit.remove_at(i)

## Knocks the trees standing at the next few of a woken ruin's footprint
## points (gate.trees, set at the wake, so only ruins that rise clear any).
func _knock_some(gate: Dictionary) -> void:
	var u := Time.get_ticks_usec()
	var trees: Node3D = game.trees
	var left: Array = gate.trees
	for k in mini(TREES_PER_FRAME,left.size()):
		var q: Vector3 = left.pop_back()
		var h: float = game.field.height(q.x,q.z)
		# 1 m up, the flight's cone raised KNOCK_ABOVE: a point near a crown's
		# edge (its low skirt) still finds the tree.
		var t: Dictionary = trees.tree_in(Vector3(q.x,h+1.0,q.z),true,KNOCK_ABOVE)
		if not t.is_empty(): trees.knock(t)
	_took(&"knock",u)

const KNOCK_ABOVE := 3.0
## The flown lines' corridors cleared of trees: each opening's width plus
## LINE_WING m a side, from LINE_PAST m before the ruin to LINE_PAST past it.
const LINE_WING := 2.8
const LINE_PAST := 40.0

## World points every 4 m along each opening's flown line at `yaw`, outside
## the footprint grid's (plan.all grown 8 m) z, which that grid covers.
static func _line_points(at: Vector3, yaw: float, plan: Dictionary) -> Array:
	var out: Array = []
	var all: AABB = plan.all
	var c := cos(yaw)
	var s := sin(yaw)
	for op: Dictionary in plan.get("openings",[]):
		var o: Vector3 = op.at
		var half := float((op.size as Vector2).x)*0.5+LINE_WING
		var nx := maxi(2,ceili(2.0*half/4.0)+1)
		var z := all.position.z-LINE_PAST
		while z <= all.end.z+LINE_PAST:
			if z < all.position.z-8.0 or z > all.end.z+8.0:
				for i in nx:
					var lx := lerpf(o.x-half,o.x+half,i/float(nx-1))
					out.append(Vector3(at.x+lx*c+z*s,0.0,at.z-lx*s+z*c))
			z += 4.0
	return out
