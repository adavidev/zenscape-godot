extends "res://scripts/city/airships/airships.gd"
## The island city's ferries: ferry landings on the shore (building kind
## "ferry_landing") build small passenger steamers of the 1890s-1900s
## (ship_types.gd "ferry", a screw steamer, and "paddle_ferry", in turn) and
## run them between the landings, so the villagers can cross between the
## islands by sea. To the villagers they are one more fleet like the airships
## and the seaplanes (the same booking, crews, riders and fetching, through
## scripts/city/transit.gd), with more seats: a ferry takes CAPACITY people,
## which is what moving many at once (getting away from fighting) needs.
##
## A landing (`landing(dock)`) is a booking office on the shore and a timber
## stage on piles run out to water deep enough for her, ending in a T-head;
## the ferry lies along the T-head's seaward face. A second ferry waiting
## for the stage lies off it.
##
## A ferry steams: she keeps to water deep enough for her (a route found over
## a grid of BLOCK-cell squares, kept clear of the shallows, the harbour works
## and the land), pulled straight where the water allows, and runs it with
## her own way and turn: she gathers way slowly, turns on a circle of
## TURN_R, eases down coming in and comes alongside along the face. Speeds
## are real (m/s) against `day_seconds`, the launcher's sim day.
##
## The timetable: in working hours a ferry lying idle at her own landing
## sails a round to the next landing every SERVICE_EVERY days (hired hands if
## her own crew are not at work), carrying whoever waits; when nobody of the
## crew is at work hands are hired for any trip (`hire_crew`), so a ferry
## always comes home.
##
## Each ship dict also carries `kind` (ship type), `v` (m/s now), `path`
## (Array of world points), `leg`, `berth_h` (her heading alongside), for
## the view (ferry_view.gd).

const ShipTypes = preload("res://scripts/ships/ship_types.gd")

const LANDING := "ferry_landing"
const KINDS := ["ferry", "paddle_ferry"]
## Passengers a ferry carries.
const FERRY_CAPACITY := 40
## Service speed and harbour speed (m/s; 6 m/s is about 12 knots), how fast
## she gathers and loses way (m/s^2), the radius she turns on (m).
const V_SERVICE := 7.0
const V_HARBOUR := 1.6
const ACCEL := 0.08
const DECEL := 0.12
const TURN_R := 55.0
## Water she needs under her (m) on a route, and at the stage's head.
const DRAUGHT := 2.0
const STAGE_DEPTH := 3.2
## How far from the office the stage's head is looked for (cells).
const STAGE_REACH := 26
## The T-head's length along the shore (m), and how far off it a second
## ferry lies.
const HEAD_LEN := 16.0
const LIE_OFF := 45.0
## Route grid: cells a square, and days before the grid is built again (the
## harbour works grow into the water).
const BLOCK := 4
const GRID_DAYS := 15.0
## The longest integration step (s), and how long (s) a trip may take before
## she is taken in hand and put at her berth (a stuck ferry).
const STEAM_STEP := 0.5
const TRIP_GIVE_UP := 2400.0
const SERVICE_EVERY := 0.34

var service_runs := 0
var passengers := 0
var _landing_cache: Dictionary = {}
var _grid: AStarGrid2D
var _grid_day := -INF
var _gw := 0
var _gh := 0

func _init(city: RefCounted) -> void:
	super(city)
	dock_kind = LANDING
	ship_cost = {"wood": 34.0, "coin": 14.0}
	build_days = 0.7
	capacity = FERRY_CAPACITY
	hire_crew = true

func _on_built() -> void:
	super()
	_landing_cache.clear()

## --- The landing ----------------------------------------------------------------

