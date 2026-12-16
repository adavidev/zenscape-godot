extends RefCounted
## The cathedral (isle kit): a seeded variation of Nahanni's ridge cathedral
## (scripts/endless/world/nahanni/placed.gd, nahanni/ridge_cathedral): a nave
## of cathedral bays between front walls, an aisle wall on one side, a tower at
## a corner. Varied in shape, not only in length: the nave 3 to 6 bays, its
## far front there or gone (cut short); the tower at the near or far corner on
## either side, 1 to 3 stages tall, or fallen (its base standing, the stages
## lying out on the ground); the side across from the aisle a transept stub
## (two arm walls and a tall portal gable), a broken aisle wall, or mostly
## gone; each front's side stubs tall (two tiers), low or gone.
##
## Lines through it (the plane comes from -z):
## - the nave, wide: down the middle at x 0, clear about 18 m between the bay
##   piers, the vault ribs 26 m and more overhead, the fronts open there;
## - the aisle, tight: through the near front's window (some 11 m wide, 2 to
##   14 m up) at x = side*AISLE_X, down the aisle (12 m between the piers and
##   the aisle wall), out the far front's open end or its window;
## - by the tower: the gap (8 to 11 m) between the tower and the front stub;
## - across: the transept's portal from the side (a line to bank round into
##   the nave), when there is a transept.

## Nahanni's grow for the walls and the tower; the bays a little bigger so the
## nave is 18 m clear between the piers (16 m at 1.6, as boxes).
const G := 1.6
const BG := 1.85
## The aisle walls' (Nahanni's 0.825 of G).
const WG := G*0.825
## A bay's pitch along the nave (its depth, 8.75 kit units).
const P := 8.75*BG
## A front wall piece's length (12.6 kit units) at G; an aisle wall's at WG.
const FRONT_LEN := 12.6*G
const AISLE_LEN := 12.6*WG
## Where a front's side stubs start either side of the nave line (m).
const FRONT_IN := 10.0
## The aisle wall's middle (its inner face 27 m out); the aisle line.
const AISLE_WALL := 30.0
const AISLE_X := 20.2
## A front's top tier ends this far out (|x|), 0.5 m inside the aisle wall's
## inner face: past the shared code's 0.3 m reach for "rests on", so the
## front, the aisle wall pieces and the bays each stand on their own ground
## and step down a slope (a top tier touching them tied them into one group
## 45-63 m long).
const TIER_OUT := 26.5
## A tower piece's half width at G (the base 4.4 kit units).
const TOWER_HALF := 4.4*G
## The stack's pitch (7.5 kit units) and the belfry's height.
const STAGE := 7.5*G
const BELFRY := 8.75*G
## The wide line's floor and ceiling (m over the base).
const WIDE := Vector2(5.0,24.0)
## The rise: the wave's length in order steps, near to far.
const WAVE := 3.2

