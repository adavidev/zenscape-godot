extends RefCounted
## The erupting ruins' collision boxes for isle-kit pieces (scripts/isle_kit.gd),
## in kit units and the piece's frame, as TempleKit.boxes gives the temple
## kit's. The kit's hulls are many small convex pieces (a cathedral bay some
## 280, a tower stage 450-740): as boxes each they made a BoxSolid and a body
## of hundreds of shapes a piece. Here each hull's box is laid into a grid of
## R kit-unit cells (a cell is in when the box holds its middle; a box too thin
## to hold one takes its nearest cell, so nothing is lost), and the cells are
## joined into as few boxes as runs allow (x, then z, then y). Stone is within
## R/2 of its hulls' boxes either way (0.4 m at 1.6x).
##
## Made once per piece for every piece in the kit on worker threads at the
## first `ready` call (a second or two); `ready` is true once all are.

const IsleKit = preload("res://scripts/isle_kit.gd")

const R := 0.5

static var _boxes := {}
static var _ids: Array = []
static var _task := -1
static var _done := false
static var _lock := Mutex.new()

## Starts the work the first time; true once every piece's boxes are made.
static func ready() -> bool:
	if _done: return true
	if _task < 0:
		for f: String in DirAccess.get_files_at(IsleKit.DIR):
			var name := f.trim_suffix(".import")
			if name.ends_with(".glb"): _ids.append(StringName(name.get_basename()))
		if _ids.is_empty():
			_done = true
			return true
		_task = WorkerThreadPool.add_group_task(_make,_ids.size(),-1,false,"isle boxes")
		return false
	if not WorkerThreadPool.is_group_task_completed(_task): return false
	WorkerThreadPool.wait_for_group_task_completion(_task)
	_done = true
	return true

static func _make(i: int) -> void:
	var id: StringName = _ids[i]
	var out := reduce(IsleKit.hulls(id))
	_lock.lock()
	_boxes[id] = out
	_lock.unlock()

## The piece's boxes (kit units, its frame); made now if `ready` hasn't yet.
static func boxes(id: StringName) -> Array[AABB]:
	_lock.lock()
	var got: Variant = _boxes.get(id)
	_lock.unlock()
	if got != null: return got
	if not IsleKit.has(id): push_error("isle_boxes: no piece %s" % id)
	var out := reduce(IsleKit.hulls(id))
	_lock.lock()
	_boxes[id] = out
	_lock.unlock()
	return out

## `hulls` (Arrays of points) as few boxes on the R grid.
static func reduce(hulls: Array) -> Array[AABB]:
	var out: Array[AABB] = []
	var bs: Array[AABB] = []
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for h: PackedVector3Array in hulls:
		if h.is_empty(): continue
		var a := AABB(h[0],Vector3.ZERO)
		for q in h: a = a.expand(q)
		bs.append(a)
		lo = lo.min(a.position)
		hi = hi.max(a.end)
	if bs.is_empty(): return out
	var nx := ceili((hi.x-lo.x)/R)+1
	var ny := ceili((hi.y-lo.y)/R)+1
	var nz := ceili((hi.z-lo.z)/R)+1
	var g := PackedByteArray()
	g.resize(nx*ny*nz)
	var n := Vector3i(nx,ny,nz)
	for a in bs:
		var f0 := (a.position-lo)/R-Vector3.ONE*0.5
		var f1 := (a.end-lo)/R-Vector3.ONE*0.5
		var i0 := Vector3i(ceili(f0.x),ceili(f0.y),ceili(f0.z))
		var i1 := Vector3i(floori(f1.x),floori(f1.y),floori(f1.z))
		for k in 3:
			if i1[k] < i0[k]:
				var m := clampi(roundi((f0[k]+f1[k])*0.5),0,n[k]-1)
				i0[k] = m
				i1[k] = m
			i0[k] = clampi(i0[k],0,n[k]-1)
			i1[k] = clampi(i1[k],0,n[k]-1)
		for y in range(i0.y,i1.y+1):
			for z in range(i0.z,i1.z+1):
				var row := (y*nz+z)*nx
				for x in range(i0.x,i1.x+1): g[row+x] = 1
	# Greedy runs: x, then rows of z, then layers of y.
	for y in ny:
		for z in nz:
			for x in nx:
				if g[(y*nz+z)*nx+x] != 1: continue
				var x1 := x
				while x1+1 < nx and g[(y*nz+z)*nx+x1+1] == 1: x1 += 1
				var z1 := z
				while z1+1 < nz and _full(g,nx,nz,x,x1,y,z1+1): z1 += 1
				var y1 := y
				while y1+1 < ny and _full_layer(g,nx,nz,x,x1,z,z1,y1+1): y1 += 1
				for yy in range(y,y1+1):
					for zz in range(z,z1+1):
						var row := (yy*nz+zz)*nx
						for xx in range(x,x1+1): g[row+xx] = 2
				out.append(AABB(lo+Vector3(x,y,z)*R,Vector3(x1-x+1,y1-y+1,z1-z+1)*R))
	return out

static func _full(g: PackedByteArray, nx: int, nz: int, x0: int, x1: int, y: int, z: int) -> bool:
	var row := (y*nz+z)*nx
	for x in range(x0,x1+1):
		if g[row+x] != 1: return false
	return true

static func _full_layer(g: PackedByteArray, nx: int, nz: int, x0: int, x1: int, z0: int, z1: int, y: int) -> bool:
	for z in range(z0,z1+1):
		if not _full(g,nx,nz,x0,x1,y,z): return false
	return true
