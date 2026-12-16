extends RefCounted
## The isle kit, baked (docs/design/isle-kit/spec-isle-kit-bake.md): the code
## ruin kit's pieces as Nahanni's isle_ruin builds them
## (scripts/endless/kinds/isle_ruin.gd), loaded as model files from
## assets/models/isle_kit/ the way the temple kit's are (scripts/temple_kit.gd).
##
## Each piece `<id>` (aqueduct_span_a ..., gothic_arch_a ...) is, in kit units (isle_ruin grows
## it by its GROW):
##   <id>.glb             the stone: meshes <id> (near) and <id>_far, UVs, no
##                        colour; drawn by shaders/ruin_stone_baked.gdshader
##                        with the maps below, in isle_ruin's stone (its fill
##                        and tint)
##   <id>_colour.png      the code stone's vertex colour, baked
##   <id>_normal.png      its faceted faces, baked (the piece's own frame)
##   <id>_ivy.res, <id>_ivy_far.res
##                        the ivy as leaf cards in the growth shader
##                        (tools/isle_kit/ivy_cards.gd), in isle_ruin's ivy
##   <id>.hulls.json      the code kit's hulls (collision)
##   <id>.bake.json       the counts
## Rebuild a piece with `python tools/isle_kit.py span --variant a --seed 11`.
##
##   var node := IsleKit.piece(&"aqueduct_span_a")   # Mesh, Ivy, Far, IvyFar
##   var hulls := IsleKit.hulls(&"aqueduct_span_a")  # Array of PackedVector3Array

const DIR := "res://assets/models/isle_kit/"
const SHADER := preload("res://shaders/ruin_stone_baked.gdshader")
const IsleRuin = preload("res://scripts/endless/kinds/isle_ruin.gd")
const RuinKit = preload("res://scripts/ruin_kit.gd")
const Aqueduct = preload("res://scripts/ruin_kit_aqueduct.gd")
const LaunchArgs = preload("res://scripts/launch_args.gd")

## Where a piece swaps to its far meshes (m from the camera): isle_ruin's
## NEAR, where its code chunks swap to the coarse build.
const FAR_AT := 220.0
## The cards' sky fill over a leaf's (the growth shader's card_fill, 1.9 for
## the code kit's cluster cards): the strand atlas's cards are open, fine
## leaves, not a clump passing the light round inside it, and at 1.9 they
## glowed lime in shade beside the code ivy.
const CARD_FILL := 1.0
## Its card_floor (0.4 the code kit's): the strand cards' brightest leaves
## stood out lime at 0.4; this narrows their light's spread.
const CARD_FLOOR := 0.6
## The far ivy's card_hold (0.3 near and the code kit's): its cards thin as
## they shrink instead of holding solid; at 0.3 they read as green blobs at
## 300 m, where the code kit's coarse ivy has all but faded.
const FAR_CARD_HOLD := 0.0
## The cards' leaves' tint in the sun's light (the growth shader's
## card_tint: direct light and the glow through): the strand atlas's open
## leaves came out brighter and yellower in sun than the code ivy's deep green
## (user, after task 1b), and a sunlit curtain still read lime after a first
## (0.52, 0.66, 0.74) (user, after task 2c); darker, the red cut most.
const CARD_TINT := Vector3(0.32, 0.4, 0.52)
## Their tint in the sky's fill (card_shade_tint): the sun's tint on the fill
## too darkened the shaded leaves past the code ivy's.
const CARD_SHADE_TINT := Vector3(1.0, 1.15, 1.15)
## Their own light above its mean (card_peak): a sunlit curtain's brightest
## leaves toned down.
const CARD_PEAK := 0.4
## All four can be tried at launch: --ivy-card-tint=r,g,b
## --ivy-card-shade=r,g,b --ivy-card-peak=x --ivy-card-floor=x.

static var _meshes := {}
static var _stone := {}
static var _ivy: ShaderMaterial
static var _ivy_far: ShaderMaterial
## Guards the caches and the loads (two threads loading the same mesh at
## once broke its RIDs). Never held across a material's duplicate: on a
## worker that waits on the main thread (the renderer's answer), and a
## main-thread caller (a yard script's IsleKit.piece) waiting on this lock
## meanwhile froze the game for good. A material made twice at once is
## made twice; the first stored is kept. isle_ruin warms them all on the
## main thread first (`warm`), so its worker only reads the caches.
static var _lock := Mutex.new()

