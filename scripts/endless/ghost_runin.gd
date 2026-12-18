extends RefCounted
## Where a chosen ghost line starts you (ghost_lines.gd `choose`): parked on
## the ground beside its plane, wingtip to wingtip, or, when nothing on the
## ground can reach it, flying just behind and beside it.
##
## - A line taped from the ground: both parked where it stood (row 0), the
##   player SIDE m to the flatter, clearer side.
## - A line taped in the air: a run-in is made in front of it: a strip of
##   flat, dry, clear turf behind the line's first point (searched back along
##   the way it starts, with some lateral room and a gentle curve), a take-off
##   roll on it (ROLL, the medium plane's full-throttle roll as measured), and
##   a climb (a Hermite curve) that joins row 0 with its position, way and
##   speed; the last BLEND s ease the pose (heading, pitch, bank, spin) to
##   row 0's. The climb must stay under CLIMB_MOST, keep CLEAR over the land
##   (and the strip's lanes and the climb clear of trees, rocks, ruins), and
##   the whole run-in take at most LONGEST s.
## - Else an air start: a LEAD s straight lead-in at row 0's way and speed,
##   the player AIR_BACK m behind and AIR_SIDE aside (the HUD counts it down).
##
## `plan` returns {kind: "ground"|"runin"|"air", rows: the run-in's rows
## (Array of PackedFloat32Array, line time from 0; empty for "ground"),
## begin: the time the recorded row 0 sits at, lift, park: {at: Vector3,
## heading} for the player (flying for "air"), side, and numbers for the
## proof (strip, secs, clear_min, ms, tried)}.

const Field = preload("res://scripts/endless/land_field.gd")
const MenuSpot = preload("res://scripts/endless/menu_spot.gd")
const PlaneStrip = preload("res://scripts/plane_strip.gd")

const RATE := 20.0
## Wingtip to wingtip: the player's lane this far aside of the ghost's (m).
const SIDE := 13.0
## The take-off roll (full throttle, medium; measured 1.82 s, 10.3 m, 11 m/s at the lift).
const ROLL_T := 1.8
const ROLL_V0 := 0.7
const ROLL_V1 := 11.0
const LIFT_PITCH := 0.22
## The climb leaves the ground this much over its slope (rad: the lift's rotation),
## and the steepest it may climb or dive along the way.
const LIFT_UP := 0.12
const CLIMB_MOST := 0.5
const DIVE_MOST := -0.35
## Over the land along the climb: this much at the most, CLIMB_OUT m a metre from the lift.
const CLEAR := 8.0
const CLIMB_OUT := 0.12
## The run-in may last this long at the most (s), roll and climb.
const LONGEST := 15.0
## The fastest the climb may turn and pitch (rad/s).
const TURN_MOST := 1.0
const NOD_MOST := 0.5
## The pose eased onto row 0's over the climb's last BLEND s.
const BLEND := 1.6
## bank = BANK_K * the heading's rate (the game's own, fitted on the samples: -0.48).
const BANK_K := -0.48
const BANK_MOST := 0.8
## The strip: the ghost's lane from STRIP_BACK behind where it stands to
## GHOST_AHEAD past the lift; the player's to PLAYER_AHEAD (a slow throttle rolls 30 m).
const STRIP_BACK := 6.0
const GHOST_AHEAD := 20.0
const PLAYER_AHEAD := 50.0
const STEP := 3.0
const SLOPE := 0.25
## Rolled uphill at most GRADE_UP overall, downhill GRADE_DOWN; across at most CROSS.
const GRADE_UP := 0.08
const GRADE_DOWN := 0.2
const CROSS := 0.2
const BUMP := 0.8
## The search: back from row 0 (m), across (m), the strip's turn off the line's way (rad).
const BACK_STEP := 15.0
const ACROSS := [0.0,-25.0,25.0,-50.0,50.0,-80.0,80.0,-120.0,120.0]
const TURNS := [0.0,-0.3,0.3]
## Air start.
const LEAD := 3.0
const AIR_BACK := 28.0
const AIR_SIDE := 12.0
## The lead-in keeps this far over the land when it can (m).
const AIR_CLEAR := 8.0
## A candidate past its cheap checks waits for the next slice when less than this is left of one (us).
const HALF_SLICE := 1500

