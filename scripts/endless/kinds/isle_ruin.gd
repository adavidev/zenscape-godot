extends Node3D
## Kind `isle_ruin`: a ruin of the archived aqueduct isle's own kit, the code
## ruin kit (scripts/ruin_kit.gd, scripts/ruin_kit_aqueduct.gd): its rough
## coursed gritstone in the "eroded" look (scripts/ruin_stone_style.gd, the
## isle's: it never chose another), its ivy, moss and hanging vines as the
## kit grows them, grown GROW x so its arches fly by hand. For a world's own
## placed list (scripts/endless/world/<id>/placed.gd).
##
## Skins:
##   aqueduct  runs of the kit's spans along a line, one character a span
##             (Aqueduct.SPAN x grow apart): params.line [[x, z], [x, z]]
##             (world XZ: where the runs are measured from, and their way),
##             params.runs [[along (m), pattern, base?]...]: base the run's
##             ground level (m; else the lower of the land at its two ends),
##             the deck level DECK x grow over it, each pier grown down to the
##             land. Pattern characters:
##               S  a span          T  a two-tier span
##               >  a broken span: its left pier, the arch and channel
##                  snapped off over a stump at its right end
##               <  the same turned round: its pier at its right end
##               .  fallen: nothing (put one between a > and a <)
##             A span stands its left pier unless the span before it does.
##   arcade    the kit's gothic pieces seated on the land along a line:
##             params.line as above, params.items [[along (m), right (m, off
##             the line), id (RuinKit.PIECES), turn (degrees; 0 lays the
##             piece's front along the line, so an arch is flown through)]...].
##
## Each run is cut into chunks of CHUNK spans (a gothic piece is a chunk of
## its own), built on a worker one site at a time: the kit's pieces merged
## into one mesh (RuinKit.merge) with its levels (scripts/ruin_lod.gd), drawn
## within NEAR m (past the chunk's own reach) and the same chunk built coarse
## (the kit's `coarse`: bigger stones, leaner growth) past it. Collision is the
## kit's own hulls, grown, as the wilderness's aqueducts take them (scripts/
## endless/arch_build.gd `columns`, `collider_boxes`; a gothic piece's hulls'
## boxes merged): a StaticBody3D a chunk on LandArches' layer (the near
## misses' wing rays) and the flight's solid (meta `solid`, placed_sites.gd).
##
## Params besides: seed, grow (GROW), weathered (WEATHERED), near (NEAR).
## --isle-grow=F tries another grow on every row.
##
## The baked kit (scripts/isle_kit.gd, docs/design/isle-kit/spec-isle-kit-
## bake.md) by default: each piece the baked model of the same piece and a
## variant by its seed (a/b/c), *_r where the span stands no left pier, its
## piers extended down to the land and a broken span's stump seated on it
## (IsleKit.extend, the feet the code piece would have), each drawn near
## within IsleKit.FAR_AT and far past it; collision from the baked pieces'
## hulls, as the code kit's. --isle-kit=code builds the code kit (the A/B).

const Aqueduct = preload("res://scripts/ruin_kit_aqueduct.gd")
const RuinKit = preload("res://scripts/ruin_kit.gd")
const RuinLod = preload("res://scripts/ruin_lod.gd")
const ArchBuild = preload("res://scripts/endless/arch_build.gd")
const BoxSolid = preload("res://scripts/endless/box_solid.gd")
const LandArches = preload("res://scripts/endless/land_arches.gd")
const LandField = preload("res://scripts/endless/land_field.gd")
const LaunchArgs = preload("res://scripts/launch_args.gd")
const IsleKit = preload("res://scripts/isle_kit.gd")

## The kit grown by this (uniformly, so its stones stay the isle's, only
## bigger): the span's clear opening Aqueduct.CLEAR (9.4 m at the defaults)
## to about 15 m, its crown 21 m over its springing's ground, a bay 17.8 m.
const GROW := 1.6
## How weathered, about (the isle's aqueduct: 0.6), each span a little either way.
const WEATHERED := 0.6
## Spans a chunk.
const CHUNK := 4
## The full build is drawn within this of a chunk (m, past its own reach), the
## coarse one past it.
const NEAR := 220.0

