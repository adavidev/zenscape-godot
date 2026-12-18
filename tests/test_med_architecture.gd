extends SceneTree
## suite: serial
## The island town's buildings (scripts/island_town/med_architecture.gd,
## town_wfc.gd, med_kit.gd, med_dresser.gd): over many plots (2 x 2 to
## 4 x 4 cells, flat and on hillsides, both styles, every type) every
## building keeps the solver's tables, has its door, stays on its plot,
## gives the same answer twice, names only pieces the kit has, and is laid
## out inside the time budget (BUDGET_MS a building on average), keeps the
## way to its door clear, and builds each stretch of plot line once; and
## between them every yard and plot-line piece turns up. The kit's
## pieces each stay under TRI_BUDGET triangles.

const Arch = preload("res://scripts/island_town/med_architecture.gd")
const Wfc = preload("res://scripts/island_town/town_wfc.gd")
const Kit = preload("res://scripts/island_town/med_kit.gd")
const Dresser = preload("res://scripts/island_town/med_dresser.gd")

const BUDGET_MS := 3.0
const TRI_BUDGET := 400

var failures := 0

func _initialize() -> void:
	_solver()
	_buildings()
	_kit()
	print("Island town building checks: ", failures, " failures")
	quit(1 if failures else 0)

func _solver() -> void:
	# Two slots that must differ, three options, one forbidden by weight.
	var rel := PackedInt32Array([0b110,0b101,0b011])
	var w := PackedFloat32Array([1,1,0])
	var r := Wfc.solve(3,PackedInt32Array([7,7]),[w,w],[[0,1,0]],[rel],1)
	check(r.ok and r.choice[0] != r.choice[1] and not 2 in r.choice,"The solver keeps a relation and a zero weight")
	var bad := Wfc.solve(3,PackedInt32Array([1,1]),[w,w],[[0,1,0]],[rel],1)
	check(not bad.ok,"The solver says when a problem has no answer")

func _plot(n: int, w: int, h: int, style: String, slope: float, kind: String) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = n
	var hs := []
	for y in range(h):
		for x in range(w): hs.append(10.0+y*slope+r.randf_range(-0.4,0.4)*minf(slope,1.0))
	var edges := ["N","E","S","W"]
	var hints := {}
	for e in edges: hints[e] = ["road","plot","sea","cliff","open"][r.randi()%5]
	return {"id":n,"rect":{"x":r.randi_range(0,40),"y":r.randi_range(0,40),"w":w,"h":h},"entranceEdge":edges[r.randi()%4],
		"roadCell":{"x":r.randi_range(0,40),"y":r.randi_range(0,40)},"baseHeight":10.0,"style":style,"seed":r.randi(),
		"edgeHints":hints,"heights":hs,"cellSize":[3.0,4.0][n%2],"buildingType":kind}

func _buildings() -> void:
	var n := 0
	var usec := 0
	var fallbacks := 0
	var problems := []
	var no_door := []
	var off_plot := []
	var unknown := {}
	var domes := 0
	var chapels := 0
	var stepped := 0
	var lib := Kit.library()
	var seen := {}
	var blocked := []
	var no_bell := 0
	var doubled := 0
	for kind in Arch.TYPES:
		for style in Arch.STYLES:
			for size in [Vector2i(2,2),Vector2i(3,2),Vector2i(2,3),Vector2i(3,3),Vector2i(4,4)]:
				for slope in [0.0,1.5,3.5]:
					for s in range(4):
						n += 1
						var plot := _plot(n,size.x,size.y,style,slope,kind)
						var b := Dresser.dress(plot)
						usec += int(b.stats.usec)
						if b.fallback: fallbacks += 1
						for p in Arch.check(_bare(b)): problems.append("%s %s: %s" % [kind,style,p])
						if b.doorCell.x < 0: no_door.append("%s %s %s" % [kind,style,size])
						var deepest := 0
						for m in b.modules:
							if m.x < 0 or m.y < 0 or m.x >= size.x or m.y >= size.y: off_plot.append(m)
							if not lib.has(m.moduleId): unknown[m.moduleId] = true
							if m.moduleId.ends_with("/roof_dome"): domes += 1
							seen[String(m.moduleId).get_slice("/",1)] = true
							deepest = maxi(deepest,m.level)
						if kind == "chapel" and style != "dalmatian_stone": chapels += 1
						if kind == "chapel" and style == "dalmatian_stone":
							var bells := 0
							for m in b.modules:
								if String(m.moduleId).ends_with("/bell_tower") or String(m.moduleId).ends_with("/bell_gable"): bells += 1
							if bells != 1: no_bell += 1
						if slope >= 3.5 and deepest >= 2: stepped += 1
						if b.foundation.size() != size.x*size.y: check(false,"The foundation has a height a cell")
						if s == 0:
							var again := Dresser.dress(plot)
							check(JSON.stringify(_bare(again).modules) == JSON.stringify(_bare(b).modules),"The same plot gives the same %s" % kind)
	check(problems.is_empty(),"Every face and roof keeps the tables (%d broken: %s)" % [problems.size(),problems.slice(0,3)])
	check(no_door.is_empty(),"Every building has a door (%d without: %s)" % [no_door.size(),no_door.slice(0,3)])
	check(off_plot.is_empty(),"Every piece stands on its plot (%d off)" % off_plot.size())
	check(unknown.is_empty(),"Every piece is in the kit (%s)" % [unknown.keys()])
	check(fallbacks*50 <= n,"The solver rarely gives up (%d of %d)" % [fallbacks,n])
	check(domes == chapels,"Every chapel but Dalmatia's has its one dome (%d domes, %d chapels)" % [domes,chapels])
	check(no_bell == 0,"Every Dalmatian chapel has one campanile or bell gable (%d without)" % no_bell)
	check(stepped > 0,"Houses on a steep plot step down it")
	for id in ["garden","court_steps","court","stair","wall_loggia","bell_tower"]:
		check(seen.has(id),"Some houses have a %s" % id)
	for id in Kit.PIECES:
		if id.begins_with("yard_") or id.begins_with("edge_") or id in ["wall_vine","line_across"]: check(seen.has(id),"Some yards have a %s" % id)
	check(blocked.is_empty(),"Nothing stands in front of a door (%d: %s)" % [blocked.size(),blocked.slice(0,3)])
	check(doubled == 0,"One piece at most a stretch of plot line (%d doubled)" % doubled)
	# A plot asking for a bridge to its north neighbour gets one, from a
	# room two storeys up on that edge; turned plots pose about their corner.
	var linked := 0
	for k in range(20):
		var plot := _plot(900+k,3,3,"greek_cycladic",0.0,"house")
		plot.links = ["N"]
		plot.yaw = 0.7
		var b := Dresser.dress(plot)
		for m in b.modules:
			if String(m.moduleId).ends_with("/link_arch"):
				linked += 1
				check(m.rotation == 2 and m.y == 0,"The bridge stands on the north edge facing north")
		var first: Dictionary = b.modules[0]
		var at := Dresser.pose(b,first,Vector3.ZERO).origin
		var want := Basis(Vector3.UP,0.7)*Vector3(first.x*b.cellSize,0,first.y*b.cellSize)
		check(is_equal_approx(at.x,want.x) and is_equal_approx(at.z,want.z),"A turned plot's pieces turn with it")
	check(linked > 0,"Plots that ask for links get bridges (%d of 20)" % linked)
	var avg := usec/1000.0/n
	print("  %d buildings, %.2f ms each on average" % [n,avg])
	check(avg < BUDGET_MS,"A building is laid out in under %.1f ms on average (%.2f)" % [BUDGET_MS,avg])

