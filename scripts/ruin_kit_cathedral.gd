extends RefCounted
## The ruin kit's cathedral (scripts/ruin_kit.gd, the same stone, wear and
## growth; docs/design/isle-kit/spec-isle-sets.md trunk task 2, lane
## `cathedral-pieces`): a nave a plane flies down the length of, and a
## tower in stackable stages. Baked into the isle kit as cath_<piece>_<v>
## (python tools/isle_kit.py <piece>, tools/isle_kit/export.gd).
##
## Built in kit units, placed grown by G (isle_ruin's GROW, 1.6), so every
## size below in metres is the world size; the code divides by G. Frames:
##
## - bay, bay_broken, bay_fallen: one bay of the nave. The origin is on the
##   nave's centre line at floor level, the nave running along Z, X across.
##   Two clustered piers at x = +-PIER_X (BAY_CLEAR m clear between their
##   bases), their capitals at ARCADE m, feet buried FOOT m (footings from
##   -FOOT). Over each pier a stub of clerestory wall along Z (to ~30 m,
##   ragged, ends torn), carried on the springers of the arcade arches that
##   ran on to the next bays; a vaulting shaft up its nave face to RIB m,
##   and from those the transverse rib across the nave, its soffit RIB_CROWN
##   m up at the crown. `_broken`: the rib's crown gone, two ragged springers
##   reaching toward each other. `_fallen`: the -x pier a stump, its wall and
##   half rib down in the rubble at its foot; the +x pier, its wall and its
##   half rib stand. Bays repeat along Z every STEP m (yaw 180 for a mirror).
##   The nave between x +-NAVE_CLEAR/2 and from the floor to RIB_CROWN is
##   open: no hull there (fallen stones lie outside x +-4.5 m, under 4 m).
## - tower_base, tower_stage, tower_belfry, tower_crown: a square tower
##   TOWER m a side (buttresses beyond), stage by stage: each origin at its
##   foot's middle, each stage's top at its height (STAGE_H, BELFRY_H; the
##   base from -FOOT to BASE_H), the next stacked on it. Base: plinth and a
##   pointed door on -Z. Stage: a lancet slit each face. Belfry: two tall
##   open lancets each face. Crown: the walls torn down ragged, one corner
##   standing highest. Corner buttresses each face, stepping in stage by
##   stage; a string course round each stage's head.
##
## Collision: each block its own convex hull (snug to the stone).

const RuinKit = preload("res://scripts/ruin_kit.gd")
const Build = RuinKit.Build

## What the pieces are placed grown by (isle_ruin GROW).
const G := 1.6
## Stones' size over the kit's (Build `course`).
const COURSE := 1.5

## The bay (m, grown). Pier axes at +-PIER_X; the pier the kit's clustered
## pier at PIER_K x its girth (3.6 m across the shafts).
const PIER_X := 10.5
const PIER_K := 2.0
const FOOT := 3.0
## The arcade's springing (the piers' capitals' tops) and the bay step.
const ARCADE := 14.0
const STEP := 14.0
## The clerestory wall: thickness, its ragged top between these.
const WALL_THICK := 2.0
const WALL_TOP := Vector2(27.5,33.0)
## Its length along Z either side of the pier, at most (ends torn).
const WALL_HALF := Vector2(3.6,5.0)
## The vaulting shaft (radius) and where the rib springs from its capital.
const SHAFT_R := 0.5
const RIB := 19.0
## The rib: clear half span at its springing (from the shaft's nave face),
## its radius over that (a pointed arch: over 1), its orders' radial depths
## and its width along the nave.
const RIB_HALF := 8.5
const RIB_PITCH := 1.15
const RIB_ORDERS := Vector2(0.95,0.75)
const RIB_WIDTH := 2.2
## Clear across the nave between the piers' bases (floor to the
## capitals); the rib's soffit at its crown (set from the above).
const BAY_CLEAR := 2.0*(PIER_X-RuinKit.SUB_BASE.y*0.5*PIER_K*G)
## The nave kept clear of growth and fallen stone: x +- this, up to the rib.
const NAVE_CLEAR := 16.0

## The tower (m, grown): its side, wall thickness, stage heights.
const TOWER := 10.0
const TOWER_WALL := 1.4
const BASE_H := 12.0
const STAGE_H := 12.0
const BELFRY_H := 14.0
const CROWN_H := Vector2(4.5,10.0)
## Corner buttresses: width, depth out from the face (base, stage, belfry, crown).
const BUTT_W := 1.5
const BUTT_DEPTH := [1.9,1.5,1.15,0.95]

