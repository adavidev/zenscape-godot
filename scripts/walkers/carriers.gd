extends Node3D
## The army's troop-carrier airships (art: carrier_kit.gd): riflemen and
## sappers board one by its rope ladders, it flies them to another island
## (or anywhere on this one), comes down until its deck nearly touches the
## ground and sets them down, then picks them up again and brings them home
## to its mooring mast by the town.
##
## Orders (walkers.gd routes the input here, no building tool in hand):
##   click the airship          select it (M selects it too, and centres on it)
##   right click, ship selected fly there and set the troops aboard down
##   Ctrl+right click           fly there and hold, troops kept aboard
##   U                          set the troops down where she is
##   Y                          all aboard: the selected men (or, with the ship
##                              selected, every man of ours within PICK_REACH)
##                              walk to her and climb up; she comes down by
##                              them first if she is elsewhere
##   M with the ship selected   back to her mast, troops kept aboard
##   right click on her, men selected: they board
##
## A carrier is a dictionary in `list`: {id, pos (origin: the hulls' axis on
## the centreline), heading (rad, 0 faces -z), speed, state ("fly" to dest,
## "hover" where she is), low (coming down to the ground), dest, then
## ("deploy", "pick", "hold", "moor" on arriving), aboard (unit ids),
## ladder (men on the ladders: {id, t, up, side}), moored, and her nodes}.
## Men aboard or on a ladder carry `aboard` = her id; walkers.gd leaves
## them to her (no thinking, moving or being shot at; she places them).

const Kit = preload("res://scripts/walkers/carrier_kit.gd")

const CAPACITY := 16
const SPEED := 16.0          # m/s, a Zeppelin's ~58 km/h
const ACCEL := 1.2
const CLIMB := 4.5           # m/s up or down
const TURN := 0.22           # rad/s
const CRUISE_CLEAR := 110.0  # m over the highest ground on the way (she flies lofty)
const HOLD_CLEAR := 30.0
const LAND_CLEAR := 1.0      # the deck's underside over the highest ground under her
const LADDER_TIME := 2.4     # s for a man from his place on deck to the ground
const STAGGER := 0.5         # s between men on one ladder
const PICK_REACH := 260.0
const ROLL_MOST := 0.06
const PITCH_MOST := 0.07

var w: Node3D                # walkers.gd
var list: Array = []
var selected: Dictionary = {}
var mast_at := Vector3.ZERO
var mast_heading := 0.0
var follow := false          # the island city's camera follows the selected ship
## The wind (world x, z; m/s, the way the air goes; the island city sets it
## from the sky): on passage she crabs into it and is carried on it; holding
## over a spot she heads into it.
var wind := Vector2.ZERO
var _next_id := 1
var _t := 0.0
var _mast_node: MeshInstance3D
## The exercise (--carrier-demo): board, hop to another island, set down,
## re-embark, home, round again.
var demo := false
var _demo_state := "wait"
var _demo_t := 6.0
var _demo_spot: Variant = null

func setup(walkers: Node3D) -> void:
	w = walkers

# --- placing ---------------------------------------------------------------

func _ground(x: float, z: float) -> float:
	return maxf(float(w.map.ground_y(x, z)), float(w.map.sea_y))

func _basis(h: float) -> Basis:
	return Basis(Vector3.UP, h)

func xf(c: Dictionary) -> Transform3D:
	return Transform3D(_basis(float(c.heading)), c.pos)

## The height of her origin with her deck LAND_CLEAR over the highest ground
## under her whole footprint (hulls, cars and deck) at `at` facing `h`.
func land_y(at: Vector3, h: float) -> float:
	var b := _basis(h)
	var top := -INF
	for x: float in [-Kit.HULL_X - 3.0, -Kit.HULL_X, -4.0, 0.0, 4.0, Kit.HULL_X, Kit.HULL_X + 3.0]:
		for z: float in [-30.0, -20.0, -10.0, 0.0, 10.0, 20.0, 30.0]:
			var p := at + b * Vector3(x, 0, z)
			top = maxf(top, _ground(p.x, p.z))
	return top - Kit.LOWEST + LAND_CLEAR

