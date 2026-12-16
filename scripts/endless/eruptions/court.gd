extends RefCounted
## The court (isle kit): a ruined cloister court with one corner still
## standing. An open court some 55 to 70 m across (wall line to wall line),
## entered from the near side, left by the far side, a tower standing tall at
## one corner with its walls meeting it at a right angle (two tiers by the
## tower, lower further off), the sides across from it low, broken or gone, a
## cloister arcade bay set in the court on the low side, fallen piers and
## columns lying on its floor.
##
## Varied in shape: the tower on either side, at the near or the far corner;
## the near side a great gothic arch, or a breach with a rose gable standing
## beside it; the far side a gothic arch, a round arcade arch or a breach; the
## arcade bay on the near side, across the middle or on the far side, one tier
## or two; the court square or long; the low side's outer wall broken or gone.
##
## Lines through it (the plane comes from -z):
## - wide: down x 0 from the near gate across the court and out the far one,
##   about 18.9 m clear between stone and 3 to 17 m up (the arch's springing
##   above, the fallen stone below);
## - tight: on the low side at x = -tower side * TIGHT_X, through the arcade
##   bay's arch (some 12 m wide, 2.5 to 9 m up), the near and far sides open
##   there; parallel to the wide line, lower and narrower.
## Both run along z, so turn true and skew 0 land the wide one on the heading.

## Nahanni's grow for the walls and the tower; the low walls' (0.825 of it).
const G := 1.6
const WG := G*0.825
## The great gothic arch's grow: 15.4 m clear from 2.5 to 13.9 m up, some
## 30 m tall (at 2.7 it stood 36 m over 18 m walls and set the court 63-88 m).
const SA := 2.2
## Where its opening's middle sits from its origin (kit units at kit y 1..6.3).
const ARCH_MID := 0.16
## The round arch (arcade_low_a) at the far side: 15.6 m clear to 18.6 m up.
const SF := 1.65
## The arcade bay's grow: its arch 12.3 m wide, 0.7 to 9 m up.
const SC := 1.3
## Half widths across x of the gates (m): arches, the round arch, the breach.
const ARCH_HALF := 7.34*SA+0.45
const ROUND_HALF := 6.76*SF
const BREACH := 8.6
## The rose gable's grow, its half width.
const SG := 1.15
const GABLE_HALF := 8.56*SG
## The arcade bay's half width (its piers' outsides).
const BAY_HALF := 6.73*SC
## A tower piece's half width at G (the base 4.4 kit units); its stack.
const TOWER_HALF := 4.4*G
const STAGE := 7.5*G
const BELFRY := 8.75*G
## A wall piece's length at G (12.6 kit units), its half thickness; a low
## edge piece's length at WG (10.7), its half thickness.
const WALL_LEN := 12.6*G
const WALL_HALF := 2.3*G
const EDGE_LEN := 10.7*WG
const EDGE_HALF := 2.3*WG
## How far a wall's top tier stops short of each end (m): past the shared
## code's 0.3 m reach for "rests on", so the tier rests on its own wall only
## and the tower and each wall stretch stand on their own ground (they step).
const TIER_TRIM := 0.6
## The lines: wide (half width, floor, ceiling) and tight (half width, floor,
## ceiling), m over the base.
const WIDE_HALF := 7.5
const WIDE := Vector2(3.0,13.5)
const TIGHT_HALF := 5.5
const TIGHT := Vector2(2.5,9.0)
## Fallen stone's grows: a pier 15.4 m long, a column 10.9 m; both 3.3 m high.
const FALL_PIER := 2.2
const FALL_COL := 0.7
## A toppled wall (gwall_edge_t_a at WG lying flat): how far it reaches in
## from the wall line (its 8.5 kit height), how high it lies (its thickness).
const TOPPLE_REACH := 8.5*WG
## The rise: the wave's length in order steps, near to far.
const WAVE := 3.0

