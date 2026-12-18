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
##
## Her trim follows her speed and climb (the sim's `v`, `vy`): on the water a
## seaplane ploughs bows-up as she gathers way, comes over the hump onto the
## step and runs flatter, and is rotated a little as her floats unstick; in
## the air her nose is her flight path plus the angle her wings need at that
## speed, so she holds it up in the flare as she slows and sits down tail-low.
## When she leaves the water or meets it her pose is blended over BLEND_S, and
## near the eye she lays a wake and throws spray (plane_spray.gd).

const PlaneModel = preload("res://scripts/planes/plane_model.gd")
const Spray = preload("res://scripts/planes/plane_spray.gd")
const FloatBody = preload("res://scripts/planes/float_body.gd")
const SeaReads = preload("res://scripts/planes/sea_reads.gd")
const Kit = preload("res://scripts/planes/plane_kit.gd")
const Fleet = preload("res://scripts/city/seaplanes/seaplanes.gd")

const FLOAT_NEAR := 700.0
const EASE := 3.0
const SHED_FAR := 3000.0
const BUOY_FAR := 450.0
const BLEND_S := 0.7
const SPRAY_NEAR := 900.0
## Flying speed off the water (the sim's), for her trim on the water.
const V_LIFT := 22.0

var fleet: RefCounted
var water := Callable()
var eye: Node3D
var _planes: Dictionary = {}     # id -> {model, body, last_h, last_p, bank, pitch, near}
var _slips: Dictionary = {}      # dock id -> Node3D
## The sea's material (EndlessSea's), for the wakes' foam to ride its swell.
var sea_material: ShaderMaterial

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
			if _planes[id].spray != null: (_planes[id].spray as Node).queue_free()
			_planes.erase(id)
	_draw_slips()

func _make(s: Dictionary) -> Dictionary:
	var m := PlaneModel.new()
	m.name = "Seaplane%d" % int(s.id)
	m.build(String(s.plane), int(s.id) + 1)
	add_child(m)
	return {"model": m, "body": null, "last_h": INF, "last_p": Vector3.ZERO, "bank": 0.0, "pitch": 0.0, "near": false,
		"rise": 0.0, "spray": null, "wet": true, "from": Transform3D(), "blend": 0.0}

## Her trim on the water at `v` m/s (rad, bows up): level at rest, ploughing
## bows-high around 40% of flying speed, flatter up on the step, rotated a
## little as she comes unstuck. And how far her floats ride up out of it (m).
static func water_trim(v: float) -> float:
	var f := clampf(v / V_LIFT, 0.0, 1.2)
	var plough := 0.095 * exp(-pow((f - 0.42) / 0.2, 2.0))
	var step := 0.03 * smoothstep(0.3, 0.65, f)
	var rotate := 0.05 * smoothstep(0.85, 1.0, f)
	return 0.008 + plough + step + rotate

static func water_rise(v: float) -> float:
	var f := clampf(v / V_LIFT, 0.0, 1.2)
	return 0.28 * smoothstep(0.45, 0.95, f)

## Her pitch in the air: the flight path plus the wings' angle at her speed.
static func air_pitch(v: float, vy: float) -> float:
	var vv := maxf(v, 8.0)
	var path := atan2(vy, vv)
	var aoa := clampf(0.05 * pow(28.0 / vv, 2.0), 0.0, 0.17)
	return clampf(path + aoa, -0.3, 0.35)

