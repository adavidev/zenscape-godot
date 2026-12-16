extends Node
## The isle kit's export (docs/design/isle-kit/spec-isle-kit-bake.md): one
## piece of the code ruin kit (scripts/ruin_kit_aqueduct.gd) built as Nahanni's
## isle_ruin builds it, written out for the Blender bake and the baked kit
## (scripts/isle_kit.gd). Run through tools/isle_kit.py, which then bakes it:
##   python tools/godot.py tools/isle_kit/export.tscn -- --piece=span --variant=a --seed=11 --weathered=0.6
## Writes:
##   scratch/isle_kit/<id>/stone.bin   the stone's flat triangles, float32:
##                                     positions, then normals (3 a vertex),
##                                     then colours (4 a vertex: rgb the tone
##                                     and occlusion, a the shelter)
##   scratch/isle_kit/<id>/meta.json   counts, the code build's triangles
##   assets/models/isle_kit/<id>_ivy.res, <id>_ivy_far.res
##                                     the ivy as leaf cards (tools/isle_kit/ivy_cards.gd)
##   assets/models/isle_kit/<id>.hulls.json
##                                     the code kit's hulls (kit units)
## <id> is aqueduct_<piece>_<variant>, gothic_<piece>_<variant> for the
## wedge's gothic pieces (GOTHIC). The piece is built in kit units, its
## ground flat at 0 (isle_ruin passes the land; the land under a run is
## task 2's), not wet (isle_ruin's).

const Aqueduct = preload("res://scripts/ruin_kit_aqueduct.gd")
const RuinKit = preload("res://scripts/ruin_kit.gd")
const IvyCards = preload("res://tools/isle_kit/ivy_cards.gd")
const LaunchArgs = preload("res://scripts/launch_args.gd")
const Span = preload("res://scripts/ruin_kit_span.gd")
# --- lane gorge-piers (loop isle-sets) ---
const GorgePier = preload("res://scripts/ruin_kit_gorge_pier.gd")
# --- end lane gorge-piers ---
# --- lane gorge-arcade (loop isle-sets): the gorge's arcade bays.
const Arcade = preload("res://scripts/ruin_kit_gorge_arcade.gd")
# --- end lane gorge-arcade
# --- lane gorge-wall (loop isle-sets) ---
const GorgeWall = preload("res://scripts/ruin_kit_gorge_wall.gd")
# --- end lane gorge-wall ---
# lane cathedral-pieces: the ridge's cathedral, cath_<piece>_<variant>.
const Cath = preload("res://scripts/ruin_kit_cathedral.gd")

const OUT_MODELS := "res://assets/models/isle_kit"
const OUT_SOURCE := "res://scratch/isle_kit"
## The ivy's triangles near and far (near: four a hanging clump, two crossed
## cards; far: one card each), unless --ivy-near / --ivy-far.
const IVY_NEAR := 2500
const IVY_FAR := 300

## The gothic pieces the wedge's arcade places (placed.gd nahanni/isle_wedge),
## baked as gothic_<piece>_<variant>; the rest are aqueduct_<piece>_<variant>.
const GOTHIC := ["arch","lancet_wall","buttress","pier","fallen_pier"]
## The rest of the gothic kit, baked for composed sites (loop isle-sets, lane
## pieces-bake): gothic_<piece>_<variant> too.
const SETS := ["wall","rose_gable","stairs","grand_stair","turret","vault","floor"]

## A piece's baked id.
static func id_of(piece: String, variant: String) -> String:
	if piece in Span.PIECES: return "span_%s_%s" % [piece,variant]
	if piece in GorgePier.PIECES: return "gorge_%s_%s" % [piece,variant] # lane gorge-piers
	# lane gorge-arcade: the piece name is the id's stem (arcade_<tier>...).
	if piece in Arcade.PIECES: return "%s_%s" % [piece,variant]
	# --- lane gorge-wall: gwall_<piece>_<variant> ---
	if piece in GorgeWall.PIECES: return "gwall_%s_%s" % [piece,variant]
	if piece in Cath.PIECES: return "cath_%s_%s" % [piece,variant]  # lane cathedral-pieces
	return "%s_%s_%s" % ["gothic" if piece in GOTHIC or piece in SETS else "aqueduct",piece,variant]

