extends RefCounted
## The broken viaduct (isle kit): a run of tall aqueduct spans lying across the
## approach (along x), uneven in height, with a tower or a gatehouse closing
## one end off the line and a lower arcade or wall running away from that end
## along z, so the plan is an L or a T.
##
## Along the viaduct, from the end structure outward, one of six compositions
## of slots a pitch apart (T two-tier span, O single-tier span, G a fallen
## span: broken stubs on the piers either side, its stones on the ground):
##   T O O G | O O T G   the gap at the outer end, a lone pier standing past it
##   T G O O | O G T T   the gap inside
##   T G O   | O G T     the gap inside, short: the outer end a broken stub, or
##                       a two-tier span standing alone past the gap
## (a single span never stands beside a two-tier one: the two-tier's piers are
## fatter and would narrow the wide line under 18 m),
## and the end structure on either side (x), forward or back of the line (z):
## a tower (base, 1 to 3 stages, belfry and crown at 2 and 3) or, with the
## three-slot ones, a gatehouse (a portal gable with a squat tower base on its
## outer end). The arm runs from it toward the approach (-z), away (+z), or
## both ways (T): an arcade (arcade_mid pieces, some broken) or a wall
## (gwall pieces, a window among them).
##
## Lines through it (the plane comes from -z):
## - wide: the single-tier span nearest the middle, at x 0 (the plan is moved
##   so): about 19 m clear between the piers up to about 14.7 m, as boxes;
## - tight: a two-tier span's upper opening, about 19 m across but only some
##   8 m tall, its floor (the lower tier's deck) near 27 m up;
## - free: the fallen gap, open to the sky between its broken stubs above the
##   rubble at the piers' feet;
## - with a gatehouse: its portal door (some 13 m across, 16 m tall).
## The tower's or gatehouse's arm is a line to bank along, not listed.
##
## turn true, skew 0: a viaduct is flown across, so it must lie across the
## plane's heading when it wakes, its arches square to the flight (a span's
## piers are 11 m deep, so a skewed pass would lose width to them). Kept on the
## contour (turn false) it would lie along the plane's line wherever the plane
## crosses the slope.

## The spans' grow: the single span's 9 kit units between the piers 18.9 m.
const S := 2.1
## The span pitch (piers at +-5.55 kit units) along the viaduct.
const P := 11.1*S
## The end structure's grow (the cathedral's tower at Nahanni's 1.6, a bit
## heftier beside the tall spans) and the walls' (Nahanni's).
const TG := 1.8
const G := 1.6
const TH := 4.4*TG
const STAGE := 7.5*TG
const BELFRY := 8.75*TG
## The arm's pieces' pitch along z (arcade 11.25 kit units; wall 12.6).
const ARC_P := 11.25*G
const WALL_P := 12.6*G
## The single span's clear (kit x -4.61..4.39 up to y 7) and the two-tier's
## upper opening's (x -4.62..4.38 from y 12.5 to 16.5), centred -0.11.
const CLEAR_MID := -0.11

const COMPS := [
	"TOOG","OOTG","TGOO","OGTT","TGO","OGT",
]

