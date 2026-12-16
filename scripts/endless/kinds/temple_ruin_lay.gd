extends RefCounted
## The temple-kit ruin lines' layouts (kind `temple_ruin`, temple_ruin.gd):
## the Blender temple kit's aqueduct, two-tier viaduct, colonnaded street and
## round temple (art/blender/temple_kit/, scripts/temple_kit.gd) laid along a
## line a placed row names, each piece seated on the land under it. The
## wilderness's own sites lay the same pieces by the same numbers
## (aqueduct_site.gd, viaduct_site.gd, street_site.gd, tholos_site.gd); these
## take their line, heights and breaks from a row's params instead of
## constants, so a world can place several.
##
## `plan(skin, p, h, wet)` -> [[id, xf (world), flags]...]: `h` a Callable(x,
## z) -> ground y, `wet` Callable(x, z) -> bool (river water there). flags:
## ROUND (a column: its boxes laid unturned), SLICED (a leaning piece: its
## boxes cut short before they're turned).
##
## Skins and their params (world XZ, metres):
##   aqueduct  line [[x, z]...] (Chaikin-smoothed), deck (the channel's top at
##             the start, world y), fall (m a metre, 0.004), missing {span:
##             stub side}, collapse [first span, last span], leans {pier: rad},
##             end_stubs (true: a snapped arch past each end)
##   viaduct   from [x, z], to [x, z] (the line; lower piers every 68.4 m from
##             `from`), y1 (the lower deck, world y; the upper is 27 m over),
##             fallen [lower spans], fallen_top [upper spans], stumps [lower
##             piers], first/last (the pier range kept)
##   street    line [[x, z]...] (straight runs; stations every 13.32 m from
##             its start), right/left (a letter a station: C column, B broken,
##             T stump, - gone, A an arch's pier), arches [stations], beams
##             [stations], lintels [[side, from, to]...], fallen [[side,
##             station]...]
##   tholos    at [x, z], yaw (deg: the ring's gap at 0 deg faces this way),
##             standing [columns 0..5], stumps [columns], bays {bay: piece}

const TempleKit = preload("res://scripts/temple_kit.gd")
const PlacedList = preload("res://scripts/endless/placed_list.gd")
const WorldProfile = preload("res://scripts/endless/world/world_profile.gd")

const ROUND := 1
const SLICED := 2

## The aqueduct's numbers (aqueduct_build.py).
const AQ_BAY := 18.5
## How far a pier's foot may hang under the deck (its boxes reach 60 m).
const AQ_HANG := 59.0
## The viaduct's (viaduct_build.py): lower bay, the piers' widths, the tiers.
const VI_BAY := 68.4
const VI_BAY2 := VI_BAY*0.5
const VI_W1 := 12.0
const VI_T1 := 8.0
const VI_TIER2 := 27.0
const VI_CROWN1 := 4.2
const VI_CROWN2 := 4.4
const VI_HANG := 84.0
## The street's (street_build.py, at the street's order S of the temple's).
const ST_S := 0.72
const ST_SEG := 18.5*ST_S
const ST_ROW := 9.8
const ST_HALF_CLEAR := 8.0
const ST_KERB_H := 0.55
## The round temple's (tholos_build.py).
const TH_RING := 18.5
const TH_STYLO := 21.9
const TH_DRUM := 26.3