## The piece's stone material: isle_ruin's stone (the kit's, with Nahanni's
## fill and tint) on the baked shader, with the piece's maps.
static func stone_material(id: StringName) -> ShaderMaterial:
	_lock.lock()
	var cached: ShaderMaterial = _stone.get(id)
	_lock.unlock()
	if cached != null: return cached
	_lock.lock()
	var colour: Texture2D = load(DIR+String(id)+"_colour.png")
	var normal: Texture2D = load(DIR+String(id)+"_normal.png")
	_lock.unlock()
	var kit: Dictionary = RuinKit.Build.materials()
	var m := (kit.stone as ShaderMaterial).duplicate() as ShaderMaterial
	m.shader = SHADER
	m.set_shader_parameter("fill",IsleRuin._arg("--isle-fill=",IsleRuin.FILL))
	m.set_shader_parameter("albedo",IsleRuin.TINT)
	m.set_shader_parameter("baked_colour",colour)
	m.set_shader_parameter("baked_normal",normal)
	_lock.lock()
	if not _stone.has(id): _stone[id] = m
	var out: ShaderMaterial = _stone[id]
	_lock.unlock()
	return out

## isle_ruin's ivy (the kit's growth, with Nahanni's fill), the strand
## cards' fill and floor; `far` the far meshes' copy, its cards thinning with
## distance.
static func ivy_material(far := false) -> ShaderMaterial:
	_lock.lock()
	var near_m := _ivy
	var far_m := _ivy_far
	_lock.unlock()
	if near_m == null:
		var kit: Dictionary = RuinKit.Build.materials()
		near_m = (kit.growth as ShaderMaterial).duplicate()
		near_m.set_shader_parameter("fill",IsleRuin._arg("--ivy-fill=",IsleRuin.IVY_FILL))
		near_m.set_shader_parameter("card_fill",CARD_FILL)
		near_m.set_shader_parameter("card_floor",IsleRuin._arg("--ivy-card-floor=",CARD_FLOOR))
		near_m.set_shader_parameter("card_tint",_vec_arg("--ivy-card-tint=",CARD_TINT))
		near_m.set_shader_parameter("card_shade_tint",_vec_arg("--ivy-card-shade=",CARD_SHADE_TINT))
		near_m.set_shader_parameter("card_peak",IsleRuin._arg("--ivy-card-peak=",CARD_PEAK))
		far_m = near_m.duplicate()
		far_m.set_shader_parameter("card_hold",FAR_CARD_HOLD)
		_lock.lock()
		if _ivy == null:
			_ivy = near_m
			_ivy_far = far_m
		near_m = _ivy
		far_m = _ivy_far
		_lock.unlock()
	return far_m if far else near_m

## A launch arg's x,y,z (the look's tuning), else `fallback`.
static func _vec_arg(key: String, fallback: Vector3) -> Vector3:
	for a: String in LaunchArgs.user_args():
		if a.begins_with(key):
			var p := a.trim_prefix(key).split(",")
			if p.size() == 3: return Vector3(float(p[0]),float(p[1]),float(p[2]))
	return fallback

## A piece's meshes: {near, far, ivy, ivy_far}, loaded once.
static func meshes(id: StringName) -> Dictionary:
	_lock.lock()
	if not _meshes.has(id): _meshes[id] = _load(id)
	var out: Dictionary = _meshes[id]
	_lock.unlock()
	return out

static func _load(id: StringName) -> Dictionary:
	var out := {}
	var scene: PackedScene = load(DIR+String(id)+".glb")
	if scene == null:
		push_error("isle_kit: no model for %s" % id)
		return out
	var root := scene.instantiate()
	for node in root.find_children("*","MeshInstance3D",true,false):
		var mi := node as MeshInstance3D
		out["far" if String(mi.name).ends_with("_far") else "near"] = mi.mesh
	root.free()
	for key: String in ["ivy","ivy_far"]:
		var path := DIR+String(id)+"_"+key+".res"
		if ResourceLoader.exists(path): out[key] = load(path)
	return out

