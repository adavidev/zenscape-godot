extends Node3D
## Draws the harbours (harbours.gd) with the period kit (harbour_kit.gd):
## one MultiMesh a piece, rebuilt when the works change. Planned
## breakwaters show as a line of spar buoys, pieces being built a pile
## driver, standing works their timber or concrete, and luggers lie at the
## pier heads. Hands the sea (EndlessSea, when the look has one) the
## harbours' calm map, so the water behind the breakwaters lies still.

const Kit = preload("res://scripts/city/harbour/harbour_kit.gd")
const Plan = preload("res://scripts/city/harbour/harbour_plan.gd")
const Harbours = preload("res://scripts/city/harbour/harbours.gd")

const K := Plan.Kind
const GEAR_IDS := ["", "bollard", "crane", "capstan", "cargo", "lamp", "shed", "steps"]
## Seconds between redraws at most.
const REDRAW := 0.25

var harbours: RefCounted
var map: RefCounted
var sea: Object = null
var _multis: Dictionary = {}     # piece id -> MultiMeshInstance3D
var _ver := -1
var _calm_ver := -1
var _t := 0.0
var _lee := ImageTexture.new()

func setup(h: RefCounted, water: Object = null) -> void:
	harbours = h
	map = h.map
	sea = water
	rebuild()

func _process(delta: float) -> void:
	_t += delta
	if harbours.version != _ver and _t >= REDRAW:
		_t = 0.0
		rebuild()
	if harbours.calm_version != _calm_ver: _push_calm()

func rebuild() -> void:
	_ver = harbours.version
	var by: Dictionary = {}
	var cell: float = map.cell_size
	var sea_y: float = map.sea_y
	for h: Dictionary in harbours.harbours.values():
		var luggers := 0
		for c: Vector2i in h.cells:
			var o: int = harbours.option_at(c)
			var k := Plan.kind_of(o)
			var t: int = harbours.tier_at(c)
			var base := Vector3(map.origin.x + c.x * cell, sea_y, map.origin.y + c.y * cell)
			if t == Harbours.PLANNED:
				# A breakwater still to come: a buoy every other cell on its line.
				if (k == K.MOLE or k == K.HEAD) and (c.x + c.y) % 2 == 0:
					_add(by, "buoy", Transform3D(Basis(), base))
				continue
			var sk: Array = Plan.sockets(o)
			match k:
				K.QUAYK:
					_add(by, "quay_body_%d" % t, Transform3D(Basis(), base))
					for d in 4:
						if _open_side(c, d): _add(by, "quay_edge_%d" % t, _turned(base, d))
				K.JETTY:
					_add(by, "jetty_core_%d" % t, Transform3D(Basis(), base))
					var arms := 0
					for d in 4:
						if sk[d] == Plan.D:
							arms += 1
							_add(by, "jetty_arm_%d" % t, _turned(base, d))
							if t == Harbours.REINFORCED: _add(by, "jetty_rail_2", _turned(base, d))
					if arms == 1:
						var front := Plan.turn_of(o)
						_add(by, "jetty_head_%d" % t, _turned(base, front))
						# A lugger or two at the pier heads, lying alongside.
						if luggers < 12 and (c.x * 7 + c.y * 3) % 3 != 0:
							luggers += 1
							var side := (front + 1) % 4
							var fwd := Vector3(Plan.DIRS[front].x, 0, Plan.DIRS[front].y)
							var off := Vector3(Plan.DIRS[side].x, 0, Plan.DIRS[side].y) * (cell * 0.5 + 1.3)
							_add(by, "lugger", Transform3D(Basis(Vector3.UP, front * PI * 0.5), base + off + fwd * 1.0 + Vector3(0, -0.1, 0)))
				K.SLIP:
					_add(by, "slip_%d" % t, _turned(base, Plan.turn_of(o)))
				K.MOLE, K.HEAD:
					_add(by, "mole_core_%d" % t, Transform3D(Basis(), base))
					for d in 4:
						if sk[d] == Plan.M: _add(by, "mole_arm_%d" % t, _turned(base, d))
					if k == K.HEAD: _add(by, "beacon_1" if t == Harbours.BUILT else "lighthouse_2", Transform3D(Basis(), base))
			var g: int = harbours.gear[map.index(c)]
			var gi: int = (g & 15) - 1
			if gi > 0:
				_add(by, "%s_%d" % [GEAR_IDS[gi], t], _turned(base, (g >> 4) & 3))
	for c: Vector2i in harbours.works():
		if harbours.tier_at(c) == Harbours.PLANNED:
			_add(by, "pile_driver", Transform3D(Basis(), Vector3(map.origin.x + c.x * cell, sea_y, map.origin.y + c.y * cell)))
	for id: String in by.keys():
		if not _multis.has(id): _multis[id] = _multi(id)
	for id: String in _multis.keys():
		var list: Array = by.get(id, [])
		var mm: MultiMesh = (_multis[id] as MultiMeshInstance3D).multimesh
		mm.instance_count = list.size()
		for n in list.size(): mm.set_instance_transform(n, list[n])

## Whether a quay's side `d` meets the sea (not land, not a quay that stands).
func _open_side(c: Vector2i, d: int) -> bool:
	var nb: Vector2i = c + Plan.DIRS[d]
	if map.height_at(nb) > 0.0: return false
	var k: int = harbours.kind_at(nb)
	return not (k == K.QUAYK and harbours.tier_at(nb) >= Harbours.BUILT)

func _turned(at: Vector3, d: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, d * PI * 0.5), at)

func _add(by: Dictionary, id: String, t: Transform3D) -> void:
	if not by.has(id): by[id] = []
	(by[id] as Array).append(t)

func _multi(id: String) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = id
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Kit.mesh(id, map.cell_size)
	mmi.multimesh = mm
	add_child(mmi)
	return mmi

## The calm as a texture over the island's grid, for the sea's shader.
func _push_calm() -> void:
	_calm_ver = harbours.calm_version
	if sea == null or not sea.has_method("set_lee"): return
	var w: int = map.width
	var hh: int = map.height
	var bytes := PackedByteArray()
	bytes.resize(w * hh)
	var calm: PackedFloat32Array = harbours.calm
	for i in bytes.size(): bytes[i] = int(clampf(calm[i], 0.0, 1.0) * 255.0)
	var img := Image.create_from_data(w, hh, false, Image.FORMAT_L8, bytes)
	if _lee.get_image() != null and _lee.get_size() == Vector2(w, hh): _lee.update(img)
	else: _lee.set_image(img)
	var corner: Vector2 = Vector2(map.origin.x, map.origin.y) - Vector2.ONE * float(map.cell_size) * 0.5
	sea.set_lee(_lee, Vector4(corner.x, corner.y, w * map.cell_size, hh * map.cell_size), harbours)