## The highest ground under a line from a to b (and a margin round it).
func _route_top(a: Vector3, b: Vector3) -> float:
	var top := -INF
	var n := maxi(int(a.distance_to(b) / 12.0), 2)
	var side := Vector3(b.z - a.z, 0, a.x - b.x).normalized() * 20.0
	for k in n + 1:
		var p := a.lerp(b, float(k) / n)
		for o: Vector3 in [Vector3.ZERO, side, -side]:
			top = maxf(top, _ground(p.x + o.x, p.z + o.z))
	return top

## Dry, open ground men can stand on (not the shallows walkers wade).
func dry(p: Vector3) -> bool:
	return float(w.map.ground_y(p.x, p.z)) > float(w.map.sea_y) + 0.8 and w.walkable(p)

## The nearest dry ground to `p` she can set down on, or null.
func dry_near(p: Vector3, h: float) -> Variant:
	if dry(p) and (dry(foot({"pos": p, "heading": h})) or dry(foot({"pos": p, "heading": h}, -1.0))): return p
	for r: float in [12.0, 24.0, 40.0, 60.0, 90.0, 130.0]:
		for k in 16:
			var a := TAU * k / 16.0
			var q := p + Vector3(sin(a), 0, cos(a)) * r
			if dry(q) and (dry(foot({"pos": q, "heading": h})) or dry(foot({"pos": q, "heading": h}, -1.0))): return q
	return null

func foot(c: Dictionary, side := 1.0) -> Vector3:
	var p := xf(c) * Vector3(side * (Kit.LADDER_X + 0.9), 0, 0)
	p.y = float(w.map.ground_y(p.x, p.z))
	return p

func _slot(k: int) -> Vector3:
	var cols := [-3.9, -2.1, 2.1, 3.9]
	return Vector3(cols[k % 4], Kit.DECK_Y, -7.0 + (k / 4) * 3.6)

func landed(c: Dictionary) -> bool:
	return c.state == "hover" and bool(c.low) and absf(float(c.pos.y) - float(c.want_y)) < 0.4

## The army's mast: open, flat ground on the town's island 80-160 m out, room
## for her length beside it; her heading points away from the town.
func find_mast() -> void:
	var home: Vector3 = w.home
	var best := Vector3.INF
	var best_h := 0.0
	var best_score := INF
	for ring: float in [90.0, 120.0, 150.0, 70.0, 180.0]:
		for k in 24:
			var a := TAU * k / 24.0
			var m := home + Vector3(sin(a), 0, cos(a)) * ring
			if not w.reachable(m): continue
			# She lies downwind of the mast, away from the town.
			var h := atan2(-(home.x - m.x), -(home.z - m.z))
			var at := m + _basis(h) * Vector3(0, 0, Kit.HULL_LEN * 0.5 + 1.5)
			var b := _basis(h)
			var lo := INF
			var hi := -INF
			var open := true
			for x: float in [-Kit.HULL_X, 0.0, Kit.HULL_X]:
				for z: float in [-30.0, -15.0, 0.0, 15.0, 30.0]:
					var p := at + b * Vector3(x, 0, z)
					if not w.walkable(p):
						open = false
						break
					var g := float(w.map.ground_y(p.x, p.z))
					lo = minf(lo, g)
					hi = maxf(hi, g)
				if not open: break
			if not open: continue
			var score := (hi - lo) * 4.0 + absf(ring - 110.0) * 0.1
			if score < best_score:
				best_score = score
				best = m
				best_h = h
		if best_score < 20.0: break
	if best == Vector3.INF:
		best = home + Vector3(0, 0, 90)
		best_h = 0.0
	mast_at = Vector3(best.x, float(w.map.ground_y(best.x, best.z)), best.z)
	mast_heading = best_h

func moor_pos() -> Vector3:
	var at := mast_at + _basis(mast_heading) * Vector3(0, 0, Kit.HULL_LEN * 0.5 + 1.5)
	at.y = land_y(at, mast_heading)
	return at