## A landing's stage: {office (the building's middle, on land), shore (where
## the stage leaves the land), head (its end, on the water), out (unit, the
## way out to sea), along (unit, along the T-head), stocks (where a hull is
## built, on the shore beside the stage)}.
func landing(dock: int) -> Dictionary:
	if _landing_cache.has(dock): return _landing_cache[dock]
	var b: Dictionary = sim.buildings.get(dock, {})
	if b.is_empty(): return {}
	var rect: Rect2i = b.rect
	var cc := rect.position + rect.size / 2
	var office: Vector3 = map.world_at(cc)
	office.y = maxf(office.y, map.sea_y)
	var best := Vector2i(-1, -1)
	var bd := INF
	var wet := Vector2i(-1, -1)
	var wd := INF
	for dy in range(-STAGE_REACH, STAGE_REACH + 1):
		for dx in range(-STAGE_REACH, STAGE_REACH + 1):
			var c := cc + Vector2i(dx, dy)
			if not map.inside(c): continue
			var h: float = map.height_at(c)
			var d2 := float(dx * dx + dy * dy)
			if h < -1.0 and d2 < wd:
				wd = d2
				wet = c
			if h > -STAGE_DEPTH or d2 >= bd: continue
			# Open water round it, room for her to lie and swing.
			var open := true
			for o: Vector2i in [Vector2i(5, 0), Vector2i(-5, 0), Vector2i(0, 5), Vector2i(0, -5)]:
				if not map.inside(c + o) or map.height_at(c + o) > -DRAUGHT: open = false
			if not open: continue
			bd = d2
			best = c
	if best.x < 0: best = wet if wet.x >= 0 else cc + Vector2i(0, 6)
	var head: Vector3 = map.world_at(best)
	head.y = map.sea_y
	var out := Vector3(head.x - office.x, 0.0, head.z - office.z)
	out = out.normalized() if out.length() > 0.5 else Vector3.FORWARD
	var along := Vector3(-out.z, 0.0, out.x)
	# The stage leaves the land where the ground meets the sea on the way out.
	var shore := office
	var n := int(office.distance_to(Vector3(head.x, office.y, head.z)) / 1.5) + 1
	for k in n:
		var p := office + out * float(k) * 1.5
		if map.ground_y(p.x, p.z) < map.sea_y + 0.3:
			shore = Vector3(p.x, map.sea_y, p.z)
			break
	# The stocks: on the shore to one side of the stage, on the flatter side.
	var stocks := shore - out * 6.0
	var best_s := INF
	for side: float in [1.0, -1.0]:
		var p := shore - out * 6.0 + along * side * 18.0
		var g: float = map.ground_y(p.x, p.z)
		var slope := absf(g - map.ground_y(p.x - out.x * 8.0, p.z - out.z * 8.0))
		if g > map.sea_y - 0.5 and slope < best_s:
			best_s = slope
			stocks = Vector3(p.x, maxf(g, map.sea_y), p.z)
	var m := {"office": office, "shore": shore, "head": head, "out": out, "along": along, "stocks": stocks}
	_landing_cache[dock] = m
	return m

## Where a ferry lies at landing `dock`, slot `k`: alongside the T-head
## (slot 0), else lying off it.
func moor_pos(dock: int, k := 0) -> Vector3:
	var m := landing(dock)
	if m.is_empty(): return Vector3.ZERO
	var beam := 6.4
	var p: Vector3 = (m.head as Vector3) + (m.out as Vector3) * (beam * 0.5 + 1.6)
	if k > 0:
		var side := 1.0 if k % 2 == 1 else -1.0
		p += (m.out as Vector3) * (LIE_OFF * float((k + 1) / 2)) + (m.along as Vector3) * side * 20.0
	p.y = map.sea_y
	return p

## Her heading alongside (along the T-head; slot 0) or lying off (bow to sea).
func berth_heading(dock: int, k := 0) -> float:
	var m := landing(dock)
	if m.is_empty(): return 0.0
	var d: Vector3 = m.along if k == 0 else m.out
	return atan2(-d.x, -d.z)

## A hull is built on the stocks on the shore beside the stage.
func hull_pos(dock: int) -> Vector3:
	var m := landing(dock)
	return m.stocks if not m.is_empty() else Vector3.ZERO

func _new_ship(d: int) -> Dictionary:
	var s := super(d)
	s.kind = KINDS[(int(s.id) - 1) % KINDS.size()]
	s.v = 0.0
	s.path = []
	s.leg = 0
	var m := landing(d)
	if not m.is_empty():
		var o: Vector3 = m.out
		s.heading = atan2(-o.x, -o.z)
	s.berth_h = float(s.heading)
	return s