## The sky's fill on the stone and on its growth (the kit's stone shader
## `fill`, 1.45 in the eroded look; the growth's 1.25): the isle's rig lit
## its charcoal stone softly all round, Nahanni's hard sun and dim sky leave
## so dark a stone black out of the sun, so the stone here takes more of the
## sky. --isle-fill= and --ivy-fill= try others.
const FILL := 16.0
## And a little warmer: the isle's sun and fill were warm, Nahanni's sky blue.
const TINT := Color(1.12,1.0,0.86)
const IVY_FILL := 5.0

static var _busy := false
static var _stone: ShaderMaterial
static var _ivy: ShaderMaterial

var _site := {}
var _task := -1
var _made := {}
## The worker's own state ({site, quit, made}): the build is static and
## holds only this, so a site that leaves the tree mid-build doesn't wait on
## it (the worker can wait on the main thread, e.g. the renderer's answer to
## a material duplicate, and that deadlocked). Its task is reaped later.
var _job := {}
var stats := {}
## Builds whose site left the tree: [task, job], reaped when done.
static var _orphans: Array = []

static func build(site: Dictionary) -> Node3D:
	var node: Node3D = (load("res://scripts/endless/kinds/isle_ruin.gd") as GDScript).new()
	node.name = "IsleRuin"
	var keep := {}
	for k in ["handle","skin","params","xform"]: keep[k] = site.get(k)
	keep["seed"] = int((site.field as RefCounted).get("seed")) if site.get("field") != null else 1
	keep["coded"] = Transform3D(Basis(Vector3.UP,deg_to_rad(float(site.heading))),Vector3(float(site.x),float(site.y),float(site.z)))
	node._site = keep
	# The kit's shared materials made here, on the main thread, before any
	# worker (as megalith.gd does): made on a worker they raced a main-thread
	# caller's.
	RuinKit.materials()
	return node

## Whether the rows build the baked kit (not --isle-kit=code).
static func baked() -> bool:
	return not "--isle-kit=code" in LaunchArgs.user_args()

static func grow_of(p: Dictionary) -> float:
	for a: String in LaunchArgs.user_args():
		if a.begins_with("--isle-grow="): return float(a.trim_prefix("--isle-grow="))
	return float(p.get("grow",GROW))

func _process(_delta: float) -> void:
	_reap()
	if _task < 0 and not _made.is_empty():
		_commit()
		return
	if _task < 0:
		if _busy or has_meta("solid"): return
		# The baked kit's meshes and materials made here first, on the main
		# thread, so the worker never waits on it (IsleKit.warm).
		if baked() and not IsleKit.warm(): return
		_busy = true
		_job = {"site":_site,"quit":false,"made":{}}
		_task = WorkerThreadPool.add_task(Callable(get_script(),"_make").bind(_job),false,"IsleRuin")
		return
	if not WorkerThreadPool.is_task_completed(_task): return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_busy = false
	_made = _job.made
	_job = {}
	_commit()

## The orphaned builds that finished: waited on (they're done) and their
## nodes freed; the next site may build.
static func _reap() -> void:
	for i in range(_orphans.size()-1,-1,-1):
		var o: Array = _orphans[i]
		if not WorkerThreadPool.is_task_completed(int(o[0])): continue
		WorkerThreadPool.wait_for_task_completion(int(o[0]))
		var made: Dictionary = (o[1] as Dictionary).made
		for ch: Dictionary in made.get("chunks",[]): (ch.node as Node).free()
		_orphans.remove_at(i)
		if _orphans.is_empty(): _busy = false

# --- The layout ------------------------------------------------------------------