## The carrier at her mast.
func spawn_at_mast() -> Dictionary:
	if mast_at == Vector3.ZERO: find_mast()
	var at := moor_pos()
	var c := {"id": _next_id, "pos": at, "heading": mast_heading, "speed": 0.0, "state": "hover", "low": true,
		"want_y": at.y, "dest": at, "then": "", "aboard": [], "ladder": [], "moored": true, "cruise_y": at.y,
		"roll": 0.0, "pitch": 0.0, "last_h": mast_heading, "last_y": at.y, "deploy_to": [], "phase": randf() * TAU}
	_next_id += 1
	_make_model(c)
	list.append(c)
	# The mast, its head at her nose's height.
	_mast_node = MeshInstance3D.new()
	_mast_node.name = "CarrierMast"
	_mast_node.mesh = Kit.mast(maxf(at.y - mast_at.y, 4.0))
	add_child(_mast_node)
	_mast_node.global_position = mast_at
	_mast_node.rotation.y = mast_heading
	return c

func _make_model(c: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Carrier%d" % int(c.id)
	add_child(root)
	var body := Node3D.new()
	root.add_child(body)
	for sx: float in [-1.0, 1.0]:
		var hull := MeshInstance3D.new()
		hull.mesh = Kit.hull()
		hull.position = Vector3(Kit.HULL_X * sx, 0, 0)
		hull.set_instance_shader_parameter(&"tone_a", Kit.CLOTH[0])
		hull.set_instance_shader_parameter(&"tone_b", Kit.CLOTH[1])
		hull.set_instance_shader_parameter(&"tone_c", Kit.CLOTH[2])
		hull.set_instance_shader_parameter(&"pattern", 0.0)
		hull.set_instance_shader_parameter(&"seed", randf() * 50.0)
		hull.set_instance_shader_parameter(&"wear", 0.15)
		body.add_child(hull)
	var frame := MeshInstance3D.new()
	frame.mesh = Kit.frame()
	body.add_child(frame)
	var props: Array = []
	for p: Vector3 in Kit.PROPS:
		var pr := MeshInstance3D.new()
		pr.mesh = Kit.propeller()
		pr.position = p
		pr.rotation.z = randf() * TAU
		body.add_child(pr)
		props.append(pr)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 30.0
	tm.outer_radius = 31.5
	tm.rings = 48
	tm.ring_segments = 4
	ring.mesh = tm
	ring.material_override = w._ring_mats.sel
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.top_level = true
	ring.visible = false
	root.add_child(ring)
	c.root = root
	c.body = body
	c.props = props
	c.ring = ring

func by_id(id: int) -> Dictionary:
	for c: Dictionary in list:
		if int(c.id) == id: return c
	return {}

# --- orders ----------------------------------------------------------------

func select(c: Dictionary) -> void:
	for o: Dictionary in list: (o.ring as MeshInstance3D).visible = false
	selected = c
	if not c.is_empty(): (c.ring as MeshInstance3D).visible = true

## The ship under the mouse, if any.
func at_screen(screen: Vector2) -> Dictionary:
	var cam: Camera3D = w.cam
	var best := {}
	var bd := INF
	for c: Dictionary in list:
		var mid: Vector3 = xf(c) * Vector3(0, -4.0, 0)
		if cam.is_position_behind(mid): continue
		var s := cam.unproject_position(mid)
		var edge := cam.unproject_position(xf(c) * Vector3(0, -4.0, Kit.HULL_LEN * 0.4))
		var edge2 := cam.unproject_position(xf(c) * Vector3(Kit.HULL_X + Kit.HULL_R, -4.0, 0))
		var r := maxf(maxf(s.distance_to(edge), s.distance_to(edge2)), 24.0)
		var d := s.distance_to(screen)
		if d < r and d < bd:
			bd = d
			best = c
	return best

## Fly to `to`; on arriving `then` is "deploy" (set the troops down), "hold"
## (hover, troops kept), "pick" (come down to take men aboard) or "moor".
func order_fly(c: Dictionary, to: Vector3, then := "deploy") -> String:
	# Setting down over the sea or the shallows: the nearest dry ground instead.
	if then == "deploy" or then == "pick":
		var h := atan2(-(to.x - c.pos.x), -(to.z - c.pos.z))
		var land: Variant = dry_near(to, h)
		if land == null: then = "hold"
		else: to = land
	if then == "moor": to = moor_pos()
	c.dest = Vector3(to.x, 0, to.z)
	c.then = then
	c.moored = false
	# Already over the spot: no flight, just the arrival.
	if Vector2(to.x - c.pos.x, to.z - c.pos.z).length() < 6.0:
		_arrive(c)
		return _said_for(c)
	c.state = "fly"
	c.low = false
	c.cruise_y = _route_top(c.pos, to) + CRUISE_CLEAR
	return _said_for(c)

func _said_for(c: Dictionary) -> String:
	var n := (c.aboard as Array).size()
	match String(c.then):
		"deploy": return "The troopship sails with %d men to set down" % n if n > 0 else "The troopship sails"
		"hold": return "The troopship sails to hold station, %d men aboard" % n
		"moor": return "The troopship makes for her mast, %d men aboard" % n
		"pick": return "The troopship comes down to take the men aboard"
	return ""

## U: set them down where she is (if there is land under her).
func order_deploy(c: Dictionary) -> String:
	if (c.aboard as Array).is_empty(): return "Nobody aboard the troopship"
	if not dry(foot(c)) and not dry(foot(c, -1.0)): return "No dry ground under her ladders here"
	c.then = "deploy"
	c.state = "hover"
	c.low = true
	return "The troopship comes down to set %d men down" % (c.aboard as Array).size()

## Men to board her: they walk to her ladders; she comes down by them first
## when she is up or elsewhere.
func order_board(group: Array, c: Dictionary) -> String:
	var men := group.filter(func(u: Dictionary) -> bool:
		return u.kind != "walker" and not u.dead and int(u.side) == 0 and int(u.get("aboard", 0)) == 0)
	if men.is_empty(): return "No riflemen or sappers to embark"
	var room := CAPACITY - _taken(c)
	men = men.slice(0, maxi(room, 0))
	if men.is_empty(): return "The troopship is full"
	var mid := Vector3.ZERO
	for u: Dictionary in men: mid += u.pos
	mid /= men.size()
	# Too far from them, or up in the air: come down beside them.
	var near := Vector2(mid.x - c.pos.x, mid.z - c.pos.z).length() < 120.0
	if not (near and bool(c.low)):
		var spot := _landing_near(mid, c)
		order_fly(c, spot, "pick")
	for u: Dictionary in men:
		w._release(u)
		u.free = false
		u.board = c.id
		u.side_l = 1.0 if (xf(c).affine_inverse() * (u.pos as Vector3)).x >= 0.0 else -1.0
		# To her feet if she's down here, else to where she'll come down.
		var to: Vector3 = _foot_for(c, u) if c.state == "hover" else (c.dest as Vector3) + Vector3(float(u.side_l) * (Kit.LADDER_X + 6.0), 0, 0)
		w._send(u, to, "board")
	return "%d men to embark" % men.size()

## Y with the ship selected: every man of ours within PICK_REACH of her.
func order_all_aboard(c: Dictionary) -> String:
	var men: Array = w.alive(0).filter(func(u: Dictionary) -> bool:
		return u.kind != "walker" and int(u.get("aboard", 0)) == 0 and Vector2(u.pos.x - c.pos.x, u.pos.z - c.pos.z).length() < PICK_REACH)
	if men.is_empty(): return "No men of ours near the troopship"
	men.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.pos as Vector3).distance_to(c.pos) < (b.pos as Vector3).distance_to(c.pos))
	return order_board(men, c)

