extends "res://tools/harness/drive.gd"
## tools/map_survey.py's half in Godot: opens the main scene headless (pass the
## world's flags after --scene-args, e.g. --world=nahanni) and writes the land
## a survey map needs over a box, from the game's own generator:
##   <out>.bin  n*m float32 ground heights, n*m float32 water levels (river
##              or pond, NaN dry), then (n/ts)*(m/ts) uint16 tree counts a tree
##              cell (`--tree-cell` m: the real trees the woods stand, each
##              block built as the game builds it, natively when it can)
##   <out>.json the box, steps, sea, seed, world, the placed sites in play,
##              the falls (their sheets' middles), the ponds and the start
##
##   python tools/drive.py tools/harness/survey_dump.gd --timeout 1500 -- --box=-6400,-6400,6400,6400 --step=8 --tree-cell=16 --out=scratch/survey --scene-args --world=nahanni
const Field = preload("res://scripts/endless/land_field.gd")
const PlacedList = preload("res://scripts/endless/placed_list.gd")
const Plan = preload("res://scripts/endless/tree_plan.gd")

func drive() -> void:
	await open("studies/endless_flight.tscn")
	var f: RefCounted = study.field
	var box := str(arg("box","-6400,-6400,6400,6400")).split_floats(",")
	var step := arg_float("step",8.0)
	var tc := arg_float("tree-cell",16.0)
	var out := str(arg("out","scratch/survey"))
	var nx := int(round((box[2]-box[0])/step))
	var nz := int(round((box[3]-box[1])/step))
	var t0 := Time.get_ticks_msec()
	# Bands of rows on the workers, each its own field (as the woods' workers
	# make theirs): the ring's heights cost about a millisecond a sample.
	_bands = []
	var rows := 16
	for j0 in range(0,nz,rows): _bands.append({"j0":j0,"j1":mini(j0+rows,nz),"nx":nx,"box":box,"step":step,"seed":int(f.seed)})
	var gid := WorkerThreadPool.add_group_task(_band,_bands.size(),-1,true)
	while not WorkerThreadPool.is_group_task_completed(gid): await study.get_tree().process_frame
	WorkerThreadPool.wait_for_group_task_completion(gid)
	var h := PackedFloat32Array()
	var w := PackedFloat32Array()
	for b: Dictionary in _bands:
		h.append_array(b.h)
		w.append_array(b.w)
	say("heights %d x %d in %.1f s" % [nx,nz,(Time.get_ticks_msec()-t0)/1000.0])
	# The workers' fields stand the game's land: spot-check against its own.
	var worst := 0.0
	for k in 64:
		var i := (k*7919)%nx
		var j := (k*104729)%nz
		worst = maxf(worst,absf(h[j*nx+i]-float(f.height(box[0]+(i+0.5)*step,box[1]+(j+0.5)*step))))
	check(worst < 0.05,"worker fields match the game's land (worst %.3f m)" % worst)
	t0 = Time.get_ticks_msec()
	var tnx := int(round((box[2]-box[0])/tc))
	var tnz := int(round((box[3]-box[1])/tc))
	var counts := PackedInt32Array(); counts.resize(tnx*tnz)
	var total := _trees(f,box,tc,tnx,tnz,counts)
	say("trees %d in %.1f s" % [total,(Time.get_ticks_msec()-t0)/1000.0])
	var tbytes := PackedByteArray(); tbytes.resize(tnx*tnz*2)
	for k in counts.size(): tbytes.encode_u16(k*2,mini(counts[k],65535))
	var fb := FileAccess.open(out+".bin",FileAccess.WRITE)
	check(fb != null,"opened %s.bin" % out)
	if fb == null: return
	fb.store_buffer(h.to_byte_array())
	fb.store_buffer(w.to_byte_array())
	fb.store_buffer(tbytes)
	fb.close()
	var sites: Array = []
	for s: Dictionary in PlacedList.in_play(study.world):
		var at := PlacedList.spot(s)
		sites.append({"handle":s.handle,"kind":s.kind,"skin":s.skin,"x":at.x,"z":at.y,"clear":float((s.params as Dictionary).get("clear",0.0))})
	var ponds: Array = []
	for p: PackedFloat32Array in f.ponds_in(box[0],box[1],box[2],box[3]):
		ponds.append({"x":p[0],"z":p[1],"radius":p[2],"level":p[3]})
	var start: Vector2 = study.get("_start") if study.get("_start") is Vector2 else Vector2.ZERO
	var spawn: Variant = study.world.get("spawn") if study.world != null else null
	var meta := {"box":Array(box),"step":step,"nx":nx,"nz":nz,"tree_cell":tc,"tnx":tnx,"tnz":tnz,"sea":Field.SEA_Y,
		"seed":int(f.seed),"world":str(study.world.id) if study.world != null else "","sites":sites,"falls":_falls(),"ponds":ponds,
		"start":[start.x,start.y],"spawn":str(spawn),"trees":total,"tree_native":study.trees != null and study.trees.native != null}
	var fj := FileAccess.open(out+".json",FileAccess.WRITE)
	fj.store_string(JSON.stringify(meta,"",false))
	fj.close()
	say("wrote %s.bin/.json" % out)
	result("trees",total)
	result("sites",sites.size())