static func plan(rng: RandomNumberGenerator) -> Dictionary:
	var pieces: Array = []
	var ci := rng.randi_range(0,COMPS.size()-1)
	var comp: String = COMPS[ci]
	var k := comp.length()
	var gap_end := comp.ends_with("G")
	# t: the outward sign along x (the end structure on the -t side).
	var t := -1.0 if rng.randf() < 0.5 else 1.0
	var gatehouse := k == 3 and rng.randf() < 0.4
	var zs := -1.0 if rng.randf() < 0.5 else 1.0 # end structure forward or back
	var arm_mode: String = ["-z","+z","T"][rng.randi_range(0,2)]
	var arm_kind: String = "arcade" if rng.randf() < 0.6 else "wall"
	var t_stages := rng.randi_range(1,3)

	# Slot centres along x (u outward from the end structure, x = t*u).
	var xs: Array = []
	for i in k: xs.append(t*P*i)
	# The stretches: runs of T/O between gaps.
	var runs: Array = []
	var cur: Array = []
	for i in k:
		if comp[i] == "G":
			if not cur.is_empty(): runs.append(cur)
			cur = []
		else: cur.append(i)
	if not cur.is_empty(): runs.append(cur)

	var spans: Array = [] # {i, kind, x, yaw}
	for r: Array in runs:
		# Built T-first, so a single span leans on a two-tier's pier and never
		# the other way: in x order, from the end whose slot is a T.
		var by_x: Array = r.duplicate()
		by_x.sort_custom(func(a: int, b: int) -> bool: return float(xs[a]) < float(xs[b]))
		var dir := 1.0
		if comp[by_x.back()] == "T" and comp[by_x.front()] != "T": dir = -1.0
		if dir < 0.0: by_x.reverse()
		var yaw := 0.0 if dir > 0.0 else PI
		for j in by_x.size():
			var i: int = by_x[j]
			var tier := "two_tier" if comp[i] == "T" else "span"
			var id := StringName("aqueduct_%s_%s%s" % [tier,"" if j == 0 else "r_","abc"[rng.randi_range(0,2)]])
			pieces.append(_p(id,Basis(Vector3.UP,yaw).scaled(Vector3.ONE*S),Vector3(float(xs[i]),0.0,0.0),0.0,false,&"run%d" % r[0]))
			spans.append({"i":i,"kind":comp[i],"x":float(xs[i]),"yaw":yaw,"piece":pieces.size()-1})

	# The gaps: a broken stub on each standing pier beside it, the fallen
	# stones on the ground; past an outer gap, a lone pier.
	for i in k:
		if comp[i] != "G": continue
		var x: float = xs[i]
		for side: float in [-1.0,1.0]:
			# The pier at x+side*P/2 belongs to the slot on that side, if any.
			var j := i+(1 if side*t > 0.0 else -1)
			var has_run := j >= 0 and j < k and comp[j] != "G"
			var yaw := 0.0 if side < 0.0 else PI # the stub's own pier side
			if has_run:
				var id := StringName("aqueduct_broken_r_%s" % "abc"[rng.randi_range(0,2)])
				pieces.append(_p(id,Basis(Vector3.UP,yaw).scaled(Vector3.ONE*S),Vector3(x,0.0,0.0),0.0,false,&"run%d" % _run_of(runs,j)))
			elif j >= k:
				# The lone pier: a pier with its stub reaching back over the gap.
				var id := StringName("aqueduct_broken_%s" % "abc"[rng.randi_range(0,2)])
				pieces.append(_p(id,Basis(Vector3.UP,yaw).scaled(Vector3.ONE*S),Vector3(x,0.0,0.0),0.0))
		_debris(rng,pieces,x)
	# The short single-span end: its outer pier with a broken stub (not with a
	# gatehouse, which already makes it long).
	if k == 3 and comp.ends_with("O") and not gatehouse:
		var x_out: float = xs[k-1]+t*P
		var yaw := 0.0 if t > 0.0 else PI
		var id := StringName("aqueduct_broken_r_%s" % "abc"[rng.randi_range(0,2)])
		pieces.append(_p(id,Basis(Vector3.UP,yaw).scaled(Vector3.ONE*S),Vector3(x_out,0.0,0.0),0.0,false,&"run%d" % _run_of(runs,k-1)))
		_debris(rng,pieces,x_out+t*P*0.25,0.6)

	# The end structure at u = -P/2 (its pier hidden in it), off the line in z.
	var openings: Array = []
	var end_x := -t*P*0.5
	var ex: float # the arm's x
	var ez: float # the end structure's middle z
	var e_half: float # its half depth along z
	if gatehouse:
		# The portal gable along x from the end pier outward, a squat tower
		# base on its outer end.
		var plen := 12.6*G
		ez = zs*rng.randf_range(0.0,3.0)
		var yaw := 0.0 if t > 0.0 else PI
		var x0 := end_x-t*(plen-1.0)
		pieces.append(_p(&"gwall_portal_a",Basis(Vector3.UP,yaw).scaled(Vector3.ONE*G),Vector3(x0,0.0,ez),0.0,false,&"gate"))
		# Its door: kit x 1.95..10.45 from the piece's start, up to 10.5.
		var door_mid := x0+t*6.2*G
		openings.append({"at":Vector3(door_mid,8.0,ez),"size":Vector2(8.5*G-0.5,10.0*G)})
		ex = x0-t*(TH-0.5)
		pieces.append(_p(&"cath_tower_base_a",Basis.from_scale(Vector3.ONE*TG),Vector3(ex,0.0,ez),0.0,false,&"gate"))
		e_half = TH
	else:
		ex = end_x-t*(TH-2.0)
		ez = zs*rng.randf_range(3.5,7.0)
		e_half = TH
		var base := Basis.from_scale(Vector3.ONE*TG)
		pieces.append(_p(&"cath_tower_base_a",base,Vector3(ex,0.0,ez),0.0,false,&"tower"))
		var y := STAGE
		for s in t_stages:
			pieces.append(_p(&"cath_tower_stage_a",base,Vector3(ex,y,ez),0.3*(s+1),false,&"tower"))
			y += STAGE
		if t_stages >= 2:
			pieces.append(_p(&"cath_tower_belfry_a",base,Vector3(ex,y,ez),0.3*(t_stages+1),false,&"tower"))
			if t_stages == 3: pieces.append(_p(&"cath_tower_crown_a",base,Vector3(ex,y+BELFRY,ez),0.3*(t_stages+2),false,&"tower"))

	# The arm along z from the end structure's face.
	var arm_dirs: Array = [-1.0] if arm_mode == "-z" else ([1.0] if arm_mode == "+z" else [-1.0,1.0])
	for d: float in arm_dirs:
		var n := rng.randi_range(2,3) if arm_dirs.size() == 1 else rng.randi_range(1,2)
		var z0 := ez+d*e_half
		for j in n:
			if arm_kind == "arcade":
				# Built from the face outward: a full piece first, then ones
				# leaning on the last pier; x along d*z.
				var id: StringName = &"arcade_mid_a" if j == 0 else [&"arcade_mid_r_a",&"arcade_mid_r_a",&"arcade_mid_broken_r_a"][rng.randi_range(0,2)]
				var zc := z0+d*(6.8*G+ARC_P*j)
				pieces.append(_p(id,Basis(Vector3.UP,-d*PI*0.5).scaled(Vector3.ONE*G),Vector3(ex,0.0,zc),0.0,false,&"arm%d" % int(d)))
			else:
				var id: StringName = [&"gwall_plain_a",&"gwall_window_a",&"gwall_plain_b",&"gwall_edge_t_a",&"gwall_plain_c"][rng.randi_range(0,4)]
				if j == n-1 and rng.randf() < 0.5: id = &"gwall_edge_t_a"
				# A wall piece runs local x 0..12.6: along d*z from its start.
				var zs0 := z0+d*WALL_P*j
				pieces.append(_p(id,Basis(Vector3.UP,-d*PI*0.5).scaled(Vector3.ONE*G),Vector3(ex,0.0,zs0),0.0,false,&"arm%d" % int(d)))

	# The lines. Wide: the single span nearest the slots' middle that has no
	# two-tier span beside it.
	var mid := t*P*(k-1)*0.5
	var wide: Dictionary = {}
	var tight: Dictionary = {}
	for s: Dictionary in spans:
		var i: int = s.i
		var by_t := (i > 0 and comp[i-1] == "T") or (i < k-1 and comp[i+1] == "T")
		if s.kind == "O" and not by_t and (wide.is_empty() or absf(float(s.x)-mid) < absf(float(wide.x)-mid)): wide = s
	for s: Dictionary in spans:
		if s.kind == "T" and (tight.is_empty() or absf(float(s.x)-float(wide.x)) < absf(float(tight.x)-float(wide.x))): tight = s
	var c_of := func(s: Dictionary) -> float: return float(s.x)+(CLEAR_MID*S if float(s.yaw) == 0.0 else -CLEAR_MID*S)
	var shift: float = c_of.call(wide)
	var lines: Array = []
	lines.append({"at":Vector3(0.0,7.5,0.0),"size":Vector2(18.0,14.0)})
	# Tight: the upper tier's opening, its floor the lower deck (12.4 kit
	# units), its roof the upper arch (15.9), measured 26.0 to 33.3 m.
	lines.append({"at":Vector3(float(c_of.call(tight))-shift,14.1*S,0.0),"size":Vector2(18.0,7.0)})
	# Free: the gap, 10.8 m between the stubs, open to the sky.
	var gx: float = xs[comp.find("G")]
	lines.append({"at":Vector3(gx-shift,14.0,0.0),"size":Vector2(10.0,20.0)})
	for o: Dictionary in openings:
		lines.append({"at":(o.at as Vector3)-Vector3(shift,0.0,0.0),"size":o.size})

	# Move it so the wide line is x 0, then the rise: near (-z) first, out
	# from the wide line along x; the tower stages already step up.
	var z_lo := INF
	var z_hi := -INF
	for p: Dictionary in pieces:
		var xf: Transform3D = p.xf
		xf.origin.x -= shift
		p.xf = xf
		z_lo = minf(z_lo,xf.origin.z)
		z_hi = maxf(z_hi,xf.origin.z)
	var zspan := maxf(z_hi-z_lo,1.0)
	for p: Dictionary in pieces:
		var o: Vector3 = (p.xf as Transform3D).origin
		p.order = float(p.order)+clampf((o.z-z_lo)/zspan,0.0,1.0)*1.4+clampf(absf(o.x)/100.0,0.0,1.0)*1.2

	var variant: int = ci*1000+(100 if gatehouse else 0)+["-z","+z","T"].find(arm_mode)*10+(5 if arm_kind == "wall" else 0)+(0 if gatehouse else t_stages)
	return {"pieces":pieces,"openings":lines,"variant":variant,"turn":true,"skew":0.0,
		"comp":comp,"side":t,"gatehouse":gatehouse,"arm":arm_mode,"arm_kind":arm_kind,"stages":t_stages,"end_z":zs}

