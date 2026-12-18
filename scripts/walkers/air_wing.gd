extends Node3D
## The army's air arm: military seaplanes (walkers.gd `air`).
##
## Your navy keeps a seaplane station on the town's shore: a timber shed
## and slip in service grey with an ensign, and a flight of WING service
## floatplanes after the Short Admiralty seaplanes of 1913-14 (plane_kit.gd
## `military`): an observer with a Maxim on a pillar mount, four 20 lb bombs
## on a rack between the floats. A plane goes down the slip on its trolley,
## taxis out, takes off seaward (scripts/planes/seaplane.gd flies her) and
## does her task:
##   bomb    run in over the target at BOMB_ALT, release one bomb a pass when
##           her sight says so (the fall's time at her speed), go round and
##           come again until the rack is empty, then home. A target that is
##           a unit is followed; a spot takes the nearest enemy near it.
##   guard   circle over a spot; her observer fires on enemy planes within
##           GUN_RANGE (she turns after one that comes near) and on enemy men
##           below. Home after GUARD_S.
## Home, she lands on the run off the slip, taxis in, is hauled up and spends
## READY_S being rearmed and refuelled (and patched up) in the shed. Enemy
## riflemen fire at a plane low over them; one badly hit trails smoke, one
## shot down spins in and burns where she falls (or floats a while and sinks
## at sea). The station builds a lost plane again (COST from the town's
## stores, REBUILD_S).
##
## In battles and wars both sides fly: yours from the station (the AI tasks
## them while you give no orders: one guarding the front, the rest bombing
## the enemy nearest the town; with --no-air-auto only your orders), the
## enemy's (and in a war you only watch, both sides') come in from the sea
## in pairs from a tender over the horizon and leave when their racks are
## empty. Out of battles your station sends bombers after raiders.
##
## Orders (walkers.gd handle): Shift+P selects the flight (again: all home),
## a click on a plane selects her; right click an enemy or the ground: bomb
## it; Ctrl+right: guard there.

const Seaplane = preload("res://scripts/planes/seaplane.gd")
const PlaneModel = preload("res://scripts/planes/plane_model.gd")
const Kit = preload("res://scripts/planes/plane_kit.gd")
const AK = preload("res://scripts/city/airships/airship_kit.gd")

const WING := 3
const READY_S := 30.0
const BOMBS := 4
const BOMB_POWER := 0.9      # walkers.incoming_shell's scale (a ship's heavy gun is 2.5)
const BOMB_ALT := 170.0      # m over the ground a bombing run flies
const GUARD_ALT := 240.0
const GUARD_R := 280.0
const GUARD_S := 240.0
const TASK_S := 420.0        # a bombing task's longest, then home
const GUN_RANGE := 230.0
const GUN_RELOAD := 1.4
const GUN_HIT := 0.3
const GUN_DMG := Vector2(9.0, 16.0)
const GROUND_FIRE := 210.0   # m: riflemen fire at a plane this close
const RIFLE_DPS := 0.15      # hp a second each rifleman in reach takes off her
const HP := 100.0
const SLIP_S := 10.0
const TAXI_OUT := 80.0
const TOUCH := 260.0         # m out from the slip's foot she touches down
const VISIT_EVERY := 110.0
const VISIT_MOST := 6
const REBUILD_S := 90.0
const COST := {"wood": 30.0, "coin": 25.0}
const FAR := 2600.0
const COLOURS := [Color(0.2, 0.28, 0.52), Color(0.6, 0.17, 0.13)]

var w: Node3D                # walkers.gd
var sea := Callable()
var sea_y := 0.0
var wind := Vector3.ZERO
var auto := true
var planes: Array = []
var selected: Array = []
## The station: {top, foot, out, along, touch, side_of} or empty.
var station := {}
var colours: Array = COLOURS.duplicate()
var _next_id := 1
var _clock := 0.0
var _ai_t := 2.0
var _visit_t := [20.0, 20.0]
var _visited := [0, 0]
var _battle_no := -1
var _rebuild_t := REBUILD_S
var _manual_t := -1000.0
var _bombs: Array = []
var _tracers: Array = []
var _lines: MeshInstance3D
var _station_node: Node3D
## For checks.
var bombs_dropped := 0
var bomb_hits := 0
var downed := [0, 0]
var sorties := 0

func setup(walkers: Node3D) -> void:
	w = walkers
	sea_y = float(w.map.sea_y)
	var im := ImmediateMesh.new()
	_lines = MeshInstance3D.new()
	_lines.name = "Tracers"
	_lines.mesh = im
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lines.material_override = m
	add_child(_lines)

func _sea(x: float, z: float) -> float:
	return float(sea.call(x, z)) if sea.is_valid() else sea_y

func _ground(x: float, z: float) -> float:
	return maxf(float(w.map.ground_y(x, z)), sea_y)

func _log(t: String) -> void:
	if w.log_events: print("air: ", t)

## --- The station ------------------------------------------------------------------

