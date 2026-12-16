extends RefCounted
## The megaliths' layouts and their build (kind `megalith`, megalith.gd):
## giant sarsens, trilithons and lintelled runs in the ruin kit's stone
## (scripts/ruin_kit.gd: its blocks, wear, moss and ivy, finished natively),
## each stone seated on the land it stands on.
##
## A layout (`plan`) is a pure function of its skin, params and seed: stones
## in the site's own frame (x right, -z its heading), with no heights yet.
## `build` (on a worker) reads the land under each stone, stands them (a
## lintelled run's tops follow its feet, smoothed, so its lintels lie true
## over sloping ground), and builds them as ruin-kit pieces, a few stones to
## a piece (so each piece's ivy, which the kit caps per piece, covers it).
## It hands back the pieces and the flight's solid (BoxSolid boxes sampled
## from the very planes the stones were cut by).
##
## Stones (dictionaries; `g` the piece it is built in):
##   up     an upright: at (Vector2), yaw (its face, x, turned from +x), w, t,
##          h (over its foot), taper (m a side to its top), lean (radians,
##          toward `lean_way`, a yaw), snap (m: a stump broken off this high;
##          0 whole), chain (uprights a lintel joins share one: their tops
##          smoothed together)
##   lintel on uprights a and b (indices): d (deep across), th (thick), keep
##          (0 whole; -1 only a's end stays, +1 only b's, broken at `frac` of
##          the way)
##   lie    a stone lying in the grass: at, yaw (its length along x), len, w
##          (across), th (up), crack (broken in two), sink
##
## Skins: "ring" (a lintelled ring, an arc of one, and/or a horseshoe of
## trilithons inside), "row" (one or two lintelled rows: a run to weave
## through, or an avenue to fly down the inside of), "gate" (a lone giant
## trilithon and a fallen partner).

const RuinKit = preload("res://scripts/ruin_kit.gd")
const Build = RuinKit.Build
const BoxSolid = preload("res://scripts/endless/box_solid.gd")
const RuinGrowth = preload("res://scripts/ruin_growth.gd")

## A sarsen's foot goes this far under the lowest ground round it (m).
const SINK := 2.5
## The arrises' worn chamfer on these stones (m): the kit's is a hand's width,
## lost on a stone this size.
const CHAMFER := 0.45
## The flight's solid: upright lines this far apart (m), runs joined within RUN_SAME.
const SAMPLE := 0.5
const RUN_SAME := 0.3
## The ground read under a piece for its growth (m between reads).
const GRID := 4.0

# --- Layouts -----------------------------------------------------------------

