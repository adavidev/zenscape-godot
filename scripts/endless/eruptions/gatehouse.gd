extends RefCounted
## The gatehouse (isle kit): a tall gate across the plane's way, a curtain wall
## with a window running off one side of it, something different on the other.
##
## - The gate: a portal (gwall_portal_a, grown GS) square across the line at
##   z 0. Flanked by two stubs of unequal height (on side -s a wall stub at
##   GS, one or two tiers or low; on side s the curtain's first wall in two
##   tiers), or by one tower, on the curtain's side (the curtain springing from
##   it) or on the other (the curtain springing from the portal). Maybe a
##   second, inner portal 34-40 m behind the first on the same line, a low side
##   wall on the curtain's side joining the two.
## - The curtain on side s: one or two walls (Nahanni's G) out along x, one of
##   them the window wall; then lower walls (the aisle walls' WG) turning back
##   along +z behind the gate, forward along -z toward the plane, a dog-leg
##   (a return along z, then on along x) or bent out at an angle, ending in a
##   ragged piece laid so its broken end points on out.
## - The other side (-s), set against it: a tower stub behind the gate (a
##   base, maybe one stage, or its stage lying beside it), a fallen stretch
##   (walls toppled flat toward the plane in front of the gate's side), or a
##   lancet wall standing a little in front of or behind the gate line, past
##   its flank.
##
## Lines through it (the plane comes from -z):
## - the gate, wide: x 0, 17 m clear between the door's jambs up to 21.8 m
##   (the door narrows above; the portal 45 m tall); through the inner portal too;
## - the window, tight: through the curtain's window wall at x = window.x,
##   13.6 m clear 2.5 to 8 m up, narrowing to 10.4 m by 11 m up;
## - the lancet, tightest (when there is one): 14.4 m clear 6.7 to 13.4 m up.
## The plan's box is 90-150 m across x: the curtain makes it wide.

## The gate's grow (the door 8.5 kit units clear as boxes: 17 m; at 2.2 the
## 50 m portal towered over the 18 m curtain), the
## curtain's (Nahanni's), its lower far stretch's, the towers', the lancet's.
const GS := 2.0
const G := 1.6
const WG := G*0.825
const TG := 2.0
const LG := 2.4
## The door's middle in the portal's kit x (its jambs' boxes at 1.95..10.45).
const DOOR_C := 6.2
## A wall piece's slot along its run (kit units), a tier's height.
const SLOT := 12.6
const TIER := 11.25
## A tower's half width (base boxes -4.44..4.56) and stack pitch at TG.
const TOWER_HALF := 4.6*TG
const STAGE := 7.5*TG
## The window's middle along its wall (kit), the lancet opening's off its origin.
const WINDOW_C := 6.2
const LANCET_C := 0.13