static func plan(rng: RandomNumberGenerator) -> Dictionary:
	var pieces: Array = []
	var openings: Array = []
	var st := -1.0 if rng.randf() < 0.5 else 1.0 # the tower's side (x)
	var lo := -st # the low side, the tight line's
	var near_mode: String = ["arch","arch","gable"][rng.randi_range(0,2)]
	var far_mode: String = ["arch","round","breach","breach"][rng.randi_range(0,3)]
	var cz := -1.0 if rng.randf() < 0.5 else 1.0 # the tower's corner: near or far
	var arc_mode: String = ["near","mid","mid","far"][rng.randi_range(0,3)]
	var arc_two := rng.randf() < 0.4
	var long := rng.randf() < 0.45
	var lo_wall := rng.randf() < 0.6 # the low side's outer wall broken (else gone)
	var stages := rng.randi_range(1,2)
	var crown := stages == 2 and rng.randf() < 0.5

	# Each gate's half width on each side.
	var near_half := {st: ARCH_HALF if near_mode == "arch" else BREACH+GABLE_HALF*2.0+0.3, lo: ARCH_HALF if near_mode == "arch" else BREACH}
	var fh: float = {"arch":ARCH_HALF,"round":ROUND_HALF,"breach":BREACH}[far_mode]
	var far_half := {st: fh, lo: fh}
	# The flank wall by the tower when its gate is a breach.
	var t_gate_half: float = (near_half if cz < 0.0 else far_half)[st]
	var t_gate_mode: String = near_mode if cz < 0.0 else far_mode
	var flank := t_gate_mode == "breach"
	if flank: t_gate_half = BREACH+EDGE_LEN
	var o_gate_half: float = (far_half if cz < 0.0 else near_half)[st]
	# The tower side's wall line: the tower clear of its gate, the wall clear of the other.
	var xs := maxf(t_gate_half+0.3+TOWER_HALF,o_gate_half+0.3+WALL_HALF)
	xs = maxf(xs,BREACH+WALL_HALF+4.0)
	# The tight line's x on the low side: clear of both gates, the bay clear of its own.
	var arc_gate_half: float = {"near":near_half[lo],"far":far_half[lo],"mid":BREACH}[arc_mode]
	# (0.5 m off its gate: its top tier past the 0.3 m "rests on" reach, so the
	# bay and the gate's arch stand on their own ground.)
	var xt := maxf(maxf(BREACH+BAY_HALF,maxf(near_half[lo],far_half[lo])+TIGHT_HALF+0.6),arc_gate_half+0.5+BAY_HALF)
	var xo := xt+BAY_HALF+EDGE_HALF+0.6 # the low side's outer wall line (the bay's top tier clear of it)
	var d := (xs+xo)*0.5
	if long: d *= rng.randf_range(1.1,1.2)
	d = clampf(d,24.0,34.0)
	var span := 2.0*d
	var order := func(z: float) -> float: return clampf((z+d)/span,0.0,1.0)*WAVE

	# The near gate.
	if near_mode == "arch":
		_arch(rng,pieces,-d,order.call(-d))
	else:
		# The rose gable beside the breach on the tower side, its foot on the near wall line.
		var gx := st*(BREACH+0.3+GABLE_HALF)
		pieces.append(_p(&"gothic_rose_gable_a",Basis.from_scale(Vector3.ONE*SG),Vector3(gx,0.0,-d),order.call(-d)+0.2))
	openings.append({"at":Vector3(0.0,(WIDE.x+WIDE.y)*0.5,-d),"size":Vector2(2.0*WIDE_HALF,WIDE.y-WIDE.x)})
	# The far gate.
	match far_mode:
		"arch": _arch(rng,pieces,d,order.call(d))
		"round": pieces.append(_p(&"arcade_low_a",Basis(Vector3.UP,PI).scaled(Vector3.ONE*SF),Vector3(0.0,0.0,d),order.call(d)))

	# The tower at its corner, its stages and belfry.
	var tx := st*xs
	var tz := cz*d
	var to: float = order.call(tz)
	var base := Basis.from_scale(Vector3.ONE*G)
	pieces.append(_p(&"cath_tower_base_a",base,Vector3(tx,0.0,tz),to,false,&"tower"))
	var y := STAGE
	for s in stages:
		pieces.append(_p(&"cath_tower_stage_a",base,Vector3(tx,y,tz),to+0.3*(s+1),false,&"tower"))
		y += STAGE
	pieces.append(_p(&"cath_tower_belfry_a",base,Vector3(tx,y,tz),to+0.3*(stages+1),false,&"tower"))
	if crown: pieces.append(_p(&"cath_tower_crown_a",base,Vector3(tx,y+BELFRY,tz),to+0.3*(stages+2),false,&"tower"))

	# The tower side's wall along z from the tower toward the other end: two
	# tiers by the tower, then full, then low, stepping down; it stops short.
	var z0 := tz-cz*(TOWER_HALF+0.2)
	var room := span-TOWER_HALF-4.0
	var k := 0
	var run := 0.0
	# Fallen stone's footprints on the floor (Rect2, x by z), kept apart.
	var placed: Array = []
	var toppled := false
	while run+WALL_LEN*0.6 < room and k < 3:
		var len := WALL_LEN if k < 2 else EDGE_LEN
		var zs := z0-cz*run-(len if cz > 0.0 else 0.0) # the piece's -z end
		var oz: float = order.call(zs+len*0.5)
		var r := rng.randf()
		if k == 0:
			_along(pieces,[&"gwall_plain_a",&"gwall_plain_b",&"gwall_plain_c"][rng.randi_range(0,2)],tx,zs,G,oz,0.0,&"wall_t")
			# Its top tier a little short at both ends (TIER_TRIM), so it rests on its
			# own wall only: the tower and the next stretch stand on their own ground.
			_along(pieces,[&"gwall_plain_t_a",&"gwall_window_t_a"][rng.randi_range(0,1)],tx,zs,G,oz+0.4,11.25*G,&"wall_t",TIER_TRIM/WALL_LEN)
		elif k == 1 and r < 0.6:
			_along(pieces,[&"gwall_window_a",&"gwall_plain_b",&"gwall_plain_c"][rng.randi_range(0,2)],tx,zs,G,oz)
		elif k == 2 and r < 0.45:
			_along(pieces,&"gwall_edge_t_a",tx,zs,WG,oz)
		elif not toppled and (k == 1 or r < 0.8) and xs-1.0-TOPPLE_REACH >= WIDE_HALF+0.8:
			# The wall's next stretch toppled flat into the court where it broke.
			toppled = true
			placed.append(_topple(pieces,st,xs,zs+(len-EDGE_LEN)*0.5,oz+0.3))
		run += len
		k += 1
	# The tower's other wall, along its gate's side: the flank by a breach.
	if flank:
		_across(pieces,&"gwall_edge_a",st,xs-TOWER_HALF-0.3-EDGE_LEN,tz,WG,to+0.2)
	# A low stub by the other gate on the tower side, when it is a breach with room.
	var oz2 := -tz
	var o_mode: String = far_mode if cz < 0.0 else near_mode
	if o_mode == "breach" and xs-WALL_HALF-0.3 > BREACH+EDGE_LEN*0.9 and rng.randf() < 0.6:
		var len2 := minf(EDGE_LEN,xs-WALL_HALF-0.3-BREACH)
		_across(pieces,&"gwall_edge_t_a",st,BREACH,oz2,len2/10.5,order.call(oz2))

	# The arcade bay on the low side, its arch on the tight line.
	var za: float = {"near":-d,"far":d,"mid":rng.randf_range(-0.2,0.2)*d}[arc_mode]
	var ax := lo*xt
	pieces.append(_p(&"arcade_mid_a",Basis.from_scale(Vector3.ONE*SC),Vector3(ax,0.0,za),order.call(za),false,&"arcade"))
	if arc_two:
		pieces.append(_p([&"arcade_top_a",&"arcade_top_broken_a",&"arcade_top_r_a"][rng.randi_range(0,2)],Basis.from_scale(Vector3.ONE*SC),Vector3(ax,13.95*SC,za),order.call(za)+0.4,false,&"arcade"))
	openings.append({"at":Vector3(ax,(TIGHT.x+TIGHT.y)*0.5,za),"size":Vector2(2.0*TIGHT_HALF,TIGHT.y-TIGHT.x)})

	# The low side's outer wall: a broken run of low pieces, or gone.
	if lo_wall:
		var zb := -d+rng.randf_range(0.0,6.0)
		while zb < d-EDGE_LEN:
			# The ragged piece reaches back 3.8 kit units past its origin.
			var rag := rng.randf() < 0.5
			var id: StringName = &"gwall_edge_rt_a" if rag else &"gwall_edge_t_a"
			var len := (14.3 if rag else 10.5)*WG
			if rng.randf() < 0.6:
				_along(pieces,id,lo*xo,zb+(3.8*WG if rag else 0.0),WG,order.call(zb+len*0.5))
			zb += len+rng.randf_range(2.0,8.0)

	# Fallen stone on the court's floor, big enough to show over the grass (3.3
	# m), so off both lines: piers and columns lying roughly along the court,
	# in the bands between the lines and the walls.
	var n_fall := rng.randi_range(3,5)
	var lo_band := Vector2(WIDE_HALF+0.8,xt-TIGHT_HALF-0.8) # |x| on the low side
	var st_band := Vector2(WIDE_HALF+0.8,xs-WALL_HALF-0.5) # |x| on the tower side
	var bay_r := Rect2(ax-BAY_HALF-0.8,za-2.5*SC-0.8,2.0*BAY_HALF+1.6,5.0*SC+1.6)
	var tower_r := Rect2(tx-TOWER_HALF-0.8,tz-TOWER_HALF-0.8,2.0*TOWER_HALF+1.6,2.0*TOWER_HALF+1.6)
	var got := 0
	var tries := 0
	while got < n_fall and tries < 80:
		tries += 1
		var kind := rng.randi_range(0,2)
		var id: StringName
		var sc := FALL_PIER
		var xr := Vector2(-3.02,3.98) # local x (length) and z (width) extents, kit units
		var zr := Vector2(-0.72,0.79)
		var yoff := 0.0
		if kind == 0:
			id = &"gothic_fallen_pier_a"
		else:
			id = [&"span_col25_a",&"span_col25_snap_a"][rng.randi_range(0,1)]
			sc = FALL_COL
			xr = Vector2(-7.75,7.75)
			zr = Vector2(-2.36,2.36)
			yoff = 2.36*sc
		var side := st if rng.randf() < 0.5 else lo
		var band: Vector2 = st_band if side == st else lo_band
		# Roughly along the court (its length along z), a little askew.
		var yaw := PI*0.5*(1.0 if rng.randf() < 0.5 else -1.0)+rng.randf_range(-0.4,0.4)
		var px := side*rng.randf_range(band.x,band.y)
		var pz := rng.randf_range(-d+5.0,d-5.0)
		var at := Vector3(px,yoff,pz)
		var rc := _rect(xr*sc,zr*sc,yaw,at)
		# Its x span on its side, as |x| (inner, outer).
		var inner := rc.position.x if side > 0.0 else -rc.end.x
		var outer := rc.end.x if side > 0.0 else -rc.position.x
		var ok := inner >= band.x and outer <= band.y
		ok = ok and rc.position.y > -d+5.5 and rc.end.y < d-5.5 and not rc.intersects(tower_r) and not rc.intersects(bay_r)
		for q: Rect2 in placed:
			if q.grow(1.0).intersects(rc): ok = false
		if not ok: continue
		placed.append(rc)
		got += 1
		# A column's length runs along its x from 0: its middle on the spot.
		if kind != 0: at -=Basis(Vector3.UP,yaw)*Vector3(7.75*sc,0.0,0.0)
		pieces.append(_p(id,Basis(Vector3.UP,yaw).scaled(Vector3.ONE*sc),at,order.call(pz)+0.6,true))

	var variant: int = ["arch","gable"].find(near_mode)*100000+["arch","round","breach"].find(far_mode)*10000+(1 if cz > 0.0 else 0)*1000+["near","mid","far"].find(arc_mode)*100+(10 if long else 0)+(1 if lo_wall else 0)
	return {"pieces":pieces,"openings":openings,"variant":variant,"turn":true,"skew":0.0,
		"tower":{"side":st,"corner":cz,"stages":stages,"crown":crown},"near":near_mode,"far":far_mode,
		"arcade":{"at":arc_mode,"x":ax,"z":za,"two":arc_two},"long":long,"lo_wall":lo_wall,"size":Vector2(xs+xo,2.0*d),
		"tight_x":ax,"wide":WIDE,"tight":TIGHT}

