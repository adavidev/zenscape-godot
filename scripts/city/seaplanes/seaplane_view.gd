extends Node3D
## Draws the city's seaplanes (seaplanes.gd) with the plane kit
## (scripts/planes/): each slipway its timber shed, slip and buoys; each
## seaplane its model, on the stocks with her wings folded, down the slip, on
## the water, taxiing and in the air.
##
## On the water near the eye a seaplane rides on her floats' buoyant body
## (scripts/planes/float_body.gd: she heaves, pitches and rolls on the swell
## and the flying boat leans onto a wing-tip float), held to the sim's place
## and heading; the sea is read within the planes' shared budget
## (sea_reads.gd). Far off, or in the air, her pose is eased from her motion:
## banked into her turns, nose up on the climb, down on the glide.

const PlaneModel = preload("res://scripts/planes/plane_model.gd")
const FloatBody = preload("res://scripts/planes/float_body.gd")
const SeaReads = preload("res://scripts/planes/sea_reads.gd")
const Kit = preload("res://scripts/planes/plane_kit.gd")
const Fleet = preload("res://scripts/city/seaplanes/seaplanes.gd")

const FLOAT_NEAR := 700.0
const EASE := 3.0
const SHED_FAR := 3000.0
const BUOY_FAR := 450.0

var fleet: RefCounted
var water := Callable()
var eye: Node3D
var _planes: Dictionary = {}     # id -> {model, body, last_h, last_p, bank, pitch, near}
var _slips: Dictionary = {}      # dock id -> Node3D

func setup(seaplanes: RefCounted, sea: Callable = Callable()) -> void:
	fleet = seaplanes
	water = sea

func _eye_at() -> Vector3:
	if eye == null: return Vector3.ZERO
	return eye.global_position if eye.is_inside_tree() else eye.position

func _sea(x: float, z: float) -> float:
	return float(water.call(x, z)) if water.is_valid() else float(fleet.map.sea_y)

func _physics_process(dt: float) -> void:
	if fleet == null: return
	var e := _eye_at()
	for s: Dictionary in fleet.ships:
		var v: Dictionary = _planes.get(int(s.id), {})
		if v.is_empty(): continue
		var wet: bool = bool(s.get("on_water", false)) and s.state != "hull"
		var p: Vector3 = s.pos
		v.near = wet and p.distance_to(e) < FLOAT_NEAR
		if not v.near:
			v.body = null
			continue
		var b: RefCounted = v.body
		if b == null:
			b = FloatBody.new(String(s.plane))
			b.place(Vector3(p.x, fleet.map.sea_y, p.z), float(s.heading))
			v.body = b
		if SeaReads.take(): b.refresh(int(Engine.get_physics_frames()) % 4, Callable(self, "_sea"))
		b.step(dt, Callable(self, "_sea"))
		# Held to the sim's place and heading: the water gives her heave, pitch and roll.
		var o: Vector3 = b.origin()
		b.pos.x += p.x - o.x
		b.pos.z += p.z - o.z
		b.vel.x = 0.0
		b.vel.z = 0.0
		b.rot = (Quaternion(Vector3.UP, wrapf(float(s.heading) - b.yaw(), -PI, PI)) * b.rot).normalized()

func _process(delta: float) -> void:
	if fleet == null: return
	var seen := {}
	for s: Dictionary in fleet.ships:
		var id := int(s.id)
		seen[id] = true
		if not _planes.has(id): _planes[id] = _make(s)
		_pose(_planes[id], s, delta)
	for id: int in _planes.keys():
		if not seen.has(id):
			(_planes[id].model as Node3D).queue_free()
			_planes.erase(id)
	_draw_slips()

func _make(s: Dictionary) -> Dictionary:
	var m := PlaneModel.new()
	m.name = "Seaplane%d" % int(s.id)
	m.build(String(s.plane), int(s.id) + 1)
	add_child(m)
	return {"model": m, "body": null, "last_h": INF, "last_p": Vector3.ZERO, "bank": 0.0, "pitch": 0.0, "near": false}