static func plan(rng: RandomNumberGenerator) -> Dictionary:
	var pieces: Array = []
	var openings: Array = []
	var s := -1.0 if rng.randf() < 0.5 else 1.0 # the curtain's side
	var flank: String = ["stubs","stubs","tower_s","tower_o"][rng.randi_range(0,3)]
	var turn_to: String = ["back","front","dogleg","dogleg","angle"][rng.randi_range(0,4)]
	var other: String = ["tower","fallen","lancet"][rng.randi_range(0,2)]
	if flank == "tower_o" and other == "tower": other = "fallen"
	var inner := rng.randf() < 0.4
	var dz := -1.0 if rng.randf() < 0.5 else 1.0 # which way a dog-leg or a bend goes

	# The gate: the portal, the door on the line.
	var gate := Basis.from_scale(Vector3.ONE*GS)
	pieces.append(_p(&"gwall_portal_a",gate,Vector3(-DOOR_C*GS,0.0,0.0),0.0,false,&"gate"))
	openings.append({"at":Vector3(0.0,11.0,0.0),"size":Vector2(16.4,20.0)})
	# How far the stone reaches from the line on each side, as it grows (m).
	var edge := {s:_edge(s),-s:_edge(-s)}
	var tower := {}
	var tall_first := false
	if flank == "stubs":
		# Side -s: one GS stub, two tiers, one or low; side s: the curtain's first wall in two tiers.
		var st := Vector3(-s*_edge(-s),0.0,0.0)
		var od := Vector3(-s,0.0,0.0)
		var r := rng.randf()
		if r < 0.4:
			_run(pieces,[&"gwall_plain_a",&"gwall_plain_b"][rng.randi_range(0,1)],st,od,GS,0.3,0.0,&"gate")
			_tier(pieces,[&"gwall_plain_t_a",&"gwall_edge_t_a",&"gwall_plain_rt_a"][rng.randi_range(0,2)],st,od,GS,0.6,&"gate")
			edge[-s] = _edge(-s)+SLOT*GS
		elif r < 0.7:
			_run(pieces,[&"gwall_plain_c",&"gwall_plain_a"][rng.randi_range(0,1)],st,od,GS,0.35,0.0,&"gate")
			edge[-s] = _edge(-s)+SLOT*GS
		else:
			_run(pieces,&"gwall_edge_t_a",st,od,GS,0.35,0.0,&"gate")
			edge[-s] = _edge(-s)+10.5*GS
		tall_first = true
	else:
		var ts := s if flank == "tower_s" else -s
		var stages := rng.randi_range(1,2)
		var belfry := stages == 2 or rng.randf() < 0.4
		_tower(pieces,ts*(_edge(ts)+TOWER_HALF+0.3),0.0,stages,belfry,0.3,&"gate_tower")
		edge[ts] = _edge(ts)+2.0*TOWER_HALF+0.3
		tower = {"side":ts,"stages":stages,"belfry":belfry}
		# With the tower on the curtain's side, the far flank low or gone.
		if ts == s and rng.randf() < 0.5:
			_run(pieces,&"gwall_edge_t_a",Vector3(-s*_edge(-s),0.0,0.0),Vector3(-s,0.0,0.0),GS,0.35,0.0,&"gate")
			edge[-s] = _edge(-s)+10.5*GS

	# The curtain on side s: one or two walls at G, one the window wall.
	var n1 := 2 if flank != "tower_s" and rng.randf() < 0.4 else 1
	var w_at := rng.randi_range(0,n1-1)
	var at := Vector3(s*float(edge[s]),0.0,0.0)
	var dir := Vector3(s,0.0,0.0)
	var o := 0.5
	var window := Vector3.ZERO
	for i in n1:
		var id: StringName = [&"gwall_plain_a",&"gwall_plain_b",&"gwall_plain_c"][rng.randi_range(0,2)]
		if i == w_at:
			id = &"gwall_window_a"
			window = at+dir*WINDOW_C*G
		var grp: StringName = &"curtain%d" % i
		_run(pieces,id,at,dir,G,o,0.0,grp)
		if i == 0 and (tall_first or rng.randf() < 0.3):
			# A second tier on the first wall (a window over the window, or a ragged top).
			var top: StringName = &"gwall_window_t_a" if id == &"gwall_window_a" and rng.randf() < 0.6 else [&"gwall_plain_t_a",&"gwall_plain_rt_a"][rng.randi_range(0,1)]
			_tier(pieces,top,at,dir,G,o+0.3,grp)
		at += dir*SLOT*G
		o += 0.3
	openings.append({"at":Vector3(window.x,5.0,window.z),"size":Vector2(12.0,7.0)})

	# Then lower (WG), turning: back along +z, forward along -z, a dog-leg, or bent.
	var low: Array[StringName] = [&"gwall_plain_t_a",&"gwall_edge_t_a",&"gwall_plain_c"]
	if turn_to == "back" or turn_to == "front":
		var zd := 1.0 if turn_to == "back" else -1.0
		# Turn the corner: the run stands just past the curtain's end, across its thickness.
		at += Vector3(s*2.3*WG,0.0,-zd*2.3*G)
		dir = Vector3(0.0,0.0,zd)
		_run(pieces,low[rng.randi_range(0,2)],at,dir,WG,o)
		at += dir*SLOT*WG
		o += 0.3
	elif turn_to == "dogleg":
		# A return along z just past the curtain's end (one or two walls: seen from
		# above a one-wall jog read as a straight line), then on out along x.
		var zdir := Vector3(0.0,0.0,dz)
		var nr := rng.randi_range(1,2)
		var rz := at+Vector3(s*2.3*WG,0.0,-dz*2.3*G)
		for i in nr:
			_run(pieces,[&"gwall_plain_b",&"gwall_edge_t_a",&"gwall_plain_t_a"][rng.randi_range(0,2) if i == 0 else 2],rz,zdir,WG,o)
			rz += zdir*SLOT*WG
			o += 0.3
		at += Vector3(s*4.6*WG,0.0,dz*(nr*SLOT*WG-2.3*G-2.3*WG))
	else:
		var a := rng.randf_range(0.6,0.95)
		dir = Vector3(s*cos(a),0.0,dz*sin(a))
		# Set off the curtain's end: a bent piece's boxes turn fat.
		at += Vector3(s*1.2,0.0,0.0)
	# The ragged end: laid backward so its broken end points on out.
	_run(pieces,[&"gwall_plain_r_a",&"gwall_plain_rf_a",&"gwall_plain_rt_a"][rng.randi_range(0,2)],at+dir*SLOT*WG,-dir,WG,o)
	at += dir*SLOT*WG

	# The other side (-s).
	var lancet := Vector3.ZERO
	var e_o: float = edge[-s]
	var od := Vector3(-s,0.0,0.0)
	if other == "tower":
		# A tower stub standing behind the gate's other side.
		var tx := -s*(_edge(-s)+rng.randf_range(4.0,14.0)+TOWER_HALF)
		var tz := rng.randf_range(20.0,26.0)
		var st := rng.randi_range(0,1)
		_tower(pieces,tx,tz,st,false,0.6,&"stub_tower")
		if st == 0 and rng.randf() < 0.6:
			# Its stage lying out on the ground beside it, outward.
			var lie := Basis(Vector3.BACK,s*PI*0.5)*Basis(Vector3.UP,rng.randf_range(-0.2,0.2))
			pieces.append(_p(&"cath_tower_stage_a",lie.scaled(Vector3.ONE*TG),Vector3(tx-s*(TOWER_HALF+0.5),4.0*TG-1.0,tz+rng.randf_range(-3.0,3.0)),1.0,true))
	elif other == "fallen":
		# Walls toppled flat toward the plane in front of the gate's other side; a low
		# stub standing where they broke, unless a flank stands there already.
		var x0 := _edge(-s)
		if flank == "tower_s" and not edge[-s] > _edge(-s):
			_run(pieces,&"gwall_edge_t_a",Vector3(-s*x0,0.0,0.0),od,G,0.6)
		var fz := -(TOWER_HALF+0.5) if tower.get("side",0.0) == -s else -(2.3*GS+0.5)
		var x := Vector3(-s*(x0+rng.randf_range(0.0,3.0)),0.0,fz)
		for i in rng.randi_range(1,2):
			var g := G if i == 0 else WG
			pieces.append(_lying(rng,[&"gwall_plain_a",&"gwall_window_a",&"gwall_plain_c"][rng.randi_range(0,2)],x,od,-1.0,g,0.9+0.3*i))
			x += od*(SLOT*g+1.5)
	else:
		# A lancet wall a little off the gate's line past the flank, across the way,
		# a buttress at its outer end.
		# Close by the flank (6 m off and 12 m out of line it read as a stray piece).
		var lx := -s*(e_o+rng.randf_range(1.0,3.0)+5.5*LG)
		var lz := rng.randf_range(-7.0,7.0)
		pieces.append(_p(&"gothic_lancet_wall_a",Basis.from_scale(Vector3.ONE*LG),Vector3(lx-LANCET_C*LG,0.0,lz),0.7,false,&"lancet"))
		lancet = Vector3(lx,0.0,lz)
		# 6 kit units clear 2.8 to 5.6 up: 14.4 m, 6.7 to 13.4 m at 2.4.
		openings.append({"at":Vector3(lx,4.2*LG,lz),"size":Vector2(5.0*LG,2.8*LG)})
		pieces.append(_p(&"gothic_buttress_a",Basis(Vector3.UP,PI*0.5).scaled(Vector3.ONE*LG),Vector3(lx-s*6.6*LG,0.0,lz+0.75*LG),1.0,false,&"lancet"))

	# The inner gate behind, on the same line; maybe a low stub on side -s.
	var inner_z := 0.0
	if inner:
		inner_z = rng.randf_range(34.0,40.0)
		pieces.append(_p(&"gwall_portal_a",gate,Vector3(-DOOR_C*GS,0.0,inner_z),1.6,false,&"inner"))
		# A low side wall from the gate back toward it on the curtain's side, so the two
		# portals read as one gatehouse with a passage, not an arch standing alone.
		# On the portal's edge: its inner face 9.5 m off the line (the door's half 8.5).
		var z0 := 2.25*GS+0.4 if tower.get("side",0.0) != s else TOWER_HALF+0.4
		var zd := Vector3(0.0,0.0,1.0)
		# A full-length low wall (a ragged one read from above as a short spur).
		if SLOT*WG < inner_z-2.25*GS-0.4-z0:
			_run(pieces,&"gwall_plain_t_a",Vector3(s*_edge(s),0.0,z0),zd,WG,1.3,0.0,&"inner")
		if other == "fallen" and rng.randf() < 0.6:
			_run(pieces,&"gwall_edge_t_a",Vector3(-s*_edge(-s),0.0,inner_z),od,GS,1.9,0.0,&"inner")

	var variant: int = ["stubs","tower_s","tower_o"].find(flank)*1000+["back","front","dogleg","angle"].find(turn_to)*100+["tower","fallen","lancet"].find(other)*10+(1 if inner else 0)
	return {"pieces":pieces,"openings":openings,"variant":variant,"turn":true,"skew":0.0,
		"side":s,"flank":flank,"curtain":turn_to,"other":other,"inner":inner,"inner_z":inner_z,
		"window":window,"lancet":lancet,"tower":tower}

