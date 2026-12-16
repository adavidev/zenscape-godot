extends Node3D
## Kind `gorge_ruin`: the span kit's baked pieces (scripts/ruin_kit_span.gd,
## assets/models/isle_kit/span_*_a) placed one by one in world coordinates,
## for a place laid out by hand or a solver (the Nahanni gorge's struts and
## bridges: docs/design/isle-kit/spec-isle-sets.md, trunk task 1).
##
## params.items [[id, x, y, z, yaw, pitch, scale, ext?]...]: the piece `id` with its
## origin at world (x, y, z), turned `yaw` degrees about up (0 lays its +X
## east, 90 north: atan2(-dz, dx) of where +X points), then `pitch` degrees
## about its own Z, grown GROW x scale. Give the row params.y 0 and heading 0:
## the site's frame is then the world's, moved to the row's x, z. `ext`, for an
## aqueduct piece: {"feet":[[x,y,z]...],"brk":bool,"seed":int}, its piers
## extended to those feet (its frame, kit units; IsleKit.extend).
##
## Built on a worker as isle_ruin builds (one site at a time, a site that
## leaves mid-build orphaned and reaped), committed a piece a frame on the
## main thread. Collision: a StaticBody3D a piece on LandArches' layer (the
## near misses' wing rays), the piece's turn and origin and no scale, its
## hulls and its extensions' (IsleKit.hulls_under) as convex shapes, SHAPES a frame.
## The flight's solid (meta
## `solid`, placed_sites.gd): each hull sliced every SLICE m along the piece's
## long axis (the column's, tilted or not) and each slice's box in the site's
## frame, so a turned or pitched column's boxes stay snug.

const BoxSolid = preload("res://scripts/endless/box_solid.gd")
const LandArches = preload("res://scripts/endless/land_arches.gd")
const IsleKit = preload("res://scripts/isle_kit.gd")
const RuinKit = preload("res://scripts/ruin_kit.gd")

## The span kit's grow (isle_ruin GROW): a piece is grown this x its scale.
const GROW := 1.6
## The solid's slice along a piece's axis (m).
const SLICE := 1.0
## The tilted columns' built pitch (ruin_kit_span.gd: 25 degrees about +Z).
const TILT := 25.0
## Collision shapes committed a frame.
const SHAPES := 20

static var _busy := false
static var _orphans: Array = []

var _site := {}
var _task := -1
var _job := {}
var _made := {}
var stats := {}

static func build(site: Dictionary) -> Node3D:
	var node: Node3D = (load("res://scripts/endless/kinds/gorge_ruin.gd") as GDScript).new()
	node.name = "GorgeRuin"
	var keep := {}
	for k in ["handle","params","xform"]: keep[k] = site.get(k)
	node._site = keep
	# The kit's shared materials made here, on the main thread (isle_ruin).
	RuinKit.materials()
	return node

func _process(_delta: float) -> void:
	_reap()
	if _task < 0 and not _made.is_empty():
		_commit()
		return
	if _task < 0:
		if _busy or has_meta("solid"): return
		# Every baked piece's meshes and materials made on the main thread
		# first, so the worker only reads IsleKit's caches (IsleKit.warm).
		if not IsleKit.warm(): return
		_busy = true
		_job = {"site":_site,"quit":false,"made":{}}
		_task = WorkerThreadPool.add_task(Callable(get_script(),"_make").bind(_job),false,"GorgeRuin")
		return
	if not WorkerThreadPool.is_task_completed(_task): return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_busy = false
	_made = _job.made
	_job = {}
	_commit()

static func _reap() -> void:
	for i in range(_orphans.size()-1,-1,-1):
		var o: Array = _orphans[i]
		if not WorkerThreadPool.is_task_completed(int(o[0])): continue
		WorkerThreadPool.wait_for_task_completion(int(o[0]))
		for pc: Dictionary in ((o[1] as Dictionary).made as Dictionary).get("pieces",[]): (pc.node as Node).free()
		_orphans.remove_at(i)
		if _orphans.is_empty(): _busy = false

## Item `it`'s frame in the world (m, no grow).
static func frame_of(it: Array) -> Transform3D:
	var b := Basis(Vector3.UP,deg_to_rad(float(it[4])))*Basis(Vector3.BACK,deg_to_rad(float(it[5])))
	return Transform3D(b,Vector3(float(it[1]),float(it[2]),float(it[3])))

## The piece's long axis in its own frame (kit units).
static func axis_of(id: String) -> Vector3:
	if id.contains("_tilt"): return Vector3(cos(deg_to_rad(TILT)),sin(deg_to_rad(TILT)),0.0)
	return Vector3.RIGHT