static func _arg(key: String, fallback: String) -> String:
	for a: String in LaunchArgs.user_args():
		if a.begins_with("--%s=" % key): return a.get_slice("=",1)
	return fallback

## The code kit's piece, as the isle builds it (and the yard's code twin).
static func build(piece: String, seed_value: int, weathered: float, coarse := false) -> Node3D:
	var flat := func(_x: float, _z: float) -> float: return 0.0
	match piece:
		"span": return Aqueduct.span(seed_value,weathered,3,false,flat,coarse)
		"two_tier": return Aqueduct.two_tier(seed_value,weathered,3,false,flat,coarse)
		# isle_ruin's ">" (and "<", the same piece turned): the left pier
		# standing, the right fallen. Baked "gone", without its stump: the
		# stump is its own piece (stump_pier), seated on the land at the code
		# stump's foot (scripts/isle_kit.gd extend), not stood on the piece's
		# flat ground and extended down as a standing pier is.
		"broken": return Aqueduct.broken(seed_value,weathered,true,"gone",false,flat,coarse)
		# A run's later pieces (isle_ruin: piers 2 after a standing span, and
		# ">" with left=false after one): the right pier only, the left being
		# the previous piece's.
		"span_r": return Aqueduct.span(seed_value,weathered,2,false,flat,coarse)
		"two_tier_r": return Aqueduct.two_tier(seed_value,weathered,2,false,flat,coarse)
		"broken_r": return Aqueduct.broken(seed_value,weathered,false,"gone",false,flat,coarse)
		# The kit's own pieces (RuinKit.PIECES aqueduct_stump, aqueduct_end),
		# which have no coarse build: the far is the bake's cut of the near.
		"stump": return Aqueduct.stump(seed_value,weathered,flat)
		"head": return Aqueduct.head(seed_value,weathered,true,false,flat)
		"pier_ext": return pier_ext(seed_value,weathered)
		"stump_pier": return stump_pier(seed_value,weathered)
	# The wedge's gothic pieces (isle_ruin's arcade skin: RuinKit.piece, seated
	# on the land whole). The kit has no coarse build of them: the far is the
	# bake's cut of the near.
	if piece in GOTHIC or piece in SETS: return RuinKit.piece(piece,seed_value,weathered)
	# The gorge's spans (scripts/ruin_kit_span.gd, span_<piece>_<variant>):
	# no coarse build, the far is the bake's cut of the near.
	if piece in Span.PIECES: return Span.build(piece,seed_value,weathered)
	# The gorge's piers and abutments (lane gorge-piers): gorge_<piece>_<variant>.
	if piece in GorgePier.PIECES: return GorgePier.build(piece,seed_value,weathered)
	# lane gorge-arcade: the gorge's arcade (scripts/ruin_kit_gorge_arcade.gd),
	# no coarse build: the far is the bake's cut of the near.
	if piece in Arcade.PIECES: return Arcade.build(piece,seed_value,weathered)
	# --- lane gorge-wall: the gorge curtain wall (scripts/ruin_kit_gorge_wall.gd),
	# no coarse build, the far is the bake's cut of the near ---
	if piece in GorgeWall.PIECES: return GorgeWall.build(piece,seed_value,weathered)
	# lane cathedral-pieces: the ridge's cathedral (scripts/ruin_kit_cathedral.gd,
	# cath_<piece>_<variant>): no coarse build, the far is the bake's cut.
	if piece in Cath.PIECES: return Cath.build(piece,seed_value,weathered)
	push_error("isle kit export: no piece %s" % piece)
	return null