static func _run_of(runs: Array, i: int) -> int:
	for r: Array in runs:
		if r.has(i): return r[0]
	return i

## Fallen stones in a gap at x: an arch chunk lying out in front or behind,
## stumps of the pier tumbled, all on the ground (no solid).
static func _debris(rng: RandomNumberGenerator, pieces: Array, x: float, k := 1.0) -> void:
	var zf := (-1.0 if rng.randf() < 0.5 else 1.0)*rng.randf_range(9.0,14.0)
	# An arch stub fallen on its face, its 15 kit units lying out along z away
	# from the line (its 3.5 deep now its height), never across the gap.
	var lie := Basis(Vector3.UP,rng.randf_range(-0.35,0.35))*Basis(Vector3.RIGHT,PI*0.5*signf(zf))
	var id := StringName("aqueduct_broken_r_%s" % "abc"[rng.randi_range(0,2)])
	pieces.append(_p(id,lie.scaled(Vector3.ONE*S*0.8*k),Vector3(x+rng.randf_range(-4.0,4.0),1.6,zf),0.0,true))
	# Pier stones tumbled by the piers' feet, by the rubble (off the gap's middle).
	for j in rng.randi_range(1,2):
		var b := Basis(Vector3.UP,rng.randf()*TAU)
		var sx := -1.0 if rng.randf() < 0.5 else 1.0
		pieces.append(_p(&"aqueduct_stump_a",b.scaled(Vector3.ONE*S*k),Vector3(x+sx*rng.randf_range(6.0,9.0),0.3,rng.randf_range(-8.0,8.0)),0.0,true))

static func _p(id: StringName, b: Basis, at: Vector3, order: float, ground := false, group: Variant = null) -> Dictionary:
	var p := {"id":id,"kit":&"isle","xf":Transform3D(b,at),"order":order}
	if ground: p.ground = true
	if group != null: p.group = group
	return p