## The chunks of the row: each {frame (world, m), make (Callable(coarse) ->
## Node3D in the kit's units, the chunk's frame), coarse (whether a coarse
## build differs), columns (collide as columns along x)}.
static func plan(skin: String, p: Dictionary, h: Callable, seed_value: int, g: float) -> Array:
	var line: Array = p.get("line",[])
	if line.size() < 2: return []
	var a := Vector2(float(line[0][0]),float(line[0][1]))
	var dir := (Vector2(float(line[1][0]),float(line[1][1]))-a).normalized()
	var yaw := atan2(-dir.y,dir.x)
	var weathered := float(p.get("weathered",WEATHERED))
	var out: Array = []
	if skin == "aqueduct":
		var r := 0
		var bases: Array = []
		var runs: Array = p.get("runs",[])
		# --isle-long=0: the first run only (the lengths before task 5 of
		# spec-isle-kit-bake.md; the A/B).
		if not long(): runs = runs.slice(0,1)
		for run: Array in runs:
			var base_at: Variant = run[2] if run.size() > 2 else null
			# "=N": run N's ground level (the same decks, a run further on).
			if base_at is String: base_at = bases[int((base_at as String).trim_prefix("="))]
			bases.append(_run(out,a+dir*float(run[0]),dir,yaw,str(run[1]),base_at,h,seed_value+1000*r,weathered,g))
			r += 1
	elif skin == "arcade":
		var i := 0
		var arches := 0
		for item: Array in p.get("items",[]):
			var at := a+dir*float(item[0])+Vector2(-dir.y,dir.x)*float(item[1])
			var id := str(item[2])
			var turn := yaw+PI*0.5+deg_to_rad(float(item[3]) if item.size() > 3 else 0.0)
			var sd := seed_value+i*7
			var w := clampf(weathered+_jit(sd)*0.15,0.0,1.0)
			# Seated on the lowest of the land under its footprint, a little sunk.
			var basis := Basis(Vector3.UP,turn)
			var low := INF
			for q: Vector2 in [Vector2(0,0),Vector2(-6,0),Vector2(6,0),Vector2(0,-3),Vector2(0,3)]:
				var wq := basis*(Vector3(q.x,0.0,q.y)*g)
				low = minf(low,float(h.call(at.x+wq.x,at.y+wq.z)))
			var frame := Transform3D(basis,Vector3(at.x,low-0.3*g,at.y))
			var baked_id := IsleKit.gothic(id,arches)
			if id == "arch": arches += 1
			out.append({"frame":frame,"coarse":false,"columns":false,
				"make":func(_coarse: bool) -> Node3D:
					var root := Node3D.new()
					var piece := RuinKit.piece(id,sd,w)
					if piece != null: root.add_child(piece)
					return root,
				# The baked piece, or null (not baked: the code piece instead).
				"bake":func() -> Node3D:
					if not IsleKit.has(baked_id): return null
					var root := Node3D.new()
					root.add_child(IsleKit.piece(baked_id))
					return root})
			i += 1
	return out

## -1..1 from a seed, fixed.
static func _jit(sd: int) -> float:
	return float(absi(hash([sd,"isle ruin"]))%2001)/1000.0-1.0

## Whether the aqueduct rows build all their runs (not --isle-long=0: only
## each row's first, as they were before they were lengthened).
static func long() -> bool:
	return not "--isle-long=0" in LaunchArgs.user_args()