## A piece as a Node3D in kit units: `Mesh` (the stone) and `Ivy` drawn
## within FAR_AT, `Far` and `IvyFar` past it.
static func piece(id: StringName) -> Node3D:
	var node := Node3D.new()
	node.name = String(id)
	node.set_meta("isle_kit",id)
	var m := meshes(id)
	var stone := stone_material(id)
	var ivy := ivy_material()
	var ivy_far := ivy_material(true)
	for part: Array in [["Mesh","near",stone,false],["Ivy","ivy",ivy,false],["Far","far",stone,true],["IvyFar","ivy_far",ivy_far,true]]:
		var mesh: Mesh = m.get(part[1])
		if mesh == null: continue
		var mi := MeshInstance3D.new()
		mi.name = part[0]
		mi.mesh = mesh
		mi.material_override = part[2]
		if part[3]: mi.visibility_range_begin = FAR_AT
		else: mi.visibility_range_end = FAR_AT
		# The ivy casts no shadow, as the code ivy's colour instance doesn't
		# (scripts/ruin_lod.gd; its shadow twins reach only 40 m).
		if part[2] == ivy or part[2] == ivy_far: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
	return node

## Piers on sloping ground. The code kit grows each pier down to the land
## (ruin_kit_aqueduct.gd `_pier_foot`: FOOTING under the lowest ground under
## it); the baked pieces were built on flat ground, their footings from
## -FOOTING. Where the land under a pier falls away, lengths of pier shaft
## (aqueduct_pier_ext_<a|b|c>, EXT tall, their top at their y 0, cutwaters
## the whole height: tools/isle_kit/export.gd `pier_ext`) are stacked under
## it from the top of its footing (EXT_TOP, where the piece's own cutwaters
## begin) down past its code foot; the last is buried. The piece's footing
## course stays as a band round the pier there. Where the land stands over
## the piece's footing, the pier is buried in it, as the code kit's is.
const EXT := 4.0
static var EXT_TOP: float = -Aqueduct.FOOTING+RuinKit.PLINTH_COURSE.x

## The extensions under a pier whose code foot (the piece's "feet" meta, its
## frame, kit units) is at `foot_y`: [{id, y (its top)}], top down; none
## while the piece's own footing reaches it.
static func extensions(foot_y: float, seed_value: int) -> Array:
	var out: Array = []
	if foot_y >= -Aqueduct.FOOTING-0.001: return out
	var y := EXT_TOP
	var i := 0
	while y > foot_y:
		out.append({"id":StringName("aqueduct_pier_ext_%s" % "abc"[absi(hash([seed_value,i]))%3]),"y":y})
		y -= EXT
		i += 1
	return out

## `node` (a baked piece, kit units) with its piers extended: each of `feet`
## (the code piece's foot per pier, its frame) gets its extensions as
## children. `broken` (a broken span, baked without its stump: tools/isle_kit/
## export.gd): its right foot (x > 0, the code stump's) gets the stump
## instead, aqueduct_stump_pier_<a|b|c>, seated with its footing on the land
## there (the code foot is FOOTING under the lowest ground under the pier),
## so it stands its own STUMP height out of the land or the water, as the
## code kit's does, not a column down from the piece's flat ground.
static func extend(node: Node3D, feet: Array, seed_value: int, broken := false) -> void:
	var k := 0
	for f: Vector3 in feet:
		if broken and f.x > 0.0:
			var stump := piece(StringName("aqueduct_stump_pier_%s" % "abc"[absi(hash([seed_value,"stump"]))%3]))
			stump.position = f+Vector3(0.0,Aqueduct.FOOTING,0.0)
			node.add_child(stump)
			k += 1
			continue
		for e: Dictionary in extensions(f.y,seed_value*31+k):
			var ext := piece(e.id)
			ext.position = Vector3(f.x,float(e.y),f.z)
			node.add_child(ext)
		k += 1