## The plan for `line` ({rows, lift, ...} as ghost_lines.gd reads it) in
## `game`, all at once (drivers; the game steps a search over frames).
static func plan(game: Node, line: Dictionary) -> Dictionary:
	var s := search(game,line,true)
	while not advance(s,1 << 30): pass
	return s.result

## A search, spread over frames: `advance(s, budget_us)` each frame until it
## returns true; then `s.result` is the plan, with its cost: ms (work),
## wall_ms, slices and slowest_ms (the longest slice), tried and why (the
## candidates turned down, by reason).
static func search(game: Node, line: Dictionary, sync := false) -> Dictionary:
	return {"game":game,"line":line,"sync":sync,"result":{},"slices":0,"tried":0,"why":{},"phase":0,
		"began":Time.get_ticks_usec(),"work":0,"slowest":0,"each":[],"cands":[],"i":0,"trees":[],"trees_at":Vector3.ZERO,
		"trees_ready":false,"p0":Vector3.ZERO,"v0":Vector3.ZERO}

static func advance(s: Dictionary, budget_us: int) -> bool:
	var t0 := Time.get_ticks_usec()
	s.slices += 1
	var done := _advance(s,t0+budget_us)
	var used := Time.get_ticks_usec()-t0
	s.work += used
	s.slowest = maxi(int(s.slowest),used)
	(s.each as Array).append(snappedf(used/1000.0,0.1))
	if done:
		var r: Dictionary = s.result
		r["ms"] = int(s.work)/1000.0
		r["wall_ms"] = (Time.get_ticks_usec()-int(s.began))/1000.0
		r["slices"] = s.slices
		r["slowest_ms"] = int(s.slowest)/1000.0
		r["each_ms"] = s.each
		r["took"] = s.get("took",{})
		r["tried"] = s.tried
		r["why"] = s.why
	return done

static func _advance(s: Dictionary, until: int) -> bool:
	var game: Node = s.game
	var line: Dictionary = s.line
	var r0 := line.rows[0] as PackedFloat32Array
	if s.phase == 0:
		if r0[11] > 0.5:
			_stand_round(s,Vector3(r0[1],r0[2],r0[3]),PLAYER_AHEAD+40.0)
			s.phase = 2
			return false
		var j := _join(line)
		s.p0 = j[0]
		s.v0 = j[1]
		_stand_round(s,s.p0,(LONGEST-ROLL_T)*(ROLL_V1+(s.v0 as Vector3).length())*0.5+80.0)
		s.phase = 3
		return false
	if s.phase == 3:
		s.cands = _candidates(line,s.p0,s.v0)
		s.phase = 1
		return false
	if s.phase == 2:
		if not _trees_done(s): return false
		s.result = _ground(game,line)
		return true
	# The trees' blocks stood in a slice of their own once built.
	if not s.trees_ready and _trees_done(s): return false
	var cands: Array = s.cands
	while int(s.i) < cands.size():
		if Time.get_ticks_usec() > until: return false
		var got := _try(s,cands[s.i],until)
		if got.has("wait"): return false
		s.i += 1
		s.tried += 1
		if got.has("no"):
			s.why[got.no] = int(s.why.get(got.no,0))+1
			continue
		s.result = got
		return true
	s.result = _air(game,line)
	return true

## What stands round `at` within `reach`: the trees' blocks asked of the
## workers (`_trees_done`), the rest (cheap) now.
static func _stand_round(s: Dictionary, at: Vector3, reach: float) -> void:
	var game: Node = s.game
	for part_name: String in ["arches","rocks","halls","tunnels","placed"]:
		var part: Variant = game.get(part_name)
		if part != null: (part as Node).prime(at)
	s.trees_at = at
	var trees: Variant = game.get("trees")
	if trees != null and (trees as Node).has_method("near_begin"): s.trees = trees.near_begin(at,reach)
	else: s.trees_ready = true

## Time spent by part (ms, the most in one go), for the proof.
static func _took(s: Dictionary, part: String, t0: int) -> void:
	if not s.has("took"): s["took"] = {}
	s.took[part] = maxf(float(s.took.get(part,0.0)),(Time.get_ticks_usec()-t0)/1000.0)