## The ids (tools/isle_kit.py, tools/isle_kit/export.gd).
const PIECES := ["bay","bay_broken","bay_fallen","tower_base","tower_stage","tower_belfry","tower_crown"]

static func build(piece: String, seed_value: int, weathered: float) -> Node3D:
	match piece:
		"bay": return bay(seed_value,weathered,"whole")
		"bay_broken": return bay(seed_value,weathered,"broken")
		"bay_fallen": return bay(seed_value,weathered,"fallen")
		"tower_base": return tower_stage(seed_value,weathered,0)
		"tower_stage": return tower_stage(seed_value,weathered,1)
		"tower_belfry": return tower_stage(seed_value,weathered,2)
		"tower_crown": return tower_stage(seed_value,weathered,3)
	push_error("ruin_kit_cathedral: no piece %s" % piece)
	return null

static func _build(seed_value: int, weathered: float, label: String) -> Build:
	var b := Build.new(seed_value,weathered,label)
	b.course = COURSE
	b.settle = 0.4
	b.ivy_gain = 2.2
	b.ivy_cap = 40
	return b

## Metres (grown) to kit units.
static func _k(m: float) -> float:
	return m/G

# --- The bay -------------------------------------------------------------------

## One bay: `kind` "whole", "broken" (the rib's crown gone) or "fallen"
## (the -x pier a stump).
static func bay(seed_value: int, weathered: float, kind: String) -> Node3D:
	var b := _build(seed_value,weathered,"CathedralBay")
	b.drop_floating = true
	# Growth stays out of the flown nave.
	b.clear.append(AABB(Vector3(-_k(NAVE_CLEAR*0.5),-1.0,-_k(STEP)),Vector3(_k(NAVE_CLEAR),_k(RIB+1.0),_k(STEP*2.0))))
	var fallen := kind == "fallen"
	for side: float in [-1.0,1.0]:
		var down := fallen and side < 0.0
		_pier_column(b,side,down)
		if down: continue
		_clerestory(b,side)
		_vaulting_shaft(b,side)
	_rib(b,kind)
	if fallen: _fallen_heap(b,-1.0)
	var node := b.finish()
	node.set_meta("cathedral",{"clear":BAY_CLEAR,"rib_crown":_rib_crown(),"step":STEP,"dropped":b.dropped})
	return node

## The rib's soffit at its crown (m).
static func _rib_crown() -> float:
	var r := RIB_HALF*RIB_PITCH
	return RIB+RuinKit._rise(RIB_HALF,r)

## A pier at x = side*PIER_X: a footing from -FOOT, the kit's clustered
## pier at PIER_K on it to ARCADE; `down`, snapped a few metres up.
static func _pier_column(b: Build, side: float, down: bool) -> void:
	var px := _k(side*PIER_X)
	var k := PIER_K
	var half := RuinKit.SUB_BASE.y*0.5*k+0.08
	# The footing: two courses of big blocks, buried.
	var y := -_k(FOOT)
	while y < -0.02:
		var y1 := minf(0.0,y+_k(1.5))
		var split := b.rng.randf_range(-0.3,0.3)*half
		for part: Vector2 in [Vector2(-half,split),Vector2(split,half)]:
			b.solid(RuinKit._box(b,Vector3(half,(y1-y)*0.5-0.01,(part.y-part.x)*0.5-0.01)),Transform3D(Basis.IDENTITY,Vector3(px,(y+y1)*0.5,(part.x+part.y)*0.5)),RuinKit._stone(b,0.88),true,false)
		y = y1
	var height := _k(ARCADE)/k
	var broken := INF
	if down: broken = b.rng.randf_range(_k(3.0),_k(6.5))/k
	var lean := Basis(Vector3(b.rng.randf_range(-1,1),0.0,b.rng.randf_range(-1,1)).normalized(),b.rng.randf_range(0.002,0.008))
	RuinKit._pier(b,Transform3D(lean.scaled(Vector3.ONE*k),Vector3(px,0.0,0.0)),height,broken)