## One run's chunks; its ground level.
static func _run(out: Array, start: Vector2, dir: Vector2, yaw: float, pattern: String, base_at: Variant, h: Callable, seed_value: int, weathered: float, g: float) -> float:
	var n := pattern.length()
	var span: float = Aqueduct.SPAN
	var span_m := span*g
	var base: float
	if base_at != null: base = float(base_at)
	else:
		var e := start+dir*span_m*n
		base = minf(float(h.call(start.x,start.y)),float(h.call(e.x,e.y)))-0.3
	var run_xf := Transform3D(Basis(Vector3.UP,yaw),Vector3(start.x,base,start.y))
	# The land under the run in its frame, in the kit's units.
	var ground := func(x: float, z: float) -> float:
		var w := run_xf*(Vector3(x,0.0,z)*g)
		return (float(h.call(w.x,w.z))-base)/g
	var k0 := 0
	while k0 < n:
		var k1 := mini(k0+CHUNK,n)
		# Skip a chunk of nothing but fallen spans.
		if pattern.substr(k0,k1-k0).replace(".","") == "":
			k0 = k1
			continue
		var from := k0
		var to := k1
		var frame := run_xf*Transform3D(Basis.IDENTITY,Vector3(from*span_m,0.0,0.0))
		out.append({"frame":frame,"coarse":true,"columns":true,
			"make":func(coarse: bool) -> Node3D:
				var root := Node3D.new()
				for i in range(from,to):
					var c := pattern[i]
					if c == ".": continue
					var sd := seed_value+i
					var w := clampf(weathered+_jit(sd)*0.15,0.0,1.0)
					var mid := (i+0.5)*span
					var prev := pattern[i-1] if i > 0 else "."
					var left := not prev in ["S","T","<"]
					var shift := func(x: float, z: float) -> float: return float(ground.call(x+mid,z))
					var piece: Node3D = null
					var turned := false
					match c:
						"S": piece = Aqueduct.span(sd,w,2|(1 if left else 0),false,shift,coarse)
						"T": piece = Aqueduct.two_tier(sd,w,2|(1 if left else 0),false,shift,coarse)
						">": piece = Aqueduct.broken(sd,w,left,"stump",false,shift,coarse)
						"<":
							turned = true
							var mirror := func(x: float, z: float) -> float: return float(ground.call(mid-x,-z))
							piece = Aqueduct.broken(sd,w,true,"stump",false,mirror,coarse)
					if piece == null: continue
					var local := mid-from*span
					piece.transform = Transform3D(Basis(Vector3.UP,PI) if turned else Basis.IDENTITY,Vector3(local,0.0,0.0))
					root.add_child(piece)
				return root,
			# The same spans baked: each the baked piece of its kind and a
			# variant by its seed, its piers extended to the code piece's feet.
			"bake":func() -> Node3D:
				var root := Node3D.new()
				for i in range(from,to):
					var c := pattern[i]
					if c == ".": continue
					var sd := seed_value+i
					var mid := (i+0.5)*span
					var prev := pattern[i-1] if i > 0 else "."
					var turned := c == "<"
					var left := turned or not prev in ["S","T","<"]
					var kind: String = {"S":"span","T":"two_tier",">":"broken","<":"broken"}[c]
					var id := StringName("aqueduct_%s%s_%s" % [kind,"" if left else "_r","abc"[absi(sd)%3]])
					if not IsleKit.has(id):
						root.free()
						return null
					var local := func(x: float, z: float) -> float: return float(ground.call(mid-x,-z)) if turned else float(ground.call(x+mid,z))
					var node := IsleKit.piece(id)
					node.transform = Transform3D(Basis(Vector3.UP,PI) if turned else Basis.IDENTITY,Vector3(mid-from*span,0.0,0.0))
					IsleKit.extend(node,_feet(2|(1 if left else 0),local),sd,c in [">","<"])
					root.add_child(node)
				return root})
		k0 = k1
	return base

## The feet a code span would have (Aqueduct._finish "feet": each pier of
## `piers` (1 left, 2 right), FOOTING under the lowest ground under it,
## `ground` in the piece's frame), without building it.
static func _feet(piers: int, ground: Callable) -> Array:
	var out: Array = []
	var half: float = Aqueduct.SPAN*0.5
	for side: float in [-1.0,1.0]:
		if not piers & (1 if side < 0.0 else 2): continue
		var x := side*half
		var low := INF
		for dx: float in [-Aqueduct.PIER.x*0.5,Aqueduct.PIER.x*0.5]:
			for dz: float in [-Aqueduct.PIER.y*0.5-Aqueduct.CUTWATER.x,Aqueduct.PIER.y*0.5+Aqueduct.CUTWATER.x]:
				low = minf(low,float(ground.call(x+dx,dz)))
		out.append(Vector3(x,low-Aqueduct.FOOTING,0.0))
	return out

# --- The build -------------------------------------------------------------------