## The pier extension (scripts/isle_kit.gd `extensions`): a length of a
## pier's shaft, EXT tall, its top at y 0 and its foot at -EXT, coursed as
## the kit's piers are (ruin_kit_aqueduct.gd `_pier`), with its cutwaters the
## whole height on both faces. The baked pieces stand on flat ground (their
## piers' footings from -FOOTING); where the land under a pier falls away,
## extensions are stacked under it from the top of its footing down, so the
## cutwaters run on down from the piece's own to the land. No ivy (the code
## kit's grows from tops; a pier's shaft has none).
## A broken span's stump (Aqueduct.broken right "stump"): its fallen pier,
## snapped STUMP + 0.6 over its ground, on flat ground (foot at -FOOTING),
## cutwaters on it. Nothing else: the broken piece carries the rubble.
static func stump_pier(seed_value: int, weathered: float) -> Node3D:
	var flat := func(_x: float, _z: float) -> float: return 0.0
	var b: RuinKit.Build = Aqueduct._build(seed_value,weathered,"AqueductStumpPier",flat,false)
	var top: float = b.rng.randf_range(Aqueduct.STUMP.x,Aqueduct.STUMP.y)+0.6
	Aqueduct._pier(b,0.0,Aqueduct._pier_foot(b,0.0),Aqueduct.SPRING,0.0,Aqueduct.PIER,Aqueduct.CUTWATER.y+Aqueduct._sunk(b),top)
	return b.finish()

const EXT := 4.0
static func pier_ext(seed_value: int, weathered: float) -> Node3D:
	var b := RuinKit.Build.new(seed_value,weathered,"AqueductPierExt")
	b.settle = Aqueduct.SETTLE
	var size := Aqueduct.PIER
	var hx := size.x*0.5
	var hz := size.y*0.5
	var y := -EXT
	var k := 0
	while y < -0.05:
		var y1 := minf(0.0,y+b.rng.randf_range(0.46,0.62)*b.course)
		if -y1 < 0.25: y1 = 0.0
		var split := b.rng.randf_range(-0.25,0.25)
		var cuts: Array[float] = [-hz,split,hz]
		if k%2 == 0: cuts = [-hz,split-0.45*hz,split+0.45*hz,hz]
		for c in range(cuts.size()-1):
			var z0 := cuts[c]
			var z1 := cuts[c+1]
			var half := Vector3(hx-0.005,(y1-y)*0.5-0.005,(z1-z0)*0.5-0.005)
			b.solid(RuinKit._box(b,half),RuinKit._settle(b,Vector3(0.0,(y+y1)*0.5,(z0+z1)*0.5),0.35),RuinKit._stone(b,1.0 if k%2 == 0 else 0.96),true,true)
		y = y1
		k += 1
	var nose: float = Aqueduct.CUTWATER.x
	for s: float in [-1.0,1.0]:
		var cy := -EXT
		while cy < -0.05:
			var y1 := minf(0.0,cy+b.rng.randf_range(0.46,0.62)*b.course)
			if -y1 < 0.25: y1 = 0.0
			var planes: Array[Plane] = [Plane(Vector3(0.0,0.0,-s),-(hz-0.05)),Plane(Vector3.DOWN,-cy),Plane(Vector3.UP,y1)]
			for e: float in [-1.0,1.0]:
				var n := Vector3(e*nose,0.0,s*hx).normalized()
				planes.append(Plane(n,n.dot(Vector3(0.0,0.0,s*(hz+nose)))))
			b.solid(planes,RuinKit._settle(b,Vector3.ZERO,0.3),RuinKit._stone(b,0.98))
			cy = y1
	return b.finish()