## The wedge's gothic pieces (isle_ruin's arcade skin, RuinKit.piece ids):
## baked as gothic_<id>_<variant> (tools/isle_kit/export.gd GOTHIC). The arch,
## placed four times on the wedge, has variants a/b/c, taken in turn (`nth`:
## how many arches the line placed before this one, so neighbours differ);
## the lancet wall, buttress, pier and fallen pier, placed once, only a.
## Seated whole as isle_ruin seats the code piece (no extensions).
## The set pieces (loop isle-sets, lane pieces-bake) baked with more than one
## variant, and how many; taken in turn by `nth` as the arch's are.
const VARIANTS := {"arch":3,"wall":3,"stairs":2,"vault":2,"floor":2}
static func gothic(id: String, nth: int) -> StringName:
	var v := "abc"[nth%int(VARIANTS.get(id,1))]
	return StringName("gothic_%s_%s" % [id,v])

static var _ids: Array = []
static var _warm_at := 0

## Every piece's meshes and materials made, a few at a time (`budget_usec`
## a call), on the main thread, before isle_ruin's worker builds: true when
## all are. Made on the worker, a material's duplicate waits on the main
## thread (the renderer's answer) and anything on main waiting on the worker
## or on a lock it holds froze the game (a yard script's IsleKit.piece, the
## quit while a site was building).
static func warm(budget_usec := 3000) -> bool:
	if _ids.is_empty():
		for f: String in DirAccess.get_files_at(DIR):
			# An exported build lists the .glb's .import (its remap) instead.
			var name := f.trim_suffix(".import")
			if name.ends_with(".glb"): _ids.append(StringName(name.get_basename()))
		if _ids.is_empty(): _ids.append(&"")
	var t0 := Time.get_ticks_usec()
	while _warm_at < _ids.size():
		var id: StringName = _ids[_warm_at]
		if id != &"":
			meshes(id)
			stone_material(id)
		_warm_at += 1
		if Time.get_ticks_usec()-t0 > budget_usec: break
	ivy_material()
	return _warm_at >= _ids.size()

## Whether a baked piece `id` is in the kit.
static func has(id: StringName) -> bool:
	return ResourceLoader.exists(DIR+String(id)+".glb")

static var _hulls := {}

## The piece's hulls (kit units), for its collision; read once.
static func hulls(id: StringName) -> Array:
	_lock.lock()
	var cached: Variant = _hulls.get(id)
	_lock.unlock()
	if cached != null: return cached
	var out: Array = []
	var f := FileAccess.open(DIR+String(id)+".hulls.json",FileAccess.READ)
	if f != null:
		var data: Dictionary = JSON.parse_string(f.get_as_text())
		for pts: Array in data.get("hulls",[]):
			var hull := PackedVector3Array()
			for q: Array in pts: hull.append(Vector3(float(q[0]),float(q[1]),float(q[2])))
			out.append(hull)
	_lock.lock()
	_hulls[id] = out
	_lock.unlock()
	return out

## The piece's hulls as convex shapes grown by `g` (m), for a placer that
## must keep them snug (a tilted or yawed span, whose hulls as boxes are
## fat): one CollisionShape3D each, under a body with the piece's turn and
## origin but no scale (physics takes no scale). Built fresh each call.
static func convex_shapes(id: StringName, g: float) -> Array[ConvexPolygonShape3D]:
	var out: Array[ConvexPolygonShape3D] = []
	for hull: PackedVector3Array in hulls(id):
		var shape := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for q in hull: pts.append(q*g)
		shape.points = pts
		out.append(shape)
	return out

## Every hull under `root` (baked pieces, each tagged by `piece` with meta
## "isle_kit", their extensions and stumps their children), in `root`'s
## frame, kit units.
static func hulls_under(root: Node3D) -> Array:
	var out: Array = []
	_collect(root,Transform3D.IDENTITY,out,true)
	return out

static func _collect(node: Node3D, xf: Transform3D, out: Array, is_root: bool) -> void:
	var here := xf if is_root else xf*node.transform
	if node.has_meta("isle_kit"):
		for hull: PackedVector3Array in hulls(node.get_meta("isle_kit")): out.append(here*hull)
	for c in node.get_children():
		if c is Node3D and not c is GeometryInstance3D: _collect(c,here,out,false)

## The piece's counts (<id>.bake.json).
static func counts(id: StringName) -> Dictionary:
	var f := FileAccess.open(DIR+String(id)+".bake.json",FileAccess.READ)
	if f == null: return {}
	return JSON.parse_string(f.get_as_text())
