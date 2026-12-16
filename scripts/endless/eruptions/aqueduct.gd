extends RefCounted
## The aqueduct recipe (scripts/endless/eruptions/recipes.gd has the
## interface): a line of 4 or 5 temple-kit aqueduct bays across the approach
## (along x), some collapsed to pier stumps with rubble under them, maybe a
## second tier of the viaduct's top arches over a run of standing bays. A
## seeded minority runs at a slant so it can be flown alongside too.
##
## Pieces (assets/models/temple_kit, numbers from their boxes): aqueduct_pier
## (deck top at its origin, 4.5 along the line, 5.5 across, foot 60 m down),
## aqueduct_arch / _b (one bay's span, 14.5 wide, springing 11.25 under the
## deck), aqueduct_arch_broken (the springer left on one pier, toward -x),
## aqueduct_pier_broken (a stump, -10 to 17.6), aqueduct_rubble (fallen stones,
## about 20 x 15, 2 m high), viaduct_top_pier / _arch (27 m tier, 34.2 bay).

## Pier centre to centre at scale 1 (art/blender/temple_kit/aqueduct_build.py BAY).
const BAY := 18.5
## The pier's half width along the line and half depth across it, from its boxes.
const PIER_HALF := 2.25
const PIER_DEEP := 2.75
## The springing under the deck: the opening's square top.
const SPRING := 11.25
## The viaduct's top tier: its bay and height at scale 1.
const TOP_BAY := 34.2
const TOP_H := 27.0
## Margin every listed opening keeps from the stone, each side, m.
const MARGIN := 2.0
## The opening's floor over the base, m.
const FLOOR := 1.5
## The share of lines laid at a slant (meant 0.3), and its angle range,
## degrees. Off for now: eruptions.gd gives each piece the AABB of its turned
## boxes as collision, so a slanted pier collides about 3 m fatter along the
## line and blocks its openings' margins. Turn it on once pieces collide with
## their own yaw (a record per piece turned by root yaw + piece yaw, boxes unturned).
static var slant_share := 0.0
const SLANT := Vector2(20.0,40.0)