## The layout for `skin` with `p` (the site's params), seeded: {stones,
## pieces (how many), reach (m from the origin that holds every stone)}.
static func plan(skin: String, p: Dictionary, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := {"stones":[],"pieces":0}
	match skin:
		"row": _row(out,p,rng)
		"gate": _gate(out,p,rng)
		_: _ring(out,p,rng)
	var reach := 0.0
	for s: Dictionary in out.stones:
		if s.has("at"): reach = maxf(reach,(s.at as Vector2).length()+float(s.get("len",s.get("w",0.0))))
	out.reach = reach+10.0
	return out

static func _up(at: Vector2, yaw: float, w: float, t: float, h: float, g: int, chain: int, rng: RandomNumberGenerator) -> Dictionary:
	return {"k":"up","at":at,"yaw":yaw,"w":w*rng.randf_range(0.92,1.08),"t":t*rng.randf_range(0.9,1.1),"h":h,"taper":rng.randf_range(0.35,0.9),
		"lean":0.0,"lean_way":0.0,"snap":0.0,"chain":chain,"g":g,"seed":rng.randi()}

static func _lintel(a: int, b: int, d: float, th: float, g: int) -> Dictionary:
	return {"k":"lintel","a":a,"b":b,"d":d,"th":th,"keep":0,"frac":0.5,"g":g}

static func _lie(at: Vector2, yaw: float, length: float, w: float, th: float, g: int, rng: RandomNumberGenerator, crack := true) -> Dictionary:
	return {"k":"lie","at":at,"yaw":yaw,"len":length,"w":w,"th":th,"crack":crack,"sink":th*rng.randf_range(0.18,0.35),"g":g,"seed":rng.randi()}

## Where a point `r` out at angle `a` (from -z, toward +x) stands.
static func _round(a: float, r: float) -> Vector2:
	return Vector2(sin(a),-cos(a))*r

## A ring of `stones` sarsens (w, t, h; `gap` m clear between their faces)
## under a ring of lintels, or the arc of it `arc` (share of the circle, its
## middle behind: +z), with a horseshoe of `trilithons` inside it opening
## ahead (-z); `missing`, `fallen` (lintels), `leaning` shares of the ruin.
static func _ring(out: Dictionary, p: Dictionary, rng: RandomNumberGenerator) -> void:
	var stones: Array = out.stones
	var n := int(p.get("stones",30))
	var w := float(p.get("w",7.0))
	var t := float(p.get("t",3.6))
	var h := float(p.get("h",24.0))
	var gap := float(p.get("gap",13.0))
	var arc := float(p.get("arc",1.0))
	var lintel_d := float(p.get("lintel_d",t*1.1))
	var lintel_th := float(p.get("lintel_th",3.2))
	var per := int(p.get("per",5))
	var r := float(p.get("r",(w+gap)/(2.0*sin(PI/n))))
	var pitch := TAU/n
	var count := n if arc >= 0.999 else int(round(n*arc))
	var first := PI-(count-1)*0.5*pitch if arc < 0.999 else float(p.get("turn",0.0))
	# The ruin: which uprights are gone (stumps or lying), which lintels fell.
	var gone := {}
	var want_gone := int(round(count*float(p.get("missing",0.15))))
	for attempt in range(200):
		if gone.size() >= want_gone or count < 3: break
		var k := rng.randi()%count
		if gone.has(k) or gone.has(k-1) or gone.has(k+1): continue
		gone[k] = true
	var ups: Array = []
	for k in range(count):
		var a := first+k*pitch
		var at := _round(a,r)
		var g := int(out.pieces)+k/per
		var s := _up(at,-a,w,t,h,g,0,rng)
		if gone.has(k):
			if rng.randf() < 0.55:
				# Fallen outward (or in), lying its length along the radius; a
				# stump of its foot left standing.
				var out_way := 1.0 if rng.randf() < 0.7 else -1.0
				var lie_at := at+_round(a,out_way*(h*0.5+t))+_round(a+PI*0.5,rng.randf_range(-3.0,3.0))
				stones.append(_lie(lie_at,-a+PI*0.5+rng.randf_range(-0.25,0.25),h*rng.randf_range(0.8,0.95),w,t,g,rng))
			s.snap = rng.randf_range(1.5,h*0.3)
		ups.append(stones.size())
		stones.append(s)
	var pieces := int(out.pieces)+(count+per-1)/per
	# The lintels, one from each upright's middle to the next's; whole only
	# over two whole uprights, and some of those fallen; a stub stays on a
	# whole upright next to a gone one.
	var links := count if arc >= 0.999 else count-1
	var fallen_share := float(p.get("fallen",0.35))
	for k in range(links):
		var a_i: int = ups[k]
		var b_i: int = ups[(k+1)%count]
		var sa: Dictionary = stones[a_i]
		var sb: Dictionary = stones[b_i]
		var l := _lintel(a_i,b_i,lintel_d,lintel_th,int(sa.g))
		var a_whole := float(sa.snap) == 0.0
		var b_whole := float(sb.snap) == 0.0
		var am := first+(k+0.5)*pitch
		if a_whole and b_whole and rng.randf() >= fallen_share:
			sa.chain = 1
			sb.chain = 1
			stones.append(l)
			continue
		if a_whole != b_whole and rng.randf() < 0.6:
			l.keep = -1 if a_whole else 1
			l.frac = rng.randf_range(0.35,0.6)
			(sa if a_whole else sb).chain = 1
			stones.append(l)
		if rng.randf() < 0.75:
			# Lying under where it fell, outside or in, turned a little.
			var off := rng.randf_range(4.0,9.0)*(1.0 if rng.randf() < 0.6 else -1.0)
			var length := (w+gap)*(0.55 if int(l.keep) != 0 else 1.0)
			stones.append(_lie(_round(am,r*cos(pitch*0.5)+off),-am+rng.randf_range(-0.4,0.4),length,lintel_d,lintel_th,int(sa.g),rng))
	# A leaning upright or two: those with no lintel on them.
	var leans := int(p.get("leaning",2))
	for k in range(count):
		if leans <= 0: break
		var s: Dictionary = stones[ups[(k*7+3)%count]]
		if float(s.snap) > 0.0 or int(s.chain) != 0: continue
		var a := first+((k*7+3)%count)*pitch
		s.lean = rng.randf_range(0.18,0.32)
		s.lean_way = -a+PI*0.5*(1.0 if rng.randf() < 0.7 else -1.0)
		leans -= 1
	out.pieces = pieces
	_horseshoe(out,p,rng)

## A horseshoe of `trilithons` inside (radius `inner`, their faces to its
## middle), opening ahead (-z): the middle one tallest. One fallen, one
## with its lintel down (as many as `trilithons` allows).
static func _horseshoe(out: Dictionary, p: Dictionary, rng: RandomNumberGenerator) -> void:
	var m := int(p.get("trilithons",0))
	if m <= 0: return
	var stones: Array = out.stones
	var w := float(p.get("tw",8.0))
	var t := float(p.get("tt",4.2))
	var h := float(p.get("th",32.0))
	var slot := float(p.get("slot",13.0))
	var inner := float(p.get("inner",48.0))
	var spread := deg_to_rad(float(p.get("spread",36.0)))
	var fall := rng.randi()%m if m >= 3 else -1
	var bare := (fall+2)%m if m >= 4 else -1
	for j in range(m):
		var a := PI+(j-(m-1)*0.5)*spread
		var c := _round(a,inner)
		var tall := h*(1.0-0.12*absf(j-(m-1)*0.5)/maxf((m-1)*0.5,1.0))
		var g := int(out.pieces)
		out.pieces = g+1
		var side := _round(a+PI*0.5,1.0)
		var half := (slot+w)*0.5
		if j == fall:
			# One upright standing, leaning in; its partner lying in toward the
			# middle; the lintel broken in the grass between.
			var s := _up(c+side*half,-a,w,t,tall,g,0,rng)
			s.lean = rng.randf_range(0.2,0.3)
			s.lean_way = -a-PI*0.5
			stones.append(s)
			stones.append(_lie(c-side*half+_round(a,-tall*0.45),-a+PI*0.5+rng.randf_range(-0.2,0.2),tall*0.92,w,t,g,rng))
			stones.append(_lie(c+_round(a,-t*2.5),-a+rng.randf_range(-0.3,0.3),slot+w*2.0,t*1.1,3.6,g,rng))
			continue
		var ia := stones.size()
		stones.append(_up(c-side*half,-a,w,t,tall,g,2+j,rng))
		var ib := stones.size()
		stones.append(_up(c+side*half,-a,w,t,tall,g,2+j,rng))
		if j == bare:
			stones[ia].chain = 0
			stones[ib].chain = 0
			stones.append(_lie(c+_round(a,t*2.2),-a+rng.randf_range(-0.3,0.3),slot+w*2.0,t*1.1,3.6,g,rng))
			continue
		var l := _lintel(ia,ib,t*1.1,3.6,g)
		l.over = w*0.35
		stones.append(l)
	# The altar stone, lying across the middle.
	if bool(p.get("altar",true)):
		stones.append(_lie(_round(PI,inner*0.35),PI*0.5+rng.randf_range(-0.2,0.2),16.0,5.0,2.2,int(out.pieces)-1,rng,false))

## One or two lintelled rows (`rows`), `length` m long down -z, `apart` m
## between their middles: uprights w, t, h, `gap` m clear between them.
## A stretch of one row fallen, lintels down here and there, one leaning.
static func _row(out: Dictionary, p: Dictionary, rng: RandomNumberGenerator) -> void:
	var stones: Array = out.stones
	var rows := int(p.get("rows",2))
	var length := float(p.get("length",300.0))
	var apart := float(p.get("apart",40.0))
	var w := float(p.get("w",7.0))
	var t := float(p.get("t",3.6))
	var h := float(p.get("h",24.0))
	var gap := float(p.get("gap",13.0))
	var bend := float(p.get("bend",0.0))
	var per := int(p.get("per",5))
	var lintel_th := float(p.get("lintel_th",3.2))
	var count := int(floor(length/(w+gap)))+1
	var pitch := length/float(count-1)
	for row in range(rows):
		var x := (row-(rows-1)*0.5)*apart
		# The collapse: a stretch of 2-3 in one row (the second), and a few
		# lintels down elsewhere.
		var c0 := -1
		var c1 := -1
		if row == rows-1 and count > 8:
			c0 = rng.randi_range(2,count-6)
			c1 = c0+rng.randi_range(1,2)
		var ups: Array = []
		for k in range(count):
			var z := length*0.5-k*pitch
			var u := float(k)/float(count-1)-0.5
			# A bend: the rows swing `bend` m to the side at their ends.
			var at := Vector2(x+bend*(u*u*4.0-1.0)*0.5,z)
			# Its face along the row (from this upright toward the next).
			var yaw := atan2(pitch,bend*4.0*u/float(count-1))
			var g := int(out.pieces)+k/per
			var s := _up(at,yaw,w,t,h,g,0,rng)
			if k >= c0 and k <= c1:
				s.snap = rng.randf_range(1.5,h*0.25)
				if rng.randf() < 0.7:
					var way := 1.0 if x >= 0.0 else -1.0
					stones.append(_lie(at+Vector2(way*(h*0.5+t),rng.randf_range(-4.0,4.0)),rng.randf_range(-0.3,0.3),h*rng.randf_range(0.8,0.95),w,t,g,rng))
			ups.append(stones.size())
			stones.append(s)
		for k in range(count-1):
			var sa: Dictionary = stones[ups[k]]
			var sb: Dictionary = stones[ups[k+1]]
			var l := _lintel(ups[k],ups[k+1],t*1.1,lintel_th,int(sa.g))
			var a_whole := float(sa.snap) == 0.0
			var b_whole := float(sb.snap) == 0.0
			if a_whole and b_whole and rng.randf() >= float(p.get("fallen",0.2)):
				sa.chain = 1+row
				sb.chain = 1+row
				stones.append(l)
				continue
			if a_whole != b_whole and rng.randf() < 0.6:
				l.keep = -1 if a_whole else 1
				l.frac = rng.randf_range(0.35,0.6)
				(sa if a_whole else sb).chain = 1+row
				stones.append(l)
			var mid := ((sa.at as Vector2)+(sb.at as Vector2))*0.5
			var way := 1.0 if rng.randf() < 0.5 else -1.0
			stones.append(_lie(mid+Vector2(way*rng.randf_range(4.0,8.0),0.0),PI*0.5+rng.randf_range(-0.4,0.4),(w+gap)*(0.55 if int(l.keep) != 0 else 1.0),t*1.1,lintel_th,int(sa.g),rng))
		# One leaning, out of the row, with no lintel on it.
		for k in range(count):
			var s: Dictionary = stones[ups[(k*5+2)%count]]
			if float(s.snap) > 0.0 or int(s.chain) != 0: continue
			s.lean = rng.randf_range(0.15,0.28)
			s.lean_way = PI if x < 0.0 else 0.0
			break
		out.pieces = int(out.pieces)+(count+per-1)/per

## A lone giant trilithon across the way (its slot `slot` m, uprights w, t,
## h), and behind it (+z, `behind` m) its fallen partner: one upright
## snapped, the other lying, the lintel broken in the grass.
static func _gate(out: Dictionary, p: Dictionary, rng: RandomNumberGenerator) -> void:
	var stones: Array = out.stones
	var w := float(p.get("w",10.0))
	var t := float(p.get("t",5.0))
	var h := float(p.get("h",46.0))
	var slot := float(p.get("slot",36.0))
	var half := (slot+w)*0.5
	var ia := stones.size()
	stones.append(_up(Vector2(-half,0.0),0.0,w,t,h,0,1,rng))
	var ib := stones.size()
	stones.append(_up(Vector2(half,0.0),0.0,w,t,h,0,1,rng))
	var l := _lintel(ia,ib,t*1.15,float(p.get("lintel_th",5.0)),0)
	l.over = w*0.3
	stones.append(l)
	out.pieces = 1
	var behind := float(p.get("behind",0.0))
	if behind <= 0.0: return
	# The partner, all on one bank (`partner_x` its middle): its uprights side
	# by side along the way (end on to it, so it stands clear of a river down
	# the middle), one snapped, one leaning back; the lintel and the snapped
	# top lying along the bank.
	var z := behind
	var off := float(p.get("partner_x",0.0))
	var s := _up(Vector2(off,z-w*0.7),PI*0.5+rng.randf_range(-0.1,0.1),w,t,h,1,0,rng)
	s.snap = h*rng.randf_range(0.35,0.5)
	stones.append(s)
	var lean := _up(Vector2(off,z+w*0.7),PI*0.5+rng.randf_range(-0.1,0.1),w,t,h*0.95,1,0,rng)
	lean.lean = rng.randf_range(0.22,0.3)
	lean.lean_way = PI
	stones.append(lean)
	var side := signf(off) if off != 0.0 else -1.0
	stones.append(_lie(Vector2(off+side*(t+2.0),z-w*0.7-h*0.35),PI*0.5+rng.randf_range(-0.15,0.15),h*0.5,w,t,1,rng))
	stones.append(_lie(Vector2(off+side*(t*2.0+4.0),z+rng.randf_range(-4.0,4.0)),PI*0.5+rng.randf_range(-0.15,0.15),slot+w*2.0,t*1.15,float(p.get("lintel_th",5.0)),1,rng))
	out.pieces = 2

# --- Standing them on the land -------------------------------------------------

## Each stone's ground read from `height` (Callable(x, z) -> y, the site's own
## frame): an upright's foot (the highest under it) and low (the lowest), a
## lying stone's middle and its slope; then the lintelled runs' tops, their
## feet's heights smoothed along each run so the lintels lie true.
static func seat(stones: Array, height: Callable) -> void:
	for s: Dictionary in stones:
		match str(s.k):
			"up":
				var hi := -INF
				var lo := INF
				var basis := Basis(Vector3.UP,float(s.yaw))
				for q: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1),Vector2.ZERO]:
					var c := basis*Vector3(q.x*float(s.w)*0.5,0.0,q.y*float(s.t)*0.5)
					var y := float(height.call((s.at as Vector2).x+c.x,(s.at as Vector2).y+c.z))
					hi = maxf(hi,y)
					lo = minf(lo,y)
				s.foot = hi
				s.low = lo
				s.top = hi+(float(s.snap) if float(s.snap) > 0.0 else float(s.h))
			"lie":
				var basis := Basis(Vector3.UP,float(s.yaw))
				var e := basis*Vector3(float(s.len)*0.5,0.0,0.0)
				var c := basis*Vector3(0.0,0.0,float(s.w)*0.5)
				var at: Vector2 = s.at
				var y0 := float(height.call(at.x-e.x,at.y-e.z))
				var y1 := float(height.call(at.x+e.x,at.y+e.z))
				var ym := float(height.call(at.x,at.y))
				var yc0 := float(height.call(at.x-c.x,at.y-c.z))
				var yc1 := float(height.call(at.x+c.x,at.y+c.z))
				s.y = minf(ym,(y0+y1)*0.5)
				s.pitch = atan2(y1-y0,float(s.len))
				s.roll = atan2(yc1-yc0,float(s.w))
	# The runs' tops: two passes toward their neighbours' mean, never under
	# 92% of their own height over their own foot.
	var next := {}
	for i in range(stones.size()):
		var s: Dictionary = stones[i]
		if str(s.k) != "lintel" or int(s.keep) != 0: continue
		if not next.has(int(s.a)): next[int(s.a)] = []
		if not next.has(int(s.b)): next[int(s.b)] = []
		(next[int(s.a)] as Array).append(int(s.b))
		(next[int(s.b)] as Array).append(int(s.a))
	for pass_k in range(3):
		var tops := {}
		for i: int in next:
			var s: Dictionary = stones[i]
			var sum := float(s.top)
			for j: int in next[i]: sum += float(stones[j].top)
			tops[i] = maxf(sum/float((next[i] as Array).size()+1),float(s.foot)+float(s.h)*0.92)
		for i: int in tops: stones[i].top = tops[i]
	# A trilithon's pair (both on one lintel and nothing else): one top.
	for i in range(stones.size()):
		var s: Dictionary = stones[i]
		if str(s.k) != "lintel" or int(s.keep) != 0: continue
		var a: Dictionary = stones[int(s.a)]
		var b: Dictionary = stones[int(s.b)]
		if (next[int(s.a)] as Array).size() == 1 and (next[int(s.b)] as Array).size() == 1:
			var top := maxf(float(a.top),float(b.top))
			a.top = top
			b.top = top

