extends Node3D
## Kind `megalith`: a megalithic ruin, Stonehenge's language grown to the
## plane's scale (giant sarsens, trilithons, lintelled rings and runs), in the
## ruin kit's weathered stone with its moss and ivy, in the world's ruin tone
## (the profile's "ruin_tone" layer; LandArches TONES, --ruin-tone=).
## Layouts and the build: megalith_lay.gd. Skins: ring, row, gate (its header).
##
## Built on a worker when placed_sites.gd brings it in (one at a time: the
## kit's builds share its statics), each stone seated on the land under it as
## the land stands when it is built (read from a LandField of its own, never
## from heights in the list), so a change to the land re-seats it. The flight's
## solid (meta `solid`, placed_sites.gd) is sampled from the very planes the
## stones were cut by; the kit's hulls are its colliders (layer 1).
##
## Params (besides the reader's y, lift, reach, clear, clears): the skin's
## sizes (megalith_lay.gd `_ring`, `_row`, `_gate`), seed, weathered (0.6, the
## Aqueduct Island's), coarse (the growth's leaf scale, 2.2), ivy_gain (2.0),
## hangs (the odds a lintel has ivy hanging from it, 0.8), mossed (true: the
## gothic set pieces' moss down the faces too).

const Lay = preload("res://scripts/endless/kinds/megalith_lay.gd")
const RuinKit = preload("res://scripts/ruin_kit.gd")
const BoxSolid = preload("res://scripts/endless/box_solid.gd")
const LandArches = preload("res://scripts/endless/land_arches.gd")
const LandField = preload("res://scripts/endless/land_field.gd")
const GothicGrowth = preload("res://scripts/gothic_growth.gd")

## One site builds at a time, across every megalith.
static var _busy := false

var _site := {}
var _task := -1
var _made := {}
var _quit := false
## The last build's numbers: {ms, pieces, stones, boxes, tris}.
var stats := {}

static func build(site: Dictionary) -> Node3D:
	var node: Node3D = (load("res://scripts/endless/kinds/megalith.gd") as GDScript).new()
	node.name = "Megalith"
	var keep := {}
	for k in ["handle","skin","params","xform"]: keep[k] = site.get(k)
	keep["seed"] = int((site.field as RefCounted).get("seed")) if site.get("field") != null else 1
	node._site = keep
	# The kit's shared materials made here, on the main thread, before any worker.
	RuinKit.materials()
	return node

func _process(_delta: float) -> void:
	if _task < 0 and not _made.is_empty():
		_commit()
		return
	if _task < 0:
		if _busy or has_meta("solid"): return
		_busy = true
		if "--megalith-log" in preload("res://scripts/launch_args.gd").user_args(): print("megalith %s: building" % _site.handle)
		_task = WorkerThreadPool.add_task(_make,false,"Megalith")
		return
	if not WorkerThreadPool.is_task_completed(_task): return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_busy = false
	_commit()

## On a worker: the layout, the land under it, the pieces and the solid.
func _make() -> void:
	var began := Time.get_ticks_usec()
	var p: Dictionary = _site.params
	var xf: Transform3D = _site.xform
	var seed_value := int(p.get("seed",absi(hash(str(_site.handle)))%100000))
	var lay := Lay.plan(str(_site.skin),p,seed_value)
	var field := LandField.new(int(_site.seed))
	var oy := xf.origin.y
	var height := func(x: float, z: float) -> float:
		var w := xf*Vector3(x,0.0,z)
		return float(field.height(w.x,w.z))-oy
	var t_field := Time.get_ticks_usec()
	Lay.seat(lay.stones,height)
	var t_seat := Time.get_ticks_usec()
	if _quit: return
	# The pieces' frame: under the lowest foot, so every top stands over it.
	var y0 := INF
	for s: Dictionary in lay.stones:
		if s.has("low"): y0 = minf(y0,float(s.low))
		if s.has("y"): y0 = minf(y0,float(s.y))
	y0 -= 1.0
	# The ground in that frame for the growth (a grid read once, bilinear).
	var reach := float(lay.reach)
	var n := int(ceil(reach*2.0/Lay.GRID))+1
	var grid := PackedFloat32Array()
	grid.resize(n*n)
	for j in range(n):
		for i in range(n):
			grid[j*n+i] = float(height.call(-reach+i*Lay.GRID,-reach+j*Lay.GRID))-y0
	var ground := func(x: float, z: float) -> float:
		var fx := clampf((x+reach)/Lay.GRID,0.0,n-1.001)
		var fz := clampf((z+reach)/Lay.GRID,0.0,n-1.001)
		var i := int(fx)
		var j := int(fz)
		var u := fx-i
		var v := fz-j
		return lerpf(lerpf(grid[j*n+i],grid[j*n+i+1],u),lerpf(grid[(j+1)*n+i],grid[(j+1)*n+i+1],u),v)
	var t_grid := Time.get_ticks_usec()
	var pieces: Array = []
	var blocks: Array = []
	var weathered := float(p.get("weathered",0.6))
	for g in range(int(lay.pieces)):
		if _quit: break
		var node := Lay.build_piece(lay.stones,g,seed_value,weathered,p,ground,y0,blocks)
		if node != null: pieces.append(node)
	var t_pieces := Time.get_ticks_usec()
	var boxes := Lay.solid_boxes(blocks,y0)
	var t_boxes := Time.get_ticks_usec()
	var far := 0.0
	for box: AABB in boxes:
		far = maxf(far,maxf(maxf(absf(box.position.x),absf(box.end.x)),maxf(absf(box.position.z),absf(box.end.z))))
	_made = {"pieces":pieces,"y0":y0,"solid":{"g":BoxSolid.build(boxes),"reach":far+2.0},
		"stats":{"ms":(Time.get_ticks_usec()-began)/1000.0,"pieces":pieces.size(),"stones":lay.stones.size(),"boxes":boxes.size(),
			"field_ms":(t_field-began)/1000.0,"seat_ms":(t_seat-t_field)/1000.0,"grid_ms":(t_grid-t_seat)/1000.0,
			"pieces_ms":(t_pieces-t_grid)/1000.0,"boxes_ms":(t_boxes-t_pieces)/1000.0}}

