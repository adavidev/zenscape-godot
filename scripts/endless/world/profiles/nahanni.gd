extends "res://scripts/endless/world/profiles/wilderness.gd"
## Nahanni (--world=nahanni): an experiment in a second map. One placed
## valley that slopes the whole way: it starts as a pass high in a ring of
## giant mountains (in place of the wilderness's sea), winds down into an
## open field, and branches there into two valleys that run on down to lakes
## under the far wall; a side valley joins it part-way. No tiers or walls:
## the land climbs off every floor in one eased slope (LandField `_vale`).
## It starts from wilderness's tables; none of wilderness's placed
## content (sites, finds) is keyed to this id.

## The valleys, each a line of [x, z, the floor's height (m over the sea),
## its half-width (m), the rock wall on its left and on its right (0 a
## gentle side .. 1 a full wall), the spurs' share (0 none .. 0.6: rock ribs
## reaching into the floor from each side in turn, and knolls on the floor)],
## from the top down; `_curve` rounds them. The floor is kept changing:
## narrows between walls, steps where it drops fast, wide stretches with
## spurs to weave through.
const MAIN := [[150,4700,470,90,0.8,0.8,0.0],[-80,4000,400,110,0.3,0.6,0.2],[-430,3450,352,70,1.0,1.0,0.0],[-380,3050,300,60,1.0,0.7,0.0],
	[-60,2700,285,190,0.0,0.3,0.5],[160,2350,265,170,0.2,0.0,0.5],[420,2000,240,75,1.0,1.0,0.0],[560,1650,198,200,0.5,0.0,0.4],
	[430,1100,172,400,0.0,0.2,0.3],[250,650,148,430,0.0,0.0,0.0],[0,250,130,520,0.0,0.0,0.0],[0,-250,122,520,0.0,0.0,0.0]]
const WEST := [[0,-250,122,520,0.0,0.0,0.0],[-700,-700,105,200,0.0,0.4,0.4],[-1300,-1300,80,90,1.0,1.0,0.0],[-1100,-2100,46,170,0.3,0.0,0.5],
	[-1900,-2700,22,220,0.0,0.0,0.3],[-2500,-3200,-14,380,0.0,0.0,0.0],[-2700,-3500,-16,380,0.0,0.0,0.0]]
const EAST := [[0,-250,122,520,0.0,0.0,0.0],[800,-600,104,190,0.4,0.0,0.4],[1500,-700,84,80,1.0,1.0,0.0],[2100,-1400,50,170,0.0,0.5,0.5],
	[2000,-2200,30,200,0.0,0.0,0.3],[2700,-2900,-14,380,0.0,0.0,0.0],[2950,-3200,-16,380,0.0,0.0,0.0]]