## The ship type's spec of ferry `s`.
static func spec_of(s: Dictionary) -> Dictionary:
	return ShipTypes.spec(String(s.get("kind", "ferry")))

## --- The water ----------------------------------------------------------------------

func _depth(x: float, z: float) -> float:
	return map.sea_y - map.ground_y(x, z)

## The route grid (rebuilt every GRID_DAYS): a square is open where the water
## is DRAUGHT deep at its middle and corners and no harbour works stand;
## squares in shoal water cost more, so she keeps off the shallows.
func _route_grid() -> AStarGrid2D:
	if _grid != null and float(sim.day) - _grid_day < GRID_DAYS: return _grid
	_grid_day = float(sim.day)
	_gw = ceili(float(map.width) / BLOCK)
	_gh = ceili(float(map.height) / BLOCK)
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, _gw, _gh)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.update()
	var hb: RefCounted = sim.get_meta("harbours") if sim.has_meta("harbours") else null
	var half := BLOCK / 2
	for y in _gh:
		for x in _gw:
			var c := Vector2i(x * BLOCK + half, y * BLOCK + half)
			var deep := INF
			for o: Vector2i in [Vector2i.ZERO, Vector2i(-half, -half), Vector2i(half, -half), Vector2i(-half, half), Vector2i(half, half)]:
				var q := c + o
				deep = minf(deep, -map.height_at(q) if map.inside(q) else 50.0)
			var w: Vector3 = map.world_at(c)
			if deep < DRAUGHT or (hb != null and hb.has_method("blocks") and hb.blocks(w.x, w.z)):
				g.set_point_solid(Vector2i(x, y))
			elif deep < DRAUGHT + 1.5: g.set_point_weight_scale(Vector2i(x, y), 4.0)
			elif deep < DRAUGHT + 4.0: g.set_point_weight_scale(Vector2i(x, y), 1.6)
	_grid = g
	return g

func _node_of(p: Vector3) -> Vector2i:
	var c: Vector2i = map.cell_at(p)
	return Vector2i(clampi(c.x / BLOCK, 0, _gw - 1), clampi(c.y / BLOCK, 0, _gh - 1))

func _node_pos(n: Vector2i) -> Vector3:
	var w: Vector3 = map.world_at(n * BLOCK + Vector2i(BLOCK / 2, BLOCK / 2))
	w.y = map.sea_y
	return w

## The open square nearest `n` (within 8 squares), or (-1, -1).
func _open_near(g: AStarGrid2D, n: Vector2i) -> Vector2i:
	if g.is_in_boundsv(n) and not g.is_point_solid(n): return n
	for r in range(1, 9):
		var best := Vector2i(-1, -1)
		var bd := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r: continue
				var q := n + Vector2i(dx, dy)
				if not g.is_in_boundsv(q) or g.is_point_solid(q): continue
				var d := float(dx * dx + dy * dy)
				if d < bd:
					bd = d
					best = q
		if best.x >= 0: return best
	return Vector2i(-1, -1)

## Whether the water is DRAUGHT deep all along a to b.
func _clear(a: Vector3, b: Vector3, need := DRAUGHT) -> bool:
	var n := maxi(int(Vector2(b.x - a.x, b.z - a.z).length() / 6.0), 1)
	for k in range(1, n):
		var p := a.lerp(b, float(k) / n)
		if _depth(p.x, p.z) < need: return false
	return true

## Whether a lane CLEAR_SIDE either side of a to b is clear too (the line
## pulled straight keeps off the shore by that much).
const CLEAR_SIDE := 14.0
func _clear_wide(a: Vector3, b: Vector3) -> bool:
	if not _clear(a, b): return false
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
	if d.length() < 1.0: return true
	var n := Vector3(-d.z, 0.0, d.x).normalized() * CLEAR_SIDE
	return _clear(a + n, b + n, DRAUGHT * 0.6) and _clear(a - n, b - n, DRAUGHT * 0.6)