static func _trees_done(s: Dictionary) -> bool:
	if s.trees_ready: return true
	s.trees_ready = s.game.trees.near_end(s.trees,s.trees_at,s.sync)
	return s.trees_ready

## One candidate: the plan, {no: why not}, or {wait: true} (the trees aren't stood yet).
static func _try(s: Dictionary, c: Dictionary, until: int) -> Dictionary:
	var game: Node = s.game
	var line: Dictionary = s.line
	var p0: Vector3 = s.p0
	var v0: Vector3 = s.v0
	var field: RefCounted = game.field
	var lift: Vector2 = c.lift
	var hs := float(c.h)
	var fwd := Vector2(-sin(hs),-cos(hs))
	var ground := MenuSpot._turf(field,lift)
	if is_nan(ground): return {"no":"wet"}
	var horiz := Vector2(p0.x,p0.z).distance_to(lift)
	var rise := p0.y-ground
	if rise > horiz*CLIMB_MOST*0.8 or rise < horiz*DIVE_MOST*0.8: return {"no":"steep"}
	# The strip: the ghost stands ROLL's length behind the lift. A quick
	# look at its ends first, then all of it.
	var stand := lift-fwd*_roll_len()
	var a_y := MenuSpot._turf(field,stand-fwd*STRIP_BACK)
	var b_y := MenuSpot._turf(field,lift+fwd*GHOST_AHEAD)
	var length := STRIP_BACK+_roll_len()+GHOST_AHEAD
	if is_nan(a_y) or is_nan(b_y) or b_y-a_y > GRADE_UP*length+BUMP or a_y-b_y > GRADE_DOWN*length+BUMP: return {"no":"strip"}
	if _lane(game,stand,hs,-STRIP_BACK,_roll_len()+GHOST_AHEAD,false) == INF: return {"no":"strip"}
	# The rest is dear: in a slice of its own when this one is half spent.
	if Time.get_ticks_usec() > until-HALF_SLICE: return {"wait":true}
	var t1 := Time.get_ticks_usec()
	var path: Dictionary
	if s.has("pend") and int(s.pend.i) == int(s.i): path = s.pend.path
	else:
		path = _climb(game,stand,hs,p0,v0,line)
		s["pend"] = {"i":s.i,"path":path}
	_took(s,"climb",t1)
	if path.is_empty(): return {"no":"climb"}
	if Time.get_ticks_usec() > until-HALF_SLICE: return {"wait":true}
	# Things standing: the strip's lanes and the climb.
	t1 = Time.get_ticks_usec()
	var ready := _trees_done(s)
	_took(s,"trees",t1)
	if not ready: return {"wait":true}
	t1 = Time.get_ticks_usec()
	if _lane(game,stand,hs,-STRIP_BACK,_roll_len()+GHOST_AHEAD,true) == INF: return {"no":"standing"}
	var side := _pick_side(game,stand,hs)
	if side == 0.0: return {"no":"side"}
	if _climb_blocked(game,path,fwd,side): return {"no":"climb_blocked"}
	_took(s,"standing",t1)
	return {"kind":"runin","rows":path.rows,"begin":float(path.begin),"lift":ROLL_T,"side":side,
		"park":{"at":_beside(stand,hs,side),"heading":hs},"strip":stand,"secs":float(path.begin),"clear_min":float(path.clear_min)}

# --- Taped from the ground ---------------------------------------------------------

static func _ground(game: Node, line: Dictionary) -> Dictionary:
	var r0 := line.rows[0] as PackedFloat32Array
	var at := Vector2(r0[1],r0[3])
	var h := float(r0[4])
	var side := _pick_side(game,at,h)
	if side == 0.0: side = 1.0
	return {"kind":"ground","rows":[],"begin":0.0,"lift":float(line.lift),"side":side,
		"park":{"at":_beside(at,h,side),"heading":h},"strip":at,"secs":float(line.lift),"clear_min":NAN}

static func _beside(at: Vector2, h: float, side: float) -> Vector3:
	var right := Vector2(cos(h),-sin(h))
	var p := at+right*side*SIDE
	return Vector3(p.x,0.0,p.y)