## The station's place: a low, gentle shore cell 90-700 m from the town with
## deep water a few cells off and a clear run out to sea (TOUCH + an
## approach), no building or road on it. False when the town has no shore.
func find_station(home: Vector3) -> bool:
	var map: RefCounted = w.map
	var cs := float(map.cell_size)
	var hc: Vector2i = map.cell_at(home)
	var R := int(700.0 / cs)
	var dirs: Array[Vector2] = []
	for k in 16: dirs.append(Vector2(cos(k * TAU / 16.0), sin(k * TAU / 16.0)))
	var best := {}
	var bd := INF
	for dy in range(-R, R + 1, 3):
		for dx in range(-R, R + 1, 3):
			var c := hc + Vector2i(dx, dy)
			if not map.inside(c): continue
			if w.land_box.has_area() and not w.land_box.has_point(c): continue
			var d := Vector2(dx, dy).length() * cs
			if d < 90.0 or d > 700.0 or d > bd: continue
			var h: float = map.height_at(c)
			if h < 0.4 or h > 7.0 or float(map.slope_at(c)) > 14.0: continue
			# Cheap first: water within 9 cells somewhere round it.
			var wet := false
			for v: Vector2 in dirs:
				var o := c + Vector2i(roundi(v.x * 9.0), roundi(v.y * 9.0))
				if map.inside(o) and float(map.height_at(o)) < -1.0: wet = true
			if not wet or not w.sim.building_at(c).is_empty() or map.is_road(c): continue
			for v: Vector2 in dirs:
				var foot_k := -1
				for k in range(1, 12):
					var o := c + Vector2i(roundi(v.x * k), roundi(v.y * k))
					if not map.inside(o): break
					if float(map.height_at(o)) < -1.2:
						foot_k = k
						break
				if foot_k < 0: continue
				# The run: open water out to TOUCH + 600 m, a few metres deep.
				var clear := true
				var n := int((TOUCH + 650.0) / 12.0)
				for j in n:
					var p := Vector2(c) + v * (float(foot_k) + float(j) * 12.0 / cs)
					var o := Vector2i(roundi(p.x), roundi(p.y))
					if map.inside(o) and float(map.height_at(o)) > -0.8:
						clear = false
						break
				if not clear: continue
				var score := d + float(foot_k) * cs * 4.0
				if score < bd:
					bd = score
					var top: Vector3 = map.world_at(c)
					top.y = _ground(top.x, top.z) + 0.2
					var out := Vector3(v.x, 0.0, v.y).normalized()
					var fc := c + Vector2i(roundi(v.x * foot_k), roundi(v.y * foot_k))
					var foot: Vector3 = map.world_at(fc)
					foot.y = sea_y
					best = {"top": top, "foot": foot, "out": out, "along": Vector3(-out.z, 0.0, out.x),
						"touch": foot + out * TOUCH, "cell": c}
	if best.is_empty(): return false
	station = best
	_draw_station()
	for i in WING: _new_plane(true)
	_log("station %.0f m from the town at %s, run out %s" % [Vector2(best.top.x - home.x, best.top.z - home.z).length(), best.top, best.out])
	return true

## The shed and slip (the slipway's, plane_kit.gd), a hard standing beside it
## where the flight waits, and an ensign on a staff.
func _draw_station() -> void:
	_station_node = Node3D.new()
	_station_node.name = "AirStation"
	add_child(_station_node)
	var top: Vector3 = station.top
	var foot: Vector3 = station.foot
	var out: Vector3 = station.out
	var run := Vector2(foot.x - top.x, foot.z - top.z).length() + 3.0
	var shed := MeshInstance3D.new()
	shed.name = "Shed"
	shed.mesh = Kit.slipway(Vector2(21.0, 15.0), maxf(run, 4.0), maxf(top.y - foot.y, 0.0))
	shed.transform = Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z)), top - out * 1.0)
	shed.visibility_range_end = 3000.0
	_station_node.add_child(shed)
	var st := AK._begin()
	var along: Vector3 = station.along
	for k in [-1, 1]:
		var c: Vector3 = _bay(k)
		var gy := _ground(c.x, c.z)
		AK._box(st, Vector3(c.x - 10.0, gy - 0.6, c.z - 10.0), Vector3(c.x + 10.0, gy + 0.05, c.z + 10.0), Color(0.5, 0.48, 0.44))
	var pole := top + along * 12.0 - out * 2.0
	var py := _ground(pole.x, pole.z)
	AK._beam(st, Vector3(pole.x, py, pole.z), Vector3(pole.x, py + 12.0, pole.z), 0.14, Color(0.85, 0.83, 0.78))
	AK._box(st, Vector3(pole.x, py + 9.6, pole.z - 0.02), Vector3(pole.x + 3.2, py + 11.6, pole.z + 0.02), colours[0])
	AK._box(st, Vector3(pole.x + 0.0, py + 10.4, pole.z - 0.03), Vector3(pole.x + 3.2, py + 10.8, pole.z + 0.03), Color(0.92, 0.9, 0.86))
	var mi := MeshInstance3D.new()
	mi.name = "Standing"
	mi.mesh = AK._end(st)
	mi.visibility_range_end = 3000.0
	_station_node.add_child(mi)

## Where plane slot k waits ashore (the shed's middle; -1/+1 beside it).
func _bay(k: int) -> Vector3:
	var top: Vector3 = station.top
	return top + (station.along as Vector3) * 22.0 * float(k) - (station.out as Vector3) * 4.5

## --- Planes -----------------------------------------------------------------------