## The way by water from `a` to `b` (both on the water, or near it), the
## grid's squares pulled straight wherever the water between allows. The
## last point is `b`. A straight line when the grid finds no way.
func water_path(a: Vector3, b: Vector3) -> Array:
	if _clear(a, b): return [b]
	var g := _route_grid()
	var na := _open_near(g, _node_of(a))
	var nb := _open_near(g, _node_of(b))
	if na.x < 0 or nb.x < 0: return [b]
	var ids := g.get_id_path(na, nb)
	if ids.is_empty(): return [b]
	var pts: Array = []
	for c in ids: pts.append(_node_pos(c))
	pts.append(b)
	# Pull it straight: from each kept point, on to the farthest one in clear water.
	var out: Array = []
	var at := a
	var i := 0
	while i < pts.size():
		var far := i
		for j in range(pts.size() - 1, i, -1):
			if _clear_wide(at, pts[j]):
				far = j
				break
		out.append(pts[far])
		at = pts[far]
		i = far + 1
	return out

## --- Trips -----------------------------------------------------------------------

func _route_to(s: Dictionary, dest: Vector3, to: int, job: String) -> void:
	var launch: bool = s.state == "hull"
	var was_moored: bool = s.state == "moored" and int(s.at) != 0
	super(s, dest, to, job)
	if not was_moored: s.berth_of = 0
	s.cruise_y = map.sea_y
	var start: Vector3 = s.pos
	var path: Array = []
	if launch:
		# Down the ways into the water, off the stage's end.
		var m := landing(int(s.dock))
		var wet: Vector3 = (m.shore as Vector3) + (m.along as Vector3).dot((m.stocks as Vector3) - (m.shore as Vector3)) * (m.along as Vector3) + (m.out as Vector3) * 10.0
		wet.y = map.sea_y
		path.append(wet)
		start = wet
		s.launching = true
	elif int(s.get("berth_of", 0)) != 0:
		# Off the berth: she backs off the face and swings, then out ahead
		# into open water before she sets her course.
		var h := float(s.heading)
		var fwd := Vector3(-sin(h), 0.0, -cos(h))
		var side := Vector3(-fwd.z, 0.0, fwd.x)
		for c: Vector3 in [fwd * 60.0, fwd * 45.0 + side * 30.0, fwd * 45.0 - side * 30.0, side * 50.0, -side * 50.0, -fwd * 50.0]:
			var q := start + c
			if _depth(q.x, q.z) >= DRAUGHT + 0.5 and _clear(start, q, DRAUGHT * 0.8):
				q.y = map.sea_y
				path.append(q)
				start = q
				break
		s.leaving = true
	var k := int(s.get("slot", 0))
	if to != 0 and sim.buildings.has(to):
		# Come in along the T-head's face from whichever end is open water
		# (else in from the sea, on a slant), and lie heading the way she came.
		var m := landing(to)
		var al: Vector3 = m.along
		var ou: Vector3 = m.out
		var pre := Vector3.INF
		for c: Vector3 in [al * 70.0, -al * 70.0, al * 55.0 + ou * 35.0, -al * 55.0 + ou * 35.0, al * 30.0 + ou * 60.0, -al * 30.0 + ou * 60.0, ou * 70.0]:
			var q := dest + c
			if _depth(q.x, q.z) >= DRAUGHT + 0.5 and _clear(q, dest, DRAUGHT * 0.8):
				pre = q
				break
		if not pre.is_finite(): pre = dest + ou * 70.0
		pre.y = map.sea_y
		var come := (dest - pre).dot(al)
		var face := al if come >= 0.0 else -al
		s.berth_h = atan2(-face.x, -face.z) if k == 0 else berth_heading(to, k)
		path.append_array(water_path(start, pre))
		path.append(dest)
	else:
		path.append_array(water_path(start, _inside(dest)))
		path.append(dest)
	_lay(s, start if launch else s.pos, path, launch, to != 0)
	s.trip_t = 0.0