static func plan(rng: RandomNumberGenerator) -> Dictionary:
	var pieces: Array = []
	var openings: Array = []
	var n: int = [3,4,4,5,5,6][rng.randi_range(0,5)]
	var half: float = n*P*0.5
	var sa := -1.0 if rng.randf() < 0.5 else 1.0 # the aisle's side
	var sb := -sa
	var front: float = half+2.3*G+0.5 # the fronts' wall line (z, +-); its top tier 0.5 m clear of the end bays
	var cut := rng.randf() < 0.35 # the far front gone
	var b_mode: String = ["transept","transept","broken","gone"][rng.randi_range(0,3)]
	var t_corner := -1.0 if rng.randf() < 0.6 else 1.0 # near (-1) or far
	if cut: t_corner = -1.0
	var t_side := sb if rng.randf() < 0.65 else sa
	var t_fallen := rng.randf() < 0.25
	var t_stages := rng.randi_range(1,3)
	var span: float = 2.0*front
	var order := func(z: float) -> float: return clampf((z+front)/span,0.0,1.0)*WAVE

	# The nave: n bays, one maybe fallen (its pier lying out on side b).
	var fallen_at := rng.randi_range(1,n-2) if n > 3 and rng.randf() < 0.6 else -1
	for i in n:
		var z := -half+P*(i+0.5)
		var id: StringName = [&"cath_bay_a",&"cath_bay_b",&"cath_bay_broken_a",&"cath_bay_broken_b"][rng.randi_range(0,3)]
		var yaw := 0.0 if rng.randf() < 0.5 else PI
		if i == fallen_at:
			id = &"cath_bay_fallen_a"
			# Its pier lies along its -x: on side b.
			yaw = 0.0 if sb < 0.0 else PI
		pieces.append(_p(id,Basis(Vector3.UP,yaw).scaled(Vector3.ONE*BG),Vector3(0.0,0.0,z),order.call(z)))
	openings.append({"at":Vector3(0.0,(WIDE.x+WIDE.y)*0.5,-front),"size":Vector2(18.0,WIDE.y-WIDE.x)})

	# The near front: the window into the aisle on side a, a stub on side b.
	_stub(pieces,&"gwall_window_a",sa,-front,order.call(-front))
	if rng.randf() < 0.45: _stub(pieces,&"gwall_window_t_a",sa,-front,order.call(-front)+0.5,11.25*G)
	openings.append({"at":Vector3(sa*AISLE_X,6.5,-front),"size":Vector2(9.0,7.0)})
	_side_stub(rng,pieces,sb,-front,order.call(-front))
	# The far front, unless cut short: side a open or a second window.
	if not cut:
		if rng.randf() < 0.5: _stub(pieces,&"gwall_window_a",sa,front,order.call(front))
		_side_stub(rng,pieces,sb,front,order.call(front))

	# The aisle wall on side a, from front to front (to the last bay if cut).
	var z_end: float = front if not cut else half
	var za := -front+0.5
	var k := 0
	while za < z_end-4.0:
		var r := rng.randf()
		var id: StringName = &""
		if r < 0.5: id = [&"gwall_plain_a",&"gwall_plain_b",&"gwall_plain_c"][rng.randi_range(0,2)]
		elif r < 0.68: id = &"gwall_window_a"
		elif r < 0.86 or k == 0: id = &"gwall_edge_t_a"
		if id != &"": _along(pieces,id,sa*AISLE_WALL,za,WG,order.call(za+AISLE_LEN*0.5))
		za += AISLE_LEN
		k += 1

	# Side b.
	var zm := -half+P*(floori(n*0.5)+0.5)
	if b_mode == "transept":
		# Two arm walls out from the nave and a tall portal gable across their end.
		var arm_in := 15.4
		for dz: float in [-8.5,8.5]:
			var id: StringName = [&"gwall_plain_b",&"gwall_edge_t_a",&"gwall_plain_t_a"][rng.randi_range(0,2)]
			_across(pieces,id,sb,arm_in,zm+dz,WG,order.call(zm))
		var gx := sb*(arm_in+AISLE_LEN+2.0)
		var gable := Basis(Vector3.UP,-PI*0.5).scaled(Vector3.ONE*G)
		pieces.append(_p(&"gwall_portal_a",gable,Vector3(gx,0.0,zm-FRONT_LEN*0.5),order.call(zm)+0.3))
	elif b_mode == "broken":
		var zb := -front+0.5
		while zb < z_end-4.0:
			if rng.randf() < 0.55:
				var id: StringName = [&"gwall_edge_t_a",&"gwall_plain_t_a",&"gwall_plain_b"][rng.randi_range(0,2)]
				_along(pieces,id,sb*AISLE_WALL,zb,WG,order.call(zb+AISLE_LEN*0.5))
			zb += AISLE_LEN
	else:
		# Mostly gone: one low stub somewhere along it.
		var zg := lerpf(-front,z_end-AISLE_LEN,rng.randf())
		_along(pieces,&"gwall_edge_t_a",sb*AISLE_WALL,zg,WG,order.call(zg))

	# The tower at a corner, outside the front stub, a gap between.
	var gap := rng.randf_range(8.0,11.0)
	var t_edge := (FRONT_IN+FRONT_LEN) if t_side == sb else (AISLE_WALL+WG*2.3)
	var tx := t_side*(t_edge+gap+TOWER_HALF)
	var tz := t_corner*front
	var to: float = order.call(tz)
	var base := Basis.from_scale(Vector3.ONE*G)
	pieces.append(_p(&"cath_tower_base_a",base,Vector3(tx,0.0,tz),to,false,&"tower"))
	if t_fallen:
		# The stages lying out from the base on the ground, end to end.
		var lie := Basis(Vector3.BACK,-t_side*PI*0.5)*Basis(Vector3.UP,rng.randf_range(-0.2,0.2))
		var x := tx+t_side*(TOWER_HALF+0.5)
		for id: StringName in [&"cath_tower_stage_a",&"cath_tower_belfry_a"]:
			pieces.append(_p(id,lie.scaled(Vector3.ONE*G),Vector3(x,4.1*G-1.5,tz+rng.randf_range(-2.0,2.0)),to+0.4,true))
			x += t_side*((STAGE if id == &"cath_tower_stage_a" else BELFRY)+0.5)
	else:
		var y := STAGE
		for s in t_stages:
			pieces.append(_p(&"cath_tower_stage_a",base,Vector3(tx,y,tz),to+0.3*(s+1),false,&"tower"))
			y += STAGE
		if t_stages >= 2:
			pieces.append(_p(&"cath_tower_belfry_a",base,Vector3(tx,y,tz),to+0.3*(t_stages+1),false,&"tower"))
			if t_stages == 3: pieces.append(_p(&"cath_tower_crown_a",base,Vector3(tx,y+BELFRY,tz),to+0.3*(t_stages+2),false,&"tower"))
	var gx2 := t_side*(t_edge+gap*0.5)
	openings.append({"at":Vector3(gx2,10.0,tz),"size":Vector2(gap-2.0,16.0)})

	var variant: int = n*1000+(1 if cut else 0)*100+["transept","broken","gone"].find(b_mode)*10+(9 if t_fallen else t_stages)
	return {"pieces":pieces,"openings":openings,"variant":variant,"turn":true,"skew":0.0,
		"tower":{"side":t_side,"corner":t_corner,"fallen":t_fallen,"stages":t_stages},"aisle_side":sa,"b_mode":b_mode,"cut":cut,"bays":n}