## On a worker: the chunks built full and coarse, their boxes, the solid.
static func _make(job: Dictionary) -> void:
	var site: Dictionary = job.site
	var began := Time.get_ticks_usec()
	var p: Dictionary = site.params
	var field := LandField.new(int(site.seed))
	var h := func(x: float, z: float) -> float: return float(field.height(x,z))
	var seed_value := int(p.get("seed",absi(hash(str(site.handle)))%100000))
	var g := grow_of(p)
	var near := float(p.get("near",NEAR))
	var chunks := plan(str(site.skin),p,h,seed_value,g)
	var inv: Transform3D = (site.coded as Transform3D).affine_inverse()
	var made: Array = []
	var all_boxes: Array = []
	var tris := {"near_stone":0,"near_growth":0,"far_stone":0,"far_growth":0}
	var use_baked := baked()
	tris["kit"] = "baked" if use_baked else "code"
	for ch: Dictionary in chunks:
		if job.quit: return
		var make: Callable = ch.make
		var site_xf: Transform3D = inv*(ch.frame as Transform3D)
		var bk: Node3D = (ch.bake as Callable).call() if use_baked and ch.has("bake") else null
		if bk != null:
			_baked_chunk(bk,ch,site_xf,g,made,all_boxes,tris)
			continue
		# --isle-coarse: the coarse build near too (to weigh the full one's cost).
		var all_coarse: bool = ch.coarse and "--isle-coarse" in LaunchArgs.user_args()
		var full: Node3D = make.call(all_coarse)
		RuinKit.merge(full)
		# The kit's hulls (one a block), grown, as boxes in the chunk's frame.
		var hulls: Array = []
		var body := full.get_node_or_null("Body")
		if body != null:
			for holder in body.get_children():
				var hull := (holder as CollisionShape3D).shape as ConvexPolygonShape3D
				if hull == null: continue
				var lo := Vector3.INF
				var hi := -Vector3.INF
				for q in hull.points:
					var w: Vector3 = (holder as CollisionShape3D).transform*q*g
					lo = lo.min(w)
					hi = hi.max(w)
				hulls.append(AABB(lo,hi-lo))
			full.remove_child(body)
			body.free()
		var boxes: Array = ArchBuild.collider_boxes(ArchBuild.columns(hulls,0.0)) if ch.columns else ArchBuild.merged(hulls)
		for b: AABB in boxes: all_boxes.append(site_xf*b)
		var t := _count(full)
		tris.near_stone += t.x
		tris.near_growth += t.y
		RuinLod.add(full)
		var holder := Node3D.new()
		holder.name = "Chunk"
		holder.transform = site_xf
		var grown := Node3D.new()
		grown.name = "Grown"
		grown.scale = Vector3.ONE*g
		holder.add_child(grown)
		full.name = "Near"
		grown.add_child(full)
		var reach := _reach(full)*g
		var near_at := near+reach
		if ch.coarse and not all_coarse:
			var coarse: Node3D = make.call(true)
			RuinKit.merge(coarse)
			var cb := coarse.get_node_or_null("Body")
			if cb != null:
				coarse.remove_child(cb)
				cb.free()
			var tc := _count(coarse)
			tris.far_stone += tc.x
			tris.far_growth += tc.y
			RuinLod.add(coarse)
			coarse.name = "Far"
			grown.add_child(coarse)
			for gi: GeometryInstance3D in full.find_children("*","GeometryInstance3D",true,false):
				if gi.visibility_range_end <= 0.0 or gi.visibility_range_end > near_at: gi.visibility_range_end = near_at
			for gi: GeometryInstance3D in coarse.find_children("*","GeometryInstance3D",true,false):
				if str(gi.name).begins_with("Shade"):
					gi.get_parent().remove_child(gi)
					gi.free()
					continue
				gi.visibility_range_begin = near_at
		else:
			tris.far_stone += t.x
			tris.far_growth += t.y
		made.append({"node":holder,"boxes":boxes})
	var far := 0.0
	for box: AABB in all_boxes:
		far = maxf(far,maxf(maxf(absf(box.position.x),absf(box.end.x)),maxf(absf(box.position.z),absf(box.end.z))))
	var solid := BoxSolid.build(all_boxes)
	tris["ms"] = (Time.get_ticks_usec()-began)/1000.0
	tris["chunks"] = made.size()
	tris["boxes"] = all_boxes.size()
	tris["grow"] = g
	job.made = {"chunks":made,"solid":{"g":solid,"reach":far+2.0},"stats":tris}

## A chunk of baked pieces (`root`, the chunk's frame, kit units): its
## hulls grown into boxes as the code chunk's, its triangles from the
## pieces' counts, held as the code chunk is (Chunk > Grown > Near). Each
## piece swaps to its far meshes itself (IsleKit.FAR_AT).
static func _baked_chunk(root: Node3D, ch: Dictionary, site_xf: Transform3D, g: float, made: Array, all_boxes: Array, tris: Dictionary) -> void:
	var hulls: Array = []
	for hull: PackedVector3Array in IsleKit.hulls_under(root):
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for q in hull:
			lo = lo.min(q*g)
			hi = hi.max(q*g)
		hulls.append(AABB(lo,hi-lo))
	var boxes: Array = ArchBuild.collider_boxes(ArchBuild.columns(hulls,0.0)) if ch.columns else ArchBuild.merged(hulls)
	for b: AABB in boxes: all_boxes.append(site_xf*b)
	for n: Node in root.find_children("*","Node3D",true,false):
		if not n.has_meta("isle_kit"): continue
		var c := IsleKit.counts(n.get_meta("isle_kit"))
		var cards: Dictionary = c.get("ivy_cards",{})
		tris.near_stone += int(c.get("near_tris",0))
		tris.near_growth += int(cards.get("near",0))
		tris.far_stone += int(c.get("far_tris",0))
		tris.far_growth += int(cards.get("far",0))
	var holder := Node3D.new()
	holder.name = "Chunk"
	holder.transform = site_xf
	var grown := Node3D.new()
	grown.name = "Grown"
	grown.scale = Vector3.ONE*g
	holder.add_child(grown)
	root.name = "Near"
	grown.add_child(root)
	made.append({"node":holder,"boxes":boxes,"baked":true})