static func _p(id: StringName, b: Basis, at: Vector3, order: float, ground := false, group: Variant = null) -> Dictionary:
	var p := {"id":id,"kit":&"isle","xf":Transform3D(b,at),"order":order}
	if ground: p.ground = true
	if group != null: p.group = group
	return p

## The xz footprint (x by z) of local extents xr (x) and zr (z) turned by yaw at `at`.
static func _rect(xr: Vector2, zr: Vector2, yaw: float, at: Vector3) -> Rect2:
	var b := Basis(Vector3.UP,yaw)
	var r := Rect2()
	var first := true
	for lx: float in [xr.x,xr.y]:
		for lz: float in [zr.x,zr.y]:
			var w := at+b*Vector3(lx,0.0,lz)
			var p := Vector2(w.x,w.z)
			if first: r = Rect2(p,Vector2.ZERO)
			else: r = r.expand(p)
			first = false
	return r

## A low wall stretch toppled flat into the court from the tower side's wall
## line (side st, |x| xs), running along +z from z: its top toward the
## middle, its thickness up. Loose debris. Returns its footprint.
static func _topple(pieces: Array, st: float, xs: float, z: float, order: float) -> Rect2:
	var b := Basis(Vector3.UP,-PI*0.5)*Basis(Vector3.RIGHT,st*PI*0.5)
	var x0 := st*(xs-1.0)
	pieces.append(_p(&"gwall_edge_t_a",b.scaled(Vector3.ONE*WG),Vector3(x0,2.3*WG-0.4,z),order,true))
	return Rect2(minf(x0,x0-st*TOPPLE_REACH),z,TOPPLE_REACH,10.5*WG)