func _taken(c: Dictionary) -> int:
	var n := (c.aboard as Array).size()
	for l: Dictionary in c.ladder:
		if bool(l.up): n += 1
	for u: Dictionary in w.units:
		if not u.dead and u.mode == "board" and int(u.get("board", 0)) == int(c.id): n += 1
	return n

## A spot to come down by `p`: open, flat enough for her, ladders on open ground.
func _landing_near(p: Vector3, c: Dictionary) -> Vector3:
	var h := float(c.heading)
	var best := p
	var bs := INF
	for r: float in [24.0, 36.0, 50.0, 70.0]:
		for k in 12:
			var a := TAU * k / 12.0
			var q := p + Vector3(sin(a), 0, cos(a)) * r
			if not w.walkable(q): continue
			var ly := land_y(q, h)
			var gy := float(w.map.ground_y(q.x, q.z))
			var score := (ly - gy) + r * 0.05
			if score < bs:
				bs = score
				best = q
		if bs < 16.0: break
	return best

func _foot_for(c: Dictionary, u: Dictionary) -> Vector3:
	var f := foot(c, float(u.get("side_l", 1.0)))
	if not w.walkable(f): f = foot(c, -float(u.get("side_l", 1.0)))
	return f

## Where the men set down form up: a block beside her starboard (or port) ladder.
func _form_slots(c: Dictionary, n: int) -> Array:
	var out := []
	var b := _basis(float(c.heading))
	var side := 1.0 if dry(foot(c)) else -1.0
	var base := xf(c) * Vector3(side * (Kit.LADDER_X + 14.0), 0, 0)
	var right := b * Vector3(side, 0, 0)
	var fwd := b * Vector3(0, 0, -1)
	for k in n:
		var col := k % 4
		var row := k / 4
		var p := base + fwd * (col - 1.5) * 3.2 + right * row * 3.2
		if not w.walkable(p): p = base
		p.y = float(w.map.ground_y(p.x, p.z))
		out.append(p)
	return out