static func plan(skin: String, p: Dictionary, h: Callable, wet: Callable, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	match skin:
		"aqueduct": return _aqueduct(p,h,wet,rng)
		"viaduct": return _viaduct(p,h,wet,rng)
		"street": return _street(p,h,rng)
		"tholos": return _tholos(p,h,rng)
	push_warning("temple_ruin: no skin '%s'" % skin)
	return []

# --- The grass kept off -----------------------------------------------------------

## The grass kept off the street's paving and kerbs and the round temple's
## base (endless_grass.gd grow_cell, as street_site.gd's on the wilderness):
## the nodes over them read as a river's water (`river` -1). For the rows in
## play in this world (placed_list.gd: its region holds them, --ruins=0 none).
const GRASS_STREET_HALF := ST_ROW+1.6
const GRASS_THOLOS_R := TH_STYLO+1.0
static var _grass_shapes: Array = []
static var _grass_read := false
static var _grass_lock := Mutex.new()

## [[kind "line"/"disc", a, b or r]...] from the rows in play.
static func _grass_shapes_now() -> Array:
	_grass_lock.lock()
	if not _grass_read:
		_grass_read = true
		for s: Dictionary in PlacedList.in_play(WorldProfile.current()):
			if str(s.get("kind","")) != "temple_ruin": continue
			var p: Dictionary = s.params
			match str(s.get("skin","")):
				"street":
					var pts := _pts(p.line)
					for k in range(pts.size()-1): _grass_shapes.append(["line",pts[k],pts[k+1]])
				"tholos": _grass_shapes.append(["disc",_v2(p.at),GRASS_THOLOS_R])
	var out := _grass_shapes
	_grass_lock.unlock()
	return out

static func grass_off(got: Dictionary, _land_seed: int, x0: float, z0: float, n: int, pad: int) -> void:
	if not got.has("river"): return
	var shapes := _grass_shapes_now()
	if shapes.is_empty(): return
	var gx0 := x0-pad
	var gz0 := z0-pad
	var rs: PackedFloat32Array = got.river
	var hit := false
	for sh: Array in shapes:
		var a: Vector2 = sh[1]
		var line: bool = sh[0] == "line"
		var b: Vector2 = sh[2] if line else a
		var r: float = GRASS_STREET_HALF if line else float(sh[2])
		var i0 := maxi(ceili(minf(a.x,b.x)-r-gx0),0)
		var i1 := mini(floori(maxf(a.x,b.x)+r-gx0),n-1)
		var j0 := maxi(ceili(minf(a.y,b.y)-r-gz0),0)
		var j1 := mini(floori(maxf(a.y,b.y)+r-gz0),n-1)
		if i0 > i1 or j0 > j1: continue
		var ab := b-a
		var len2 := maxf(ab.length_squared(),1e-6)
		for jj in range(j0,j1+1):
			for ii in range(i0,i1+1):
				var q := Vector2(gx0+ii,gz0+jj)
				var t := clampf((q-a).dot(ab)/len2,0.0,1.0) if line else 0.0
				if q.distance_squared_to(a+ab*t) > r*r: continue
				var at := jj*n+ii
				rs[at] = minf(rs[at],-1.0)
				hit = true
	if hit: got.river = rs

# --- Helpers -------------------------------------------------------------------

static func _v2(a: Variant) -> Vector2:
	var arr: Array = a
	return Vector2(float(arr[0]),float(arr[1]))

static func _pts(a: Variant) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for q: Variant in (a as Array): out.append(_v2(q))
	return out

## A frame at XZ `p` with local +x along `d`, at `y`, scaled `sc`.
static func _frame(p: Vector2, d: Vector2, y: float, sc := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP,atan2(-d.y,d.x)).scaled_local(Vector3.ONE*sc),Vector3(p.x,y,p.y))

## The lowest and highest ground under a footprint (half sizes along and across `d`).
static func _range(h: Callable, p: Vector2, d: Vector2, along: float, across: float) -> Vector2:
	var lo := INF
	var hi := -INF
	var q := d.orthogonal()
	for i in [-1.0,0.0,1.0]:
		for j in [-1.0,0.0,1.0]:
			var w: Vector2 = p+d*along*float(i)+q*across*float(j)
			var y := float(h.call(w.x,w.y))
			lo = minf(lo,y)
			hi = maxf(hi,y)
	return Vector2(lo,hi)

static func _low_along(h: Callable, a: Vector2, b: Vector2, across: float) -> float:
	var lo := INF
	var d := (b-a).normalized()
	var n := maxi(2,ceili(a.distance_to(b)/4.0))
	for i in range(n+1):
		var c := a.lerp(b,float(i)/n)
		for v: float in [-across,0.0,across]:
			var w := c+d.orthogonal()*v
			lo = minf(lo,float(h.call(w.x,w.y)))
	return lo