## The clerestory stub over the pier at side: walling along Z from the
## capitals to a ragged top, torn at both ends, on the springers of the
## arcade arches that ran on to the bays either side.
static func _clerestory(b: Build, side: float) -> void:
	var px := _k(side*PIER_X)
	# The wall's frame: X along the nave (+Z), its middle over the pier.
	var pose := Transform3D(Basis(Vector3.UP,-PI*0.5),Vector3(px,0.0,0.0))
	var d := _k(WALL_THICK)*0.5
	var spring := _k(ARCADE)
	var reach: Array[float] = [-_k(b.rng.randf_range(WALL_HALF.x,WALL_HALF.y)),_k(b.rng.randf_range(WALL_HALF.x,WALL_HALF.y))]
	var line := RuinKit._ruin_line(b,reach[0],reach[1],_k(WALL_TOP.x),_k(WALL_TOP.y),b.weathered)
	# The ends torn down: steeply, ragged, toward each end.
	var torn := func(x: float) -> float:
		var top := float(line.call(x))
		var off := 0.0
		if x < 0.0: off = x-reach[0]
		else: off = reach[1]-x
		var edge := _k(3.0)
		if off < edge: top -= (edge-off)*2.6+b.noise.get_noise_1d(x*7.0)*0.3
		return top if off > 0.0 else -99.0
	# The arcade: half its clear span, its arc (equilateral), its middle.
	var pier_r := 0.56*PIER_K+0.05
	var h := _k(STEP*0.5)-pier_r
	var radius := 2.0*h*0.92
	var ring := RuinKit.ORDER*1.4
	var outer := radius+ring+0.02
	for dir: float in [-1.0,1.0]:
		var cx := dir*_k(STEP*0.5)
		var hole := func(y: float) -> Vector2:
			if y < spring: return Vector2(cx,h)
			return Vector2(cx,RuinKit._arc_half(h,radius,outer-radius,y-spring))
		var x0 := reach[0] if dir < 0.0 else 0.0
		var x1 := 0.0 if dir < 0.0 else reach[1]
		RuinKit._courses(b,pose,x0,x1,spring,torn,d,hole,0.5*b.course)
		# The arcade's springers: its ring on this pier's side, as far as
		# the wall (and a stone or two more) still stands.
		# Its half runs on to the crown midway to the next bay's pier, where
		# the next bay's half meets it (the arcade reads as arches along the
		# nave, not piers with springers); a weathered half has lost its top
		# few voussoirs.
		var keep := 7
		if b.rng.randf() < 0.4*b.weathered: keep = b.rng.randi_range(3,5)
		RuinKit._ring_order(b,pose,cx,spring,h,radius,0.0,ring,d-RuinKit.RECESS,7,keep,-dir,RuinKit._stone(b,1.03),0,Callable(),true,0.0,-dir)
	# A string course along its nave face under the clerestory (the
	# triforium's sill): a moulded band, gapped.
	var band := _k(ARCADE+8.5)
	var x := reach[0]+0.3
	while x < reach[1]-0.3:
		var l := minf(b.rng.randf_range(1.0,1.6),reach[1]-0.3-x)
		if float(torn.call(x+l*0.5)) > band+0.5 and b.rng.randf() > 0.15*b.weathered:
			var planes := RuinKit._box(b,Vector3(l*0.5-0.02,0.14,0.16))
			var n := Vector3(0.0,1.0,1.0).normalized()
			planes.append(Plane(n,n.dot(Vector3(0.0,0.14,0.04))))
			for s: float in [-1.0,1.0]:
				b.solid(planes,pose*RuinKit._settle(b,Vector3(x+l*0.5,band,s*(d+0.12)),0.4)*Transform3D(Basis(Vector3.UP,0.0 if s > 0.0 else PI),Vector3.ZERO),RuinKit._stone(b,1.06))
		x += l

## The vaulting shaft on the wall's nave face over the capital: drums to RIB,
## a small capital the rib springs from.
static func _vaulting_shaft(b: Build, side: float) -> void:
	var sx := _k(side*(PIER_X-WALL_THICK*0.5-SHAFT_R+0.1))
	var r := _k(SHAFT_R)
	var y := _k(ARCADE)
	var cap_h := 0.62*0.62
	var top := _k(RIB)-cap_h
	while y < top-0.02:
		var l := minf(b.rng.randf_range(0.55,0.85),top-y)
		if top-(y+l) < 0.25: l = top-y
		b.solid(RuinKit._prism(8,r,r,0.0,l-0.02,PI/8.0),Transform3D(Basis(Vector3.UP,b.rng.randf_range(-0.2,0.2)),Vector3(sx,y,0.0)),RuinKit._stone(b,1.02),true,true,[],-1,0.7)
		y += l
	RuinKit._capital(b,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*0.62),Vector3(sx,top,0.0)))

