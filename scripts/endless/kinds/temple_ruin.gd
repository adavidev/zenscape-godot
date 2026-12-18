extends Node3D
## Kind `temple_ruin`: a line of the Blender temple kit's ruins laid by a
## placed row (an aqueduct, a two-tier viaduct, a colonnaded street, a round
## temple), for a world's own placed list. Layouts: temple_ruin_lay.gd (its
## header lists the skins and their params). The pieces are the wilderness
## sites' (scripts/temple_kit.gd), drawn the way those are: MultiMeshes per
## piece and LOD in chunks of the line (each chunk's LOD ranges from its own
## middle), a StaticBody3D of the pieces' boxes per chunk on LandArches' layer
## (the near misses' wing rays), and the flight's solid (meta `solid`,
## placed_sites.gd) of every box.
##
## Built when placed_sites.gd brings the row in: the kit's models warmed on
## the main thread first (TempleKit.warm, a few a frame), the layout and its
## land read on a worker (a LandField of its own, so the land as it stands
## seats it), then a chunk a frame put in the tree. One builds at a time.
##
## Params (besides the layout's and the reader's): chunk (m, the chunks'
## grid, 160), mid_nearest / far_nearest (m past a chunk's radius where its
## pieces swap to the mid and far LODs; 50 and 300).

const Lay = preload("res://scripts/endless/kinds/temple_ruin_lay.gd")
const TempleKit = preload("res://scripts/temple_kit.gd")
const BoxSolid = preload("res://scripts/endless/box_solid.gd")
const LandArches = preload("res://scripts/endless/land_arches.gd")
const LandField = preload("res://scripts/endless/land_field.gd")

## A leaning piece's boxes are cut this tall before they're turned.
const LEAN_SLICE := 5.0

static var _busy := false

var _site := {}
var _task := -1
var _made := {}
var _quit := false
var stats := {}

static func build(site: Dictionary) -> Node3D:
	var node: Node3D = (load("res://scripts/endless/kinds/temple_ruin.gd") as GDScript).new()
	node.name = "TempleRuin"
	var keep := {}
	for k in ["handle","skin","params","xform"]: keep[k] = site.get(k)
	keep["seed"] = int((site.field as RefCounted).get("seed")) if site.get("field") != null else 1
	keep["coded"] = Transform3D(Basis(Vector3.UP,deg_to_rad(float(site.heading))),Vector3(float(site.x),float(site.y),float(site.z)))
	node._site = keep
	TempleKit.material()
	return node

func _process(_delta: float) -> void:
	if _task < 0 and not _made.is_empty():
		_commit()
		return
	if _task < 0:
		if _busy or has_meta("solid"): return
		# The kit's models loaded here, on the main thread, before any worker reads them.
		if not TempleKit.warm(): return
		_busy = true
		_task = WorkerThreadPool.add_task(_make,false,"TempleRuin")
		return
	if not WorkerThreadPool.is_task_completed(_task): return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_busy = false
	_commit()