func _new_plane(at_station: bool, side := 0, at := Vector3.ZERO, heading := 0.0) -> Dictionary:
	var p := Seaplane.new("floatplane", Callable(self, "_sea"), sea_y)
	var m := PlaneModel.new()
	m.name = "ServicePlane%d" % _next_id
	var col: Color = colours[side] if not at_station else colours[_station_side_or_0()]
	m.build_military(col)
	m.set_fold(1.0)
	add_child(m)
	var pd := {"id": _next_id, "side": side, "plane": p, "model": m, "state": "air", "t": 0.0, "hp": HP,
		"bombs": BOMBS, "task": {}, "home": at_station, "slot": 0, "ready_at": 0.0, "gun_t": 0.0, "smoke_t": 0.0,
		"prev": Transform3D(), "cur": Transform3D(), "from": at, "colour": col}
	_next_id += 1
	if at_station:
		var used := {}
		for o: Dictionary in planes:
			if bool(o.home): used[int(o.slot)] = true
		for k: int in [0, -1, 1, 2, -2]:
			if not used.has(k):
				pd.slot = k
				break
		pd.state = "shed"
		pd.ready_at = _clock + (0.0 if planes.is_empty() else 5.0)
	else:
		p.airborne = true
		p.pos = at
		p.heading = heading
		p.speed = Seaplane.V_CRUISE
		p.phase = "air"
		p.throttle = 0.6
	pd.cur = _xf(pd)
	pd.prev = pd.cur
	planes.append(pd)
	return pd

## The side your station flies for now: in a war, the side you are (none
## when you only watch); else the Navy's.
func station_side() -> int:
	if station.is_empty(): return -1
	if w.war: return int(w.player_side)
	return 0

func _station_side_or_0() -> int:
	return maxi(station_side(), 0)

func by_id(id: int) -> Dictionary:
	for pd: Dictionary in planes:
		if int(pd.id) == id: return pd
	return {}

func aloft(side := -1) -> Array:
	return planes.filter(func(pd: Dictionary) -> bool:
		return (pd.plane as RefCounted).airborne and pd.state == "air" and (side < 0 or int(pd.side) == side))

func ready_planes() -> Array:
	return planes.filter(func(pd: Dictionary) -> bool:
		return pd.state == "shed" and _clock >= float(pd.ready_at))

## --- Orders -----------------------------------------------------------------------

## Bomb `at` (a unit to follow if `target` is one); sends the ready planes
## in the shed (all of those `group` names, else up to two).
func order_bomb(at: Vector3, target := {}, group: Array = []) -> String:
	return _order({"kind": "bomb", "at": at, "target": int(target.get("id", 0))}, group, "bomb")

func order_guard(at: Vector3, group: Array = []) -> String:
	return _order({"kind": "guard", "at": at}, group, "guard")

func _order(task: Dictionary, group: Array, what: String) -> String:
	_manual_t = _clock
	var list := group if not group.is_empty() else ready_planes().slice(0, 2)
	if list.is_empty(): return "No service seaplane is ready (rearming takes %d s)" % int(READY_S)
	var n := 0
	for pd: Dictionary in list:
		if pd.state in ["falling", "wreck", "slip_up"]: continue
		if what == "bomb" and int(pd.bombs) == 0: continue
		pd.manual = true
		_task(pd, task.duplicate())
		n += 1
	if n == 0: return "Those seaplanes have no bombs left: home to rearm (Shift+P twice)"
	return "%d service seaplane%s off to %s" % [n, "" if n == 1 else "s", "bomb there" if what == "bomb" else "guard there"]

func recall(group: Array = []) -> String:
	var list := group if not group.is_empty() else planes
	var n := 0
	for pd: Dictionary in list:
		if bool(pd.home) and pd.state in ["air", "taxi_out", "takeoff"]:
			_task(pd, {"kind": "home"})
			n += 1
	return "%d service seaplane%s called home" % [n, "" if n == 1 else "s"]

func _task(pd: Dictionary, task: Dictionary) -> void:
	task.since = _clock
	pd.task = task
	if pd.state == "shed" and task.kind != "home":
		pd.state = "slip_down"
		pd.t = 0.0
		pd.side = _station_side_or_0()
		sorties += 1
		_log("plane %d down the slip to %s at %s" % [int(pd.id), String(task.kind), task.get("at", Vector3.ZERO)])

func select(list: Array) -> void:
	selected = list.duplicate()

## The nearest of yours drawn near a screen point.
func at_screen(screen: Vector2) -> Dictionary:
	var best := {}
	var bd := 28.0
	for pd: Dictionary in planes:
		if not bool(pd.home) or pd.state in ["wreck"]: continue
		var p: Vector3 = (pd.cur as Transform3D).origin
		if w.cam.is_position_behind(p): continue
		var d: float = (w.cam.unproject_position(p) as Vector2).distance_to(screen)
		if d < bd:
			bd = d
			best = pd
	return best

## Shift+P: the station's flight selected (a second press: all home).
func key_select() -> String:
	if station.is_empty(): return "The town has no seaplane station (no shore for one)"
	var mine := planes.filter(func(pd: Dictionary) -> bool: return bool(pd.home) and not pd.state in ["falling", "wreck"])
	if not selected.is_empty():
		selected.clear()
		return recall(mine)
	select(mine)
	return "Service seaplanes selected (%d ready, %d aloft): right click to bomb, Ctrl+right to guard there, Shift+P again calls them home" % [ready_planes().size(), aloft(_station_side_or_0()).filter(func(pd: Dictionary) -> bool: return bool(pd.home)).size()]

## --- The AI -----------------------------------------------------------------------