## The side (+1 right, -1 left) whose lane is flat, dry and clear; the
## flatter of the two when both are; 0 when neither.
static func _pick_side(game: Node, at: Vector2, h: float) -> float:
	var best := 0.0
	var best_rough := INF
	for side: float in [1.0,-1.0]:
		var rough := _lane(game,at+Vector2(cos(h),-sin(h))*side*SIDE,h,-STRIP_BACK,PLAYER_AHEAD,true)
		if rough < best_rough:
			best_rough = rough
			best = side
	return best

## Why lanes failed (for the proof).
static var lane_no := {}
static func _no(why: String) -> float:
	lane_no[why] = int(lane_no.get(why,0))+1
	return INF

static func _nc(why: String) -> Dictionary:
	_no("climb_"+why)
	return {}

## A lane of turf from `from` to `to` m along heading `h` from `at`: how
## rough it is (its most off a straight grade, m, plus its grade), or INF if
## it is wet, steeper than GRADE_UP / GRADE_DOWN overall or SLOPE a step (along or across),
## bumpier than BUMP off its grade, or (with `solid`) has something standing in it.
static func _lane(game: Node, at: Vector2, h: float, from: float, to: float, solid: bool) -> float:
	var field: RefCounted = game.field
	var fwd := Vector2(-sin(h),-cos(h))
	var right := Vector2(-fwd.y,fwd.x)
	var mid := PackedFloat32Array()
	var d := from
	while d <= to+0.001:
		var c := at+fwd*d
		var y := MenuSpot._turf(field,c)
		if is_nan(y): return _no("wet")
		if not mid.is_empty() and absf(y-mid[-1]) > SLOPE*STEP: return _no("step")
		mid.append(y)
		for across: float in [-4.0,4.0]:
			var q := c+right*across
			var y2 := MenuSpot._turf(field,q)
			if is_nan(y2) or absf(y2-y) > CROSS*4.0: return _no("cross")
		if solid:
			for across: float in [-4.0,0.0,4.0]:
				var q := c+right*across
				if game._blocked(Vector3(q.x,y+1.2,q.y)): return INF
		d += STEP
	var grade := (mid[-1]-mid[0])/maxf(to-from,1.0)
	if grade > GRADE_UP or grade < -GRADE_DOWN: return _no("grade")
	var bump := 0.0
	for i in mid.size():
		bump = maxf(bump,absf(mid[i]-lerpf(mid[0],mid[-1],float(i)/maxf(mid.size()-1,1))))
	if bump > BUMP: return _no("bump")
	return bump+absf(grade)*3.0

# --- Taped in the air: the run-in ----------------------------------------------------

## Row 0's position and its velocity (from the first rows' motion).
static func _join(line: Dictionary) -> Array:
	var rows: Array = line.rows
	var a := rows[0] as PackedFloat32Array
	var k := 1
	var b := rows[k] as PackedFloat32Array
	var p0 := Vector3(a[1],a[2],a[3])
	var v := (Vector3(b[1],b[2],b[3])-p0)/maxf(b[0]-a[0],0.001)
	if v.length() < 3.0:
		v = Basis.from_euler(Vector3(a[5],a[4],0.0))*Vector3.FORWARD*maxf(a[8],8.0)
	return [p0,v]

## Every candidate lift point and strip heading, cheapest run-in first: back
## along the line's way from row 0, across it, the strip along the way,
## aimed at row 0, halfway, or a little off.
static func _candidates(line: Dictionary, p0: Vector3, v0: Vector3) -> Array:
	var speed0 := v0.length()
	var flat := Vector2(v0.x,v0.z)
	var h_row := float((line.rows[0] as PackedFloat32Array)[4])
	var dir0 := flat.normalized() if flat.length() > 0.5 else Vector2(-sin(h_row),-cos(h_row))
	var h0 := atan2(-dir0.x,-dir0.y)
	var most_air := (LONGEST-ROLL_T)*(ROLL_V1+speed0)*0.5
	var cands: Array = []
	var back := 30.0
	while back <= most_air:
		for across: float in ACROSS:
			var l2 := Vector2(p0.x,p0.z)-dir0*back+Vector2(-dir0.y,dir0.x)*across
			var to := Vector2(p0.x,p0.z)-l2
			var aim := atan2(-to.x,-to.y)
			var ways: Array = []
			for hs: float in [h0,aim,h0+wrapf(aim-h0,-PI,PI)*0.5,h0+TURNS[1],h0+TURNS[2]]:
				var dup := false
				for w: float in ways: dup = dup or absf(wrapf(w-hs,-PI,PI)) < 0.06
				if not dup: ways.append(hs)
			var chord := to.length()
			for hs: float in ways:
				cands.append({"lift":l2,"h":hs,"cost":chord/(ROLL_V1+speed0)*2.0+absf(across)/30.0+absf(wrapf(hs-aim,-PI,PI))*4.0})
		back += BACK_STEP
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.cost) < float(b.cost))
	return cands