func _ready() -> void:
	var piece := _arg("piece","span")
	var variant := _arg("variant","a")
	var seed_value := int(_arg("seed","11"))
	var weathered := float(_arg("weathered","0.6"))
	var id := id_of(piece,variant)
	var node := build(piece,seed_value,weathered)
	if node == null:
		get_tree().quit(1)
		return
	RuinKit.merge(node)
	var mesh_node := node.get_node("Mesh") as MeshInstance3D
	var mesh := mesh_node.mesh as ArrayMesh
	var stone: Array = mesh.get_meta("arrays",[])
	var growth: Array = mesh.get_meta("growth_arrays",[])
	# The pier extension's top is a joint inside the pier above it: the moss
	# the kit grows there stood out as flat cards round the pier.
	if piece == "pier_ext": growth = []
	if stone.is_empty():
		push_error("isle kit export: no stone arrays")
		get_tree().quit(1)
		return
	var src := OUT_SOURCE.path_join(id)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(src))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_MODELS))
	# The stone.
	var v: PackedVector3Array = stone[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = stone[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = stone[Mesh.ARRAY_COLOR]
	var idx: Variant = stone[Mesh.ARRAY_INDEX]
	if idx != null and (idx as PackedInt32Array).size() > 0:
		var flat_v := PackedVector3Array()
		var flat_n := PackedVector3Array()
		var flat_c := PackedColorArray()
		for i: int in idx:
			flat_v.append(v[i])
			flat_n.append(n[i])
			flat_c.append(c[i])
		v = flat_v
		n = flat_n
		c = flat_c
	var buf := PackedFloat32Array()
	buf.resize(v.size()*10)
	for i in range(v.size()):
		buf[i*3] = v[i].x
		buf[i*3+1] = v[i].y
		buf[i*3+2] = v[i].z
	var o := v.size()*3
	for i in range(n.size()):
		buf[o+i*3] = n[i].x
		buf[o+i*3+1] = n[i].y
		buf[o+i*3+2] = n[i].z
	o = v.size()*6
	for i in range(c.size()):
		buf[o+i*4] = c[i].r
		buf[o+i*4+1] = c[i].g
		buf[o+i*4+2] = c[i].b
		buf[o+i*4+3] = c[i].a
	var f := FileAccess.open(src.path_join("stone.bin"),FileAccess.WRITE)
	f.store_buffer(buf.to_byte_array())
	f.close()
	# The ivy, as cards.
	# (A piece with no growth, the pier extension, has no ivy files.)
	var near_ivy := IvyCards.make(growth,int(_arg("ivy-near",str(IVY_NEAR))),seed_value)
	var far_ivy := IvyCards.make(growth,int(_arg("ivy-far",str(IVY_FAR))),seed_value+1,false)
	if near_ivy.get_surface_count() > 0: ResourceSaver.save(near_ivy,OUT_MODELS.path_join(id+"_ivy.res"),ResourceSaver.FLAG_COMPRESS)
	if far_ivy.get_surface_count() > 0: ResourceSaver.save(far_ivy,OUT_MODELS.path_join(id+"_ivy_far.res"),ResourceSaver.FLAG_COMPRESS)
	# The hulls.
	var hulls: Array = []
	var body := node.get_node_or_null("Body")
	if body != null:
		for holder in body.get_children():
			var shape := (holder as CollisionShape3D).shape as ConvexPolygonShape3D
			if shape == null: continue
			var pts: Array = []
			for q: Vector3 in shape.points:
				var w := (holder as CollisionShape3D).transform*q
				pts.append([snappedf(w.x,0.001),snappedf(w.y,0.001),snappedf(w.z,0.001)])
			hulls.append(pts)
	var hf := FileAccess.open(OUT_MODELS.path_join(id+".hulls.json"),FileAccess.WRITE)
	hf.store_string(JSON.stringify({"hulls":hulls}))
	hf.close()
	# The code build's own counts, near and coarse, for the report.
	var coarse := build(piece,seed_value,weathered,true)
	RuinKit.merge(coarse)
	var cm := (coarse.get_node("Mesh") as MeshInstance3D).mesh as ArrayMesh
	var meta := {"id":id,"piece":piece,"seed":seed_value,"weathered":weathered,
		"stone_tris":v.size()/3,"code_near":{"stone":v.size()/3,"ivy":_tris(growth)},
		"code_coarse":{"stone":_tris(cm.get_meta("arrays",[])),"ivy":_tris(cm.get_meta("growth_arrays",[]))},
		"ivy_cards":{"near":_card_tris(near_ivy),"far":_card_tris(far_ivy)},
		"hulls":hulls.size()}
	var mf := FileAccess.open(src.path_join("meta.json"),FileAccess.WRITE)
	mf.store_string(JSON.stringify(meta,"  "))
	mf.close()
	print("ISLE_KIT_EXPORT ",JSON.stringify(meta))
	coarse.free()
	node.free()
	get_tree().quit(0)

static func _card_tris(mesh: ArrayMesh) -> int:
	return _tris(mesh.surface_get_arrays(0)) if mesh.get_surface_count() > 0 else 0

static func _tris(arr: Array) -> int:
	if arr.size() <= Mesh.ARRAY_INDEX: return 0
	if arr[Mesh.ARRAY_INDEX] != null and (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0: return (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size()/3
	if arr[Mesh.ARRAY_VERTEX] == null: return 0
	return (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()/3