## A great gothic arch across the wide line at z, its opening's middle on x 0.
static func _arch(rng: RandomNumberGenerator, pieces: Array, z: float, order: float) -> void:
	var id: StringName = [&"gothic_arch_a",&"gothic_arch_b"][rng.randi_range(0,1)]
	pieces.append(_p(id,Basis.from_scale(Vector3.ONE*SA),Vector3(-ARCH_MID*SA,0.0,z),order))

## A wall piece running along +z from z, its middle at x, y up.
## `trim`: the share of its length left off each end (a top tier kept clear of its neighbours).
static func _along(pieces: Array, id: StringName, x: float, z: float, g: float, order: float, y := 0.0, group: Variant = null, trim := 0.0) -> void:
	var len := 12.6*g
	pieces.append(_p(id,Basis(Vector3.UP,-PI*0.5).scaled(Vector3(g,g,g*(1.0-2.0*trim))),Vector3(x,y,z+len*trim),order,false,group))

## A wall piece running out across x on `side` from x_in, at z.
static func _across(pieces: Array, id: StringName, side: float, x_in: float, z: float, g: float, order: float) -> void:
	var yaw := 0.0 if side > 0.0 else PI
	pieces.append(_p(id,Basis(Vector3.UP,yaw).scaled(Vector3.ONE*g),Vector3(side*x_in,0.0,z),order))