## A heap's frame on the ground: at the middle's height, sunk by the fall
## across its reach so the low side doesn't show its underside.
static func _on_ground(h: Callable, p: Vector2, d: Vector2, reach: float, sc := 1.0) -> Transform3D:
	var mid := float(h.call(p.x,p.y))
	var r := _range(h,p,d,reach,reach*0.7)
	return _frame(p,d,mid-minf(mid-r.x,2.0)*0.6,sc)

## `pts` smoothed (Chaikin, `times`), then a point every `step` along it from
## its start: [[XZ, direction]...].
static func _stations(pts: Array[Vector2], times: int, step: float) -> Array:
	for _i in times:
		var out: Array[Vector2] = [pts[0]]
		for k in range(pts.size()-1):
			out.append(pts[k].lerp(pts[k+1],0.25))
			out.append(pts[k].lerp(pts[k+1],0.75))
		out.append(pts[-1])
		pts = out
	var res: Array = []
	var seg := 0
	var acc := 0.0
	var s := 0.0
	while true:
		while seg < pts.size()-1 and acc+pts[seg].distance_to(pts[seg+1]) < s:
			acc += pts[seg].distance_to(pts[seg+1])
			seg += 1
		if seg >= pts.size()-1: break
		var L := pts[seg].distance_to(pts[seg+1])
		res.append([pts[seg].lerp(pts[seg+1],(s-acc)/L),(pts[seg+1]-pts[seg]).normalized()])
		s += step
	return res

# --- The aqueduct ----------------------------------------------------------------