## The transverse rib across the nave, springing from the shafts'
## capitals: two moulded orders, thick; `kind` "broken": its crown gone,
## the two springers ragged; "fallen": only the +x half, part of it.
static func _rib(b: Build, kind: String) -> void:
	var h := _k(RIB_HALF)
	var radius := h*RIB_PITCH
	var spring := _k(RIB)
	var d := _k(RIB_WIDTH)*0.5
	var n := 11
	var o0 := _k(RIB_ORDERS.x)
	var o1 := _k(RIB_ORDERS.y)
	for side: float in [-1.0,1.0]:
		var keep := 99
		var keep_out := 99
		match kind:
			"broken":
				keep = b.rng.randi_range(4,7)
				keep_out = keep-b.rng.randi_range(0,2)
			"fallen":
				if side < 0.0: continue
				keep = b.rng.randi_range(6,8)
				keep_out = keep-1
		RuinKit._ring_order(b,Transform3D.IDENTITY,0.0,spring,h,radius,0.0,o0,d-RuinKit.RECESS*1.5,n,keep,side,RuinKit._stone(b,1.03),0,Callable(),true,0.0,side)
		RuinKit._ring_order(b,Transform3D.IDENTITY,0.0,spring,h,radius,o0,o1,d,n,keep_out,side,RuinKit._stone(b,0.98),0,Callable(),false,0.0,side)
		# Over the springing, the rib's back filled solid into the wall (the
		# tas-de-charge): coursed blocks from the shaft's capital up behind
		# the first voussoirs.
		for i in range(3):
			var y0 := spring+i*0.55
			var x_in := side*(h+o0*0.2+i*0.12)
			var x_out := side*_k(PIER_X-WALL_THICK*0.5+0.2)
			b.solid(RuinKit._box(b,Vector3(absf(x_out-x_in)*0.5,0.27,d+0.04)),RuinKit._settle(b,Vector3((x_in+x_out)*0.5,y0+0.27,0.0),0.3),RuinKit._stone(b,1.0))
		# Curtains from under the rib, where it stands, short.
		if kind == "whole" or keep >= 5:
			for i in range(3):
				var t := b.rng.randf_range(0.2,0.85 if kind == "whole" else 0.45)
				var ang := t*acos(clampf((radius-h)/radius,-1.0,1.0))
				var at := Vector3(side*(radius*cos(ang)-(radius-h)),0.0,b.rng.randf_range(-d,d)*0.8)
				var soffit := spring+radius*sin(ang)
				b.hang(at,b.rng.randf_range(1.5,3.2)*(0.4+b.weathered),true,soffit-0.05)

## What fell when the pier at `side` went: drums, a capital, the rib's and
## wall's stones, heaped at its foot outside the nave's flown middle.
static func _fallen_heap(b: Build, side: float) -> void:
	var px := _k(side*PIER_X)
	var k := PIER_K
	for i in range(3):
		var at := Vector3(px-side*_k(b.rng.randf_range(1.5,4.0)),0.0,_k(b.rng.randf_range(-6.0,6.0)))
		if i == 0: at = Vector3(px+side*_k(3.0),0.0,_k(b.rng.randf_range(-3.0,3.0)))
		var lie := Basis(Vector3.UP,b.rng.randf_range(-0.6,0.6)+(PI*0.5 if i == 1 else 0.0))*Basis(Vector3.BACK,PI*0.5)
		var r := 0.56*k
		RuinKit._drum_cluster(b,Transform3D(lie.scaled(Vector3.ONE*k),at+Vector3(-0.62*k*0.5,r-0.15,0.0)),0.62,[])
	# The capital, tipped.
	var tip := Basis(Vector3.UP,b.rng.randf()*TAU)*Basis(Vector3.RIGHT,b.rng.randf_range(1.3,1.6))
	RuinKit._capital(b,Transform3D(tip.scaled(Vector3.ONE*k),Vector3(px+side*_k(1.5),RuinKit.ABACUS*k*0.8,_k(b.rng.randf_range(4.0,7.0)))))
	# Voussoirs and wall blocks, strewn, big ones low.
	for i in range(14):
		var s := Vector3(b.rng.randf_range(0.5,1.0),b.rng.randf_range(0.3,0.55),b.rng.randf_range(0.4,0.8))*(1.0-0.4*float(i)/14.0)
		var x := px+side*_k(b.rng.randf_range(-3.0,5.5))
		if absf(x) < _k(5.5): x = side*_k(5.5+b.rng.randf()*1.5)
		var at := Vector3(x,s.y*0.75+0.1*float(i%3),_k(b.rng.randf_range(-7.0,7.0)))
		b.solid(RuinKit._box(b,s),Transform3D(Basis(Vector3.UP,b.rng.randf()*TAU)*Basis(Vector3.RIGHT,b.rng.randf_range(-0.4,0.4)),at),RuinKit._stone(b),true,true,[],-1,1.6)