## The path she steams: its corners rounded (a curve inside each, as wide
## as the legs allow, TURN_R at most) and the speed she may make at each
## point (`vmax`: slow round the tight ones, harbour speed off the berth or
## the ways, nothing at the berth).
const A_LAT := 0.6
func _lay(s: Dictionary, from: Vector3, raw: Array, launch: bool, to_dock: bool) -> void:
	var pts: Array = [s.pos]
	if launch: pts.append(from)
	for q: Vector3 in raw:
		if Vector2(q.x - (pts[-1] as Vector3).x, q.z - (pts[-1] as Vector3).z).length() > 1.0: pts.append(q)
	var path: Array = [pts[0]]
	var vmax: Array = [V_HARBOUR if (launch or bool(s.get("leaving", false))) else V_SERVICE]
	for i in range(1, pts.size() - 1):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var c: Vector3 = pts[i + 1]
		var u := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var w := Vector3(c.x - b.x, 0.0, c.z - b.z)
		var th := u.angle_to(w)
		if th < 0.08:
			path.append(b)
			vmax.append(V_SERVICE)
			continue
		var t := minf(0.45 * minf(u.length(), w.length()), TURN_R * tan(th * 0.5))
		var r := t / maxf(tan(th * 0.5), 0.001)
		var vc := clampf(sqrt(A_LAT * r), V_HARBOUR, V_SERVICE)
		var p0 := b - u.normalized() * t
		var p2 := b + w.normalized() * t
		var n := clampi(int(th / 0.2) + 2, 3, 10)
		for k in n + 1:
			var f := float(k) / n
			var q := p0.lerp(b, f).lerp(b.lerp(p2, f), f)
			q.y = map.sea_y
			path.append(q)
			vmax.append(vc)
	path.append(pts[-1])
	vmax.append(0.0)
	# Off the berth or the ways: harbour speed for the first stretch.
	if launch or bool(s.get("leaving", false)):
		var run := 0.0
		for i in range(1, path.size()):
			run += (path[i] as Vector3).distance_to(path[i - 1])
			if run > 70.0: break
			vmax[i] = minf(float(vmax[i]), V_HARBOUR)
	s.path = path
	s.vmax = vmax
	s.leg = 1

## A point well inside the map nearest `p` (the mainland run's way off).
func _inside(p: Vector3) -> Vector3:
	var r: Rect2 = map.world_rect()
	var q := Vector3(clampf(p.x, r.position.x + 60.0, r.end.x - 60.0), map.sea_y, clampf(p.z, r.position.y + 60.0, r.end.y - 60.0))
	return q

func _mainland(p: Vector3) -> Vector3:
	var q := super(p)
	q.y = map.sea_y
	return q

## A ferry under way: along her path, her own way and turn. Riders and
## crew are aboard; she lands them alongside.
func _fly(s: Dictionary, days: float, landed: Array) -> void:
	var total := days * day_seconds
	var n := clampi(ceili(total / STEAM_STEP), 1, 800)
	var dt := total / n
	for k in n:
		if _steam_step(s, dt):
			landed.append([s, int(s.dest_dock)])
			return

func _steam_step(s: Dictionary, dt: float) -> bool:
	var path: Array = s.path
	var vmax: Array = s.get("vmax", [])
	var leg := int(s.leg)
	var p: Vector3 = s.pos
	var h := float(s.heading)
	var v := float(s.get("v", 0.0))
	s.trip_t = float(s.get("trip_t", 0.0)) + dt
	if path.is_empty() or leg >= path.size() or vmax.size() != path.size() or float(s.trip_t) > TRIP_GIVE_UP:
		# Nowhere to go, or stuck: she is warped in to her berth.
		s.pos = s.dest
		s.heading = float(s.get("berth_h", h))
		s.v = 0.0
		return true
	# The speed she may make: the path's limits ahead, each braked down to
	# from where she is.
	var v_want := V_SERVICE
	var run := Vector2(p.x - (path[leg] as Vector3).x, p.z - (path[leg] as Vector3).z).length()
	v_want = minf(v_want, sqrt(float(vmax[leg - 1]) ** 2 + 2.0 * DECEL * 1000.0) if leg > 0 else V_SERVICE)
	for k in range(leg, path.size()):
		if k > leg: run += (path[k] as Vector3).distance_to(path[k - 1])
		v_want = minf(v_want, sqrt(float(vmax[k]) ** 2 + 2.0 * DECEL * maxf(run - 1.0, 0.0)))
		if run > 320.0: break
	if leg > 0: v_want = minf(v_want, maxf(float(vmax[leg - 1]), float(vmax[leg])))
	v = move_toward(v, maxf(v_want, 0.3), (ACCEL if v_want > v else DECEL) * dt)
	if bool(s.get("launching", false)) and leg > 2 and _depth(p.x, p.z) > DRAUGHT + 0.3: s.launching = false
	# Along the path, as far as her way takes her this step.
	var go := v * dt
	var way := h
	while go > 0.0 and leg < path.size():
		var tgt: Vector3 = path[leg]
		var to := Vector3(tgt.x - p.x, 0.0, tgt.z - p.z)
		var d := to.length()
		if d > 0.05: way = atan2(-to.x, -to.z)
		if d <= go:
			p = Vector3(tgt.x, map.sea_y, tgt.z)
			go -= d
			leg += 1
		else:
			p += to / d * go
			go = 0.0
	s.leg = leg
	# Her head swings to the way she goes (her turn's rate, faster slow);
	# alongside, to the berth's heading.
	var want_h := way
	var left := Vector2(s.dest.x - p.x, s.dest.z - p.z).length()
	if int(s.dest_dock) != 0 and left < 45.0:
		want_h = lerp_angle(way, float(s.get("berth_h", way)), clampf(1.0 - left / 45.0, 0.0, 1.0))
	h = wrapf(rotate_toward(h, want_h, (0.12 + 0.6 / maxf(v, 1.0)) * dt), -PI, PI)
	p.y = map.sea_y
	s.pos = p
	s.heading = h
	s.v = v
	if leg >= path.size():
		s.v = 0.0
		s.launching = false
		s.leaving = false
		if int(s.dest_dock) != 0: s.heading = float(s.get("berth_h", h))
		return true
	return false

