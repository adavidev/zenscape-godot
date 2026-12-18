extends Node3D
## Draws the fleet (airships.gd) with the airship kit (airship_kit.gd): each
## ship its envelope (the balloons' canvas, a palette and pattern of its own),
## rigging, fins, gondola and two turning propellers; a hull on the stocks as
## its gondola and the ribs raised so far; every dock a timber deck on stilts
## with its mooring tower. Ships are few, so each is its own node.
##
## Believable motion: a moored ship rides on its mast, weathervaning and
## bobbing a little; in flight it pitches with its climb, the gondola swings
## out on a turn (the whole ship rolls a few degrees away from it), and it
## breathes up and down in the air. All eased, so nothing snaps.

const Kit = preload("res://scripts/city/airships/airship_kit.gd")

## Most roll on a turn and pitch on a climb (rad), and how hard they follow.
const ROLL_MOST := 0.10
const PITCH_MOST := 0.12
const EASE := 2.5
const PROP_SPIN := 22.0   ## rad/s flying

var fleet: RefCounted
var _ships: Dictionary = {}     # ship id -> {root, body, env, gear: [], frame, props: [], last_h, last_y, roll, pitch, frame_k, livery}
var _docks: Dictionary = {}     # dock id -> MeshInstance3D
var _t := 0.0

func setup(airships: RefCounted) -> void:
	fleet = airships

func _process(delta: float) -> void:
	if fleet == null: return
	_t += delta
	var seen := {}
	for s: Dictionary in fleet.ships:
		var id := int(s.id)
		seen[id] = true
		if not _ships.has(id): _ships[id] = _make_ship(id)
		_pose(_ships[id], s, delta)
	for id: int in _ships.keys():
		if not seen.has(id):
			(_ships[id].root as Node3D).queue_free()
			_ships.erase(id)
	_draw_docks()

func _make_ship(id: int) -> Dictionary:
	var root := Node3D.new()
	root.name = "Airship%d" % id
	add_child(root)
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	var env := _mesh(body, "Envelope", Kit.envelope())
	# Its livery: the cloth, fins, car and ensign of one of the period's
	# dresses, a little sun-worn.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["airship", id])
	var lv := rng.randi() % Kit.LIVERIES.size()
	var L: Dictionary = Kit.LIVERIES[lv]
	env.set_instance_shader_parameter(&"tone_a", L.cloth[0])
	env.set_instance_shader_parameter(&"tone_b", L.cloth[1])
	env.set_instance_shader_parameter(&"tone_c", L.cloth[2])
	env.set_instance_shader_parameter(&"pattern", float(L.pattern))
	env.set_instance_shader_parameter(&"seed", rng.randf() * 50.0)
	env.set_instance_shader_parameter(&"wear", rng.randf_range(0.3, 0.6))
	var gear: Array = [_mesh(body, "Rigging", Kit.rigging(lv)), _mesh(body, "Fins", Kit.fins(lv))]
	var gondola := _mesh(body, "Gondola", Kit.gondola(lv))
	var props: Array = []
	for side: float in [-1.0, 1.0]:
		var p := _mesh(body, "Prop", Kit.propeller())
		p.position = Vector3(Kit.PROP_AT.x * side, Kit.PROP_AT.y, Kit.PROP_AT.z)
		p.rotation.z = rng.randf() * TAU
		props.append(p)
	var frame := MeshInstance3D.new()
	frame.name = "Frame"
	body.add_child(frame)
	return {"root": root, "body": body, "env": env, "gear": gear, "gondola": gondola, "frame": frame, "props": props,
		"last_h": INF, "last_y": 0.0, "roll": 0.0, "pitch": 0.0, "frame_k": -1, "phase": rng.randf() * TAU, "livery": String(L.name)}

