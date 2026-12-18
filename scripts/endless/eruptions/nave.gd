extends RefCounted
## The nave recipe (scripts/endless/eruptions/recipes.gd has the interface): a
## roofless hall flown down its length (+z). Two side walls of 3 to 5 bays
## (sanctuary walls: whole, holed, arcaded, burst, stumps or gone), a pier at
## every bay line, a great arch at the far end to fly out through, maybe one
## at the near end, and 0 to 3 surviving cross arches overhead. Laid out the
## way Nahanni's cathedral is (a bay rhythm down a wide nave, aisle walls torn
## open, a tower at the near corner, out under the end arch); the cathedral's
## own pieces are IsleKit ones the eruptions don't load, so this is temple kit.
##
## Clear inside: between the piers 23.7 m x s, between the walls 27.1 m x s;
## under a cross arch 17.8 m x s at the piers' inner faces, 22.5 m x s at the crown
## (27 m piers), 8.5 m x s more on a tall nave's plinths.

## Bay length along z (a sanctuary wall's length), m at scale 1.
const BAY := 18.4
## A viaduct top arch's half span, m, and the stretch across that widens it
## (the arches only; the piers and walls just stand on the wider line).
const HALF_SPAN := 14.1
const SPAN := 1.08
## The wall and pier line's x, m at scale 1.
const SIDE := HALF_SPAN*SPAN
## A pier's height (its origin is at its top) and its plinth's, m at scale 1.
const PIER_H := 27.0
const PLINTH_H := 8.5
## The flyable rect under an arch, inside 2 m of stone: width, top (m at scale 1),
## and its floor (m): over a broken arcade's fallen stones (1.4 m x s) at the nave's sides.
const ARCH_OPEN := Vector2(19.6,15.5)
const OPEN_FLOOR := 2.0
## The longest nave, m.
const MOST_LONG := 100.0

## Wall bay kinds by weight; "" is a gone bay.
const WALLS := [
	[&"sanctuary_wall",0.16],
	[&"sanctuary_wall_cracked",0.08],
	[&"sanctuary_wall_holed",0.16],
	[&"sanctuary_arch",0.2],
	[&"sanctuary_arch_broken",0.1],
	[&"sanctuary_wall_burst",0.12],
	[&"sanctuary_wall_stump",0.1],
	[&"",0.08],
]
## Bays low enough to peel out over or through.
const LOW := [&"sanctuary_wall_burst",&"sanctuary_wall_stump",&"",&"sanctuary_arch",&"sanctuary_arch_broken"]

## Blocks lying outside the walls: id, its reach from its origin across the ground (m),
## its lift so it lies on the ground (m at scale 1), lying on its side.
const FALLEN := [
	[&"column_broken",11.0,1.9,true],
	[&"dome_slab",7.0,0.0,false],
	[&"baths_fragment",5.0,0.0,false],
	[&"baths_rubble",11.0,0.0,false],
	[&"citadel_blocking_left",7.6,2.0,false],
	[&"viaduct_top_stump",9.0,2.6,true],
]