func _ai(delta: float) -> void:
	_ai_t -= delta
	if _ai_t > 0.0: return
	_ai_t = 3.0
	var ss := station_side()
	if w.battle:
		if int(w.battle_no) != _battle_no:
			_battle_no = int(w.battle_no)
			_visited = [0, 0]
			_visit_t = [25.0, 45.0]
			colours = COLOURS.duplicate()
			if w.war and w.get("colours") != null:
				for s in 2:
					if w.colours[s] != null: colours[s] = w.colours[s]
		for s in 2:
			if w.alive(1 - s).is_empty(): continue
			if s != ss:
				_visit_t[s] = float(_visit_t[s]) - 3.0
				var here := planes.filter(func(pd: Dictionary) -> bool: return not bool(pd.home) and int(pd.side) == s and pd.state == "air")
				if float(_visit_t[s]) <= 0.0 and int(_visited[s]) < VISIT_MOST and here.size() < 2:
					_visit_t[s] = VISIT_EVERY
					_visit(s)
			elif auto and _clock - _manual_t > 90.0:
				_task_station(s)
		return
	# Out of battles: the station after raiders.
	if ss == 0 and auto and _clock - _manual_t > 90.0 and not w.alive(1).is_empty():
		var up := planes.filter(func(pd: Dictionary) -> bool: return bool(pd.home) and pd.state != "shed" and String(pd.task.get("kind", "")) == "bomb")
		if up.size() < 2:
			for pd: Dictionary in ready_planes().slice(0, 2 - up.size()):
				var t := _bomb_target(0)
				if not t.is_empty(): _task(pd, {"kind": "bomb", "at": t.pos, "target": int(t.id)})

## The station's planes in a battle: one guarding the front, the rest bombing.
func _task_station(s: int) -> void:
	var guards := 0
	for pd: Dictionary in planes:
		if bool(pd.home) and pd.state != "shed" and String(pd.task.get("kind", "")) == "guard": guards += 1
	for pd: Dictionary in ready_planes():
		if guards == 0:
			_task(pd, {"kind": "guard", "at": _front(s)})
			guards += 1
			continue
		var t := _bomb_target(s)
		if t.is_empty(): break
		_task(pd, {"kind": "bomb", "at": t.pos, "target": int(t.id)})

func _front(s: int) -> Vector3:
	return (w.homes[s] as Vector3).lerp(w.homes[1 - s], 0.4)

## What side `s` bombs: the enemy walker nearest its town (men count at a
## longer reach), else nothing.
func _bomb_target(s: int) -> Dictionary:
	var home: Vector3 = w.homes[s] if w.battle else w.home
	var best := {}
	var bd := INF
	for u: Dictionary in w.alive(1 - s):
		var d := (u.pos as Vector3).distance_to(home) * (0.7 if u.kind == "walker" else 1.0)
		if d < bd:
			bd = d
			best = u
	return best

## A pair of the enemy's (or a side's you watch) from over the horizon.
func _visit(s: int) -> void:
	var at: Vector3 = w.homes[s]
	var away := at - (w.homes[1 - s] as Vector3)
	away.y = 0.0
	away = away.normalized() if away.length() > 1.0 else Vector3.FORWARD
	var from := at + away * 1900.0
	from.y = _ground(from.x, from.z) + 300.0
	var foes_up := aloft(1 - s).size()
	for k in 2:
		var p0 := from + Vector3(-away.z, 0.0, away.x) * (k * 70.0 - 35.0) + Vector3.UP * k * 20.0
		var pd := _new_plane(false, s, p0, atan2(away.x, away.z))
		pd.colour = colours[s]
		if k == 1 and foes_up > 0:
			_task(pd, {"kind": "guard", "at": _front(s)})
		else:
			var t := _bomb_target(s)
			_task(pd, {"kind": "bomb", "at": t.get("pos", _front(1 - s)), "target": int(t.get("id", 0))})
		_visited[s] = int(_visited[s]) + 1
	w.say_battle("Seaplanes of %s come in from the sea" % String(w.names[s]), from)

## --- The step ---------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if w == null or w.map == null: return
	_clock += dt
	_ai(dt)
	_rebuild(dt)
	for pd: Dictionary in planes.duplicate():
		_step(pd, dt)
		pd.prev = pd.cur
		pd.cur = _xf(pd)
	_bomb_step(dt)
	for i in range(_tracers.size() - 1, -1, -1):
		_tracers[i].t = float(_tracers[i].t) + dt
		if float(_tracers[i].t) > 0.18: _tracers.remove_at(i)

func _rebuild(dt: float) -> void:
	if station.is_empty(): return
	var have := planes.filter(func(pd: Dictionary) -> bool: return bool(pd.home)).size()
	if have >= WING:
		_rebuild_t = REBUILD_S
		return
	_rebuild_t -= dt
	if _rebuild_t > 0.0: return
	var g: Dictionary = w.sim.goods
	if float(g.get("wood", 0.0)) < COST.wood or float(g.get("coin", 0.0)) < COST.coin:
		_rebuild_t = 20.0
		return
	g.wood = float(g.wood) - COST.wood
	g.coin = float(g.coin) - COST.coin
	_rebuild_t = REBUILD_S
	var pd := _new_plane(true)
	pd.ready_at = _clock + READY_S
	w.said.emit("The seaplane station has a new service seaplane (%d wood, %d coin)" % [int(COST.wood), int(COST.coin)])