# --- the step ---------------------------------------------------------------

func step(delta: float) -> void:
	_t += delta
	if demo: _demo_step(delta)
	for c: Dictionary in list:
		_fly(c, delta)
		_ladders(c, delta)
		_place_men(c)
		_pose(c, delta)
		if (c.ring as MeshInstance3D).visible:
			var g := Vector3(c.pos.x, float(w.map.ground_y(c.pos.x, c.pos.z)) + 0.6, c.pos.z)
			(c.ring as MeshInstance3D).global_transform = Transform3D(Basis(), g)

func _arrive(c: Dictionary) -> void:
	c.state = "hover"
	c.speed = 0.0
	match String(c.then):
		"deploy", "pick": c.low = true
		"moor":
			c.low = true
			c.moored = true
		_: c.low = false

func _fly(c: Dictionary, delta: float) -> void:
	var pos: Vector3 = c.pos
	var h := float(c.heading)
	if c.state == "fly":
		var dest: Vector3 = c.dest
		var to := Vector3(dest.x - pos.x, 0, dest.z - pos.z)
		var dist := to.length()
		var face := atan2(-to.x, -to.z)
		# Crab into the wind to hold the track (her engines stem it near the spot).
		var wk := clampf((dist - 30.0) / 60.0, 0.0, 1.0)
		var wv := wind * wk
		if wv.length() > 0.3 and dist > 1.0:
			var track := Vector2(to.x, to.z) / dist
			var nrm := Vector2(-track.y, track.x)
			var side := wv.dot(nrm)
			var along := sqrt(maxf(SPEED * SPEED - side * side, SPEED * SPEED * 0.09))
			var a := track * along - nrm * side
			face = atan2(-a.x, -a.y)
		var dy := wrapf(face - h, -PI, PI)
		# Turn (faster near the spot, as she checks her way and uses her rudders hard).
		var turn := TURN * (1.0 if dist > 80.0 else 1.8)
		h += clampf(dy, -turn * delta, turn * delta)
		var want_y := float(c.cruise_y)
		# Coming in: down to holding height over the spot.
		if dist < 120.0: want_y = minf(want_y, maxf(land_y(pos, h) + HOLD_CLEAR * 0.5, _route_top(pos, dest) + 20.0))
		# Climb clear before she goes far; ease off as she nears it.
		var up_ok := pos.y > want_y - 15.0 or dist < 60.0
		# Climbing she makes way too, on a long slant, if the ground ahead is well under her.
		var ahead := pos + Vector3(-sin(h), 0, -cos(h)) * 90.0
		var clear := pos.y > maxf(_ground(ahead.x, ahead.z), _ground(pos.x, pos.z)) + 35.0
		var want := SPEED * pow(maxf(cos(dy), 0.0), 2.0) * (1.0 if up_ok else (0.4 if clear else 0.12))
		want = minf(want, maxf(dist * 0.18, 0.8))
		c.speed = move_toward(float(c.speed), want, ACCEL * delta)
		var fwd := Vector3(-sin(h), 0, -cos(h))
		pos += fwd * float(c.speed) * delta + Vector3(wv.x, 0.0, wv.y) * delta * clampf(float(c.speed) / 3.0, 0.0, 1.0)
		c.want_y = want_y
		pos.y = move_toward(pos.y, want_y, CLIMB * delta)
		if dist < 3.0 or (dist < 8.0 and float(c.speed) < 1.0):
			c.pos = pos
			c.heading = h
			_arrive(c)
			return
	else:
		var want_y := land_y(pos, h) if bool(c.low) else _ground(pos.x, pos.z) + HOLD_CLEAR - Kit.LOWEST
		if bool(c.moored):
			# Riding at her mast: weathervaning a touch, her nose held there.
			h = lerp_angle(h, mast_heading, clampf(delta * 0.5, 0.0, 1.0))
		elif not bool(c.low) and wind.length() > 0.5:
			# Holding over a spot: nose into the wind, her engines stemming it.
			h = lerp_angle(h, atan2(wind.x, wind.y), clampf(delta * 0.15, 0.0, 1.0))
		c.want_y = want_y
		pos.y = move_toward(pos.y, want_y, CLIMB * (0.5 if bool(c.low) and pos.y - want_y < 6.0 else 1.0) * delta)
		if c.then == "deploy" and landed(c): _start_deploy(c)
	c.pos = pos
	c.heading = h