# --- The tower -----------------------------------------------------------------

## One stage of the tower: `stage` 0 base, 1 plain, 2 belfry, 3 crown.
static func tower_stage(seed_value: int, weathered: float, stage: int) -> Node3D:
	var b := _build(seed_value,weathered,["TowerBase","TowerStage","TowerBelfry","TowerCrown"][stage])
	b.drop_floating = true
	var half := _k(TOWER)*0.5
	var t := _k(TOWER_WALL)
	var y0 := -_k(FOOT) if stage == 0 else 0.0
	var height := _k([BASE_H,STAGE_H,BELFRY_H,CROWN_H.y][stage])
	var course := 0.5*b.course
	# The crown's ragged head, round the four faces (one corner highest).
	var crown := Callable()
	if stage == 3:
		var lines: Array = []
		for f in range(4): lines.append(RuinKit._ruin_line(b,-half,half,_k(CROWN_H.x),_k(CROWN_H.y)-0.8,1.0))
		var high_corner := b.rng.randi_range(0,3)
		crown = func(f: int, x: float) -> float:
			var y := float(lines[f].call(x))
			# The standing corner: the face's +x end on face f, -x on the next.
			var near := 0.0
			if f == high_corner: near = clampf(1.0-(half-x)/_k(3.2),0.0,1.0)
			if f == (high_corner+1)%4: near = clampf(1.0-(x+half)/_k(3.2),0.0,1.0)
			return lerpf(y,_k(CROWN_H.y),near*near)
	for f in range(4):
		# Face f: its outward normal turned f quarters from -Z ... Its frame:
		# X along the face, Z out of it.
		var turn := Basis(Vector3.UP,-PI*0.5*f)
		var long := f%2 == 0
		var reach := half if long else half-t
		var pose := Transform3D(turn,turn*Vector3(0.0,0.0,half-t*0.5))
		var top: Callable
		if stage == 3:
			var ff := f
			top = func(x: float) -> float: return float(crown.call(ff,x))
		else:
			var h := height
			top = func(_x: float) -> float: return h
		match stage:
			0:
				# The plinth: the foot's courses stand out round it, to a metre
				# over the floor; a pointed door on -Z.
				var plinth := _k(1.2)
				var hole := _slit(_k(5.5),_k(8.5),_k(0.35))
				if f == 2:
					var w := _k(1.4)
					var sp := _k(4.0)
					hole = func(yy: float) -> Vector2:
						if yy < 0.0: return Vector2(0.0,-1.0)
						if yy < sp: return Vector2(0.0,w)
						return Vector2(0.0,RuinKit._arc_half(w,w*2.0,RuinKit.ORDER*2.0+0.04,yy-sp))
					RuinKit._arch_ring(b,pose,0.0,sp,w,w*2.0,t*0.5,true)
				var foot_reach := reach+(0.12 if long else -0.12)
				RuinKit._courses(b,pose,-foot_reach,foot_reach,y0,func(_x: float) -> float: return plinth,t*0.5+0.12,hole,course)
				RuinKit._courses(b,pose,-reach,reach,plinth,top,t*0.5,hole,course)
			1:
				RuinKit._courses(b,pose,-reach,reach,0.0,top,t*0.5,_slit(_k(4.5),_k(8.0),_k(0.4)),course)
			2:
				# Two tall open lancets, the walling split between them.
				var w := _k(0.85)
				var low := _k(3.2)
				var sp := _k(10.0)
				var mid := reach*0.5-_k(0.2) if long else reach*0.5
				for s: float in [-1.0,1.0]:
					var cx := s*mid
					var hole := func(yy: float) -> Vector2:
						if yy < low: return Vector2(cx,-1.0)
						if yy < sp: return Vector2(cx,w)
						return Vector2(cx,RuinKit._arc_half(w,w*2.0,RuinKit.ORDER*2.0+0.04,yy-sp))
					RuinKit._courses(b,pose,-reach if s < 0.0 else 0.0,0.0 if s < 0.0 else reach,0.0,top,t*0.5,hole,course)
					RuinKit._arch_ring(b,pose,cx,sp,w,w*2.0,t*0.5,true,0,1.0,top)
					# The sill: one long stone, proud.
					b.solid(RuinKit._box(b,Vector3(w+0.2,0.1,t*0.5+0.12)),pose*RuinKit._settle(b,Vector3(cx,low-0.1,0.0),0.4),RuinKit._stone(b,1.05))
			3:
				var w := _k(0.85)
				var sp := _k(4.5)
				var cx := b.rng.randf_range(-0.3,0.3)*reach
				var hole := func(yy: float) -> Vector2:
					if yy < _k(1.5): return Vector2(cx,-1.0)
					if yy < sp: return Vector2(cx,w)
					return Vector2(cx,RuinKit._arc_half(w,w*2.0,RuinKit.ORDER*2.0+0.04,yy-sp))
				RuinKit._courses(b,pose,-reach,reach,0.0,top,t*0.5,hole if f%2 == 1 else Callable(),course)
		# The string course round the stage's head, proud of the face.
		if stage < 3: _string_course(b,pose,half if long else half,height,t*0.5)
	# The corner buttresses, two at each corner, one on each face.
	var depth := _k(BUTT_DEPTH[stage])
	var bw := _k(BUTT_W)
	for f in range(4):
		var turn := Basis(Vector3.UP,-PI*0.5*f)
		for s: float in [-1.0,1.0]:
			var at := turn*Vector3(s*(half-bw*0.5),y0,half)
			var stages: Array
			if stage == 3:
				var ff := f
				var cy := float(crown.call(ff,s*(half-bw*0.5)))
				var stop := maxf(_k(1.2),cy-b.rng.randf_range(0.2,1.2))
				stages = [[stop,depth]]
			elif stage == 0:
				stages = [[-y0+_k(1.0),depth*1.1],[-y0+height*0.55,depth],[-y0+height,depth*0.86]]
			else:
				stages = [[height*0.55,depth],[height,depth*0.84]]
			RuinKit._buttress(b,Transform3D(turn,at),stages,bw)
	if stage == 3:
		# What fell off the crown, lying on the stage's head inside? No: it
		# fell to the ground, far below. A stone or two on the wall heads.
		pass
	var node := b.finish()
	node.set_meta("cathedral",{"height":height*G,"foot":y0*G,"dropped":b.dropped})
	return node