static func _roll_len() -> float:
	return (ROLL_V0+ROLL_V1)*0.5*ROLL_T

## The roll's pitch at share `k` of it: sat on the tail, tail up, rotating.
static func _roll_pitch(rest: float, k: float) -> float:
	if k < 0.5: return lerpf(rest,0.04,smoothstep(0.0,0.5,k))
	return lerpf(0.04,LIFT_PITCH,smoothstep(0.6,1.0,k))

## The run-in's rows from standing at `stand` (heading `hs`) to row 0, or {}
## if the climb is too steep, too long or through the land: {rows, begin, clear_min}.
static func _climb(game: Node, stand: Vector2, hs: float, p0: Vector3, v0: Vector3, line: Dictionary) -> Dictionary:
	var field: RefCounted = game.field
	var r0 := line.rows[0] as PackedFloat32Array
	var hfn := func(p: Vector2) -> float: return float(field.height(p.x,p.y))
	var fwd2 := Vector2(-sin(hs),-cos(hs))
	var lift2 := stand+fwd2*_roll_len()
	var lift_rest := PlaneStrip.rest(hfn,lift2,hs)
	var lift := Vector3(lift2.x,lift_rest.w+PlaneStrip.contact(LIFT_PITCH),lift2.y)
	var speed0 := v0.length()
	var chord := lift.distance_to(p0)
	# Off the wheels LIFT_UP over the way it was rolling (the ground's slope).
	var before2 := lift2-fwd2*1.0
	var before := Vector3(before2.x,PlaneStrip.rest(hfn,before2,hs).w+PlaneStrip.contact(LIFT_PITCH),before2.y)
	var slope := (lift-before).normalized()
	var up0 := asin(clampf(slope.y,-1.0,1.0))+LIFT_UP
	var d0 := Vector3(fwd2.x*cos(up0),sin(up0),fwd2.y*cos(up0))
	var d1 := v0.normalized()
	# Arc length of the curve (a fine table, also used to walk it at speed).
	var n := 120
	var pts := PackedVector3Array()
	var arc := PackedFloat32Array()
	var acc := 0.0
	for i in n+1:
		var u := float(i)/n
		var q := _hermite(lift,d0*chord,p0,d1*chord,u)
		if i > 0: acc += q.distance_to(pts[i-1])
		pts.append(q)
		arc.append(acc)
	var air_t := 2.0*acc/(ROLL_V1+speed0)
	if ROLL_T+air_t > LONGEST: return _nc("long")
	# The climb's way and the land under it.
	var clear_min := INF
	var last_w := d0
	for i in range(1,n+1):
		var q := pts[i]
		var w := (q-pts[i-1]).normalized()
		var up := asin(clampf(w.y,-1.0,1.0))
		if up > CLIMB_MOST or up < DIVE_MOST: return _nc("up")
		# How fast it turns and pitches there, at the speed it will have.
		var seg := maxf(arc[i]-arc[i-1],0.001)
		var v := lerpf(ROLL_V1,speed0,arc[i]/maxf(acc,1.0))
		var turn := absf(wrapf(atan2(-w.x,-w.z)-atan2(-last_w.x,-last_w.z),-PI,PI))/seg*v
		var nod := absf(up-asin(clampf(last_w.y,-1.0,1.0)))/seg*v
		last_w = w
		if turn > TURN_MOST: return _nc("turn")
		if nod > NOD_MOST: return _nc("nod")
		var s := Vector2(q.x-lift.x,q.z-lift.z).length()
		var land := float(field.height(q.x,q.z))
		var c := q.y-land
		clear_min = minf(clear_min,c) if s > 25.0 else clear_min
		if c < minf(CLEAR,0.4+s*CLIMB_OUT) and s > 3.0: return _nc("land")
	var rows: Array = []
	# The roll: ROLL_T s, the medium plane's full-throttle roll.
	var rest0 := PlaneStrip.rest(hfn,stand,hs)
	var k := 0
	while k/RATE < ROLL_T-0.0001:
		var t := k/RATE
		var x := t/ROLL_T
		var v := lerpf(ROLL_V0,ROLL_V1,x) if k > 0 else 0.0
		var dist := (ROLL_V0*t+(ROLL_V1-ROLL_V0)*t*t/(2.0*ROLL_T)) if k > 0 else 0.0
		var p2 := stand+fwd2*dist
		var r := PlaneStrip.rest(hfn,p2,hs)
		var pitch := _roll_pitch(rest0.y,x)
		rows.append(_row(t,Vector3(p2.x,r.w+PlaneStrip.contact(pitch),p2.y),hs,pitch,r.z*(1.0-x),0.0,v,r0,1.0))
		k += 1
	# The climb: walked at a speed eased from the lift's to row 0's.
	var prev_h := hs
	var bank_s := 0.0
	var m := 0
	while true:
		var tau := m/RATE
		if tau >= air_t-0.02: break
		var x := tau/air_t
		var s := ROLL_V1*tau+(speed0-ROLL_V1)*air_t*(x*x*x-x*x*x*x*0.5)
		var u := _u_at(arc,s)
		var q := _hermite(lift,d0*chord,p0,d1*chord,u)
		var tan := _hermite_d(lift,d0*chord,p0,d1*chord,u).normalized()
		var h := atan2(-tan.x,-tan.z)
		var pitch := asin(clampf(tan.y,-1.0,1.0))
		# Rotated at the lift: the nose eases from LIFT_PITCH to the climb's way.
		pitch += (LIFT_PITCH-asin(clampf(d0.y,-1.0,1.0)))*(1.0-smoothstep(0.0,1.2,tau))
		var hdot := wrapf(h-prev_h,-PI,PI)*RATE if m > 0 else 0.0
		prev_h = h
		bank_s = lerpf(bank_s,clampf(BANK_K*hdot,-BANK_MOST,BANK_MOST),0.35)
		var bank := bank_s
		# The last BLEND s: onto row 0's pose.
		var w := smoothstep(air_t-BLEND,air_t,tau)
		h = lerp_angle(h,r0[4],w)
		pitch = lerp_angle(pitch,r0[5],w)
		bank = lerp_angle(bank,r0[6],w)
		var spin := lerp_angle(0.0,r0[7],w)
		var v := ROLL_V1+(speed0-ROLL_V1)*smoothstep(0.0,1.0,x)
		v = lerpf(v,r0[8],w)
		rows.append(_row(ROLL_T+tau,q,h,pitch,bank,spin,v,r0,0.0))
		m += 1
	return {"rows":rows,"begin":ROLL_T+air_t,"clear_min":clear_min}