func _start_deploy(c: Dictionary) -> void:
	c.then = ""
	var ids: Array = (c.aboard as Array).duplicate()
	var slots := _form_slots(c, ids.size())
	var side := 1.0 if dry(foot(c)) else -1.0
	var k := 0
	for id: int in ids:
		c.ladder.append({"id": id, "t": -float(k) * STAGGER, "up": false, "side": side, "to": slots[k]})
		k += 1
	c.aboard = []

## Men on the ladders: going down they end at the foot and walk to their place
## in the block; going up they end at their place on deck.
func _ladders(c: Dictionary, delta: float) -> void:
	# Men at her feet waiting to board, once she's down.
	if landed(c) and _taken(c) > 0:
		for u: Dictionary in w.units:
			if u.dead or u.mode != "board" or int(u.get("board", 0)) != int(c.id): continue
			var f := _foot_for(c, u)
			var d := Vector2(f.x - u.pos.x, f.z - u.pos.z).length()
			if d < 5.0:
				u.mode = "aboard"
				u.aboard = c.id
				u.path = PackedVector3Array()
				u.vel = Vector3.ZERO
				var side := 1.0 if (xf(c).affine_inverse() * f).x >= 0.0 else -1.0
				c.ladder.append({"id": int(u.id), "t": 0.0, "up": true, "side": side, "slot": (c.aboard as Array).size() + _ups(c), "from": u.pos})
			elif (u.path as PackedVector3Array).is_empty() or (u.goal as Vector3).distance_to(f) > 4.0:
				w._send(u, f, "board")
	var xfm := xf(c)
	for i in range(c.ladder.size() - 1, -1, -1):
		var l: Dictionary = c.ladder[i]
		var u: Dictionary = w.by_id(int(l.id))
		if u.is_empty() or u.dead:
			c.ladder.remove_at(i)
			continue
		l.t = float(l.t) + delta
		if float(l.t) < 0.0:
			u.pos = xfm * _slot((c.aboard as Array).size() + i)
			continue
		var k := clampf(float(l.t) / LADDER_TIME, 0.0, 1.0)
		var side := float(l.side)
		var top := xfm * Vector3(side * Kit.LADDER_X, Kit.DECK_Y, 0.0)
		var f := foot(c, side)
		if bool(l.up):
			var slot := xfm * _slot(int(l.slot))
			# Up the ladder, then along the deck to his place.
			# Across to the ladder's foot, up it, then along the deck to his place.
			var start: Vector3 = l.get("from", f)
			if k < 0.2: u.pos = start.lerp(f, k / 0.2)
			elif k < 0.7: u.pos = f.lerp(top, (k - 0.2) / 0.5)
			else: u.pos = top.lerp(slot, (k - 0.7) / 0.3)
			if k >= 1.0:
				(c.aboard as Array).append(int(u.id))
				c.ladder.remove_at(i)
		else:
			var from := xfm * _slot(i)
			u.pos = from.lerp(top, k / 0.35) if k < 0.35 else top.lerp(f, (k - 0.35) / 0.65)
			if k >= 1.0:
				c.ladder.remove_at(i)
				u.aboard = 0
				u.mode = "idle"
				u.pos = f
				u.vel = Vector3.ZERO
				# On the town's island they go back to the trenches; elsewhere
				# they hold where they formed up until ordered.
				u.free = w.reachable(f)
				w._send(u, l.to, "move")
		u.yaw = float(c.heading) + (PI * 0.5 * side if k < 0.9 else 0.0)