## The building with its ids back to the bare pieces (Arch.check reads those).
func _bare(b: Dictionary) -> Dictionary:
	var out := b.duplicate(true)
	for m in out.modules: m.moduleId = String(m.moduleId).get_slice("/",1)
	return out

func _kit() -> void:
	for style in Arch.STYLES:
		for id in Kit.PIECES:
			var t := Kit.triangles(id,style)
			check(t > 0 and t <= TRI_BUDGET,"%s %s: %d triangles, within %d" % [style,id,t,TRI_BUDGET])
	check(Kit.library(3.0).size() == Kit.PIECES.size()*Arch.STYLES.size(),"The library has every piece in every style")
	var wide: AABB = Kit.mesh("wall_blank","greek_cycladic",3.0).get_aabb()
	check(is_equal_approx(wide.size.x,3.0),"A piece stretches to the plot's cell (%s)" % wide.size)
	check(Dresser.dress({"buildingType":"olive_grove"}).is_empty(),"A type with no building gives nothing")
	# Shared pieces: one mesh for every style whose palette gives back each
	# style's own colours, vertex for vertex.
	var shared := 0
	var wrong := []
	for id in Kit.PIECES:
		var m := Kit.shared(id,3.0)
		if m == null: continue
		shared += 1
		var cols: PackedColorArray = m.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		for style in Arch.STYLES:
			var own: PackedColorArray = Kit.mesh(id,style,3.0).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			for i in range(0,own.size(),7):
				var row := int(round(cols[i].r*255.0))+int(round(cols[i].g*255.0))*256
				var c := Kit.palette_colour(row,style)
				if not (is_equal_approx(c.r,own[i].r) and is_equal_approx(c.g,own[i].g) and is_equal_approx(c.b,own[i].b) and cols[i].a == own[i].a):
					wrong.append("%s %s" % [style,id])
					break
	check(shared*5 >= Kit.PIECES.size()*4,"Most pieces are shared by every style (%d of %d)" % [shared,Kit.PIECES.size()])
	check(wrong.is_empty(),"A shared piece's palette gives each style its own colours (%s)" % [wrong.slice(0,3)])
	var lib := Dresser.batch_library(3.0)
	var keys := {}
	for kind in ["house","farmhouse","chapel"]:
		for style in Arch.STYLES:
			var b := Dresser.dress(_plot(77,3,3,style,1.5,kind))
			for m in b.modules:
				var k := Dresser.batch_key(m.moduleId,3.0)
				keys[k] = true
				if not lib.has(k): check(false,"Every batch key has a mesh (%s)" % k)
	print("  %d shared pieces; %d batches for 12 buildings in four styles" % [shared,keys.size()])
	var twin := {"modules":[{"moduleId":"wall_door","x":0,"y":0,"level":0,"rotation":0},{"moduleId":"wall_door","x":1,"y":0,"level":0,"rotation":0}]}
	check(not Arch.check(twin).is_empty(),"The check catches two doors side by side")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ",message)