# --side-meadow: up the west tributary from the viaduct. Two broad
# shelves either side of a narrow shoulder. Leave the mouth on SIDE.
const MEADOW := [
	[-2700,2200,430,100,0.5,0.5,0.3],
	[-2510,2150,411,190,0.12,0.55,0.22],
	[-2280,2240,390,285,0.0,0.16,0.09],
	[-2060,2435,378,220,0.34,0.0,0.22],
	[-1910,2490,365,145,0.0,0.56,0.26],
	[-1700,2500,349,315,0.05,0.0,0.0],
	[-1520,2430,344,295,0.0,0.0,0.06],
	[-1270,2285,330,248,0.14,0.0,0.14],
	[-1070,2260,314,165,0.5,0.14,0.24],
	[-850,2300,305,80,1.0,1.0,0.0],
	[150,2380,266,150,0.0,0.0,0.0],
]
const SIDE := [[-2700,2200,430,100,0.5,0.5,0.3],[-1750,2550,365,110,0.0,0.6,0.4],[-850,2300,305,80,1.0,1.0,0.0],[150,2380,266,150,0.0,0.0,0.0]]
## The wedge above the field: a tongue of land to ride up from its tail
## [x, z] to its tip [x, z], this tall and this wide (half) at the tip, where
## it breaks off in a cliff over the field; the river passes to its east, a
## tight way to its west.
const WEDGE := [330.0,1500.0,-20.0,640.0,95.0,110.0]
## Rock fins on the land (LandField `vale_fins`, the fin ridge's section, in
## the native field too): each its middle (x, z), heading (degrees clockwise
## from -z; its length runs that way), length and base width (m), top width
## (m, the grass crest), height (m), bend (m, its spine's swing each way, + to
## the east in its south half at heading 0), face (-1 sheer on its west side
## at heading 0 only, 1 the east, 0 both; the other side a grass ramp), and an
## optional notch: notch at (-1 north end .. 1 south end), notch_half (m),
## notch_floor (share of the crest left standing in it), and an optional
## waterfall: fall_at (-1..1 as the notch), fall_half (m: its face sheer to the
## floor that far each way), fall_side (1 the east face at heading 0, -1 the
## west), pool_r (m: the plunge pool dug at its foot); its water hung by
## piece_dress.gd.
const FINS := [
	# The fin ridge (was a land piece: length 900, base width 120, top 36). Its
	# north end off the west valley's river, its south end past the wedge's tip
	# with a gap of about 90 m between them; a saddle notched in its south half.
	{"at":Vector2(-330.0,330.0),"heading":8.0,"length":1300.0,"width":190.0,"top":60.0,"tall":150.0,"bend":60.0,"face":0.0,
		"notch_at":0.36,"notch_half":24.0,"notch_floor":0.22,
		# Its waterfall on the east face of its north half, clear of the notch
		# and of the rib's slot on its west side.
		"fall_at":-0.185,"fall_half":10.0,"fall_side":1.0,"pool_r":18.0},
	# An outlier in line with it, lower, beyond its south end.
	{"at":Vector2(-470.0,1170.0),"heading":8.0,"length":280.0,"width":80.0,"top":18.0,"tall":45.0,"bend":15.0,"face":-1.0},
	# A lower rib west of its north half, sheer toward it: a slot 110-180 m wide.
	{"at":Vector2(-590.0,90.0),"heading":8.0,"length":520.0,"width":70.0,"top":14.0,"tall":55.0,"bend":-20.0,"face":1.0},
	# A rock garden in the field south-west of it: outcrops to weave through.
	{"at":Vector2(-650.0,520.0),"heading":20.0,"length":110.0,"width":40.0,"top":8.0,"tall":28.0,"bend":10.0,"face":1.0},
	{"at":Vector2(-770.0,610.0),"heading":70.0,"length":90.0,"width":35.0,"top":6.0,"tall":22.0,"bend":0.0,"face":-1.0},
	{"at":Vector2(-640.0,690.0),"heading":340.0,"length":130.0,"width":45.0,"top":10.0,"tall":34.0,"bend":12.0,"face":0.0},
	{"at":Vector2(-790.0,770.0),"heading":35.0,"length":80.0,"width":30.0,"top":6.0,"tall":18.0,"bend":0.0,"face":1.0},
	{"at":Vector2(-560.0,820.0),"heading":300.0,"length":100.0,"width":38.0,"top":8.0,"tall":25.0,"bend":-8.0,"face":-1.0},
	# The west valley above the scarp: two fins along the floor, sheer to each
	# other, 140 m apart (a slot about 90 m wide over their scree and boulders).
	{"at":Vector2(-1240.0,-2330.0),"heading":307.0,"length":240.0,"width":45.0,"top":10.0,"tall":40.0,"bend":8.0,"face":1.0},
	{"at":Vector2(-1156.0,-2442.0),"heading":307.0,"length":200.0,"width":45.0,"top":10.0,"tall":36.0,"bend":-6.0,"face":-1.0},
	# Below the scarp, short of the lake: a rock garden on the floor.
	{"at":Vector2(-2030.0,-3000.0),"heading":40.0,"length":120.0,"width":42.0,"top":8.0,"tall":30.0,"bend":10.0,"face":1.0},
	{"at":Vector2(-1950.0,-2910.0),"heading":95.0,"length":90.0,"width":34.0,"top":6.0,"tall":24.0,"bend":0.0,"face":-1.0},
	{"at":Vector2(-2120.0,-3080.0),"heading":350.0,"length":100.0,"width":38.0,"top":8.0,"tall":26.0,"bend":-8.0,"face":0.0},
	{"at":Vector2(-1890.0,-3030.0),"heading":20.0,"length":80.0,"width":30.0,"top":6.0,"tall":20.0,"bend":0.0,"face":1.0},
]
## Scarps across the land (LandField `vale_scarps`): each its middle foot (x,
## z), heading (degrees clockwise from -z: it faces down the valley the way a
## flight up it comes at it), half its span (m), height (m), and how far in
## front and behind (m) the land's own climb is gathered into it. The west
## valley's (was a land piece, scripts/pieces/scarp.gd): across its lower
## reach, facing down it, so flying up from the lake you meet its face; its
## front stops short of the lake, the river through it in a gorge.
const SCARPS := [
	{"at":Vector2(-1577.0,-2504.0),"heading":125.0,"half":480.0,"tall":75.0,"front":350.0,"back":950.0},
]
const EastRock = preload("res://scripts/endless/world/nahanni/east_rock.gd")
## The west valley's gorge (world/nahanni/gorge.gd; --gorge=0 none): its rows
## in WEST in place of WEST's two upper rows, its fall a `vale_falls` row.
const Gorge = preload("res://scripts/endless/world/nahanni/gorge.gd")
## The west line's index among the lines (MAIN, WEST, EAST, SIDE).
const WEST_LINE := 1
## Placed flower fields (EndlessPatch `field_rows`; --flower-fields=0 none):
## each a spine of Vector3(x, z, half-width m) laid along the land, its kind
## (EndlessPatch FIELD_KINDS: buttercup, daisy, poppy, lupine, pink, magenta,
## dandelion), heart (the drifts' weight at its spine: 1 a drift's heart, more
## grows thicker), feather (m, the edge's fade inside the half-width), an
## optional paint (the ground's colour under and past the flowers, 1 as a
## drift's kind, more for a dark kind) and an optional keep (the share of
## flower tries kept inside the field, EndlessGrass FIELD_KEEP 0.35 if left
## out). The drifts' warp rags the edges. At most 16 spans in all.
## None placed: the two east valley fields (magenta at the mouth, poppy on the
## reach above the lake) were flown and taken out.
const FLOWER_FIELDS := []
## Hill country (--hills) leaves the land round the pass as it was: none of it
## within [x, z] [2] m, all of it past [3] m (the spawn's first km down the valley).
const HILLS_KEEP := [-200.0,3600.0,700.0,1100.0]
## A curve's points stand this far apart (m); GORGE_STEP on a span to or
## from a gorge's row (a wall over 1), so its bends and slot stay round.
const STEP := 80.0
const GORGE_STEP := 25.0
## A half-width is never under 30 m, a gorge's line's under GORGE_HALF.
const GORGE_HALF := 8.0