## A lancet slit's hole (`at` its centre x 0): from `low` to its springing
## at `sp`, `w` half wide, a pointed head.
static func _slit(low: float, sp: float, w: float) -> Callable:
	return func(yy: float) -> Vector2:
		if yy < low: return Vector2(0.0,-1.0)
		if yy < sp: return Vector2(0.0,w)
		return Vector2(0.0,RuinKit._arc_half(w,w*2.0,0.04,yy-sp))

## A string course at `pose`'s face (half `half` along X) under `y`: a
## moulded band standing out of the face, its top sloped off.
static func _string_course(b: Build, pose: Transform3D, half: float, y: float, d: float) -> void:
	var x := -half
	var hh := 0.16
	while x < half-0.05:
		var l := minf(b.rng.randf_range(1.0,1.6),half-x)
		if half-(x+l) < 0.4: l = half-x
		if b.rng.randf() > 0.12*b.weathered:
			var planes := RuinKit._box(b,Vector3(l*0.5-0.02,hh,0.2))
			var n := Vector3(0.0,1.0,0.9).normalized()
			planes.append(Plane(n,n.dot(Vector3(0.0,hh,0.06))))
			b.solid(planes,pose*RuinKit._settle(b,Vector3(x+l*0.5,y-hh-0.25,d+0.12),0.3),RuinKit._stone(b,1.06))
		x += l