static func _row(t: float, p: Vector3, h: float, pitch: float, bank: float, spin: float, v: float, r0: PackedFloat32Array, ground: float) -> PackedFloat32Array:
	return PackedFloat32Array([t,p.x,p.y,p.z,h,pitch,bank,spin,v,r0[9],r0[10],ground])

## Something standing in the climb, or in the player's way beside it for its first stretch.
static func _climb_blocked(game: Node, path: Dictionary, fwd: Vector2, side: float) -> bool:
	var right := Vector3(-fwd.y,0.0,fwd.x)
	var rows: Array = path.rows
	for i in range(0,rows.size(),2):
		var r := rows[i] as PackedFloat32Array
		if r[11] > 0.5: continue
		var q := Vector3(r[1],r[2],r[3])
		if game._blocked(q) or game._blocked(q+Vector3.DOWN*2.5): return true
		# The player beside it for the first 5 s of the climb.
		if r[0] < ROLL_T+5.0 and game._blocked(q+right*side*SIDE): return true
	return false

static func _hermite(p0: Vector3, m0: Vector3, p1: Vector3, m1: Vector3, u: float) -> Vector3:
	var u2 := u*u
	var u3 := u2*u
	return p0*(2.0*u3-3.0*u2+1.0)+m0*(u3-2.0*u2+u)+p1*(-2.0*u3+3.0*u2)+m1*(u3-u2)