func _ups(c: Dictionary) -> int:
	var n := 0
	for l: Dictionary in c.ladder:
		if bool(l.up): n += 1
	return n

func _place_men(c: Dictionary) -> void:
	var xfm := xf(c)
	var keep := []
	for id: int in c.aboard:
		var u: Dictionary = w.by_id(id)
		if u.is_empty() or u.dead: continue
		keep.append(id)
		u.pos = xfm * _slot(keep.size() - 1)
		u.yaw = float(c.heading)
		u.vel = Vector3.ZERO
	c.aboard = keep

func _pose(c: Dictionary, delta: float) -> void:
	var root: Node3D = c.root
	var body: Node3D = c.body
	var dt := maxf(delta, 0.001)
	var h := float(c.heading)
	var turn := wrapf(h - float(c.last_h), -PI, PI) / dt
	var climb := (float(c.pos.y) - float(c.last_y)) / dt
	c.last_h = h
	c.last_y = c.pos.y
	var flying: bool = c.state == "fly"
	var k := clampf(delta * 2.0, 0.0, 1.0)
	c.roll = lerpf(float(c.roll), clampf(-turn * 0.4, -ROLL_MOST, ROLL_MOST) if flying else 0.0, k)
	c.pitch = lerpf(float(c.pitch), clampf(climb * 0.012, -PITCH_MOST, PITCH_MOST), k)
	var ph := float(c.phase)
	var bob := 0.0
	if not landed(c): bob = sin(_t * 0.45 + ph) * 0.5 + sin(_t * 1.1 + ph * 2.0) * 0.12
	else: bob = sin(_t * 0.6 + ph) * 0.12
	root.position = (c.pos as Vector3) + Vector3.UP * bob
	root.basis = _basis(h)
	body.basis = Basis(Vector3.RIGHT, float(c.pitch)) * Basis(Vector3.BACK, float(c.roll) + sin(_t * 0.7 + ph) * 0.008)
	var spin := 18.0 * clampf(float(c.speed) / SPEED, 0.15, 1.0) if not (bool(c.moored) and landed(c)) else 0.0
	for p: Node3D in c.props: p.rotate_object_local(Vector3.BACK, spin * delta)

func summary() -> String:
	if list.is_empty(): return ""
	var c: Dictionary = list[0]
	var what := "moored" if bool(c.moored) and c.state == "hover" else ("flying" if c.state == "fly" else ("down" if landed(c) else "holding"))
	var s := "Troopship %s, %d/%d aboard" % [what, (c.aboard as Array).size(), CAPACITY]
	if not selected.is_empty(): s += " [SELECTED: right click flies and sets down, Ctrl holds, U set down, Y all aboard, M home]"
	return s

## The 2D layer: a label over the selected ship.
func draw_overlay(o: Control) -> void:
	if selected.is_empty(): return
	var c := selected
	var p: Vector3 = xf(c) * Vector3(0, Kit.HULL_R + 3.0, 0)
	if w.cam.is_position_behind(p): return
	var s: Vector2 = w.cam.unproject_position(p)
	var text := "Troopship  %d/%d aboard" % [(c.aboard as Array).size(), CAPACITY]
	var f := ThemeDB.fallback_font
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	o.draw_rect(Rect2(s - Vector2(tw * 0.5 + 6, 18), Vector2(tw + 12, 24)), Color(0, 0, 0, 0.55), true)
	o.draw_string(f, s - Vector2(tw * 0.5, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.75, 1.0, 0.75))

# --- the exercise (--carrier-demo) -----------------------------------------