func _step(pd: Dictionary, dt: float) -> void:
	var p: RefCounted = pd.plane
	p.wind = wind
	pd.t = float(pd.t) + dt
	var t := float(pd.t)
	match String(pd.state):
		"shed":
			pd.hp = minf(float(pd.hp) + 2.0 * dt, HP)
			if _clock >= float(pd.ready_at): pd.bombs = BOMBS
		"slip_down":
			if t >= SLIP_S:
				var out: Vector3 = station.out
				p.set_down(station.foot, atan2(-out.x, -out.z))
				p.taxi_to((station.foot as Vector3) + out * TAXI_OUT + (station.along as Vector3) * 25.0 * float(pd.slot), 5.0)
				_to(pd, "taxi_out")
		"taxi_out":
			p.step(dt)
			if p.done() or t > 70.0:
				p.take_off(station.out)
				_to(pd, "takeoff")
		"takeoff":
			p.step(dt)
			if p.airborne and p.pos.y > _ground(p.pos.x, p.pos.z) + 15.0: _to(pd, "air")
		"air":
			_fly_task(pd, dt)
			p.step(dt)
			_guns(pd, dt)
			_ground_fire(pd, dt)
		"landing":
			var legs: Array = pd.get("legs", [])
			if not legs.is_empty() and p.airborne:
				var to: Vector3 = legs[0]
				p.fly_to(Vector3(to.x, sea_y + (80.0 if legs.size() > 1 else 50.0), to.z), Seaplane.V_CRUISE)
				if Vector2(to.x - p.pos.x, to.z - p.pos.z).length() < 90.0:
					legs.pop_front()
					if legs.is_empty(): p.land_at(station.touch, -(station.out as Vector3))
			p.step(dt)
			_guns(pd, dt)
			if not p.airborne: _to(pd, "taxi_in")
			elif t > 240.0:
				# Never got lined up: set her down where she is.
				p.set_down(Vector3(p.pos.x, sea_y, p.pos.z), p.heading)
				_to(pd, "taxi_in")
		"taxi_in":
			if String(p.order.kind) != "taxi": p.taxi_to(station.foot, 5.0)
			p.step(dt)
			if p.done() or p.position().distance_to(station.foot) < 10.0 or t > 120.0:
				_to(pd, "slip_up")
		"slip_up":
			if t >= SLIP_S:
				_to(pd, "shed")
				pd.ready_at = _clock + READY_S
				pd.task = {}
				pd.manual = false
				_log("plane %d home and hauled up (hp %.0f)" % [int(pd.id), float(pd.hp)])
		"falling":
			_fall(pd, dt)
		"wreck":
			var m: Node3D = pd.model
			if bool(pd.get("wet", false)): pd.sink = float(pd.get("sink", 0.0)) + dt * 0.08
			if t > 45.0:
				m.queue_free()
				planes.erase(pd)
				selected.erase(pd)
	# Smoke from a badly hit plane.
	if pd.state in ["air", "landing", "falling", "takeoff"] and float(pd.hp) < 50.0:
		pd.smoke_t = float(pd.smoke_t) - dt
		if float(pd.smoke_t) <= 0.0:
			pd.smoke_t = 0.18 if pd.state == "falling" else 0.35
			var c := Color(0.2, 0.19, 0.18, 0.8) if float(pd.hp) < 25.0 or pd.state == "falling" else Color(0.5, 0.5, 0.5, 0.6)
			w._puff((pd.cur as Transform3D).origin, 1.3, c, 3.0, 4)

func _to(pd: Dictionary, s: String) -> void:
	pd.state = s
	pd.t = 0.0

func _fly_task(pd: Dictionary, dt: float) -> void:
	var p: RefCounted = pd.plane
	var task: Dictionary = pd.task
	var k := String(task.get("kind", "home"))
	var age := _clock - float(task.get("since", _clock))
	if k == "bomb" and (int(pd.bombs) == 0 or age > TASK_S): k = "home"
	if k == "guard" and age > GUARD_S: k = "home"
	if k == "bomb" and int(task.get("target", 0)) == 0 and not w.battle and w.alive(1 - int(pd.side)).is_empty(): k = "home"
	if k == "home" and String(task.get("kind", "")) != "home":
		pd.task = {"kind": "home", "since": _clock}
	# A foe in the air near: turn after him (guards always, bombers once the
	# rack is empty or when one is close on their tail).
	var foe := _air_foe(pd, 900.0 if k == "guard" else 260.0)
	if not foe.is_empty() and (k == "guard" or (foe.plane.pos as Vector3).distance_to(p.pos) < 260.0):
		var fp: Vector3 = foe.plane.pos
		var lead: Vector3 = fp + (foe.plane as RefCounted).forward() * float(foe.plane.speed) * 1.5
		p.fly_to(Vector3(lead.x, maxf(fp.y, _ground(fp.x, fp.z) + 60.0), lead.z), Seaplane.V_CRUISE + 3.0)
		return
	match k:
		"bomb": _bomb_run(pd, dt)
		"guard":
			var at: Vector3 = task.at
			p.circle(at, GUARD_R, _ground(at.x, at.z) + GUARD_ALT, 1.0 if int(pd.id) % 2 == 0 else -1.0)
		"home":
			if not bool(pd.home):
				# Away to the tender over the horizon.
				var from: Vector3 = pd.from
				p.fly_to(from, Seaplane.V_CRUISE)
				if Vector2(from.x - p.pos.x, from.z - p.pos.z).length() < 120.0:
					(pd.model as Node).queue_free()
					planes.erase(pd)
				return
			# Out to sea past the run and round onto it, heading in for the
			# slip: a wide point off to her side of the line, then a point
			# on it, then the approach (seaplane.gd land_at) from its gate.
			var out: Vector3 = station.out
			var along: Vector3 = station.along
			var touch: Vector3 = station.touch
			var off := 1.0 if (p.pos - touch).dot(along) >= 0.0 else -1.0
			pd.legs = [touch + out * 1100.0 + along * 230.0 * off, touch + out * 760.0]
			p.fly_to(Vector3(pd.legs[0].x, sea_y + 80.0, pd.legs[0].z), Seaplane.V_CRUISE)
			_to(pd, "landing")