## How far the portal reaches from the line on `side` (m; its boxes 0..12.45).
static func _edge(side: float) -> float:
	return (SLOT-DOOR_C)*GS if side > 0.0 else DOOR_C*GS

static func _p(id: StringName, b: Basis, at: Vector3, order: float, ground := false, group: Variant = null) -> Dictionary:
	var p := {"id":id,"kit":&"isle","xf":Transform3D(b,at),"order":order}
	if ground: p.ground = true
	if group != null: p.group = group
	return p

## A wall piece running from `start` along the level `dir` (its kit x), y up.
static func _run(pieces: Array, id: StringName, start: Vector3, dir: Vector3, g: float, order: float, y := 0.0, group: Variant = null) -> void:
	var b := Basis(Vector3.UP,atan2(-dir.z,dir.x)).scaled(Vector3.ONE*g)
	pieces.append(_p(id,b,start+Vector3(0.0,y,0.0),order,false,group))

## A top tier (11.25 kit units up) on the wall run from `start` along `dir`; a
## ragged one (_rt) laid backward from the far end so its broken end points out
## along the run, not back over what it springs from.
static func _tier(pieces: Array, id: StringName, start: Vector3, dir: Vector3, g: float, order: float, group: Variant) -> void:
	if String(id).contains("_rt_"): _run(pieces,id,start+dir*SLOT*g,-dir,g,order,TIER*g,group)
	else: _run(pieces,id,start,dir,g,order,TIER*g,group)