static func _p(id: StringName, b: Basis, at: Vector3, order: float, ground := false, group: Variant = null) -> Dictionary:
	var p := {"id":id,"kit":&"isle","xf":Transform3D(b,at),"order":order}
	if ground: p.ground = true
	if group != null: p.group = group
	return p

## A front piece on `side`, from FRONT_IN out (its x runs outward), at z, y up.
## A top tier (y over 0) stops at TIER_OUT, short of the aisle wall's inner
## face, so it rests on its own wall only (see TIER_OUT).
static func _stub(pieces: Array, id: StringName, side: float, z: float, order: float, y := 0.0) -> void:
	var k := 1.0 if y <= 0.0 else (TIER_OUT-FRONT_IN)/FRONT_LEN
	var x0 := -FRONT_IN-FRONT_LEN*k if side < 0.0 else FRONT_IN
	pieces.append(_p(id,Basis.from_scale(Vector3(G*k,G,G)),Vector3(x0,y,z),order,false,&"front%d%d" % [int(side),int(signf(z))]))

## A front's side stub: two tiers, one low piece, or none.
static func _side_stub(rng: RandomNumberGenerator, pieces: Array, side: float, z: float, order: float) -> void:
	var r := rng.randf()
	if r < 0.4:
		_stub(pieces,[&"gwall_plain_b",&"gwall_plain_c"][rng.randi_range(0,1)],side,z,order)
		_stub(pieces,[&"gwall_plain_t_a",&"gwall_edge_t_a"][rng.randi_range(0,1)],side,z,order+0.5,11.25*G)
	elif r < 0.8:
		_stub(pieces,[&"gwall_edge_t_a",&"gwall_plain_t_a",&"gwall_plain_a"][rng.randi_range(0,2)],side,z,order)

## A wall piece running along +z from z, its middle at x.
static func _along(pieces: Array, id: StringName, x: float, z: float, g: float, order: float) -> void:
	pieces.append(_p(id,Basis(Vector3.UP,-PI*0.5).scaled(Vector3.ONE*g),Vector3(x,0.0,z),order))

## A wall piece running out across x on `side` from x_in, at z.
static func _across(pieces: Array, id: StringName, side: float, x_in: float, z: float, g: float, order: float) -> void:
	var yaw := 0.0 if side > 0.0 else PI
	pieces.append(_p(id,Basis(Vector3.UP,yaw).scaled(Vector3.ONE*g),Vector3(side*x_in,0.0,z),order))