## Triangles under `root` (the merged "Mesh": stone, growth), before its
## levels. From the arrays the kit keeps on its meshes (never read back from
## the renderer: on a worker that waits on the main thread).
static func _count(root: Node) -> Vector2i:
	var out := Vector2i.ZERO
	for mi: MeshInstance3D in root.find_children("Mesh","MeshInstance3D",true,false):
		var m := mi.mesh as ArrayMesh
		if m == null: continue
		out.x += _tris(m.get_meta("arrays",[]))
		out.y += _tris(m.get_meta("growth_arrays",[]))
	return out

static func _tris(arr: Array) -> int:
	if arr.size() <= Mesh.ARRAY_INDEX: return 0
	if arr[Mesh.ARRAY_INDEX] != null and (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0: return (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size()/3
	if arr[Mesh.ARRAY_VERTEX] == null: return 0
	return (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()/3

## How far a chunk's mesh reaches from its middle (kit units): the visibility
## ranges are measured to it.
static func _reach(root: Node) -> float:
	var r := 0.0
	for mi: MeshInstance3D in root.find_children("Mesh","MeshInstance3D",true,false):
		r = maxf(r,mi.get_aabb().size.length()*0.5)
	return r

static func _arg(key: String, fallback: float) -> float:
	for a: String in LaunchArgs.user_args():
		if a.begins_with(key): return float(a.trim_prefix(key))
	return fallback

## The kit's stone and growth materials with Nahanni's fill (main thread):
## `chunk`'s meshes put on them.
static func _dress(chunk: Node) -> void:
	var kit: Dictionary = RuinKit.Build.materials()
	if _stone == null:
		_stone = (kit.stone as ShaderMaterial).duplicate()
		_stone.set_shader_parameter("fill",_arg("--isle-fill=",FILL))
		_stone.set_shader_parameter("albedo",TINT)
		_ivy = (kit.growth as ShaderMaterial).duplicate()
		_ivy.set_shader_parameter("fill",_arg("--ivy-fill=",IVY_FILL))
	for mi: MeshInstance3D in chunk.find_children("*","MeshInstance3D",true,false):
		if mi.mesh == null: continue
		if str(mi.name) == "Growth":
			mi.material_override = _ivy
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if m == kit.stone: mi.set_surface_override_material(s,_stone)
			elif m == kit.growth: mi.set_surface_override_material(s,_ivy)

## On the main thread, a chunk a frame: its meshes and its body; with the
## last, the solid.
func _commit() -> void:
	if _made.is_empty(): return
	var began := Time.get_ticks_usec()
	if stats.is_empty():
		stats = _made.stats
		stats.commit_ms = 0.0
	var left: Array = _made.chunks
	if not left.is_empty():
		var ch: Dictionary = left.pop_back()
		var root: Node3D = ch.node
		if not ch.get("baked",false): _dress(root)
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
	set_meta("isle_ruin_stats",stats)
	_made = {}
	if "--ruin-log" in LaunchArgs.user_args():
		print("isle_ruin %s: %s" % [_site.handle,str(stats)])

func _exit_tree() -> void:
	if _task >= 0:
		_job.quit = true
		if WorkerThreadPool.is_task_completed(_task):
			WorkerThreadPool.wait_for_task_completion(_task)
			for ch: Dictionary in (_job.made as Dictionary).get("chunks",[]): (ch.node as Node).free()
			_busy = false
		else: _orphans.append([_task,_job])
		_task = -1
		_job = {}
	for ch: Dictionary in _made.get("chunks",[]): (ch.node as Node).free()
	_made = {}