## On the main thread, a piece a frame: the pieces in the tree, the tone on
## their stone; with the last, the solid.
var _holder: Node3D
func _commit() -> void:
	if _made.is_empty(): return
	var began := Time.get_ticks_usec()
	if _holder == null:
		_holder = Node3D.new()
		_holder.name = "Stones"
		_holder.position.y = float(_made.y0)
		add_child(_holder)
		stats = _made.stats
		stats.tris = 0
		stats.growth_tris = 0
		stats.commit_ms = 0.0
	var stone := _stone_look(bool((_site.params as Dictionary).get("mossed",true)) and not "--megalith-bare" in preload("res://scripts/launch_args.gd").user_args())
	var pieces: Array = _made.pieces
	if not pieces.is_empty():
		var piece: Node3D = pieces.pop_back()
		for mi in piece.find_children("*","MeshInstance3D",true,false):
			var m := (mi as MeshInstance3D).mesh
			if m == null: continue
			for i in m.get_surface_count():
				if m.surface_get_material(i) == RuinKit.materials().stone:
					stats.tris += m.surface_get_array_len(i)/3
					(mi as MeshInstance3D).set_surface_override_material(i,stone)
				else: stats.growth_tris += m.surface_get_array_len(i)/3
		_holder.add_child(piece)
	var took := (Time.get_ticks_usec()-began)/1000.0
	stats.commit_ms = maxf(float(stats.commit_ms),took)
	if not pieces.is_empty(): return
	set_process(false)
	set_meta("solid",_made.solid)
	set_meta("megalith_stats",stats)
	_made = {}
	if "--megalith-log" in preload("res://scripts/launch_args.gd").user_args():
		print("megalith %s: %s" % [_site.handle,str(stats)])

## The kit's stone lifted to the world's ruin tone at this site (as LandArches
## `_sunlit` lifts the land's ruins), one material a tone, shared.
static var _looks := {}
## The painted moss (`mossed`): how much, how high its ground band climbs,
## how far its tongues run down, its colours (sRGB).
const MOSS := {"moss":0.7,"moss_low":12.0,"moss_tongue":0.52,
	"moss_olive":Color("34401f"),"moss_grey":Color("3e443a"),"moss_ochre":Color("4f5328"),
	"moss_rust":Color("3a3424"),"moss_deep":Color("161c10")}
func _stone_look(mossed: bool) -> Material:
	var at: Vector3 = (_site.xform as Transform3D).origin
	var tone := LandArches.tone_name(at)
	var tile := float((_site.params as Dictionary).get("tile",0.0))
	var key := tone+("/moss" if mossed else "")+"/%.1f" % tile
	if not _looks.has(key):
		var lift: Color = LandArches.TONES[tone]
		if mossed:
			# The gothic pieces' painted moss (shaders/stone_moss.gdshaderinc:
			# thick on tops, tongues down the faces, a band from the ground),
			# in a valley's greens rather than the amberlands' dry olive.
			var s := GothicGrowth.stone().duplicate() as ShaderMaterial
			s.set_shader_parameter("albedo",lift)
			s.set_shader_parameter("stone_lift",1.0)
			s.set_shader_parameter("shade_lift",GothicGrowth.SHADE_LIFT)
			s.set_shader_parameter("fill",3.6)
			s.set_shader_parameter("rim",0.1)
			s.set_shader_parameter("stone_tile",tile)
			for k: String in MOSS: s.set_shader_parameter(k,MOSS[k])
			_looks[key] = s
		else:
			var plain := (RuinKit.materials().stone as ShaderMaterial).duplicate() as ShaderMaterial
			plain.set_shader_parameter("albedo",lift)
			plain.set_shader_parameter("fill",3.6)
			plain.set_shader_parameter("rim",0.1)
			# One block each, not coursed masonry: the cut-stone tile off (params.tile 1 on).
			plain.set_shader_parameter("stone_tile",tile)
			_looks[key] = plain
	return _looks[key]

func _exit_tree() -> void:
	_quit = true
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_busy = false
	if not _made.is_empty():
		for piece: Node in _made.pieces: piece.free()
		_made = {}