func _init() -> void:
	super()
	id = "nahanni"
	title = "Nahanni"
	var vale := PackedFloat32Array()
	var west: Array = WEST
	var gorge := Gorge.wanted()
	if gorge: west = [WEST[0]]+Gorge.rows()+WEST.slice(3)
	var side_meadow := "--side-meadow" in preload("res://scripts/launch_args.gd").user_args()
	for line: Array in [MAIN,west,EAST]: vale.append_array(_curve(line))
	var branch := _curve(SIDE)
	if side_meadow:
		# Preserve the interpolated mouth and its spur phase at the junction.
		var upstream := _curve(MEADOW)
		var tail := int(ceil(Vector2(1000,80).length()/STEP))+1
		branch = branch.slice(branch.size()-9*tail)
		upstream.resize(upstream.size()-9*tail)
		upstream.append_array(branch)
		branch = upstream
	vale.append_array(branch)
	land.merge({
		# The land off the valleys: rolling, the ranges tall on the high ground
		# between them; no tiers, and none of the noise's own valleys (so none of their rivers).
		"continent_lift":34.0,"continent_swing":40.0,"hill_tall":20.0,"peak_tall":Vector2(160.0,300.0),"snow":800.0,
		"valleys":0.0,
		# The placed valleys: the land climbs 0.32 m a metre off a floor, eased
		# in over 350 m; the lines wander 110 m by the warp noise.
		"vale":vale,"vale_slope":0.32,"vale_ease":350.0,"vale_keep":0.1,"vale_warp":110.0,"vale_river":9.0,"vale_wall":70.0,"vale_knoll":26.0,"vale_wedge":PackedFloat32Array(WEDGE),
		# The rock less ruled: buttresses and gullies in the walls and the
		# wedge's cliffs (m), the rim's foot pushed out in spurs and lobes (m),
		# scree fans at its foot and under the wedge (m), the floors' roll (m);
		# and the fins (FINS).
		"vale_relief":22.0,"vale_foot":340.0,"vale_talus":70.0,"vale_hummock":4.0,"vale_fins":_fin_rows(FINS),"vale_scarps":_scarp_rows(SCARPS),
		# The edge: no sea. The land climbs rim_tall m into a ring of mountains
		# from rim_ramp m short of the line (LandField `_rim`).
		"coast_x":0.0,"coast_z":0.0,"coast_half":5600.0,"coast_corner":3200.0,"coast_ramp":1400.0,"coast_depth":0.0,"coast_wobble":450.0,
		"rim_tall":1500.0,"rim_ramp":2600.0,
		# Its upper faces broken: ribs and couloirs down them, a ragged skyline (m).
		"rim_relief":190.0},true)
	# The east valley's rock (world/nahanni/east_rock.gd: boulders at its
	# mouth and in the narrows' river, the slide at the bend and its
	# outrun, boulders in the lake's shallows); --east-rock=0 none.
	if "--east-rock=0" not in preload("res://scripts/launch_args.gd").user_args():
		land["vale_blocks"] = _block_rows(EastRock.ALL)
	# The gorge's fall at its head: the floor's fall over 50 m each side of
	# it gathered into one face.
	if gorge:
		var way := _way_near(_curve(west),Gorge.fall_at())
		land["vale_falls"] = PackedFloat32Array([WEST_LINE,way,Gorge.FALL_DROP,50.0,50.0])
	# Hill country (--hills; LandField `vale_hills`): the west and south-east
	# uplands let down under the grass line into rolling high meadow, the
	# floors given swells and round hills (none on the rivers and lakes);
	# the ring, and the pass and the run down from the spawn, as they were.
	if "--hills" in preload("res://scripts/launch_args.gd").user_args():
		land["vale_hills"] = 1.0
		land["vale_hills_keep"] = _hills_keep()
	elif side_meadow:
		land["vale_hills"] = 0.72
		# The existing hill mask accepts circular exclusions. Four distant
		# centres leave a softly bounded patch along this tributary. The
		# fifth keeps a flat landing meadow inside the lower bend.
		land["vale_hills_keep"] = PackedFloat32Array([
			49300,2350,50000,50350, -53300,2350,50000,50350,
			-2000,-48600,50000,50400, -2000,53200,50000,50400,
			-1610,2620,95,230])
	# The woods a little thinner, and up the slopes to a tree line moved up with the land.
	flora["forest"] = 0.35
	# Copses and lone trees out on the valley floors and the meadows
	# (--scatter=0 none; --forest=0.5 the woods as they were).
	flora["scatter"] = 1.3
	flora["scatter_lone"] = 0.6
	flora["tree_line"] = Vector2(430.0,560.0)
	# Wide flower fields of one kind (FLOWER_FIELDS).
	flora["flower_fields"] = FLOWER_FIELDS
	if side_meadow:
		preload("res://scripts/endless/world/nahanni/side_flora.gd").apply(flora)
	# The paint's heights (m over the sea) moved up with the land: turf up the
	# valley sides, bare stone and snow only on the rim.
	paint["alpine_lift"] = 480.0
	# The rivers drawn as the falls are, laid flat: white streaks rushing down
	# (EndlessLook river_rush_wanted; --river-look=mirror the water before).
	paint["river_rush"] = 1.0
	paint["river_silt"] = 1.0
	(paint.ground as Dictionary).merge({"alpine_lift":480.0,"turf_high":Vector2(380.0,540.0),"alpine_stone":Vector2(430.0,720.0),"summit_snow":Vector2(700.0,950.0)},true)
	layers = {"trees":true,"grass":true,"birds":true,"fish":true,"tunnels":0.0,"arches":0.0,"splits":0.0,"stacks":0.0,
		"balloons":true,"whale":false,"peak":false,"traffic":-1,
		# The megaliths (world/nahanni/placed.gd) in a dark weathered sarsen grey.
		"ruin_tone":"sarsen"}
	# The hot air balloons (endless_balloons.gd): groups only over the valley
	# floors and the lakes (the vale rows), a little ahead (the valleys bend),
	# coming more often and overlapping (room), so a handful hang in view;
	# no fields (a crowd), and no seed-1 odd groups (wilderness's finds).
	# Half the groups lead with a middle-height balloon, not a low one, to hang
	# against the valley walls. --balloon-gap= still sets the gap.
	balloons = {"vale":vale,"appear":Vector2(650.0,1500.0),"gap":55.0,"first":Vector2(2.0,6.0),"room":3,"fields":false,"odd":false,"low_first":0.5}
	# The start: in the pass at the valley's head, facing down it.
	spawn = {"at":Vector2(-80.0,4000.0),"alt":70.0,"heading":0.0}
	# (The fin ridge and the scarp stood here as greybox pieces,
	# scripts/endless/land_pieces.gd; they are rows of FINS and SCARPS now.)