static func _hermite_d(p0: Vector3, m0: Vector3, p1: Vector3, m1: Vector3, u: float) -> Vector3:
	var u2 := u*u
	return p0*(6.0*u2-6.0*u)+m0*(3.0*u2-4.0*u+1.0)+p1*(-6.0*u2+6.0*u)+m1*(3.0*u2-2.0*u)

## The curve's parameter at arc length `s` (the table's 0..1).
static func _u_at(arc: PackedFloat32Array, s: float) -> float:
	var n := arc.size()-1
	if s <= 0.0: return 0.0
	if s >= arc[n]: return 1.0
	var i := arc.bsearch(s)
	var a := arc[i-1]
	var b := arc[i]
	return (float(i-1)+(s-a)/maxf(b-a,0.0001))/n

# --- The air start -------------------------------------------------------------------

## A LEAD s straight lead-in at row 0's way and speed; the player behind and aside.
static func _air(game: Node, line: Dictionary) -> Dictionary:
	var r0 := line.rows[0] as PackedFloat32Array
	var j := _join(line)
	var p0: Vector3 = j[0]
	var v0: Vector3 = j[1]
	var speed := v0.length()
	var way := v0.normalized()
	var length := speed*LEAD
	# Along row 0's way; if that runs into the land (a line that starts
	# low over rising land behind it), a lead-in that comes in level or down
	# onto it and bends onto its way.
	var best: Array = []
	var best_clear := -INF
	for dip: float in [NAN,0.0,-0.15,-0.3,0.2]:
		var lead_way := way if is_nan(dip) else Vector3(way.x,0.0,way.z).normalized()*cos(dip)+Vector3.UP*sin(dip)
		var from := p0-lead_way*length
		var clear := INF
		for i in 13:
			var q := _hermite(from,lead_way*length,p0,way*length,i/12.0)
			clear = minf(clear,q.y-float(game.field.height(q.x,q.z)))
		if clear > best_clear:
			best_clear = clear
			best = [from,lead_way]
		if clear >= AIR_CLEAR: break
	var from: Vector3 = best[0]
	var lead_way: Vector3 = best[1]
	var rows: Array = []
	var k := 0
	var nose := float(r0[5])-asin(clampf(way.y,-1.0,1.0))
	while k/RATE < LEAD-0.0001:
		var t := k/RATE
		var u := t/LEAD
		var p := _hermite(from,lead_way*length,p0,way*length,u)
		var tan := _hermite_d(from,lead_way*length,p0,way*length,u).normalized()
		var w := smoothstep(LEAD-1.0,LEAD,t)
		rows.append(_row(t,p,r0[4],asin(clampf(tan.y,-1.0,1.0))+nose,lerp_angle(0.0,r0[6],w),lerp_angle(0.0,r0[7],w),r0[8],r0,0.0))
		k += 1
	var h := float(r0[4])
	var flat := Vector2(lead_way.x,lead_way.z).normalized()
	var right := Vector2(-flat.y,flat.x)
	var side := 1.0
	var at2 := Vector2(from.x,from.z)-flat*AIR_BACK+right*side*AIR_SIDE
	var at := Vector3(at2.x,from.y-lead_way.y*AIR_BACK,at2.y)
	at.y = maxf(at.y,float(game.field.height(at.x,at.z))+AIR_CLEAR)
	return {"kind":"air","rows":rows,"begin":LEAD,"lift":0.0,"side":side,"speed":r0[8],
		"park":{"at":at,"heading":h,"pitch":asin(clampf(lead_way.y,-1.0,1.0)),"speed":speed},"strip":null,"secs":LEAD,"clear_min":best_clear,"tried":0}