func _land_one(s: Dictionary, d: int) -> void:
	passengers += (s.riders as Array).size()
	super(s, d)

func _settle(s: Dictionary, d: int) -> void:
	super(s, d)
	s.path = []
	s.leg = 0
	s.v = 0.0
	s.launching = false
	s.leaving = false
	if d != 0:
		var slot := int(s.get("slot", 0))
		s.berth_of = d
		# Alongside she lies heading the way she came in; lying off, bow to sea.
		s.heading = float(s.get("berth_h", berth_heading(d, slot))) if slot == 0 else berth_heading(d, slot)
	else:
		s.pos.y = map.sea_y

## Where she waits out fighting with no quiet landing: the airships' point
## off the war zone, moved onto the nearest open water.
func _hold_point(s: Dictionary) -> Vector3:
	var p := super(s)
	var g := _route_grid()
	var n := _open_near(g, _node_of(p))
	if n.x < 0: n = _open_near(g, _node_of(s.pos))
	return _node_pos(n) if n.x >= 0 else Vector3(s.pos.x, map.sea_y, s.pos.z)

## Ferries carry passengers and the mail; trade goes by the airships.
func _trade_load(_v: RefCounted) -> Dictionary:
	return {}

## --- The timetable -------------------------------------------------------------------

func _decide() -> void:
	super()
	var h := float(sim.day) - floorf(float(sim.day))
	if h < 0.25 or h > 0.8: return
	var all := docks()
	if all.size() < 2: return
	for s: Dictionary in ships:
		if s.state != "moored" or int(s.at) == 0 or int(s.at) != int(s.dock): continue
		if not (s.riders as Array).is_empty(): continue
		if float(sim.day) - float(s.get("service_day", -INF)) < SERVICE_EVERY: continue
		var here := int(s.at)
		var isl := island_of_dock(here)
		# The next landing on another island, in turn.
		var others: Array = []
		for d: int in all:
			if d != here and island_of_dock(d) != isl: others.append(d)
		if others.is_empty(): continue
		s.service_day = float(sim.day)
		var to: int = others[int(s.get("service_n", 0)) % others.size()]
		s.service_n = int(s.get("service_n", 0)) + 1
		# Whoever waits here for there goes too.
		var list: Array = []
		for i: int in waiting:
			if int(waiting[i].from) == here: list.append(i)
		list.sort()
		_load(s, list, to, villagers())
		var crew := _crew_at(here)
		if crew >= 0: _board_crew(s, crew)
		else: s.crew = -1
		service_runs += 1
		_depart(s, to, "ferry")

## --- Saves -------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var d := super()
	d.service_runs = service_runs
	d.passengers = passengers
	return d