## Another island's open ground (not on the town's walk island) near enough to
## hop to; failing that, far ground on this one.
func other_island() -> Variant:
	var gw: int = w._gw
	var gh: int = w._gh
	var reach: PackedInt32Array = w._reach
	var cands := []
	for j in range(0, gh, 3):
		for i in range(0, gw, 3):
			var n := Vector2i(i, j)
			if w._astar.is_point_solid(n): continue
			if not reach.is_empty() and reach[j * gw + i] >= 0: continue
			var p: Vector3 = w.world_of(n)
			if not dry(p): continue
			cands.append([p.distance_to(w.home), n])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var tried := 0
	for cd: Array in cands:
		if cd[0] < 200.0: continue
		tried += 1
		if tried > 400: break
		var n: Vector2i = cd[1]
		if _component(n, 300) < 300: continue
		var p: Vector3 = w.world_of(n)
		var h := atan2(-(p.x - w.home.x), -(p.z - w.home.z))
		if land_y(p, h) - float(w.map.ground_y(p.x, p.z)) > 16.0: continue
		if not dry(foot({"pos": p, "heading": h})) and not dry(foot({"pos": p, "heading": h}, -1.0)): continue
		return p
	# One island: a hop across it.
	var best: Variant = null
	for k in 48:
		var a := TAU * k / 48.0
		var p: Vector3 = w.home + Vector3(sin(a), 0, cos(a)) * 420.0
		if dry(p) and land_y(p, a) - float(w.map.ground_y(p.x, p.z)) < 16.0:
			best = p
			break
	return best

func _component(start: Vector2i, cap: int) -> int:
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	var head := 0
	while head < q.size() and q.size() < cap:
		var n: Vector2i = q[head]
		head += 1
		for s: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var m := n + s
			if seen.has(m) or not w._astar.is_in_boundsv(m) or w._astar.is_point_solid(m): continue
			seen[m] = true
			q.append(m)
	return q.size()

func _demo_say(t: String) -> void:
	w.said.emit(t)
	print("carrier demo: %s (t %.0f s)" % [t, _t])

func _demo_step(delta: float) -> void:
	if list.is_empty() or w.battle: return
	var c: Dictionary = list[0]
	_demo_t -= delta
	match _demo_state:
		"wait":
			if _demo_t > 0.0: return
			var men: Array = w.alive(0).filter(func(u: Dictionary) -> bool: return u.kind != "walker")
			if men.is_empty():
				_demo_t = 10.0
				return
			men.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.kind == "rifle" and b.kind != "rifle")
			_demo_say(order_board(men.slice(0, 12), c))
			_demo_state = "boarding"
			_demo_t = 150.0
		"boarding":
			if _taken(c) > (c.aboard as Array).size() and _demo_t > 0.0: return
			if _demo_spot == null: _demo_spot = other_island()
			if _demo_spot == null or (c.aboard as Array).is_empty():
				_demo_state = "wait"
				_demo_t = 30.0
				return
			_demo_say(order_fly(c, _demo_spot, "deploy"))
			_demo_state = "out"
			_demo_t = 400.0
		"out":
			if not (c.aboard as Array).is_empty() or not (c.ladder as Array).is_empty():
				# Arrived but could not set down (or took too long): home with them.
				if _demo_t < 0.0 or (c.state == "hover" and not bool(c.low)):
					_demo_say("No ground to set down there; the troopship turns for home")
					_demo_spot = null
					order_fly(c, moor_pos(), "deploy")
					_demo_state = "home"
					_demo_t = 400.0
				return
			_demo_say("The men are set down on the far island")
			_demo_state = "ashore"
			_demo_t = 45.0
		"ashore":
			if _demo_t > 0.0: return
			_demo_say(order_all_aboard(c))
			_demo_state = "reembark"
			_demo_t = 150.0
		"reembark":
			if _taken(c) > (c.aboard as Array).size() and _demo_t > 0.0: return
			_demo_say(order_fly(c, moor_pos(), "deploy"))
			_demo_state = "home"
			_demo_t = 400.0
		"home":
			if not (c.aboard as Array).is_empty() or not (c.ladder as Array).is_empty():
				if _demo_t < 0.0 or (c.state == "hover" and not bool(c.low)): _demo_state = "wait"
				return
			_demo_say("The troopship is home and the men ashore")
			order_fly(c, moor_pos(), "moor")
			_demo_state = "wait"
			_demo_t = 60.0
