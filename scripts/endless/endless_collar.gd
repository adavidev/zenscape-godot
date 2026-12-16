extends RefCounted
## The collar: one standing ring of dense cloud round a place, apart from the
## cloud field (scripts/endless/endless_clouds.gd calls it; the march is
## shaders/endless_cloud_march.glsl, "The collar"). A flat slab between an
## inner and an outer radius and a band of heights, its noise turning slowly
## about its centre. It does not drift with the wind and `--cloud-cover`
## does not touch it; it stands in every world the scene plays.
##
## `EndlessClouds.set_collar(centre, radius, lo, hi)` puts it in
## (`clear_collar()` takes it out). `--collar=0` leaves it out whatever the
## scene asks; `--collar=x,z,radius,lo,hi` stands one at that spot for a still
## (the scene's own calls are then ignored).

const Field = preload("res://scripts/endless/land_field.gd")
const LaunchArgs = preload("res://scripts/launch_args.gd")

## The turn (rad/s): about one round in 26 minutes.
const TURN := 0.004
## The ring's inner radius as a share of the outer, when not given.
const INNER_SHARE := 0.45
## The first of the march buffer's spare floats (spare[3]; scripts/endless/
## endless_clouds.gd _fill): the centre xz, outer and inner radius, then
## the base y, the top y (world), the turn and on.
const AT := 80
# Optional rolling inversion inside the same cylinder. Spare[9] holds
# the number of crowns, spare[10..15] their centres and curvatures,
# spare[16..17] their world heights. Keep in sync with collar_inside.
const BANK := 104
const MAX_ROLLS := 6
var crowns := PackedVector4Array()
var tops := PackedFloat32Array()

var on := false
var centre := Vector2.ZERO
var radius := 0.0
## Optional minimum base of passing clouds over a high pass, in world metres.
var lift := 0.0
var inner := 0.0
## World heights.
var lo := 0.0
var hi := 0.0
var allowed := true
var forced := false

## Reads the launch flags: `--collar=0`, or `--collar=x,z,radius,lo,hi`.
func read_flags() -> void:
	for a: String in LaunchArgs.user_args():
		if not a.begins_with("--collar="): continue
		var v := a.get_slice("=", 1)
		if v == "0":
			allowed = false
			on = false
			return
		var p := v.split(",")
		if p.size() >= 5:
			forced = false
			set_ring(Vector2(p[0].to_float(), p[1].to_float()), p[2].to_float(), p[3].to_float(), p[4].to_float())
			forced = true

## A ring at `at` (xz; a Vector3's x and z), outer radius `outer` m, its base
## and top `base` and `top` m over the sea (SEA_Y), the hole `hole` m
## across the inside (default INNER_SHARE of the radius, 0 a whole disc).
## Optional rolls shape the top inside this bound. Each is an offset in XZ,
## a pair of positive radii and a crest in metres above sea.
func set_ring(at: Variant, outer: float, base: float, top: float, hole := -1.0, lift_to := 0.0, rolls: Array = []) -> void:
	if not allowed or forced: return
	centre = Vector2(at.x, at.z) if at is Vector3 else Vector2(at)
	radius = maxf(outer, 10.0)
	lift = lift_to
	inner = clampf(radius * INNER_SHARE if hole < 0.0 else hole * 0.5, 0.0, radius - 5.0)
	lo = Field.SEA_Y + base
	hi = Field.SEA_Y + maxf(top, base + 10.0)
	crowns.clear()
	tops.clear()
	assert(rolls.size() <= MAX_ROLLS)
	for i in mini(rolls.size(),MAX_ROLLS):
		var roll: Array = rolls[i]
		var offset: Vector2 = roll[0]
		var axes: Vector2 = roll[1]
		assert(axes.x > 0.0 and axes.y > 0.0)
		var crest := clampf(Field.SEA_Y + float(roll[2]),lo,hi)
		var curve := Vector2.ONE*(crest-lo)/(axes*axes)
		crowns.append(Vector4(offset.x,offset.y,curve.x,curve.y))
		tops.append(crest)
	on = true

func clear() -> void:
	if forced: return
	on = false

## The march's floats (spare[3], spare[4]) at the clock `time`.
func put(p: PackedFloat32Array, time: float) -> void:
	p[BANK] = 0.0
	if not on:
		for i in 8: p[AT + i] = 0.0
		return
	p[BANK] = crowns.size()
	for i in crowns.size():
		for axis in 4: p[BANK+4+i*4+axis] = crowns[i][axis]
		p[BANK+28+i] = tops[i]
	p[AT] = centre.x
	p[AT + 1] = centre.y
	p[AT + 2] = radius
	p[AT + 3] = inner
	p[AT + 4] = lo
	p[AT + 5] = hi
	p[AT + 6] = fposmod(time * TURN, TAU)
	p[AT + 7] = maxf(1.0,lift) # 0 off, 1 ordinary, >1 raised cloud floor

## How far `p` is into the collar's smooth body (m; negative outside).
func depth(p: Vector3) -> float:
	if not on: return -1e9
	var rel := Vector2(p.x,p.z)-centre
	var r := rel.length()
	var top := hi
	if not crowns.is_empty():
		top = -INF
		for i in crowns.size():
			var c := crowns[i]
			var offset := rel-Vector2(c.x,c.y)
			top = maxf(top,tops[i]-(offset*offset).dot(Vector2(c.z,c.w)))
	var wall := minf(radius-r,r-inner) if inner > 0.0 else radius-r
	return minf(wall,minf(p.y-lo,top-p.y))