## FINS as LandField's `vale_fins` rows (16 floats each).
static func _fin_rows(fins: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for f: Dictionary in fins:
		var at: Vector2 = f.at
		out.append_array([at.x,at.y,float(f.heading),float(f.length),float(f.width),float(f.top),float(f.tall),float(f.get("bend",0.0)),
			float(f.get("face",0.0)),float(f.get("notch_at",2.0)),float(f.get("notch_half",0.0)),float(f.get("notch_floor",1.0)),
			float(f.get("fall_at",2.0)),float(f.get("fall_half",0.0)),float(f.get("fall_side",1.0)),float(f.get("pool_r",10.0))])
	return out

## Blocks (world/nahanni/east_rock.gd's rows) as LandField's `vale_blocks`
## rows (24 floats each): the heading as its cos and sin, the facets' normals
## (each over its distance, in radii) from the row's seed (as
## tools/nahanni_rock.py's preview reads them), the last repeated to fill six.
static func _block_rows(groups: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for rows: Array in groups:
		for b: Array in rows:
			var hd := deg_to_rad(float(b[4]))
			out.append_array([float(b[0]),float(b[1]),float(b[2]),float(b[3]),cos(hd),sin(hd),float(b[5]),float(b[6]),float(b[7]),float(b[8]),float(b[9]),float(b[10])])
			var n := clampi(int(b[11]),3,6)
			var seed := float(b[12])
			var first := Vector2.ZERO
			for k in 6:
				var f := first
				if k < n:
					var a := TAU*(k+0.6*(_hash01(seed,k)-0.5))/n
					f = Vector2(cos(a),sin(a))/(0.86+0.26*_hash01(seed,k+17))
					if k == 0: first = f
				out.append_array([f.x,f.y])
	return out

static func _hash01(seed: float, k: int) -> float:
	var v := sin(seed*12.9898+k*78.233)*43758.5453
	return v-floor(v)

## SCARPS as LandField's `vale_scarps` rows (7 floats each).
static func _scarp_rows(scarps: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for c: Dictionary in scarps:
		var at: Vector2 = c.at
		out.append_array([at.x,at.y,float(c.heading),float(c.half),float(c.tall),float(c.front),float(c.back)])
	return out

## Hill country's keeps (LandField `vale_hills_keep` rows): the pass
## (HILLS_KEEP), and the land under each megalith (its clear + HILLS_SITE m) and
## along each isle ruin's line (circles every 120 m), as it was: they were laid
## out on it.
const HILLS_SITE := Vector2(30.0,200.0)
static func _hills_keep() -> PackedFloat32Array:
	var out := PackedFloat32Array(HILLS_KEEP)
	for row: Array in preload("res://scripts/endless/world/nahanni/placed.gd").SITES:
		var p: Dictionary = row[6]
		if row[1] == "megalith":
			var c := float(p.get("clear",60.0))
			out.append_array([float(row[3]),float(row[4]),c+HILLS_SITE.x,c+HILLS_SITE.y])
		elif row[1] == "isle_ruin" and p.has("line"):
			var a := Vector2(p.line[0][0],p.line[0][1])
			var b := Vector2(p.line[-1][0],p.line[-1][1])
			var n := maxi(int(ceil(a.distance_to(b)/120.0)),1)
			for i in n+1:
				var q := a.lerp(b,float(i)/n)
				out.append_array([q.x,q.y,60.0+HILLS_SITE.x,60.0+HILLS_SITE.y])
	return out

## `line` as a Catmull-Rom curve with a point every STEP m: LandField's `vale`
## rows (x, z, floor, half-width, 1 on the line's first point, wall left,
## wall right, the way along the line so far (m), the spurs' share).
static func _curve(line: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n := line.size()
	var way := 0.0
	var last := Vector2(float(line[0][0]),float(line[0][1]))
	# (Walls over 1 only on a line with a gorge's rows; else the share is held to 1 as ever.)
	var wall_most := 1.0
	for r: Array in line: wall_most = maxf(wall_most,minf(maxf(float(r[4]),float(r[5])),2.0))
	for i in n-1:
		var p0: Array = line[maxi(i-1,0)]
		var p1: Array = line[i]
		var p2: Array = line[i+1]
		var p3: Array = line[mini(i+2,n-1)]
		var span := Vector2(float(p2[0])-float(p1[0]),float(p2[1])-float(p1[1])).length()
		var gorge := maxf(maxf(float(p1[4]),float(p1[5])),maxf(float(p2[4]),float(p2[5]))) > 1.0
		var cuts := maxi(int(ceil(span/(GORGE_STEP if gorge else STEP))),1)
		for c in cuts+(1 if i == n-2 else 0):
			var t := float(c)/float(cuts)
			var v := PackedFloat32Array()
			for k in 7:
				var a := float(p0[k])
				var b := float(p1[k])
				var d := float(p2[k])
				var e := float(p3[k])
				v.append(0.5*((2.0*b)+(d-a)*t+(2.0*a-5.0*b+4.0*d-e)*t*t+(3.0*b-a-3.0*d+e)*t*t*t))
			way += Vector2(v[0],v[1]).distance_to(last)
			last = Vector2(v[0],v[1])
			out.append_array([v[0],v[1],v[2],maxf(v[3],30.0 if wall_most <= 1.0 else GORGE_HALF),1.0 if i == 0 and c == 0 else 0.0,clampf(v[4],0.0,wall_most),clampf(v[5],0.0,wall_most),way,clampf(v[6],0.0,0.6)])
	return out

## The way (m) along a line's curve rows (`_curve`) where it passes nearest `p`.
static func _way_near(rows: PackedFloat32Array, p: Vector2) -> float:
	var best := INF
	var way := 0.0
	for i in range(1,rows.size()/9):
		var a := Vector2(rows[(i-1)*9],rows[(i-1)*9+1])
		var b := Vector2(rows[i*9],rows[i*9+1])
		var t := clampf((p-a).dot(b-a)/maxf((b-a).length_squared(),1e-6),0.0,1.0)
		var d := p.distance_to(a.lerp(b,t))
		if d < best:
			best = d
			way = lerpf(rows[(i-1)*9+7],rows[i*9+7],t)
	return way