static func plan(rng: RandomNumberGenerator) -> Dictionary:
	var pieces: Array = []
	var openings: Array = []
	var slanted := rng.randf() < slant_share
	# Count and scale: each opening at least 16 m wide with MARGIN either side
	# needs (BAY-2*PIER_HALF)*s >= 16+2*MARGIN, so s >= 1.43; a 160 m line then
	# holds 5 bays at most.
	var n := 4 if rng.randf() < 0.45 else 5
	var s := rng.randf_range(1.43,1.6) if n == 4 else rng.randf_range(1.43,1.48)
	var b := BAY*s
	# The springing (the opening's top) 18 to 22 m over the base.
	var spring := rng.randf_range(18.0,22.0)
	var deck := spring+SPRING*s
	var top := spring-MARGIN
	# Which bays fell: never all, at least two neighbours standing.
	var gone := _collapse(rng,n)
	var stands := func(j: int) -> bool: return j >= 0 and j < n and not gone.has(j)
	# The wave: from the middle out, or from one end.
	var wave := rng.randi_range(0,2)
	var order := func(x: float) -> float:
		match wave:
			0: return absf(x)/b
			1: return (x+n*b*0.5)/b
		return (n*b*0.5-x)/b
	var sb := Basis.from_scale(Vector3.ONE*s)
	var flip := Basis(Vector3.UP,PI)
	# The piers: whole beside a standing bay, a stump between two fallen ones.
	for k in n+1:
		var x := (k-n*0.5)*b
		if stands.call(k-1) or stands.call(k):
			var pb := sb if rng.randf() < 0.5 else flip*sb
			pieces.append({"id":&"aqueduct_pier","xf":Transform3D(pb,Vector3(x,deck,0.0)),"order":order.call(x)})
		else:
			var yb := Basis(Vector3.UP,rng.randf_range(-0.12,0.12))*sb
			pieces.append({"id":&"aqueduct_pier_broken","xf":Transform3D(yb,Vector3(x,-rng.randf_range(0.5,5.0)*s,0.0)),
				"ground":true,"order":order.call(x)-0.3})
	# The spans: an arch over a standing bay (after its piers), springers and
	# rubble in a fallen one.
	for j in n:
		var x := (j+0.5-n*0.5)*b
		if stands.call(j):
			var ab := sb if rng.randf() < 0.5 else flip*sb
			pieces.append({"id":&"aqueduct_arch" if rng.randf() < 0.55 else &"aqueduct_arch_b",
				"xf":Transform3D(ab,Vector3(x,deck,0.0)),"order":order.call(x)+0.8})
			var w := b-2.0*PIER_HALF*s-2.0*MARGIN
			openings.append({"at":Vector3(x,(FLOOR+top)*0.5,0.0),"size":Vector2(w,top-FLOOR)})
			continue
		# A springer left on each whole pier beside it, most of the time.
		if (stands.call(j-1) or stands.call(j)) and rng.randf() < 0.75:
			pieces.append({"id":&"aqueduct_arch_broken","xf":Transform3D(sb,Vector3(x,deck,0.0)),"order":order.call(x)+0.6})
		if (stands.call(j+1) or stands.call(j)) and rng.randf() < 0.75:
			pieces.append({"id":&"aqueduct_arch_broken","xf":Transform3D(flip*sb,Vector3(x,deck,0.0)),"order":order.call(x)+0.6})
		if rng.randf() < 0.85:
			pieces.append({"id":&"aqueduct_rubble","xf":_rubble(rng,s*0.85,Vector3(x,0.0,rng.randf_range(-3.0,3.0))),
				"ground":true,"order":order.call(x)-0.2})
	# The ends: a springer reaching out over nothing, rubble below it.
	for e: float in [-1.0,1.0]:
		var k := 0 if e < 0.0 else n
		if not (stands.call(k-1) or stands.call(k)): continue
		var x := (k-n*0.5)*b+e*b*0.5
		if rng.randf() < 0.6:
			pieces.append({"id":&"aqueduct_arch_broken","xf":Transform3D(sb if e > 0.0 else flip*sb,Vector3(x,deck,0.0)),"order":order.call(x)+0.6})
		if rng.randf() < 0.5:
			pieces.append({"id":&"aqueduct_rubble","xf":_rubble(rng,s*0.6,Vector3(x-e*b*0.25,0.0,rng.randf_range(-3.0,3.0))),
				"ground":true,"order":order.call(x)-0.2})
	# A second tier over a run of standing bays: the viaduct's top arches,
	# scaled so one spans one bay, a pier over each pier under it.
	var run := _longest_run(gone,n)
	if run.y-run.x >= 2 and rng.randf() < 0.4:
		var t := b/TOP_BAY
		var tb := Basis.from_scale(Vector3.ONE*t)
		var span := mini(run.y-run.x,rng.randi_range(2,3))
		var j0 := rng.randi_range(run.x,run.y-span)
		var y2 := deck+TOP_H*t
		for k in range(j0,j0+span+1):
			var x := (k-n*0.5)*b
			pieces.append({"id":&"viaduct_top_pier","xf":Transform3D(tb,Vector3(x,y2,0.0)),"order":order.call(x)+1.6})
		for j in range(j0,j0+span):
			var x := (j+0.5-n*0.5)*b
			pieces.append({"id":&"viaduct_top_arch" if rng.randf() < 0.5 else &"viaduct_top_arch_b",
				"xf":Transform3D(tb if rng.randf() < 0.5 else flip*tb,Vector3(x,y2,0.0)),"order":order.call(x)+2.2})
		# A broken top springer past one end of the run, sometimes.
		if rng.randf() < 0.5:
			var e := -1.0 if rng.randf() < 0.5 else 1.0
			var k := j0 if e < 0.0 else j0+span
			var x := (k-n*0.5)*b+e*b*0.5
			pieces.append({"id":&"viaduct_top_arch_broken","xf":Transform3D(tb if e > 0.0 else flip*tb,Vector3(x,y2,0.0)),"order":order.call(x)+2.2})
	var variant := 0
	if slanted:
		# The whole line turned about its middle; openings carry their own yaw.
		var a := deg_to_rad(rng.randf_range(SLANT.x,SLANT.y))*(-1.0 if rng.randf() < 0.5 else 1.0)
		var turn := Transform3D(Basis(Vector3.UP,a),Vector3.ZERO)
		for p: Dictionary in pieces: p.xf = turn*(p.xf as Transform3D)
		for o: Dictionary in openings:
			o.at = turn*(o.at as Vector3)
			o.yaw = a
		variant = 1
	return {"pieces":pieces,"openings":openings,"variant":variant,"bays":n,"scale":s,"gone":gone.keys()}

## The fallen bays: none to two (never all, two neighbours left standing).
static func _collapse(rng: RandomNumberGenerator, n: int) -> Dictionary:
	var want: int = [0,1,1,2,2][rng.randi_range(0,4)]
	for _t in 20:
		var gone := {}
		while gone.size() < want: gone[rng.randi_range(0,n-1)] = true
		var run := _longest_run(gone,n)
		if run.y-run.x >= 2: return gone
	return {}

## The longest run of standing bays: [first, past the last).
static func _longest_run(gone: Dictionary, n: int) -> Vector2i:
	var best := Vector2i(0,0)
	var at := 0
	for j in n+1:
		if j == n or gone.has(j):
			if j-at > best.y-best.x: best = Vector2i(at,j)
			at = j+1
	return best

## Fallen stones on the ground at `at`, a little turned.
static func _rubble(rng: RandomNumberGenerator, sc: float, at: Vector3) -> Transform3D:
	var yb := Basis(Vector3.UP,rng.randf_range(-0.3,0.3)+(PI if rng.randf() < 0.5 else 0.0))
	return Transform3D(yb.scaled(Vector3.ONE*sc),at+Vector3(0.0,-0.3,0.0))