static func _aqueduct(p: Dictionary, h: Callable, wet: Callable, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var st := _stations(_pts(p.line),int(p.get("smooth",3)),AQ_BAY)
	var n := st.size()
	if n < 2: return out
	var deck0 := float(p.deck)
	var fall := float(p.get("fall",0.004))
	var missing: Dictionary = p.get("missing",{})
	var collapse: Vector2i = Vector2i(-1,-2)
	if p.has("collapse"): collapse = Vector2i(int(p.collapse[0]),int(p.collapse[1]))
	var leans: Dictionary = p.get("leans",{})
	var ps: Array[Vector2] = []
	var dirs: Array[Vector2] = []
	for e: Array in st: ps.append(e[0])
	for k in range(n-1): dirs.append((ps[k+1]-ps[k]).normalized())
	var deck := func(k: int) -> float: return deck0-fall*AQ_BAY*k
	var gone := func(k: int) -> bool: return missing.has(k) or missing.has(str(k)) or (k >= collapse.x and k <= collapse.y)
	# The piers: none where the land stands over the deck (the line runs into
	# a rise), a stump inside the collapse.
	var standing := {}
	for k in range(n):
		var d: Vector2 = (dirs[mini(k,n-2)]+dirs[maxi(k-1,0)]).normalized()
		var pk: Vector2 = ps[k]
		var g := _range(h,pk,d,2.0,2.5)
		if g.x > float(deck.call(k))-2.0: continue
		var in_collapse := k > collapse.x and k <= collapse.y
		var lean := float(leans.get(k,leans.get(str(k),0.0)))
		if in_collapse and lean == 0.0:
			out.append([&"aqueduct_pier_broken",_frame(pk,d.rotated(rng.randf_range(-0.12,0.12)),g.x-rng.randf_range(0.5,6.0)),0])
			continue
		standing[k] = true
		var xf := _frame(pk,d if rng.randf() < 0.5 else -d,float(deck.call(k)))
		if lean != 0.0:
			var foot := Vector3(pk.x,g.x,pk.y)
			var turn := Transform3D(Basis(Vector3(d.x,0.0,d.y),lean),Vector3.ZERO)
			xf = Transform3D(Basis(),foot)*turn*Transform3D(Basis(),-foot)*xf
			out.append([&"aqueduct_pier",xf,SLICED])
			continue
		out.append([&"aqueduct_pier",xf,0])
	# The spans: an arch between two standing piers; a gap's stub on its
	# standing pier, rubble under (not in the river).
	for k in range(n-1):
		if not standing.has(k) and not standing.has(k+1): continue
		var a: Vector2 = ps[k]
		var b: Vector2 = ps[k+1]
		var m := (a+b)*0.5
		var d: Vector2 = dirs[k]
		var y := (float(deck.call(k))+float(deck.call(k+1)))*0.5
		if not bool(gone.call(k)) and standing.has(k) and standing.has(k+1):
			out.append([&"aqueduct_arch" if rng.randf() < 0.55 else &"aqueduct_arch_b",_frame(m,d if rng.randf() < 0.5 else -d,y),0])
			continue
		var stub := 0
		if missing.has(k) or missing.has(str(k)): stub = int(missing.get(k,missing.get(str(k),0)))
		elif k == collapse.x: stub = 1
		elif k == collapse.y: stub = -1
		elif standing.has(k) and not standing.has(k+1): stub = 1
		elif standing.has(k+1) and not standing.has(k): stub = -1
		if stub > 0 and standing.has(k): out.append([&"aqueduct_arch_broken",_frame(m,d,y),0])
		if stub < 0 and standing.has(k+1): out.append([&"aqueduct_arch_broken",_frame(m,-d,y),0])
		if bool(gone.call(k)):
			var r := m+d.orthogonal()*rng.randf_range(-3.0,3.0)
			if not bool(wet.call(r.x,r.y)): out.append([&"aqueduct_rubble",_on_ground(h,r,d.rotated(rng.randf_range(-0.5,0.5)),6.0),0])
	if bool(p.get("end_stubs",true)):
		for e: Array in [[0,-1.0],[n-1,1.0]]:
			var k: int = e[0]
			if not standing.has(k): continue
			var dd: Vector2 = dirs[mini(k,n-2)]*float(e[1])
			out.append([&"aqueduct_arch_broken",_frame(ps[k]+dd*AQ_BAY*0.5,dd,float(deck.call(k))),0])
			var r: Vector2 = ps[k]+dd*AQ_BAY*0.8
			if not bool(wet.call(r.x,r.y)): out.append([&"aqueduct_rubble",_on_ground(h,r,dd.rotated(0.4),6.0),0])
	return out

# --- The two-tier viaduct ----------------------------------------------------------

static func _viaduct(p: Dictionary, h: Callable, wet: Callable, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var o := _v2(p.from)
	var u := (_v2(p.to)-o).normalized()
	var v := Vector2(-u.y,u.x)
	var y1 := float(p.y1)
	var y2 := y1+VI_TIER2
	var fallen: Array = p.get("fallen",[])
	var fallen_top: Array = p.get("fallen_top",[])
	var stumps: Array = p.get("stumps",[])
	var count := int(ceil(o.distance_to(_v2(p.to))/VI_BAY))
	var first := int(p.get("first",0))
	var last := int(p.get("last",count))
	var at := func(s: float, w := 0.0) -> Vector2: return o+u*s+v*w
	var g := func(s: float, w := 0.0) -> float:
		var q: Vector2 = at.call(s,w)
		return float(h.call(q.x,q.y))
	var low := func(s0: float, s1: float, half: float) -> float:
		return _low_along(h,at.call(s0),at.call(s1),half)
	var fr := func(s: float, y: float, w := 0.0, yaw := 0.0, size := 1.0) -> Transform3D:
		var q: Vector2 = at.call(s,w)
		return Transform3D(Basis(Vector3.UP,atan2(-u.y,u.x)+yaw).scaled_local(Vector3.ONE*size),Vector3(q.x,y,q.y))
	# The lower piers (none where the land stands over the lower deck, nor
	# where it falls past their reach).
	# `lower`: a pier holds the lower deck there (standing, or the land itself
	# where it rises over the deck: the line runs into the rise).
	var lower := {}
	for k in range(first,last+1):
		var s := k*VI_BAY
		if k in stumps:
			out.append([&"viaduct_pier_stump",fr.call(s,float(g.call(s))-1.5,0.0,0.4),0])
			continue
		var lo := float(low.call(s-VI_W1*0.5,s+VI_W1*0.5,VI_T1*0.5))
		if lo > y1-VI_HANG:
			# Standing, or buried where the land rises over the deck (the
			# upper pier on it keeps a foot).
			out.append([&"viaduct_pier",fr.call(s,y1),0])
			lower[k] = true
	# The upper piers: none on a stump, over a fallen span's crown, or past the lower ones.
	for m in range(2*first,2*last+1):
		var s := m*VI_BAY2
		var k := m/2
		if m%2 == 0 and (k in stumps or not lower.has(k)): continue
		if m%2 == 1 and (k in fallen or not (lower.has(k) and lower.has(k+1))): continue
		if float(low.call(s-3.0,s+3.0,3.0)) >= y2-1.0: continue
		out.append([&"viaduct_top_pier",fr.call(s,y2),0])
	# The lower spans, and what fell from them.
	for j in range(first,last):
		var s := j*VI_BAY+VI_BAY*0.5
		var hh := (j*7919)%5
		if j in fallen or not (lower.has(j) and lower.has(j+1)):
			var stub := 0.0 if hh%2 == 0 else PI
			if not lower.has(j): stub = PI
			if not lower.has(j+1): stub = 0.0
			if lower.has(j) or lower.has(j+1):
				out.append([&"viaduct_arch_broken",fr.call(s,y1,0.0,stub),0])
				var m := 2*j if stub == 0.0 else 2*j+1
				if not (m in fallen_top) and (lower.has(j) if stub == 0.0 else lower.has(j+1)):
					out.append([&"viaduct_top_arch_broken",fr.call(m*VI_BAY2+VI_BAY2*0.5,y2,0.0,stub),0])
			if j in fallen:
				for e: Array in [[-18.0,8.5,1.5],[-4.0,-9.5,1.4],[11.0,9.0,1.5],[22.0,-8.5,1.2]]:
					var rs := s+float(e[0])
					var rv := float(e[1])
					var q: Vector2 = at.call(rs,rv)
					if bool(wet.call(q.x,q.y)): continue
					out.append([&"aqueduct_rubble",fr.call(rs,float(g.call(rs,rv))-0.9,rv,float(j)*1.7+float(e[0]),float(e[2])),0])
			continue
		if float(low.call(s-VI_BAY*0.4,s+VI_BAY*0.4,VI_T1*0.5)) < y1-VI_CROWN1-1.0:
			out.append([&"viaduct_arch_b" if hh < 2 else &"viaduct_arch",fr.call(s,y1,0.0,PI if hh%2 == 1 else 0.0),0])
	# The upper spans over the standing lower ones.
	for m in range(2*first,2*last):
		var j := m/2
		if j in fallen or not (lower.has(j) and lower.has(j+1)): continue
		var s := m*VI_BAY2+VI_BAY2*0.5
		var hh := (m*7919)%5
		if float(low.call(s-VI_BAY2*0.4,s+VI_BAY2*0.4,3.0)) >= y2-VI_CROWN2-1.0: continue
		if m in fallen_top:
			out.append([&"viaduct_top_arch_broken",fr.call(s,y2,0.0,0.0 if hh%2 == 0 else PI),0])
			var side := 1.0 if hh%2 == 0 else -1.0
			var rs := s+3.0
			var rv := side*15.0
			var q: Vector2 = at.call(rs,rv)
			if not bool(wet.call(q.x,q.y)): out.append([&"aqueduct_rubble",fr.call(rs,float(g.call(rs,rv))-0.3,rv,float(m)*2.3,1.2),0])
		else:
			out.append([&"viaduct_top_arch_b" if hh >= 3 else &"viaduct_top_arch",fr.call(s,y2,0.0,PI if hh%2 == 1 else 0.0),0])
	# The ends: the line stops broken in the air where it was cut short of the
	# land (an arch's stub off the last standing pier each way).
	for e: Array in [[first,-1.0],[last,1.0]]:
		var k: int = e[0]
		if not lower.has(k): continue
		var nb := k+int(e[1])
		if nb < first or nb > last or not lower.has(nb):
			if lower.has(nb): continue
			# The stub reaching out from pier k over the span toward nb.
			var s := k*VI_BAY+float(e[1])*VI_BAY*0.5
			var gap := float(low.call(minf(s,k*VI_BAY),maxf(s,k*VI_BAY),VI_T1*0.5))
			if gap < y1-VI_CROWN1-1.0: out.append([&"viaduct_arch_broken",fr.call(s,y1,0.0,0.0 if e[1] > 0.0 else PI),0])
	return out

# --- The colonnaded street -----------------------------------------------------------

static func _letter(row: String, k: int) -> String:
	return row[k] if k < row.length() else "C"

static func _street(p: Dictionary, h: Callable, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var st := _stations(_pts(p.line),int(p.get("smooth",0)),ST_SEG)
	var n := st.size()
	var right := str(p.get("right",""))
	var left := str(p.get("left",""))
	var rows := {-1:right,1:left}
	var arches: Array = p.get("arches",[])
	var beams: Array = p.get("beams",[])
	var fallen: Array = p.get("fallen",[])
	var dirs: Array[Vector2] = []
	for k in range(n):
		var d: Vector2 = st[k][1]
		if k > 0: d = (d+((st[k][0] as Vector2)-(st[k-1][0] as Vector2)).normalized()).normalized()
		dirs.append(d)
	var side := func(k: int, sd: int) -> Vector2: return (st[k][0] as Vector2)+dirs[k].orthogonal()*float(sd)*ST_ROW
	# The column foot each side: on its footprint's lowest ground, the stylobate's top.
	var foot := {}
	for k in range(n):
		for sd: int in [-1,1]:
			var q: Vector2 = side.call(k,sd)
			foot[Vector2i(k,sd)] = _range(h,q,dirs[k],2.0,2.0).x+ST_KERB_H
	for k in range(n):
		var c: Vector2 = st[k][0]
		var d: Vector2 = dirs[k]
		for sd: int in [-1,1]:
			var q: Vector2 = side.call(k,sd)
			var y: float = foot[Vector2i(k,sd)]
			var outw := d.orthogonal()*float(sd)
			match _letter(rows[sd],k):
				"C": out.append([&"column",_frame(q,d if rng.randf() < 0.5 else -d,y-0.05,ST_S),ROUND])
				"B":
					var to := -outw if [sd,k] in fallen else d.rotated(rng.randf_range(-PI,PI))
					out.append([&"column_broken",_frame(q,to,y-0.05,ST_S),ROUND])
				"T": out.append([&"street_stump",_frame(q,d.rotated(rng.randf_range(-PI,PI)),y-0.05,ST_S),0])
			if [sd,k] in fallen:
				# The drums across the way from its stump, half sunk.
				var yy := float(h.call(c.x,c.y))-0.6
				out.append([&"column_drums",_frame(q,(-outw).rotated(0.12*float(sd)),yy,ST_S),0])
		if k in arches:
			out.append([&"street_arch",_frame(c,d.orthogonal(),minf(foot[Vector2i(k,-1)],foot[Vector2i(k,1)])),0])
		if k in beams:
			out.append([&"street_lintel_cross",_frame(c,d.orthogonal(),minf(foot[Vector2i(k,-1)],foot[Vector2i(k,1)])),0])
	# The bays: stylobates, paving, lintels along the rows.
	for k in range(n-1):
		var a: Vector2 = st[k][0]
		var b: Vector2 = st[k+1][0]
		var m := (a+b)*0.5
		var d := (b-a).normalized()
		for sd: int in [-1,1]:
			if _letter(rows[sd],k) == "_" or _letter(rows[sd],k+1) == "_": continue
			var pa: Vector2 = side.call(k,sd)
			var pb: Vector2 = side.call(k+1,sd)
			out.append([&"street_kerb",_tilted((pa+pb)*0.5,(pb-pa).normalized(),float(foot[Vector2i(k,sd)])-ST_KERB_H,float(foot[Vector2i(k+1,sd)])-ST_KERB_H,0.0,0.0),0])
		var broken := rng.randf() < float(p.get("broken_paving",0.35))
		var q := d.orthogonal()*(ST_HALF_CLEAR-1.0)
		var g0 := float(h.call((m-d*ST_SEG*0.45).x,(m-d*ST_SEG*0.45).y))
		var g1 := float(h.call((m+d*ST_SEG*0.45).x,(m+d*ST_SEG*0.45).y))
		var gl := float(h.call((m+q).x,(m+q).y))
		var gr := float(h.call((m-q).x,(m-q).y))
		out.append([&"street_paving_broken" if broken else &"street_paving",_tilted(m,d,g0,g1,gl-gr,ST_HALF_CLEAR-1.0),0])
	for e: Array in (p.get("lintels",[]) as Array):
		var sd: int = e[0]
		for k in range(int(e[1]),int(e[2])):
			var pa: Vector2 = side.call(k,sd)
			var pb: Vector2 = side.call(k+1,sd)
			var y := minf(foot[Vector2i(k,sd)],foot[Vector2i(k+1,sd)])-0.05
			out.append([&"lintel",_frame((pa+pb)*0.5,(pb-pa).normalized(),y,ST_S),0])
	return out

## A frame at `p` along `d`, its ends at heights ya (back) and yb (front),
## rolled so its sides differ by `across` over 2*`half` (pieces on the ground).
static func _tilted(p: Vector2, d: Vector2, ya: float, yb: float, across: float, half: float) -> Transform3D:
	var pitch := atan2(yb-ya,ST_SEG)
	var roll := atan2(across,2.0*half) if half > 0.0 else 0.0
	var b := Basis(Vector3.UP,atan2(-d.y,d.x))*Basis(Vector3.BACK,pitch)*Basis(Vector3.RIGHT,roll)
	return Transform3D(b,Vector3(p.x,(ya+yb)*0.5,p.y))

# --- The round temple ------------------------------------------------------------------

static func _tholos(p: Dictionary, h: Callable, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var c := _v2(p.at)
	var yaw0 := float(p.get("yaw",0.0))
	# The stylobate over the highest ground under it.
	var hi := -INF
	for i in range(-11,12):
		for j in range(-11,12):
			var dd := Vector2(i,j)*2.0
			if dd.length() > TH_STYLO: continue
			hi = maxf(hi,float(h.call(c.x+dd.x,c.y+dd.y)))
	var y := hi+0.6
	var polar := func(deg: float, r: float) -> Vector2:
		var a := deg_to_rad(deg+yaw0)
		return c+Vector2(cos(a),sin(a))*r
	var at := func(q: Vector2, yy: float, yaw := 0.0) -> Transform3D: return Transform3D(Basis(Vector3.UP,yaw),Vector3(q.x,yy,q.y))
	out.append([&"tholos_base",at.call(c,y,-deg_to_rad(yaw0)),0])
	for k: int in (p.get("standing",[0,1,2,3,4,5]) as Array):
		out.append([&"column",at.call(polar.call(k*60.0,TH_RING),y,-deg_to_rad(k*60.0+yaw0)),ROUND])
	for k: int in (p.get("stumps",[]) as Array):
		out.append([&"column_broken",at.call(polar.call(k*60.0,TH_RING),y,-deg_to_rad(k*60.0+yaw0)+PI*0.5),ROUND])
	var bays: Dictionary = p.get("bays",{})
	for k: Variant in bays:
		out.append([StringName(str(bays[k])),at.call(c,y,-deg_to_rad((int(k)+0.5)*60.0+yaw0)),0])
	# A lost column's drums down the slope past the drum, toward `spill` (deg).
	var spill := float(p.get("spill",180.0))
	for i in range(int(p.get("drums",5))):
		var q: Vector2 = polar.call(spill+rng.randf_range(-35.0,35.0),TH_DRUM+4.0+18.0*float(i)/4.0+rng.randf_range(-2.0,2.0))
		out.append([&"agora_drum",_on_ground(h,q,Vector2.from_angle(rng.randf_range(0.0,TAU)),3.0),0])
	return out