var _bands: Array = []

func _band(k: int) -> void:
	var b: Dictionary = _bands[k]
	var fl: RefCounted = Field.new(int(b.seed))
	var nx := int(b.nx)
	var box: PackedFloat64Array = b.box
	var step := float(b.step)
	var h := PackedFloat32Array()
	var w := PackedFloat32Array()
	for j in range(int(b.j0),int(b.j1)):
		var z := box[1]+(j+0.5)*step
		for i in nx:
			var x := box[0]+(i+0.5)*step
			h.append(fl.height(x,z))
			w.append(fl.river_y(x,z))
	b.h = h
	b.w = w

## The real trees over the box, counted a `tc` m cell: each woods block
## (LandTrees BLOCK) built as the game builds it.
func _trees(f: RefCounted, box: PackedFloat64Array, tc: float, tnx: int, tnz: int, counts: PackedInt32Array) -> int:
	var lt: Node = study.trees
	if lt == null or not bool(lt.enabled): return 0
	var bs: float = lt.BLOCK
	var plan: RefCounted = lt._plan_for()
	var nat: Object = lt.native
	var pad: float = plan.sample_pad()
	var total := 0
	var b0 := Vector2i(floori(box[0]/bs),floori(box[1]/bs))
	var b1 := Vector2i(floori((box[2]-0.01)/bs),floori((box[3]-0.01)/bs))
	for bz in range(b0.y,b1.y+1):
		for bx in range(b0.x,b1.x+1):
			var x0 := bx*bs
			var z0 := bz*bs
			var all := PackedFloat32Array()
			var impl: Object = f.native_impl_in(x0-pad,z0-pad,x0+bs+pad,z0+bs+pad) if nat != null else null
			if impl != null:
				var arches: PackedFloat64Array = plan.arches_flat(f,x0,z0,x0+bs,z0+bs)
				var ponds: Array = f.ponds_in(x0-pad,z0-pad,x0+bs+pad,z0+bs+pad)
				var got: Dictionary = nat.block(impl,Vector2i(bx,bz),arches,ponds,hash([lt.seed,bx,bz,"trees"]),false)
				all = got.all
			else:
				all = plan.area(f,x0,z0,bs)
			for q in range(0,all.size(),Plan.STRIDE):
				var i := floori((all[q]-box[0])/tc)
				var j := floori((all[q+2]-box[1])/tc)
				if i < 0 or j < 0 or i >= tnx or j >= tnz: continue
				counts[j*tnx+i] += 1
				total += 1
	return total

## The waterfalls the game dresses (PieceDress): each fall's meshes' middle.
func _falls() -> Array:
	var out: Array = []
	var seen := {}
	for n: Node in study.find_children("*","MeshInstance3D",true,false):
		var p := n.get_parent()
		var fall: Node = null
		while p != null and p != study:
			if "fall" in String(p.name).to_lower(): fall = p
			p = p.get_parent()
		if fall == null or seen.has(fall): continue
		seen[fall] = true
		var mi := n as MeshInstance3D
		var c := mi.global_transform*mi.get_aabb().get_center()
		out.append({"name":String(fall.name),"x":c.x,"y":c.y,"z":c.z})
	return out