## On a worker: the pieces, their solid's boxes.
static func _make(job: Dictionary) -> void:
	var site: Dictionary = job.site
	var began := Time.get_ticks_usec()
	var p: Dictionary = site.params
	var inv: Transform3D = (site.xform as Transform3D).affine_inverse()
	var pieces: Array = []
	var boxes: Array = []
	var tris := {"near_stone":0,"near_ivy":0,"far_stone":0,"far_ivy":0}
	for it: Array in p.get("items",[]):
		if job.quit: return
		var id := StringName(str(it[0]))
		if not IsleKit.has(id):
			push_warning("gorge_ruin %s: no piece %s" % [site.handle,id])
			continue
		var g := GROW*(float(it[6]) if it.size() > 6 else 1.0)
		var local := inv*frame_of(it)
		var node := IsleKit.piece(id)
		# An aqueduct piece's piers extended down to its feet (as isle_ruin's
		# baked spans are, IsleKit.extend).
		if it.size() > 7 and it[7] is Dictionary:
			var ext: Dictionary = it[7]
			var feet: Array = []
			for q: Array in ext.get("feet",[]): feet.append(Vector3(float(q[0]),float(q[1]),float(q[2])))
			if not feet.is_empty(): IsleKit.extend(node,feet,int(ext.get("seed",0)),bool(ext.get("brk",false)))
		node.transform = Transform3D(local.basis*Basis.from_scale(Vector3.ONE*g),local.origin)
		var to_site := Transform3D(local.basis*Basis.from_scale(Vector3.ONE*g),local.origin)
		# The piece's hulls and its extensions' (its frame, kit units).
		var hulls := IsleKit.hulls_under(node)
		for hull: PackedVector3Array in hulls:
			_slices(hull,axis_of(str(id)),g,to_site,boxes)
		var c := IsleKit.counts(id)
		var cards: Dictionary = c.get("ivy_cards",{})
		tris.near_stone += int(c.get("near_tris",0))
		tris.near_ivy += int(cards.get("near",0))
		tris.far_stone += int(c.get("far_tris",0))
		tris.far_ivy += int(cards.get("far",0))
		pieces.append({"node":node,"id":id,"g":g,"xf":local,"src":hulls})
	var far := 0.0
	for box: AABB in boxes:
		far = maxf(far,maxf(maxf(absf(box.position.x),absf(box.end.x)),maxf(absf(box.position.z),absf(box.end.z))))
	var solid := BoxSolid.build(boxes)
	tris["pieces"] = pieces.size()
	tris["boxes"] = boxes.size()
	tris["ms"] = (Time.get_ticks_usec()-began)/1000.0
	job.made = {"pieces":pieces,"solid":{"g":solid,"reach":far+2.0},"stats":tris}

## Hull `hull` (kit units) cut into slabs SLICE m thick along `axis` (its
## frame), each slab's box (exact: the hull's points in it and where the
## segments between its points cross the slab's faces) through `to_site`.
static func _slices(hull: PackedVector3Array, axis: Vector3, g: float, to_site: Transform3D, out: Array) -> void:
	if hull.is_empty(): return
	var ts := PackedFloat32Array()
	ts.resize(hull.size())
	var t_lo := INF
	var t_hi := -INF
	for i in range(hull.size()):
		ts[i] = hull[i].dot(axis)
		t_lo = minf(t_lo,ts[i])
		t_hi = maxf(t_hi,ts[i])
	var n := maxi(1,int(ceil((t_hi-t_lo)*g/SLICE-0.25)))
	var step := (t_hi-t_lo)/n
	for k in range(n):
		var a := t_lo+step*k
		var b := t_lo+step*(k+1) if k < n-1 else t_hi
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for i in range(hull.size()):
			if ts[i] >= a-1e-5 and ts[i] <= b+1e-5:
				var w := to_site*hull[i]
				lo = lo.min(w)
				hi = hi.max(w)
		if n > 1:
			for i in range(hull.size()):
				for j in range(i+1,hull.size()):
					var ti := ts[i]
					var tj := ts[j]
					if absf(ti-tj) < 1e-6: continue
					for cut: float in [a,b]:
						if (cut-ti)*(cut-tj) > 0.0: continue
						var w := to_site*hull[i].lerp(hull[j],(cut-ti)/(tj-ti))
						lo = lo.min(w)
						hi = hi.max(w)
		if lo.x <= hi.x: out.append(AABB(lo,hi-lo))

## On the main thread, a piece a frame: its meshes and its body; with the
## last, the solid.
func _commit() -> void:
	if _made.is_empty(): return
	var began := Time.get_ticks_usec()
	if stats.is_empty():
		stats = _made.stats
		stats.commit_ms = 0.0
	var left: Array = _made.pieces
	if not left.is_empty():
		# A piece's hulls SHAPES a frame (a bridge has some 300: their convex
		# hulls built at once cost a 40 ms frame headless, 40 a frame 8 ms);
		# its meshes with the first.
		var pc: Dictionary = left[-1]
		if not pc.has("body"):
			var body := StaticBody3D.new()
			body.name = "Body"
			body.collision_layer = LandArches.LAYER
			body.collision_mask = 0
			body.transform = pc.xf
			pc.body = body
			# The piece's hulls (IsleKit.hulls_under), SHAPES at a time.
			pc.hulls = (pc.src as Array).duplicate()
			add_child(pc.node)
			add_child(body)
		var hulls: Array = pc.hulls
		var g := float(pc.g)
		for k in range(mini(SHAPES,hulls.size())):
			var pts := PackedVector3Array()
			for q: Vector3 in (hulls.pop_back() as PackedVector3Array): pts.append(q*g)
			var shape := ConvexPolygonShape3D.new()
			shape.points = pts
			var cs := CollisionShape3D.new()
			cs.shape = shape
			(pc.body as Node).add_child(cs)
		if hulls.is_empty(): left.pop_back()
	stats.commit_ms = maxf(float(stats.commit_ms),(Time.get_ticks_usec()-began)/1000.0)
	if not left.is_empty(): return
	set_process(false)
	set_meta("solid",_made.solid)
	set_meta("gorge_ruin_stats",stats)
	_made = {}
	if "--ruin-log" in OS.get_cmdline_user_args():
		print("gorge_ruin %s: %s" % [_site.handle,str(stats)])

func _exit_tree() -> void:
	if _task >= 0:
		_job.quit = true
		if WorkerThreadPool.is_task_completed(_task):
			WorkerThreadPool.wait_for_task_completion(_task)
			for pc: Dictionary in (_job.made as Dictionary).get("pieces",[]): (pc.node as Node).free()
			_busy = false
		else: _orphans.append([_task,_job])
		_task = -1
		_job = {}
	for pc: Dictionary in _made.get("pieces",[]): (pc.node as Node).free()
	_made = {}