# --- Building ------------------------------------------------------------------

## Piece `g`'s stones built (on a worker): the ruin kit's Build in a frame
## `y0` under the site's origin (so every top stands well over its floor, as
## the kit's growth wants), `ground` the land in that frame for its ivy;
## each block's [planes, pose] appended to `blocks` (the frame's).
static func build_piece(stones: Array, g: int, seed_value: int, weathered: float, look: Dictionary, ground: Callable, y0: float, blocks: Array) -> Node3D:
	var b := Build.new(seed_value+g*7919,weathered,"Megaliths%d" % g)
	b.growth_coarse = float(look.get("coarse",3.0))
	b.ivy_gain = float(look.get("ivy_gain",3.0))
	# Lean growth (the land's aqueduct bridges'): fewer, bigger leaves a strand,
	# half the moss cushions; a stone this size takes the kit's fine growth
	# by the hundred thousand leaves, none of which reads at its scale.
	b.lean = bool(look.get("lean",true))
	b.ivy_cap = int(look.get("ivy_cap",60))
	b.level *= float(look.get("detail",0.85))
	b.terrain = ground
	b.cull = true
	var any := false
	for i in range(stones.size()):
		var s: Dictionary = stones[i]
		if int(s.g) != g: continue
		any = true
		match str(s.k):
			"up": _build_up(b,s,y0,blocks)
			"lie": _build_lie(b,s,y0,blocks)
			"lintel": _build_lintel(b,stones,s,y0,blocks,float(look.get("hangs",1.0)))
	if not any: return null
	var node := b.finish()
	# The growth its own instance, drawn only within `growth_far` m (its leaves
	# are lost past that on stones this size) and casting no shadow.
	var mi := node.get_node_or_null("Mesh") as MeshInstance3D
	if mi != null and (mi.mesh as ArrayMesh).get_surface_count() > 1:
		var mesh := mi.mesh as ArrayMesh
		var arrays: Array = mesh.get_meta("arrays",[])
		var leaves := ArrayMesh.new()
		RuinGrowth.add_surface(leaves,b.growth)
		mesh.clear_surfaces()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(0,Build.materials().stone if b.stone_look == null else b.stone_look)
		var gi := MeshInstance3D.new()
		gi.name = "Growth"
		gi.mesh = leaves
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gi.visibility_range_end = float(look.get("growth_far",900.0))
		gi.visibility_range_end_margin = 80.0
		gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		node.add_child(gi)
	return node

