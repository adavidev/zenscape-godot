extends "res://tools/harness/drive.gd"
## The isle kit's yard (docs/design/isle-kit/spec-isle-kit-bake.md): a code
## piece of the ruin kit as Nahanni's isle_ruin builds it (full near, coarse
## past isle_ruin.NEAR, its LODs and its dressing) and the baked piece
## (scripts/isle_kit.gd) side by side on a flat of Nahanni, both grown by
## isle_ruin's GROW, the code one on the left (west), seen from the views
## below under the scene's light; each still also goes into a sheet.
##   python tools/drive.py tools/harness/isle_kit_compare.gd --rendered -- --id=aqueduct_span_a --tag=0700 --scene-args --world=nahanni --hour=7
## --id the baked piece (its code twin from its .bake.json: seed, weathered),
## --views=close,hang,skim,mid,air,far (default all), --out=DIR (captures/isle_kit),
## --tag a suffix for the files, --hold=N frames before each still (240).
## Views: close (the code piece's pier and arch from 7 m, then the baked
## one's from the same place), hang (the curtains down the pier's face
## beside the arch, 4 m off), skim (along the arcade from 3 m off its
## face, low, as a plane skims it), mid (both from 70 m), air (both from
## 130 m out and up), far (both from 320 m: the far meshes, the code coarse).
## Prints each piece's triangles (stone, ivy) near and far.
const Field = preload("res://scripts/endless/land_field.gd")
const IsleKit = preload("res://scripts/isle_kit.gd")
const IsleRuin = preload("res://scripts/endless/kinds/isle_ruin.gd")
const Export = preload("res://tools/isle_kit/export.gd")
const RuinKit = preload("res://scripts/ruin_kit.gd")
const RuinLod = preload("res://scripts/ruin_lod.gd")

## Between the two pieces' middles (m).
const APART := 30.0

var base := Vector3.ZERO
var pieces := {}
## The code piece's near box (kit units), for the close views of a piece
## that is not a span (stump, head): they aim at its middle, not a span's arch.
var aim := AABB()
## 1, the span views aim at the left pier; -1 the right (a *_r piece).
var side := 1.0

func drive() -> void:
	await open("studies/endless_flight.tscn")
	study.walk_ready = false
	if study.plane_figure != null: study.plane_figure.visible = false
	var id := StringName(str(arg("id","aqueduct_span_a")))
	var info := IsleKit.counts(id)
	if not check(not info.is_empty(),"baked piece %s" % id): return finish()
	base = _yard_flat()
	say("yard at %s" % base)
	var g := IsleRuin.GROW
	# The code piece, as isle_ruin builds a chunk.
	var piece := str(info.get("piece",str(id).trim_prefix("aqueduct_").rsplit("_",true,1)[0]))
	var code := Node3D.new()
	code.name = "CodePiece"
	var full := Export.build(piece,int(info.seed),float(info.weathered))
	RuinKit.merge(full)
	# A right-pier-only piece (*_r): the close views look at its right pier.
	if piece.ends_with("_r"): side = -1.0
	if not piece.trim_suffix("_r") in ["span","two_tier","broken"]: aim = (full.get_node("Mesh") as MeshInstance3D).mesh.get_aabb()
	_drop_body(full)
	RuinLod.add(full)
	full.name = "Near"
	var coarse := Export.build(piece,int(info.seed),float(info.weathered),true)
	RuinKit.merge(coarse)
	_drop_body(coarse)
	RuinLod.add(coarse)
	coarse.name = "Far"
	code.add_child(full)
	code.add_child(coarse)
	for gi: GeometryInstance3D in full.find_children("*","GeometryInstance3D",true,false):
		if gi.visibility_range_end <= 0.0 or gi.visibility_range_end > IsleKit.FAR_AT: gi.visibility_range_end = IsleKit.FAR_AT
	for gi: GeometryInstance3D in coarse.find_children("*","GeometryInstance3D",true,false):
		gi.visibility_range_begin = IsleKit.FAR_AT
	IsleRuin._dress(code)
	var baked := IsleKit.piece(id)
	baked.name = "BakedPiece"
	for node: Node3D in [code,baked]:
		node.scale = Vector3.ONE*g
		study.add_child(node)
	code.global_position = base+Vector3(-APART*0.5,0.0,0.0)
	baked.global_position = base+Vector3(APART*0.5,0.0,0.0)
	pieces = {"code":code,"baked":baked}
	var fh: RefCounted = study.field
	if aim.size != Vector3.ZERO:
		# A small piece (stump, head) seated on the land at its own spot, as
		# isle_ruin seats an arcade item: the yard's flat rolls a metre or two
		# over 30 m, enough to bury a stump in the grass.
		for node: Node3D in [code,baked]:
			node.global_position.y = float(fh.height(node.global_position.x,node.global_position.z))-0.3
	say("ground: code %.2f baked %.2f (yard %.2f)" % [float(fh.height(code.global_position.x,code.global_position.z)),float(fh.height(baked.global_position.x,baked.global_position.z)),base.y])
	var code_near: Dictionary = info.code_near
	var code_far: Dictionary = info.code_coarse
	var ivy: Dictionary = info.ivy_cards
	say("TRIS code near: stone %d ivy %d total %d | baked near: stone %d ivy %d total %d" % [code_near.stone,code_near.ivy,int(code_near.stone)+int(code_near.ivy),info.near_tris,ivy.near,int(info.near_tris)+int(ivy.near)])
	say("TRIS code far (coarse): stone %d ivy %d total %d | baked far: stone %d ivy %d total %d" % [code_far.stone,code_far.ivy,int(code_far.stone)+int(code_far.ivy),info.far_tris,ivy.far,int(info.far_tris)+int(ivy.far)])
	result("tris",{"code_near":code_near,"code_far":code_far,"baked_near":{"stone":info.near_tris,"ivy":ivy.near},"baked_far":{"stone":info.far_tris,"ivy":ivy.far}})
	var out := str(arg("out","captures/isle_kit"))
	var tag := str(arg("tag",""))
	var shots: Array = []
	for v: String in str(arg("views","close,hang,skim,mid,air,far")).split(","):
		for eye: Array in _eyes(v):
			_point(eye[0],eye[1])
			await _hold_view(arg_int("hold",240))
			var path := "%s/%s_%s%s%s.png" % [out,str(id),v,str(eye[2]),("_"+tag) if tag != "" else ""]
			await shot(path,false,Vector2i(1440,900))
			shots.append(path)
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		make_sheet(shots,"%s/%s_sheet%s.png" % [out,str(id),("_"+tag) if tag != "" else ""],2,720)
	finish()