## A wall lying flat from `start` along `dir`, toppled toward world z `side_z`
## (for a run along x) or the run's right/left: its height lies along z, its
## thickness up. Loose debris on the ground.
static func _lying(rng: RandomNumberGenerator, id: StringName, start: Vector3, dir: Vector3, side_z: float, g: float, order: float) -> Dictionary:
	var yaw := atan2(-dir.z,dir.x)+rng.randf_range(-0.12,0.12)
	var flip := signf(dir.x) if absf(dir.x) > 0.01 else 1.0
	var b := Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,side_z*flip*PI*0.5)
	return _p(id,b.scaled(Vector3.ONE*g),start+Vector3(0.0,2.3*g-0.4,0.0),order,true)

## A cathedral tower at TG: its base, `stages` stages, maybe a belfry.
static func _tower(pieces: Array, x: float, z: float, stages: int, belfry: bool, order: float, group: StringName) -> void:
	var b := Basis.from_scale(Vector3.ONE*TG)
	pieces.append(_p(&"cath_tower_base_a",b,Vector3(x,0.0,z),order,false,group))
	var y := STAGE
	for i in stages:
		pieces.append(_p(&"cath_tower_stage_a",b,Vector3(x,y,z),order+0.3*(i+1),false,group))
		y += STAGE
	if belfry and stages > 0:
		pieces.append(_p(&"cath_tower_belfry_a",b,Vector3(x,y,z),order+0.3*(stages+1),false,group))