## On a worker: the layout on the land, its chunks' sets and boxes, the solid.
func _make() -> void:
	var began := Time.get_ticks_usec()
	var p: Dictionary = _site.params
	var field := LandField.new(int(_site.seed))
	var h := func(x: float, z: float) -> float: return float(field.height(x,z))
	var wet := func(x: float, z: float) -> bool: return not is_nan(float(field.river_y(x,z)))
	var seed_value := int(p.get("seed",absi(hash(str(_site.handle)))%100000))
	var pieces := Lay.plan(str(_site.skin),p,h,wet,seed_value)
	var t_lay := Time.get_ticks_usec()
	if _quit: return
	# Into the site's own frame (the reader places the node at its xform).
	var inv: Transform3D = (_site.coded as Transform3D).affine_inverse()
	var cell := float(p.get("chunk",160.0))
	var chunks := {}
	var boxes: Array = []
	for e: Array in pieces:
		var id: StringName = e[0]
		var xf: Transform3D = inv*(e[1] as Transform3D)
		var flags := int(e[2])
		var key := Vector2i(floori(xf.origin.x/cell),floori(xf.origin.z/cell))
		if not chunks.has(key): chunks[key] = {}
		var by_id: Dictionary = chunks[key]
		if not by_id.has(id): by_id[id] = []
		(by_id[id] as Array).append(xf)
		for box: AABB in TempleKit.boxes(id):
			if flags & Lay.ROUND:
				# A round piece's boxes laid unturned (a turned box's bounds grow).
				var sc := xf.basis.get_scale()
				boxes.append(AABB(xf.origin+box.position*sc,box.size*sc))
			elif flags & Lay.SLICED:
				for part: AABB in _sliced(box): boxes.append(xf*part)
			else: boxes.append(xf*box)
	if _quit: return
	var mid_nearest := float(p.get("mid_nearest",50.0))
	var far_nearest := float(p.get("far_nearest",300.0))
	var made_chunks: Array = []
	for key: Vector2i in chunks:
		var by_id: Dictionary = chunks[key]
		var origin := Vector3((key.x+0.5)*cell,0.0,(key.y+0.5)*cell)
		var to_local := Transform3D(Basis(),-origin)
		var sets: Array = []
		for id: StringName in by_id:
			var xfs: Array = []
			for xf: Transform3D in (by_id[id] as Array): xfs.append(to_local*xf)
			var meshes: Array = [TempleKit.lod(id,TempleKit.NEAR),TempleKit.lod(id,TempleKit.MID),TempleKit.lod(id,TempleKit.FAR)]
			var piece_box := AABB()
			var first := true
			for m: Mesh in meshes:
				if m == null: continue
				piece_box = m.get_aabb() if first else piece_box.merge(m.get_aabb())
				first = false
			var set_box: AABB = (xfs[0] as Transform3D)*piece_box
			for xf: Transform3D in xfs: set_box = set_box.merge(xf*piece_box)
			var centre := set_box.get_center()
			var radius := 0.0
			for xf: Transform3D in xfs:
				var b: AABB = xf*piece_box
				for k in 8: radius = maxf(radius,b.get_endpoint(k).distance_to(centre))
			var far_at := far_nearest+radius
			var mid_at := mid_nearest+radius if meshes[1] != null else far_at
			var ranges := [Vector2(0.0,mid_at),Vector2(mid_at,far_at),Vector2(far_at,0.0)]
			for level in 3:
				if meshes[level] == null: continue
				sets.append([meshes[level],xfs,set_box,String(id)+(["","_mid","_far"][level] as String),ranges[level]])
		made_chunks.append({"origin":origin,"sets":sets})
	# Each chunk's colliders: the boxes whose middle falls in it.
	for ch: Dictionary in made_chunks: ch["boxes"] = []
	var index := {}
	for i in range(made_chunks.size()):
		var o: Vector3 = made_chunks[i].origin
		index[Vector2i(floori(o.x/cell),floori(o.z/cell))] = i
	for box: AABB in boxes:
		var c := box.get_center()
		var key := Vector2i(floori(c.x/cell),floori(c.z/cell))
		var i := int(index.get(key,0))
		var o: Vector3 = made_chunks[i].origin
		((made_chunks[i] as Dictionary).boxes as Array).append(AABB(box.position-o,box.size))
	var far := 0.0
	for box: AABB in boxes:
		far = maxf(far,maxf(maxf(absf(box.position.x),absf(box.end.x)),maxf(absf(box.position.z),absf(box.end.z))))
	var solid := BoxSolid.build(boxes)
	_made = {"chunks":made_chunks,"solid":{"g":solid,"reach":far+2.0},
		"stats":{"ms":(Time.get_ticks_usec()-began)/1000.0,"lay_ms":(t_lay-began)/1000.0,"pieces":pieces.size(),"boxes":boxes.size(),"chunks":made_chunks.size()}}

## A box cut into LEAN_SLICE-tall pieces.
static func _sliced(box: AABB) -> Array:
	var out: Array = []
	var y := box.position.y
	while y < box.end.y-0.01:
		var top := minf(y+LEAN_SLICE,box.end.y)
		out.append(AABB(Vector3(box.position.x,y,box.position.z),Vector3(box.size.x,top-y,box.size.z)))
		y = top
	return out

## On the main thread, a chunk a frame: its MultiMeshes and its body; with
## the last, the solid.
func _commit() -> void:
	if _made.is_empty(): return
	var began := Time.get_ticks_usec()
	if stats.is_empty():
		stats = _made.stats
		stats.commit_ms = 0.0
	var left: Array = _made.chunks
	if not left.is_empty():
		var ch: Dictionary = left.pop_back()
		var root := Node3D.new()
		root.name = "Chunk"
		root.position = ch.origin
		TempleKit.fill(root,ch.sets)
		var body := StaticBody3D.new()
		body.name = "Body"
		body.collision_layer = LandArches.LAYER
		body.collision_mask = 0
		for box: AABB in (ch.boxes as Array):
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = box.size
			cs.shape = shape
			cs.position = box.get_center()
			body.add_child(cs)
		root.add_child(body)
		add_child(root)
	stats.commit_ms = maxf(float(stats.commit_ms),(Time.get_ticks_usec()-began)/1000.0)
	if not left.is_empty(): return
	set_process(false)
	set_meta("solid",_made.solid)
	set_meta("temple_ruin_stats",stats)
	_made = {}
	if "--ruin-log" in preload("res://scripts/launch_args.gd").user_args():
		print("temple_ruin %s: %s" % [_site.handle,str(stats)])

func _exit_tree() -> void:
	_quit = true
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_busy = false
	_made = {}