## The bombing run: at the target at BOMB_ALT, a bomb away when the fall
## carries it there; on past, round, and in again.
func _bomb_run(pd: Dictionary, _dt: float) -> void:
	var p: RefCounted = pd.plane
	var task: Dictionary = pd.task
	var at: Vector3 = task.at
	var tgt: Dictionary = w.by_id(int(task.get("target", 0))) if int(task.get("target", 0)) != 0 else {}
	if not tgt.is_empty() and not tgt.dead:
		at = tgt.pos
	else:
		# The nearest enemy near the spot, if any.
		var best := {}
		var bd := 160.0
		for u: Dictionary in w.alive(1 - int(pd.side)):
			var d := Vector2(u.pos.x - at.x, u.pos.z - at.z).length()
			if d < bd:
				bd = d
				best = u
		if not best.is_empty():
			task.target = int(best.id)
			at = best.pos
	task.at = at
	var gy := _ground(at.x, at.z)
	var alt := gy + BOMB_ALT
	# Past the target: on for a bit, then round.
	if _clock < float(task.get("on_until", 0.0)):
		var ahead: Vector3 = p.pos + p.forward() * 300.0
		p.fly_to(Vector3(ahead.x, alt, ahead.z), Seaplane.V_CRUISE)
		return
	p.fly_to(Vector3(at.x, alt, at.z), Seaplane.V_CRUISE)
	# The sight: where a bomb let go now would fall (her speed over the fall's
	# time), against where the target will be then (a moving one led).
	var h := maxf(p.pos.y - gy, 5.0)
	var fall_t := sqrt(2.0 * h / 9.81)
	var f: Vector3 = p.forward()
	var falls: Vector3 = p.pos + f * float(p.speed) * fall_t
	var lead := at
	if not tgt.is_empty() and tgt.get("vel") is Vector3: lead = at + (tgt.vel as Vector3) * fall_t
	var miss := Vector2(falls.x - lead.x, falls.z - lead.z).length()
	var rel := Vector3(lead.x - p.pos.x, 0.0, lead.z - p.pos.z)
	if h > 60.0 and miss < 28.0 and _clock >= float(task.get("next_drop", 0.0)) and int(task.get("stick", 0)) < 2:
		_drop(pd)
		task.next_drop = _clock + 0.5
		task.stick = int(task.get("stick", 0)) + 1
	elif int(task.get("stick", 0)) > 0 and miss > 40.0:
		# The stick is away: on past, round, in again.
		task.stick = 0
		task.on_until = _clock + 8.0
	elif rel.dot(f) < float(p.speed) * fall_t - 40.0 and rel.length() < float(p.speed) * fall_t + 30.0:
		# Too close and not lined up: out and in again.
		task.on_until = _clock + 8.0

func _drop(pd: Dictionary) -> void:
	var p: RefCounted = pd.plane
	pd.bombs = int(pd.bombs) - 1
	(pd.model as Node).set_bombs(int(pd.bombs))
	var mi := MeshInstance3D.new()
	mi.mesh = Kit.arms().bomb
	mi.scale = Vector3.ONE * 1.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var at: Vector3 = (pd.cur as Transform3D) * Vector3(0.0, 1.3, -0.6)
	_bombs.append({"node": mi, "pos": at, "vel": p.forward() * float(p.speed), "side": int(pd.side)})
	bombs_dropped += 1

func _bomb_step(dt: float) -> void:
	for i in range(_bombs.size() - 1, -1, -1):
		var b: Dictionary = _bombs[i]
		b.vel = (b.vel as Vector3) + Vector3.DOWN * 9.81 * dt
		b.pos = (b.pos as Vector3) + (b.vel as Vector3) * dt
		var pos: Vector3 = b.pos
		var v: Vector3 = b.vel
		(b.node as Node3D).transform = Transform3D(Basis.looking_at(v.normalized(), Vector3.UP if absf(v.normalized().y) < 0.99 else Vector3.RIGHT), pos)
		var gy := float(w.map.ground_y(pos.x, pos.z))
		if pos.y > maxf(gy, sea_y): continue
		(b.node as Node).queue_free()
		_bombs.remove_at(i)
		var side := int(b.side)
		if gy < sea_y - 0.2:
			var at := Vector3(pos.x, sea_y, pos.z)
			# A ship of the enemy's within reach takes it.
			var g: Node = _gunnery()
			if g != null:
				for o: Dictionary in g.engaged:
					if int(o.side) == side: continue
					if ((o.s.body.pos as Vector3) - at).length() < 16.0:
						bomb_hits += 1
						w._burst(at + Vector3.UP * 4.0, true, 1.3)
						g._ship_hurt(o, randf_range(6.0, 10.0))
						break
			w._puff(at, 1.6, Color(0.92, 0.95, 0.97, 0.9), 1.2, 6)
			continue
		var direct := {}
		for u: Dictionary in w.units:
			if not u.dead and int(u.side) != side and u.kind == "walker" and Vector2(u.pos.x - pos.x, u.pos.z - pos.z).length() < 4.0: direct = u
		if not direct.is_empty(): bomb_hits += 1
		w.incoming_shell(Vector3(pos.x, gy, pos.z), BOMB_POWER, direct)

