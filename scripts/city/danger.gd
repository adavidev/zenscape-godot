extends Node
## Where the fighting is: the war zones civilians keep out of.
##
## A list of hot spots {p, r, until}, stamped where men and walkers are in
## action, where shells burst, round the enemy's columns and round the
## men-of-war in a sea fight. A spot stays hot HOLD seconds after its last
## stamp, so an area counts as settled once nothing has happened in it for
## that long. Villagers (villagers.gd), the airships and seaplanes
## (airships.gd) and the shipping in the roads (navy.gd) ask `hot()` and keep
## clear, and go back when it is settled.
##
## Hooked by studies/island_city.gd as sim meta "danger" (and navy.danger).
## Real seconds, like the army's: the city's day speed doesn't stretch a war.

const HOLD := 30.0          ## s an area stays a war zone after its last shot
const MERGE := 60.0         ## m: a stamp this near a spot freshens that spot
const MAX_SPOTS := 160
const POLL := 0.5           ## s between looks at the armies
const R_FIGHT := 160.0      ## m round a unit in action (a foe in its reach)
const R_COLUMN := 110.0     ## m round an attacking column on the move
const R_BLAST := 130.0      ## m round a shell's burst
const R_SEA_FIGHT := 380.0  ## m round a man-of-war in a sea fight

signal said(text: String)

var walkers: Node = null
var gunnery: Node = null
var spots: Array = []       ## {p: Vector3, r: float, until: float}
var clock := 0.0
var version := 0            ## bumped when a war zone starts or ends
var stamps := 0             ## for checks
var usec := 0               ## time in _process, for the log
var _poll_t := 0.0
var _was_hot := false
var _quiet_t := 0.0
const QUIET_SAY := 45.0     ## s with no zone before "all quiet" is said

func setup(army: Node, guns: Node = null) -> void:
	walkers = army
	gunnery = guns
	if walkers != null and walkers.get("on_blast") != null:
		walkers.on_blast = func(at: Vector3, power: float) -> void: stamp(at, R_BLAST * sqrt(maxf(power, 0.5)))

## Marks the ground within `radius` of `at` as a war zone from now for HOLD s.
func stamp(at: Vector3, radius: float, hold := HOLD) -> void:
	stamps += 1
	_dirty = true
	var until := clock + hold
	for s: Dictionary in spots:
		if Vector2(at.x - s.p.x, at.z - s.p.z).length() < MERGE:
			s.until = maxf(float(s.until), until)
			s.r = maxf(float(s.r), radius)
			return
	if spots.size() >= MAX_SPOTS:
		# Full: the one nearest its end gives way.
		var k := 0
		for j in spots.size():
			if float(spots[j].until) < float(spots[k].until): k = j
		spots.remove_at(k)
	spots.append({"p": at, "r": radius, "until": until})
	if spots.size() == 1: version += 1

## Whether `p` is in a war zone (within `margin` m of one). Reads packed
## copies of the spots (_pack), as villagers ask it hundreds of times a step.
func hot(p: Vector3, margin := 0.0) -> bool:
	if _dirty: _pack()
	for k in _px.size():
		var r := _pr[k] + margin
		var dx := p.x - _px[k]
		var dz := p.z - _pz[k]
		if dx * dx + dz * dz < r * r: return true
	return false

var _px := PackedFloat32Array()
var _pz := PackedFloat32Array()
var _pr := PackedFloat32Array()
var _dirty := true
func _pack() -> void:
	_dirty = false
	_px.resize(spots.size())
	_pz.resize(spots.size())
	_pr.resize(spots.size())
	for k in spots.size():
		_px[k] = spots[k].p.x
		_pz[k] = spots[k].p.z
		_pr[k] = spots[k].r

func any() -> bool:
	return not spots.is_empty()

## The hot spot nearest `p` (its centre), or null with none.
func nearest(p: Vector3) -> Variant:
	var best: Variant = null
	var bd := INF
	for s: Dictionary in spots:
		var d := Vector2(p.x - s.p.x, p.z - s.p.z).length() - float(s.r)
		if d < bd:
			bd = d
			best = s.p
	return best

## A point `dist` m beyond the war zones from `p`, away from the nearest one.
func away(p: Vector3, dist: float) -> Vector3:
	var c: Variant = nearest(p)
	if c == null: return p
	var d := Vector3(p.x - c.x, 0.0, p.z - c.z)
	if d.length() < 1.0: d = Vector3(1, 0, 0)
	return Vector3(c.x, p.y, c.z) + d.normalized() * dist

## How far the war zones reach from their middle (for HUD lines).
func extent() -> Rect2:
	var r := Rect2()
	for k in spots.size():
		var s: Dictionary = spots[k]
		var b := Rect2(s.p.x - s.r, s.p.z - s.r, s.r * 2.0, s.r * 2.0)
		r = b if k == 0 else r.merge(b)
	return r

func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	var t0 := Time.get_ticks_usec()
	clock += delta
	_poll_t -= delta
	if _poll_t <= 0.0:
		_poll_t = POLL
		_poll()
	# Settled areas drop out.
	for k in range(spots.size() - 1, -1, -1):
		if float(spots[k].until) < clock:
			spots.remove_at(k)
			_dirty = true
	# Announced with some hysteresis: "all quiet" only after QUIET_SAY s with
	# no zone at all, so one straggler's shot after a battle doesn't flip it.
	var now := not spots.is_empty()
	_quiet_t = 0.0 if now else _quiet_t + delta
	if now != _was_hot and (now or _quiet_t >= QUIET_SAY):
		_was_hot = now
		version += 1
		var t := "Fighting: the townsfolk, airships and shipping keep clear of it" if now else "All quiet: the townsfolk and the shipping come back"
		print("war: ", t)
		said.emit(t)
	usec += Time.get_ticks_usec() - t0

## The armies and the fleets as they stand: units in action, enemy columns,
## men-of-war in a sea fight.
func _poll() -> void:
	if walkers != null and walkers.get("units") != null:
		var stats: Dictionary = walkers.STATS
		for u: Dictionary in walkers.units:
			if u.dead or int(u.get("aboard", 0)) != 0: continue
			var f: Dictionary = u.get("foe", {})
			var reach := float((stats.get(u.kind, {}) as Dictionary).get("range", 0.0))
			if not f.is_empty() and not f.dead and (f.pos as Vector3).distance_to(u.pos) <= reach * 1.1:
				stamp(u.pos, R_FIGHT)
			elif int(u.side) == 1 and String(u.get("mode", "")) == "amove":
				# A raiding column or a landing on its way in.
				stamp(u.pos, R_COLUMN)
	if gunnery != null and gunnery.get("engaged") != null:
		for e: Dictionary in gunnery.engaged:
			var s: Dictionary = e.s
			if s.has("body"): stamp((s.body as RefCounted).pos, R_SEA_FIGHT)