## [eye, look, label] for view `v` (world).
func _eyes(v: String) -> Array:
	var h := 21.0*0.5
	var cl: Vector3 = (pieces.code as Node3D).global_position
	var bl: Vector3 = (pieces.baked as Node3D).global_position
	var mid := base+Vector3(0.0,h,0.0)
	if aim.size != Vector3.ZERO and v in ["close","hang","skim"]:
		# Around the piece's own box: its middle c, its reach r (m).
		var g := IsleRuin.GROW
		var c := aim.get_center()*g
		var r := maxf(aim.size.x,maxf(aim.size.y,aim.size.z))*g*0.5
		var out: Array = []
		for k: Array in [["_code",cl],["_baked",bl]]:
			var p: Vector3 = k[1]+c
			match v:
				"close": out.append([p+Vector3(-0.9*r,0.1*r,1.6*r),p,k[0]])
				"hang": out.append([p+Vector3(-0.4*r,0.5*r,1.1*r),p+Vector3(0.0,0.2*r,0.0),k[0]])
				"skim": out.append([p+Vector3(-2.2*r,0.6*r,0.9*r),p+Vector3(0.6*r,0.0,0.0),k[0]])
		return out
	match v:
		"close":
			# From the front, 7 m off, at a pier's foot, up at the arch's spring.
			var out: Array = []
			for k: Array in [["_code",cl],["_baked",bl]]:
				var p: Vector3 = k[1]
				out.append([p+Vector3(-6.5*side,3.0,7.0),p+Vector3(-4.0*side,7.0,0.0),k[0]])
			return out
		"hang":
			# The curtains down the pier's face beside the arch, 4 m off.
			var out: Array = []
			for k: Array in [["_code",cl],["_baked",bl]]:
				var p: Vector3 = k[1]
				out.append([p+Vector3(-4.5*side,4.5,4.0),p+Vector3(-1.0*side,6.5,0.0),k[0]])
			return out
		"skim":
			var out: Array = []
			for k: Array in [["_code",cl],["_baked",bl]]:
				var p: Vector3 = k[1]
				out.append([p+Vector3(-14.0,12.0,4.0),p+Vector3(6.0,11.0,1.5),k[0]])
			return out
		"mid": return [[mid+Vector3(0.0,0.0,70.0),mid,""]]
		"air": return [[mid+Vector3(0.0,95.0,95.0),mid,""]]
		"far": return [[mid+Vector3(0.0,110.0,300.0),mid,""]]
	return []

func _point(eye: Vector3, look: Vector3) -> void:
	var cam: Camera3D = study.camera
	eye.y = maxf(eye.y,maxf(float(study.field.height(eye.x,eye.z))+2.5,Field.SEA_Y+1.5))
	cam.global_position = eye
	cam.look_at(look,Vector3.UP)

## The yard: open water near the start (a lake or the sea, no grass or trees
## in the way, flat as the code piece's own ground), the piers standing in it
## as the lake aqueduct's do; else the flattest land. Within 4 km.
func _yard_flat() -> Vector3:
	var field: RefCounted = study.field
	var start: Vector3 = study.camera.global_position
	var best := Vector3(start.x,0.0,start.z)
	var best_score := INF
	for i in range(-40,41):
		for j in range(-40,41):
			var x := start.x+i*100.0
			var z := start.z+j*100.0
			var lo := INF
			var hi := -INF
			for dx: float in [-60.0,-30.0,0.0,30.0,60.0]:
				for dz: float in [-40.0,0.0,40.0]:
					var y := float(field.height(x+dx,z+dz))
					lo = minf(lo,y)
					hi = maxf(hi,y)
			var wet := hi < Field.SEA_Y-1.5
			var score := (0.0 if wet else 1000.0+hi-lo)+Vector2(i,j).length()*0.01
			if score < best_score:
				best_score = score
				best = Vector3(x,Field.SEA_Y-1.0 if wet else lo-0.3,z)
	say("yard %s (score %.2f)" % ["in water" if best_score < 1000.0 else "on land",best_score])
	return best

func _drop_body(node: Node) -> void:
	var body := node.get_node_or_null("Body")
	if body != null:
		node.remove_child(body)
		body.free()

func _hold_view(n: int) -> void:
	var cam: Camera3D = study.camera
	for i in n:
		var eye := cam.global_position
		var fwd := -cam.global_basis.z
		study.land.step(eye)
		study.arches.step(eye)
		if study.grass != null: study.grass.step(eye,fwd)
		if study.trees != null: study.trees.step(eye,eye)
		if study.look != null: study.look.step(1.0/60.0,eye,fwd,cam)
		if study.react == null: study.sea.position = Vector3(snappedf(eye.x,64.0),Field.SEA_Y,snappedf(eye.z,64.0))
		await frames(1)