func _gunnery() -> Node:
	var city := w.get_parent()
	var navy: Variant = city.get("navy") if city != null else null
	if navy == null: return null
	return navy.get("gunnery")

## --- Guns -------------------------------------------------------------------------

func _air_foe(pd: Dictionary, reach: float) -> Dictionary:
	var p: Vector3 = (pd.plane as RefCounted).pos
	var best := {}
	var bd := reach
	for o: Dictionary in planes:
		if int(o.side) == int(pd.side) or o.state != "air" or not (o.plane as RefCounted).airborne: continue
		var d := (o.plane.pos as Vector3).distance_to(p)
		if d < bd:
			bd = d
			best = o
	return best

## The observer's Maxim: at an enemy plane in reach, else at enemy men below.
func _guns(pd: Dictionary, dt: float) -> void:
	pd.gun_t = float(pd.gun_t) - dt
	var p: RefCounted = pd.plane
	var foe := _air_foe(pd, GUN_RANGE)
	var aim: Variant = null
	if not foe.is_empty():
		aim = foe.plane.pos
	elif String(pd.task.get("kind", "")) == "guard":
		var best := {}
		var bd := GUN_RANGE * 1.2
		for u: Dictionary in w._near(p.pos):
			if u.dead or int(u.side) == int(pd.side) or u.kind == "walker" or int(u.get("aboard", 0)) != 0: continue
			var d := (u.pos as Vector3).distance_to(p.pos)
			if d < bd:
				bd = d
				best = u
		if not best.is_empty(): aim = best
	if aim == null:
		pd.aim = null
		return
	var at: Vector3 = aim if aim is Vector3 else (aim as Dictionary).pos
	pd.aim = at
	if float(pd.gun_t) > 0.0: return
	pd.gun_t = GUN_RELOAD * randf_range(0.8, 1.3)
	var from: Vector3 = (pd.cur as Transform3D) * Vector3(0.0, 3.35, 0.15)
	for k in 3:
		var miss := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (from.distance_to(at) * 0.04)
		_tracers.append({"a": from, "b": at + miss, "t": -k * 0.06})
	if aim is Vector3:
		if randf() < GUN_HIT * clampf(1.4 - from.distance_to(at) / GUN_RANGE, 0.3, 1.0):
			_hurt(foe, randf_range(GUN_DMG.x, GUN_DMG.y), "shot down by %s's seaplane" % String(w.names[int(pd.side)]))
	else:
		var u: Dictionary = aim
		if randf() < 0.35: w.hurt(u, 60.0, "air")
		w._puff(Vector3(at.x, float(w.map.ground_y(at.x, at.z)) + 0.3, at.z), 0.5, Color(0.7, 0.62, 0.5, 0.7), 0.8, 3)

## Riflemen under a low plane fire at her.
func _ground_fire(pd: Dictionary, dt: float) -> void:
	pd.gf_t = float(pd.get("gf_t", 0.0)) - dt
	if float(pd.gf_t) > 0.0: return
	pd.gf_t = 1.0
	var p: Vector3 = (pd.plane as RefCounted).pos
	if p.y - _ground(p.x, p.z) > GROUND_FIRE: return
	var n := 0
	for u: Dictionary in w.alive(1 - int(pd.side), "rifle"):
		if int(u.get("aboard", 0)) == 0 and (u.pos as Vector3).distance_to(p) < GROUND_FIRE: n += 1
	if n > 0: _hurt(pd, RIFLE_DPS * float(mini(n, 12)) * randf_range(0.5, 1.5), "brought down by rifle fire")

func _hurt(pd: Dictionary, dmg: float, cause: String) -> void:
	if pd.state in ["falling", "wreck", "shed", "slip_down", "slip_up"]: return
	pd.hp = float(pd.hp) - dmg
	if float(pd.hp) > 0.0: return
	_to(pd, "falling")
	downed[int(pd.side)] += 1
	var p: RefCounted = pd.plane
	if not p.airborne:
		p.airborne = true
		p.pos = p.body.origin()
		p.speed = 8.0
	pd.spin = 1.0 if randf() < 0.5 else -1.0
	var who := "Our" if int(pd.side) == station_side() else String(w.names[int(pd.side)]) + "'s"
	w.say_battle("%s seaplane is %s" % [who, cause], p.pos)

## Spinning in.
func _fall(pd: Dictionary, dt: float) -> void:
	var p: RefCounted = pd.plane
	p.bank = move_toward(float(p.bank), 0.9 * float(pd.spin), dt)
	p.climb = maxf(float(p.climb) - 9.81 * dt * 0.7, -28.0)
	p.speed = move_toward(float(p.speed), 26.0, 3.0 * dt)
	p.heading = wrapf(float(p.heading) + float(pd.spin) * 1.1 * dt, -PI, PI)
	p.pitch = lerpf(float(p.pitch), -0.7, dt)
	p.pos = (p.pos as Vector3) + p.forward() * float(p.speed) * dt + Vector3.UP * float(p.climb) * dt
	var gy := float(w.map.ground_y(p.pos.x, p.pos.z))
	if p.pos.y > maxf(gy, sea_y) + 0.5: return
	var at: Vector3 = p.pos
	if gy < sea_y - 0.2:
		pd.wet = true
		p.pos = Vector3(at.x, sea_y - 0.3, at.z)
		w._puff(Vector3(at.x, sea_y, at.z), 2.4, Color(0.92, 0.95, 0.97, 0.9), 1.6, 8)
	else:
		p.pos = Vector3(at.x, gy, at.z)
		w._burst(p.pos + Vector3.UP, true, 1.2)
		w._puff(p.pos + Vector3.UP * 2.0, 2.0, Color(0.15, 0.13, 0.12, 0.85), 5.0, 8)
		w.scars.shell(p.pos, 4.0)
	p.pitch = -0.25
	p.bank = 0.6 * float(pd.spin)
	_to(pd, "wreck")

