extends RefCounted
## The west valley's gorge on the Nahanni map (nahanni.gd; --gorge=0 the west
## valley as it was): a winding slot cut from the field's edge down toward the
## west lake, its river dropping in over a fall at its head. Its rows stand in
## the WEST line in place of its two upper rows (LandField `vale`: a wall
## share over 1 is a gorge's wall, GORGE_*), the fall a `vale_falls` row.

## The gorge's run: from HEAD (at the field's edge) to MOUTH (where the valley
## opens again), and its points along it: [share of the way from HEAD to
## MOUTH, swing off that line (m, + to the right going down), floor (m over the
## sea), half-width (m), wall left, wall right (1 a valley wall .. 2 a gorge's
## sheer, tall wall)]. Four bends (the swings), so the mouth is out of sight
## from the head; the slot pinches to about 30 m between its walls and opens
## to about 80 (the warp and the walls' relief swing it some).
const HEAD := Vector2(-440.0,-570.0)
const MOUTH := Vector2(-1240.0,-1520.0)
const POINTS := [
	[0.0,0.0,106.0,40.0,1.9,1.9],
	[0.085,0.0,76.0,22.0,1.8,1.6],
	[0.24,95.0,73.0,14.0,2.0,2.0],
	[0.41,-85.0,69.0,30.0,1.6,1.9],
	[0.575,85.0,65.0,11.0,2.0,2.0],
	[0.74,-75.0,61.0,28.0,1.9,1.5],
	[0.89,35.0,57.0,15.0,2.0,1.9],
	[1.0,0.0,53.0,40.0,1.3,1.2],
]
## The fall at its head: between its first two points, this drop (m) of the
## floor's fall gathered into one face (LandField `vale_falls`).
const FALL_DROP := 30.0

## The gorge's control rows for nahanni.gd's line format ([x, z, floor, half,
## wall L, wall R, spurs]).
static func rows() -> Array:
	var along := MOUTH-HEAD
	var side := Vector2(-along.y,along.x).normalized()
	# (+ to the right going down: the line's right is its -side here.)
	var out: Array = []
	for p: Array in POINTS:
		var at: Vector2 = HEAD+along*float(p[0])-side*float(p[1])
		out.append([at.x,at.y,float(p[2]),float(p[3]),float(p[4]),float(p[5]),0.0])
	return out

## The fall's middle on the gorge's line (x, z): halfway between its first two points.
static func fall_at() -> Vector2:
	var r := rows()
	return (Vector2(r[0][0],r[0][1])+Vector2(r[1][0],r[1][1]))*0.5

## Line `line`'s rows in LandField's `vale` (rows of 9) as [x, z, way] (the
## land's own frame: before the warp).
static func line_of(vale: PackedFloat32Array, line: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var at := -1
	for i in vale.size()/9:
		if i == 0 or vale[i*9+4] > 0.5: at += 1
		if at == line: out.append(Vector3(vale[i*9],vale[i*9+1],vale[i*9+7]))
		elif at > line: break
	return out

## The point of `rows` (`line_of`) `way` m along, and its way down (x, z; unit).
static func at_way(rows: Array[Vector3], way: float) -> Array[Vector2]:
	for i in range(1,rows.size()):
		if rows[i].z >= way or i == rows.size()-1:
			var a := rows[i-1]
			var b := rows[i]
			var t := clampf((way-a.z)/maxf(b.z-a.z,1e-6),0.0,1.0)
			return [Vector2(lerpf(a.x,b.x,t),lerpf(a.y,b.y,t)),Vector2(b.x-a.x,b.y-a.y).normalized()]
	return [Vector2.ZERO,Vector2(0.0,-1.0)]

## The way along `rows` where it passes nearest `p`.
static func way_near(rows: Array[Vector3], p: Vector2) -> float:
	var best := INF
	var way := 0.0
	for i in range(1,rows.size()):
		var a := Vector2(rows[i-1].x,rows[i-1].y)
		var b := Vector2(rows[i].x,rows[i].y)
		var t := clampf((p-a).dot(b-a)/maxf((b-a).length_squared(),1e-6),0.0,1.0)
		var d := p.distance_to(a.lerp(b,t))
		if d < best:
			best = d
			way = lerpf(rows[i-1].z,rows[i].z,t)
	return way

## Where a point of the land's own frame (a line's, before the warp) stands in
## the world: LandField `_vale` moves each world point by its valleys' warp
## (`vale_warp` m, the noise LandField `_noise(_valley_warp,11,...)` makes for
## land seed `land_seed`) before reading the lines, so this undoes it.
static func to_world(p: Vector2, land_seed: int, warp: float) -> Vector2:
	if warp <= 0.0: return p
	var n := FastNoiseLite.new()
	n.seed = land_seed*7919+11*104729
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 1.0/1100.0
	n.fractal_type = FastNoiseLite.FRACTAL_NONE
	n.fractal_octaves = 1
	var w := p
	for k in 30:
		w = p-Vector2(n.get_noise_2d(w.x,w.y),n.get_noise_2d(w.x-4111.0,w.y+2027.0))*warp
	return w

## The gorge's line in the world, a point every `step` m of its way, from
## `before` m short of its head to `after` m past its mouth (x, z).
static func path(land: Dictionary, land_seed: int, step := 10.0, before := 0.0, after := 0.0) -> Array[Vector2]:
	var rows := line_of(land.get("vale",PackedFloat32Array()),1)
	var r := rows()
	var w0 := way_near(rows,Vector2(r[0][0],r[0][1]))-before
	var w1 := way_near(rows,Vector2(r[r.size()-1][0],r[r.size()-1][1]))+after
	var out: Array[Vector2] = []
	var way := w0
	while way <= w1:
		out.append(to_world(at_way(rows,way)[0],land_seed,float(land.get("vale_warp",0.0))))
		way += step
	return out

## Whether the gorge is wanted (--gorge=0 none).
static func wanted() -> bool:
	return "--gorge=0" not in preload("res://scripts/launch_args.gd").user_args()