func _pose(v: Dictionary, s: Dictionary, delta: float) -> void:
	var m: Node3D = v.model
	var p: Vector3 = s.pos
	var h := float(s.heading)
	var dt := maxf(delta, 0.001)
	var turn := 0.0 if float(v.last_h) == INF else wrapf(h - float(v.last_h), -PI, PI) / dt
	var vel := (p - (v.last_p as Vector3)) / dt if float(v.last_h) != INF else Vector3.ZERO
	v.last_h = h
	v.last_p = p
	var mode: String = Fleet.mode_of(s)
	var state := String(s.state)
	var k := clampf(delta * EASE, 0.0, 1.0)
	# Wings folded on the stocks and down the slip; spread once afloat.
	m.set_fold(move_toward(m.fold, 0.0 if state == "hull" or mode == "slip" else 1.0, delta * 0.4))
	m.turn_prop(1.0 if mode == "air" else (0.45 if mode == "water" else 0.0), delta)
	if mode == "air":
		var spd := Vector2(vel.x, vel.z).length()
		v.bank = lerpf(float(v.bank), clampf(-turn * 0.25, -0.55, 0.55), k)
		v.pitch = lerpf(float(v.pitch), clampf(atan2(vel.y, maxf(spd, 1.0)) * 1.5 + 0.05, -0.25, 0.3), k)
		m.transform = Transform3D(Basis(Vector3.UP, h) * Basis(Vector3.RIGHT, float(v.pitch)) * Basis(Vector3.BACK, -float(v.bank)), p)
		return
	v.bank = lerpf(float(v.bank), 0.0, k)
	v.pitch = lerpf(float(v.pitch), 0.0, k)
	if state == "hull" or mode == "slip":
		# On the slip's cradle: her keel on the timbers, nose down the slope.
		var slope := 0.0
		var m2: Dictionary = fleet.mooring(int(s.dock))
		if not m2.is_empty():
			var top: Vector3 = m2.top
			var foot: Vector3 = m2.foot
			slope = atan2(top.y - foot.y, Vector2(top.x - foot.x, top.z - foot.z).length())
		m.transform = Transform3D(Basis(Vector3.UP, h) * Basis(Vector3.RIGHT, -slope), p + Vector3.UP * 0.45)
		return
	var b: RefCounted = v.body
	if v.near and b != null:
		m.transform = b.transform()
	else:
		m.transform = Transform3D(Basis(Vector3.UP, h), Vector3(p.x, fleet.map.sea_y, p.z))

## A shed, slip and buoys at every slipway.
func _draw_slips() -> void:
	var have := {}
	for d: int in fleet.docks():
		have[d] = true
		if _slips.has(d): continue
		var m: Dictionary = fleet.mooring(d)
		if m.is_empty(): continue
		var b: Dictionary = fleet.sim.buildings[d]
		var rect: Rect2i = b.rect
		var top: Vector3 = m.top
		var foot: Vector3 = m.foot
		var out: Vector3 = m.out
		var size := Vector2(minf(rect.size.x, rect.size.y), maxf(rect.size.x, rect.size.y)) * float(fleet.map.cell_size)
		var root := Node3D.new()
		root.name = "Slipway%d" % d
		add_child(root)
		var shed := MeshInstance3D.new()
		shed.name = "Shed"
		var run := Vector2(foot.x - top.x, foot.z - top.z).length() + 3.0
		shed.mesh = Kit.slipway(Vector2(maxf(size.x, 7.0), maxf(size.y * 0.8, 7.0)), maxf(run, 4.0), maxf(top.y - foot.y, 0.0))
		shed.transform = Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z)), top - out * 1.0)
		shed.visibility_range_end = SHED_FAR
		root.add_child(shed)
		for k in 3:
			var bu := MeshInstance3D.new()
			bu.mesh = Kit.buoy()
			bu.position = fleet.moor_pos(d, k) + (m.out as Vector3) * 3.5 + Vector3.UP * 0.1
			root.add_child(bu)
		_slips[d] = root
	for d: int in _slips.keys():
		if not have.has(d):
			(_slips[d] as Node3D).queue_free()
			_slips.erase(d)