## --- Drawing ----------------------------------------------------------------------

func _xf(pd: Dictionary) -> Transform3D:
	var p: RefCounted = pd.plane
	match String(pd.state):
		"shed", "slip_down", "slip_up":
			var bay := _bay(int(pd.slot))
			var foot: Vector3 = station.foot
			var k := clampf(float(pd.t) / SLIP_S, 0.0, 1.0)
			if pd.state == "shed": k = 0.0
			elif pd.state == "slip_up": k = 1.0 - k
			var at := bay.lerp(foot, smoothstep(0.0, 1.0, k))
			at.y = maxf(_ground(at.x, at.z) + 0.7, sea_y)
			var out: Vector3 = station.out
			return Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z)), at)
		"wreck":
			var xf: Transform3D = p.transform()
			xf.origin.y -= float(pd.get("sink", 0.0))
			return xf
	return p.transform()

func _process(delta: float) -> void:
	if w == null: return
	var u := Engine.get_physics_interpolation_fraction()
	var eye: Vector3 = w.cam.global_position if w.cam != null and w.cam.is_inside_tree() else Vector3.ZERO
	for pd: Dictionary in planes:
		var a: Transform3D = pd.prev
		var c: Transform3D = pd.cur
		var m: Node3D = pd.model
		if not is_instance_valid(m): continue
		m.transform = Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(c.basis.get_rotation_quaternion(), u)), a.origin.lerp(c.origin, u))
		m.visible = m.position.distance_to(eye) < FAR
		var p: RefCounted = pd.plane
		var turning: bool = pd.state in ["taxi_out", "takeoff", "air", "landing", "taxi_in"]
		m.turn_prop(p.prop_rate() if turning else 0.0, delta)
		m.aim_gun(pd.get("aim"))
		var low: bool = not p.airborne or pd.state == "wreck"
		if bool(pd.get("shadow", true)) != low:
			pd.shadow = low
			m.set_shadows(low)
	var im: ImmediateMesh = _lines.mesh
	im.clear_surfaces()
	var any := false
	for t: Dictionary in _tracers:
		if float(t.t) < 0.0: continue
		if not any:
			im.surface_begin(Mesh.PRIMITIVE_LINES)
			any = true
		var a: Vector3 = t.a
		var b: Vector3 = t.b
		var k := clampf(float(t.t) / 0.18, 0.0, 1.0)
		im.surface_set_color(Color(1.0, 0.85, 0.5, 0.9 * (1.0 - k)))
		im.surface_add_vertex(a.lerp(b, k * 0.6))
		im.surface_set_color(Color(1.0, 0.7, 0.35, 0.0))
		im.surface_add_vertex(a.lerp(b, minf(k * 0.6 + 0.4, 1.0)))
	if any: im.surface_end()

func summary() -> String:
	if station.is_empty() and planes.is_empty(): return ""
	var mine := planes.filter(func(pd: Dictionary) -> bool: return bool(pd.home) and pd.state != "wreck")
	var up := mine.filter(func(pd: Dictionary) -> bool: return pd.state != "shed").size()
	var s := "Seaplanes %d (%d out)" % [mine.size(), up]
	var foes := planes.filter(func(pd: Dictionary) -> bool: return not bool(pd.home) and pd.state == "air" and int(pd.side) != station_side()).size()
	if foes > 0: s += " enemy %d" % foes
	if not selected.is_empty(): s += " [SELECTED]"
	return s

## Marks on the 2D overlay: a ring on each selected plane, health bars on
## hurt ones, a red tick on enemy planes.
func draw_overlay(ctl: Control) -> void:
	for pd: Dictionary in planes:
		if pd.state in ["wreck", "falling"]: continue
		var p: Vector3 = (pd.model as Node3D).position
		if w.cam.is_position_behind(p): continue
		var s: Vector2 = w.cam.unproject_position(p)
		var mine := bool(pd.home)
		if selected.has(pd): ctl.draw_arc(s, 12.0, 0.0, TAU, 20, Color(0.5, 1.0, 0.5, 0.9), 2.0)
		elif not mine and pd.state == "air": ctl.draw_arc(s, 9.0, 0.0, TAU, 16, Color(1.0, 0.4, 0.3, 0.8), 1.5)
		if float(pd.hp) < HP and pd.state != "shed":
			var k := clampf(float(pd.hp) / HP, 0.0, 1.0)
			ctl.draw_rect(Rect2(s + Vector2(-14, -20), Vector2(28, 4)), Color(0, 0, 0, 0.6), true)
			ctl.draw_rect(Rect2(s + Vector2(-13, -19), Vector2(26 * k, 2)), Color(0.4, 0.9, 0.4) if mine else Color(0.95, 0.35, 0.25), true)