func _pose(v: Dictionary, s: Dictionary, delta: float) -> void:
	var m: Node3D = v.model
	var p: Vector3 = s.pos
	var h := float(s.heading)
	var dt := maxf(delta, 0.001)
	var turn := 0.0 if float(v.last_h) == INF else wrapf(h - float(v.last_h), -PI, PI) / dt
	v.last_h = h
	v.last_p = p
	var mode: String = Fleet.mode_of(s)
	var state := String(s.state)
	var k := clampf(delta * EASE, 0.0, 1.0)
	var spd := float(s.get("v", 0.0))
	var vy := float(s.get("vy", 0.0))
	# Wings folded on the stocks and down the slip; spread once afloat.
	m.set_fold(move_toward(m.fold, 0.0 if state == "hull" or mode == "slip" else 1.0, delta * 0.4))
	var wet := mode != "air"
	var prop := 1.0 if mode == "air" else (0.0 if mode == "slip" or mode == "" else clampf(0.3 + spd / V_LIFT, 0.3, 1.0))
	m.turn_prop(prop, delta)
	# Off the water or onto it: blend from where she was drawn.
	if wet != bool(v.wet):
		v.from = m.transform
		v.blend = BLEND_S
	v.wet = wet
	var xf: Transform3D
	if mode == "air":
		# A balanced turn: banked to tan(bank) = v * turn rate / g.
		v.bank = lerpf(float(v.bank), clampf(-atan(spd * turn / 9.81), -0.6, 0.6), clampf(delta * 2.0, 0.0, 1.0))
		v.pitch = lerpf(float(v.pitch), air_pitch(spd, vy), clampf(delta * 2.0, 0.0, 1.0))
		v.rise = 0.0
		xf = Transform3D(Basis(Vector3.UP, h) * Basis(Vector3.RIGHT, float(v.pitch)) * Basis(Vector3.BACK, -float(v.bank)), p)
	elif state == "hull" or mode == "slip":
		v.bank = 0.0
		v.pitch = 0.0
		# On the slip's cradle: her keel on the timbers, nose down the slope.
		var slope := 0.0
		var m2: Dictionary = fleet.mooring(int(s.dock))
		if not m2.is_empty():
			var top: Vector3 = m2.top
			var foot: Vector3 = m2.foot
			slope = atan2(top.y - foot.y, Vector2(top.x - foot.x, top.z - foot.z).length())
		xf = Transform3D(Basis(Vector3.UP, h) * Basis(Vector3.RIGHT, -slope), p + Vector3.UP * 0.45)
	else:
		v.bank = lerpf(float(v.bank), 0.0, k)
		# Her trim follows her speed, eased (she takes a moment to come up).
		v.pitch = lerpf(float(v.pitch), water_trim(spd), clampf(delta * 2.5, 0.0, 1.0))
		v.rise = lerpf(float(v.rise), water_rise(spd), clampf(delta * 2.0, 0.0, 1.0))
		var trim := Transform3D(Basis(Vector3.RIGHT, float(v.pitch)), Vector3.UP * float(v.rise))
		var b: RefCounted = v.body
		if v.near and b != null:
			xf = b.transform() * trim
		else:
			xf = Transform3D(Basis(Vector3.UP, h), Vector3(p.x, fleet.map.sea_y, p.z)) * trim
	if float(v.blend) > 0.0:
		v.blend = maxf(float(v.blend) - delta, 0.0)
		var u := smoothstep(0.0, 1.0, 1.0 - float(v.blend) / BLEND_S)
		var a: Transform3D = v.from
		xf = Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(xf.basis.get_rotation_quaternion(), u)), a.origin.lerp(xf.origin, u))
	m.transform = xf
	_spray(v, s, xf, spd if (wet and mode != "slip" and mode != "") else 0.0, wet, delta)

## Wake and spray near the eye (made the first time she comes near).
func _spray(v: Dictionary, s: Dictionary, xf: Transform3D, spd: float, wet: bool, delta: float) -> void:
	var near := xf.origin.distance_to(_eye_at()) < SPRAY_NEAR
	var sp: Node3D = v.spray
	if sp == null:
		if not near: return
		sp = Spray.new()
		sp.name = (v.model as Node).name + "Spray"
		add_child(sp)
		sp.setup(String(s.plane), water, float(fleet.map.sea_y), sea_material)
		v.spray = sp
	sp.track(delta, xf, spd if near else 0.0, wet)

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