static func _add(b: Build, planes: Array[Plane], pose: Transform3D, colour: Color, extra: Array[Plane], rough: float, blocks: Array) -> void:
	b.solid(planes,pose,colour,true,true,extra,-1,rough)
	var all: Array[Plane] = planes.duplicate()
	all.append_array(extra)
	blocks.append([all,pose])

## An upright: rough-dressed, narrowing to its top, a corner or two hewn off,
## its foot SINK under the lowest ground round it; leaning over from its foot,
## or snapped off in a ragged break.
static func _build_up(b: Build, s: Dictionary, y0: float, blocks: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(s.seed)
	var sink := SINK+float(s.lean)*float(s.w)*0.5
	var bottom := float(s.low)-sink-y0
	var top := float(s.top)-y0
	var tall := top-bottom
	var half := Vector3(float(s.w)*0.5,tall*0.5,float(s.t)*0.5)
	var planes := RuinKit._box(b,half,CHAMFER*rng.randf_range(0.7,1.4))
	var taper := float(s.taper)
	for side: float in [-1.0,1.0]:
		var n := Vector3(side*tall,taper,0.0).normalized()
		planes.append(Plane(n,n.dot(Vector3(side*half.x,-half.y,0.0))))
		var m := Vector3(0.0,taper*0.5,side*tall).normalized()
		planes.append(Plane(m,m.dot(Vector3(0.0,-half.y,side*half.z))))
	# Hewn: an upright arris taken off deep, and the top's shoulders rounded.
	for k in range(rng.randi_range(1,2)):
		var sx := 1.0 if rng.randf() < 0.5 else -1.0
		var sz := 1.0 if rng.randf() < 0.5 else -1.0
		var n := Vector3(sx*rng.randf_range(0.6,1.0),rng.randf_range(-0.08,0.08),sz*rng.randf_range(0.6,1.0)).normalized()
		var corner := Vector3(sx*half.x,0.0,sz*half.z)
		planes.append(Plane(n,n.dot(corner)-minf(half.x,half.z)*rng.randf_range(0.35,0.7)))
	for side: float in [-1.0,1.0]:
		var n := Vector3(side*rng.randf_range(0.5,0.9),1.0,rng.randf_range(-0.3,0.3)).normalized()
		planes.append(Plane(n,n.dot(Vector3(side*half.x,half.y,0.0))-rng.randf_range(0.3,0.9)))
	# Rough-dressed faces: each broad and narrow face knocked into two or
	# three facets, tilted a little each way, so no face is a flat slab.
	_facets(planes,half,rng,[Vector3.RIGHT,Vector3.LEFT,Vector3.BACK,Vector3.FORWARD],Vector3.UP)
	var extra: Array[Plane] = []
	if float(s.snap) > 0.0:
		# The break: a tilted, uneven top a little under `top`.
		var a := rng.randf()*TAU
		var lean := rng.randf_range(0.25,0.6)
		var n := Vector3(cos(a)*lean,1.0,sin(a)*lean).normalized()
		extra.append(Plane(n,n.dot(Vector3(0.0,half.y-0.6,0.0))))
		var n2 := Vector3(-cos(a)*lean*0.6,1.0,-sin(a)*lean*0.6+0.3).normalized()
		extra.append(Plane(n2,n2.dot(Vector3(0.0,half.y-rng.randf_range(0.4,1.6),0.0))))
	var at: Vector2 = s.at
	var foot := Vector3(at.x,bottom,at.y)
	var basis := Basis(Vector3.UP,float(s.yaw))
	if float(s.lean) > 0.0:
		var way := float(s.lean_way)
		var axis := Vector3(-sin(way),0.0,-cos(way)).cross(Vector3.UP).normalized()
		basis = Basis(axis,float(s.lean))*basis
		# Leaning, it stands from where its foot meets the ground, not the low.
		foot.y = float(s.foot)-y0-sink*0.6
	else:
		basis = Basis(Vector3(rng.randf_range(-1,1),0.0,rng.randf_range(-1,1)).normalized(),rng.randf_range(0.0,0.012))*basis
	var pose := Transform3D(basis,foot+basis*Vector3(0.0,half.y,0.0))
	_add(b,planes,pose,RuinKit._stone(b,1.12),extra,1.6,blocks)

## Faces `axes` of a block of half size `half` each knocked into two or three
## facets, tilted a little each way, cut a little in: rough-dressed, no face
## a flat slab. `long` the block's long axis (the facets' spread runs along it).
static func _facets(planes: Array[Plane], half: Vector3, rng: RandomNumberGenerator, axes: Array, long: Vector3, amount := 1.0) -> void:
	for axis: Vector3 in axes:
		var reach := absf(axis.dot(half))
		var span := absf(long.dot(half))
		var side := axis.cross(long).normalized()
		for k in range(rng.randi_range(2,3)):
			var tilt := Basis(long,rng.randf_range(-0.22,0.22)*amount)*Basis(side,rng.randf_range(-0.12,0.12)*amount)
			var n := (tilt*axis).normalized()
			var at := axis*reach+long*rng.randf_range(-span,span)*0.8
			planes.append(Plane(n,n.dot(at)-rng.randf_range(0.05,0.35)*amount))

## A lintel from upright a's middle to b's, its underside on their tops; its
## ends cut on the line between the runs (a ring's lintels meet over each
## upright); `over` m past each end (a trilithon's), or broken off.
static func _build_lintel(b: Build, stones: Array, s: Dictionary, y0: float, blocks: Array, hangs: float) -> void:
	var sa: Dictionary = stones[int(s.a)]
	var sb: Dictionary = stones[int(s.b)]
	var pa := Vector3((sa.at as Vector2).x,float(sa.top)-y0,(sa.at as Vector2).y)
	var pb := Vector3((sb.at as Vector2).x,float(sb.top)-y0,(sb.at as Vector2).y)
	# Broken off over a gone upright: level with the one it stays on.
	if int(s.keep) < 0: pb.y = pa.y
	elif int(s.keep) > 0: pa.y = pb.y
	var along := pb-pa
	var length := along.length()
	var x := along/length
	var z := x.cross(Vector3.UP).normalized()
	var y := z.cross(x).normalized()
	var th := float(s.th)
	var d := float(s.d)
	var over := float(s.get("over",-1.0))
	var ext := over if over >= 0.0 else d*0.5+0.4
	var basis := Basis(x,y,z)
	var pose := Transform3D(basis,(pa+pb)*0.5+y*th*0.5)
	var half := Vector3(length*0.5+ext,th*0.5,d*0.5)
	var planes := RuinKit._box(b,half,CHAMFER*0.8)
	_facets(planes,half,b.rng,[Vector3.BACK,Vector3.FORWARD],Vector3.RIGHT,0.7)
	var inv := pose.affine_inverse()
	var extra: Array[Plane] = []
	if over < 0.0:
		# Cut where it meets its neighbours: square to the run's line at each
		# upright (that line's way from the stone before to the one after).
		for end: Array in [[sa,pa,-1.0],[sb,pb,1.0]]:
			var n := _run_way(stones,int(s.a) if float(end[2]) < 0.0 else int(s.b),x)*float(end[2])
			extra.append(inv*Plane(n,n.dot(end[1] as Vector3)+0.02))
	if int(s.keep) != 0:
		var side := float(s.keep)
		var at := (float(s.frac)-0.5)*length*(-side)
		var n := Vector3(-side,b.rng.randf_range(-0.4,0.4),b.rng.randf_range(-0.3,0.3)).normalized()
		extra.append(Plane(n,n.dot(Vector3(at,0.0,0.0))))
	_add(b,planes,pose,RuinKit._stone(b,1.08),extra,1.3,blocks)
	# Ivy hanging from its underside into the opening.
	if int(s.keep) == 0:
		var gap_from := float(sa.w)*0.5/length+0.05
		var hang_n := int(round(hangs*b.rng.randf_range(0.6,3.4)))
		for k in range(hang_n):
			var u := b.rng.randf_range(gap_from,1.0-gap_from)
			var under := pa.lerp(pb,u)+z*b.rng.randf_range(-d*0.3,d*0.3)
			b.hang(Vector3(under.x,0.0,under.z),b.rng.randf_range(4.0,12.0),true,under.y)

## The way a run goes at upright `i` (the lintels on it: from one neighbour
## to the other), or `own` where it has one lintel.
static func _run_way(stones: Array, i: int, own: Vector3) -> Vector3:
	var ends: Array = []
	for s: Dictionary in stones:
		if str(s.k) != "lintel": continue
		if int(s.a) == i: ends.append(stones[int(s.b)])
		elif int(s.b) == i: ends.append(stones[int(s.a)])
	if ends.size() < 2: return own
	var p0: Vector2 = ends[0].at
	var p1: Vector2 = ends[1].at
	var way := Vector3(p1.x-p0.x,0.0,p1.y-p0.y).normalized()
	return way if way.dot(own) >= 0.0 else -way

## A stone lying in the grass, half sunk, along the ground's slope; cracked
## across in two that have drifted apart a little.
static func _build_lie(b: Build, s: Dictionary, y0: float, blocks: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(s.seed)
	var at: Vector2 = s.at
	var half := Vector3(float(s.len)*0.5,float(s.th)*0.5,float(s.w)*0.5)
	var basis := Basis(Vector3.UP,float(s.yaw))*Basis(Vector3.BACK,float(s.pitch))*Basis(Vector3.RIGHT,-float(s.roll))
	basis = basis*Basis(Vector3(rng.randf_range(-1,1),0.0,rng.randf_range(-1,1)).normalized(),rng.randf_range(0.02,0.08))
	var centre := Vector3(at.x,float(s.y)-y0+half.y-float(s.sink),at.y)
	var planes := RuinKit._box(b,half,CHAMFER)
	_facets(planes,half,rng,[Vector3.BACK,Vector3.FORWARD,Vector3.UP],Vector3.RIGHT)
	if not bool(s.crack):
		_add(b,planes,Transform3D(basis,centre),RuinKit._stone(b,1.04),[],1.5,blocks)
		return
	var crack := Vector3(1.0,0.0,rng.randf_range(-0.4,0.4)).normalized()
	var off := rng.randf_range(-0.25,0.25)*half.x
	for side: float in [-1.0,1.0]:
		var cut: Array[Plane] = [Plane(-crack*side,-side*off-0.05)]
		var shift := Transform3D(Basis(Vector3.UP,side*rng.randf_range(0.03,0.12)),crack*side*rng.randf_range(0.2,0.6)+Vector3(0.0,-0.15*float(side > 0.0),0.0))
		_add(b,planes,Transform3D(basis,centre)*shift,RuinKit._stone(b,1.04),cut,1.5,blocks)

# --- The flight's solid -----------------------------------------------------

## The boxes (the site's frame: `lift` m added to y) of every block's planes:
## upright lines SAMPLE m apart through each, its stretch between the planes,
## a SAMPLE-wide box round each line, run on along x and z while the next
## line's stretch matches within RUN_SAME.
static func solid_boxes(blocks: Array, lift: float) -> Array:
	var out: Array = []
	var up := Transform3D(Basis.IDENTITY,Vector3(0.0,lift,0.0))
	for block: Array in blocks:
		var pose: Transform3D = up*(block[1] as Transform3D)
		var planes: Array[Plane] = []
		for pl: Plane in block[0]: planes.append(pose*pl)
		var points := Geometry3D.compute_convex_mesh_points(planes)
		if points.size() < 4: continue
		var lo := Vector2(INF,INF)
		var hi := Vector2(-INF,-INF)
		for q in points:
			lo = lo.min(Vector2(q.x,q.z))
			hi = hi.max(Vector2(q.x,q.z))
		var i0 := int(floor(lo.x/SAMPLE))
		var i1 := int(ceil(hi.x/SAMPLE))
		var j0 := int(floor(lo.y/SAMPLE))
		var j1 := int(ceil(hi.y/SAMPLE))
		var rows: Array = []
		for j in range(j0,j1+1):
			var z := j*SAMPLE
			var open: Variant = null
			for i in range(i0,i1+2):
				var s := _stretch(planes,i*SAMPLE,z) if i <= i1 else Vector2(INF,-INF)
				var has := s.x < s.y
				if open != null:
					var box: AABB = open
					if has and absf(s.x-box.position.y) < RUN_SAME and absf(s.y-box.end.y) < RUN_SAME:
						var y0 := minf(box.position.y,s.x)
						var y1 := maxf(box.end.y,s.y)
						open = AABB(Vector3(box.position.x,y0,box.position.z),Vector3(box.size.x+SAMPLE,y1-y0,SAMPLE))
						continue
					rows.append(open)
					open = null
				if has: open = AABB(Vector3(i*SAMPLE-SAMPLE*0.5,s.x,z-SAMPLE*0.5),Vector3(SAMPLE,s.y-s.x,SAMPLE))
		out.append_array(BoxSolid._run_z(rows))
	return out

## Where the upright line at (x, z) is inside every plane: (low, high), or
## low past high for none.
static func _stretch(planes: Array[Plane], x: float, z: float) -> Vector2:
	var lo := -INF
	var hi := INF
	for pl in planes:
		var n := pl.normal
		var rest := pl.d-n.x*x-n.z*z
		if n.y > 1e-5: hi = minf(hi,rest/n.y)
		elif n.y < -1e-5: lo = maxf(lo,rest/n.y)
		elif rest < 0.0: return Vector2(INF,-INF)
	return Vector2(lo,hi)