static func plan(rng: RandomNumberGenerator) -> Dictionary:
	var pieces: Array = []
	var openings: Array = []
	var bays := rng.randi_range(3,5)
	var s := rng.randf_range(1.0,minf(1.15,MOST_LONG/(bays*BAY)))
	var tall := rng.randf() < 0.5
	var bay := BAY*s
	var z0 := -bays*bay*0.5
	var top := (PIER_H+(PLINTH_H if tall else 0.0))*s
	var sb := Basis.from_scale(Vector3.ONE*s)
	var ab := Basis.from_scale(Vector3(SPAN*s,s,s))
	# Which bay lines carry an arch: the far end always, the near end maybe,
	# 0 to 3 between.
	var arched := {bays:true}
	var entry_arch := rng.randf() < 0.5
	if entry_arch: arched[0] = true
	var inner: Array = range(1,bays)
	_shuffle(inner,rng)
	var n_cross := mini(rng.randi_range(0,3),inner.size())
	for k in n_cross: arched[inner[k]] = true
	# The piers, a pair per bay line: an arched line's and the near end's
	# whole and on the shared base (the arch sits on them; they stretch the
	# slope test's footprint end to end), the rest whole, broken or gone on
	# the ground under them.
	for i in bays+1:
		var z := z0+i*bay
		var order := float(i)
		for side: float in [-1.0,1.0]:
			var x := side*SIDE*s
			var kind := 0
			if not (arched.has(i) or i == 0):
				var r := rng.randf()
				kind = 0 if r < 0.55 else (1 if r < 0.85 else 2)
			match kind:
				0:
					var shared := arched.has(i) or i == 0
					if tall: pieces.append(_piece(&"viaduct_top_stump",Transform3D(sb,Vector3(x,0.0,z)),order,not shared))
					pieces.append(_piece(&"viaduct_top_pier",Transform3D(sb,Vector3(x,top,z)),order+0.1,not shared))
				1:
					pieces.append(_piece(&"viaduct_top_stump",Transform3D(sb,Vector3(x,0.0,z)),order,true))
		if arched.has(i):
			# The arch rises after its piers, up through the nave onto them.
			var id := &"viaduct_top_arch" if rng.randf() < 0.5 else &"viaduct_top_arch_b"
			pieces.append(_piece(id,Transform3D(ab,Vector3(0.0,top,z)),order+0.8,false))
			openings.append({"at":Vector3(0.0,(OPEN_FLOOR+ARCH_OPEN.y*s)*0.5,z),"size":Vector2(ARCH_OPEN.x*s,ARCH_OPEN.y*s-OPEN_FLOOR)})
		elif i > 0 and i < bays and rng.randf() < 0.3:
			# A rib that fell: half an arch still on one pier, high over the side.
			var b := ab if rng.randf() < 0.5 else Basis(Vector3.UP,PI)*ab
			var side := -1.0 if b.x.x > 0.0 else 1.0
			# Only where that side's pier still stands whole; it and its plinth
			# move to the shared base so the half arch stays seated on them.
			if _seat(pieces,Vector3(side*SIDE*s,top,z)):
				pieces.append(_piece(&"viaduct_top_arch_broken",Transform3D(b,Vector3(0.0,top,z)),order+0.8,false))
	if not entry_arch:
		# The open near end: in between the walls, under nothing.
		openings.push_front({"at":Vector3(0.0,(OPEN_FLOOR+22.0*s)*0.5,z0),"size":Vector2(ARCH_OPEN.x*s,22.0*s-OPEN_FLOOR)})
	# The side walls, a bay at a time; at least one bay between the ends low
	# or open on one side, a way to peel out partway.
	var walls: Array = []
	for i in bays: walls.append([_pick_wall(rng),_pick_wall(rng)])
	var peel := false
	for i in range(1,bays-1): peel = peel or LOW.has(walls[i][0]) or LOW.has(walls[i][1])
	if not peel: walls[rng.randi_range(1,bays-2)][rng.randi_range(0,1)] = LOW[rng.randi_range(0,LOW.size()-1)]
	for i in bays:
		var z := z0+(i+0.5)*bay
		for k in 2:
			var id: StringName = walls[i][k]
			if id == &"": continue
			var side := float(2*k-1)
			var turn := PI*0.5 if rng.randf() < 0.5 else -PI*0.5
			# A broken arcade's fallen stones: its short heap (local -z) toward the nave.
			if id == &"sanctuary_arch_broken": turn = side*PI*0.5
			var b := Basis(Vector3.UP,turn)*sb
			pieces.append(_piece(id,Transform3D(b,Vector3(side*SIDE*s,0.0,z)),float(i)+0.4,true))
	# Things outside the walls, kept apart: centres and radii across the ground.
	var outside: Array = []
	# A tower at a near corner, maybe, the way the cathedral's west front has one.
	if rng.randf() < 0.45:
		var corner := -1.0 if rng.randf() < 0.5 else 1.0
		var id := &"tombs_tower" if rng.randf() < 0.6 else &"tombs_tower_cracked"
		var at := Vector3(corner*(SIDE+1.7+7.7+1.5)*s,0.0,z0+6.0*s)
		pieces.append(_piece(id,Transform3D(sb,at),0.0,true))
		outside.append([at,11.0*s])
	# Fallen blocks outside the walls, never in the nave.
	for k in rng.randi_range(1,4):
		var f: Array = FALLEN[rng.randi_range(0,FALLEN.size()-1)]
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var r: float = float(f[1])*s
		var at := Vector3(side*(SIDE*s+3.0*s+r+rng.randf_range(1.0,8.0)),float(f[2])*s,rng.randf_range(z0,-z0))
		var b := Basis(Vector3.UP,rng.randf()*TAU)
		if f[3]: b = b*Basis(Vector3.RIGHT,PI*0.5)
		var free := true
		for o: Array in outside: free = free and Vector2(at.x-o[0].x,at.z-o[0].z).length() > r+float(o[1])+2.0
		if not free: continue
		outside.append([at,r])
		pieces.append(_piece(f[0],Transform3D(b.scaled(Vector3.ONE*s),at),(at.z-z0)/bay+0.2,true))
	return {"pieces":pieces,"openings":openings,"variant":bays*10+(1 if tall else 0),"turn":true,"skew":0.0}

static func _piece(id: StringName, xf: Transform3D, order: float, ground: bool) -> Dictionary:
	var p := {"id":id,"xf":xf,"order":order}
	if ground: p.ground = true
	return p

static func _pick_wall(rng: RandomNumberGenerator) -> StringName:
	var total := 0.0
	for w: Array in WALLS: total += float(w[1])
	var x := rng.randf()*total
	for w: Array in WALLS:
		x -= float(w[1])
		if x <= 0.0: return w[0]
	return &""

## The whole pier at `at` (its top) and its plinth put on the shared base; false if none stands there.
static func _seat(pieces: Array, at: Vector3) -> bool:
	var found := false
	for p: Dictionary in pieces:
		if p.id == &"viaduct_top_pier" and (p.xf as Transform3D).origin.distance_to(at) < 0.5: found = true
	if not found: return false
	for p: Dictionary in pieces:
		var o: Vector3 = (p.xf as Transform3D).origin
		if Vector2(o.x-at.x,o.z-at.z).length() < 0.5 and p.id in [&"viaduct_top_pier",&"viaduct_top_stump"]: p.erase("ground")
	return true

## Fisher-Yates with the given rng (Array.shuffle uses the global one).
static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size()-1,0,-1):
		var j := rng.randi_range(0,i)
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t