func _mesh(parent: Node3D, n: String, m: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = m
	parent.add_child(mi)
	return mi

func _pose(v: Dictionary, s: Dictionary, delta: float) -> void:
	var root: Node3D = v.root
	var body: Node3D = v.body
	var state := String(s.state)
	var hull := state == "hull"
	var moored := state == "moored"
	var p: Vector3 = s.pos
	var h := float(s.heading)
	# Rates as the eye sees them (the sim is time-lapse; clamp the extremes).
	var dt := maxf(delta, 0.001)
	var turn := 0.0 if float(v.last_h) == INF else wrapf(h - float(v.last_h), -PI, PI) / dt
	var climb := (p.y - float(v.last_y)) / dt if float(v.last_h) != INF else 0.0
	v.last_h = h
	v.last_y = p.y
	var want_roll := 0.0
	var want_pitch := 0.0
	var ph := float(v.phase)
	if not hull and not moored:
		# The gondola swings out on a turn: the ship rolls away from it.
		want_roll = clampf(-turn * 0.12, -ROLL_MOST, ROLL_MOST)
		want_pitch = clampf(climb * 0.014, -PITCH_MOST, PITCH_MOST)
	var k := clampf(delta * EASE, 0.0, 1.0)
	v.roll = lerpf(float(v.roll), want_roll, k)
	v.pitch = lerpf(float(v.pitch), want_pitch, k)
	var bob := 0.0
	var yaw_sway := 0.0
	var roll_sway := 0.0
	if moored:
		# Riding at the mast: a slow weathervane and a little heave.
		bob = sin(_t * 0.7 + ph) * 0.25
		yaw_sway = sin(_t * 0.23 + ph) * 0.06
		roll_sway = sin(_t * 0.9 + ph * 2.0) * 0.012
	elif not hull:
		bob = sin(_t * 0.5 + ph) * 0.6 + sin(_t * 1.3 + ph * 3.0) * 0.15
		roll_sway = sin(_t * 0.8 + ph) * 0.02
		# She hunts a little on her course in the wind, as the long hulls did.
		var gusty := clampf(float(fleet.get("wind").length()) / 8.0, 0.0, 1.5) if fleet.get("wind") != null else 0.5
		yaw_sway = (sin(_t * 0.31 + ph) * 0.025 + sin(_t * 0.83 + ph * 1.7) * 0.01) * gusty
	root.position = p + Vector3.UP * bob
	root.basis = Basis(Vector3.UP, h + yaw_sway)
	body.basis = Basis(Vector3.RIGHT, float(v.pitch)) * Basis(Vector3.BACK, float(v.roll) + roll_sway)
	# On the stocks: the gondola first, then the ribs going up.
	(v.env as Node3D).visible = not hull
	for g: Node3D in v.gear: g.visible = not hull
	for pr: Node3D in v.props: pr.visible = not hull
	var frame: MeshInstance3D = v.frame
	frame.visible = hull
	if hull:
		var fk := int(clampf(float(s.build), 0.0, 1.0) * 10.0)
		if fk != int(v.frame_k):
			v.frame_k = fk
			frame.mesh = Kit.frame(float(s.build))
	var spin := PROP_SPIN if not hull and not moored else 0.6
	for pr: Node3D in v.props: pr.rotate_object_local(Vector3.BACK, spin * delta)

## A timber dock with its mooring tower on every airship dock building.
func _draw_docks() -> void:
	var have := {}
	for d: int in fleet.docks():
		have[d] = true
		if _docks.has(d): continue
		var b: Dictionary = fleet.sim.buildings[d]
		var rect: Rect2i = b.rect
		var map: RefCounted = fleet.map
		var top := -INF
		var low := INF
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var hh: float = map.height_at(Vector2i(x, y))
				top = maxf(top, hh)
				low = minf(low, hh)
		var deck_y: float = maxf(top, 0.0) + map.sea_y + 0.5
		var centre: Vector3 = fleet.moor_pos(d)
		var tower: float = centre.y + Kit.GONDOLA_KEEL - deck_y
		var size := Vector2(rect.size.x, rect.size.y) * float(map.cell_size)
		var mi := MeshInstance3D.new()
		mi.name = "Dock%d" % d
		mi.mesh = Kit.dock(size, (top - low) + 1.2, maxf(tower, 2.0))
		mi.position = Vector3(centre.x, deck_y, centre.z)
		# The steps face the dock's door.
		mi.rotation.y = {"S": 0.0, "E": PI * 0.5, "N": PI, "W": -PI * 0.5}.get(String(b.edge), 0.0)
		add_child(mi)
		_docks[d] = mi
	for d: int in _docks.keys():
		if not have.has(d):
			(_docks[d] as Node3D).queue_free()
			_docks.erase(d)
