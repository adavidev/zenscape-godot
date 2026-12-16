extends RefCounted
## The isle kit's cheap ivy (docs/design/isle-kit/spec-isle-kit-bake.md): the
## code kit's growth surface (scripts/ruin_growth.gd: stems, leaves, curtains,
## mats, moss) gathered into leaf cards of the ivy atlas
## (art/blender/ivy_cards/, assets/textures/ivy_cards.png), drawn by the same
## growth shader (shaders/ruin_growth.gdshader, cut out, opaque) so it sways,
## parts and lights as the code ivy does.
##
## The growth's triangles are binned in cubes (one bin a kind: pressed to a
## face, hanging free, lying on a top), the cube grown until the bins are no
## more than the cards asked for. Each bin becomes a card over the
## bin's own spread (a hanging bin two, crossed): a pressed bin's lie on its face, a hanging bin's
## stand across its row of strands, a top's lie flat. Each corner takes the
## sway data (UV, UV2, CUSTOM0) of the growth vertex nearest it, so a
## curtain's card swings from its root as the strands did; its colour is the
## bin's mean.
##
## Task 1b: the cards draw mostly from the second atlas (ivy_strands.png,
## cells 4..7: fine vines and a leaf mat, small leaves), not the big
## clusters. A hanging bin with hanging growth below it takes the through
## vines and runs to its cube's bottom edge; one with growth above starts at
## its cube's top, so a curtain's cards join down its length; the curtain's
## last card takes vines that end. Walls take the mat or vines, tops the mat,
## a few of either a cluster.

const RuinGrowth = preload("res://scripts/ruin_growth.gd")

enum {PRESSED,HANGING,FLAT}

## How far a card stands out of its bin's spread, each way (share), and its
## least size (m).
const PAD := 0.12
const LEAST := 0.18
## A card at least this share of its bin's cube each way.
const FILL := 0.8
## A card no thinner than this share of its length (a hanging card no
## thinner than HANG_ASPECT, the vines' cells square).
const ASPECT := 0.45
const HANG_ASPECT := 0.7
## The cells (ruin_growth.gdshader): 0..3 the clusters, then the strands.
const THROUGH := 4
const ENDS := 5
const ENDS_SPARSE := 6
const MAT := 7
## Off the stone (m) for a pressed card.
const LIFT := 0.04

## The cards (one ArrayMesh surface, the growth shader's format and
## material) for `growth` (a growth surface's arrays), in at most `budget`
## triangles (two a card: a hanging bin two crossed cards if `crossed`, the
## rest one).
static func make(growth: Array, budget: int, seed_value: int, crossed := true) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if growth.is_empty() or growth[Mesh.ARRAY_VERTEX] == null: return mesh
	var v: PackedVector3Array = growth[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = growth[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = growth[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = growth[Mesh.ARRAY_TEX_UV2]
	var cu: PackedFloat32Array = growth[Mesh.ARRAY_CUSTOM0]
	var order := PackedInt32Array()
	var idx: Variant = growth[Mesh.ARRAY_INDEX]
	if idx != null and (idx as PackedInt32Array).size() > 0: order = idx
	else:
		order.resize(v.size())
		for i in range(v.size()): order[i] = i
	# Each triangle: its middle, area and kind.
	var tri_count := order.size()/3
	var mids := PackedVector3Array()
	var areas := PackedFloat32Array()
	var kinds := PackedInt32Array()
	mids.resize(tri_count)
	areas.resize(tri_count)
	kinds.resize(tri_count)
	for t in range(tri_count):
		var a := order[t*3]
		var p0 := v[a]
		var p1 := v[order[t*3+1]]
		var p2 := v[order[t*3+2]]
		mids[t] = (p0+p1+p2)/3.0
		areas[t] = maxf((p1-p0).cross(p2-p0).length()*0.5,1e-6)
		var ox := cu[a*4]
		var oz := cu[a*4+1]
		var free := cu[a*4+2]
		if Vector2(ox,oz).length() > 0.1 and free < 0.5: kinds[t] = PRESSED
		elif uv[a].y > 0.01: kinds[t] = HANGING
		else: kinds[t] = FLAT
	# The cube: the smallest whose bins come to no more than `target`.
	var lo := 0.05
	var hi := 6.0
	for _i in range(22):
		var s := (lo+hi)*0.5
		if _cost(_bins(mids,kinds,s),crossed) > budget: lo = s
		else: hi = s
	var bins := _bins(mids,kinds,hi)
	var per_kind := [0,0,0]
	for t in range(tri_count): per_kind[kinds[t]] += 1
	print("IVY_CARDS cube %.2f m, %d bins; growth triangles pressed %d hanging %d flat %d" % [hi,bins.size(),per_kind[0],per_kind[1],per_kind[2]])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := RuinGrowth.Faces.new()
	var keys := bins.keys()
	keys.sort()
	for key: Vector4i in keys:
		_card(out,bins,key,hi,crossed,order,v,c,uv,uv2,cu,mids,areas,rng)
	if out.is_empty(): return mesh
	var arrays := out.arrays()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},RuinGrowth.FORMAT)
	mesh.surface_set_material(0,RuinGrowth.material())
	return mesh

## The triangles bins come to.
static func _cost(bins: Dictionary, crossed: bool) -> int:
	var n := 0
	for key: Vector4i in bins: n += 4 if key.w == HANGING and crossed else 2
	return n

static func _bins(mids: PackedVector3Array, kinds: PackedInt32Array, s: float) -> Dictionary:
	var bins := {}
	for t in range(mids.size()):
		var m := mids[t]/s
		var key := Vector4i(floori(m.x),floori(m.y),floori(m.z),kinds[t])
		if bins.has(key): (bins[key] as PackedInt32Array).append(t)
		else: bins[key] = PackedInt32Array([t])
	return bins

## One bin's card into `out`.
static func _card(out: RefCounted, bins: Dictionary, key: Vector4i, cube: float, crossed: bool, order: PackedInt32Array, v: PackedVector3Array, c: PackedColorArray,
		uv: PackedVector2Array, uv2: PackedVector2Array, cu: PackedFloat32Array, mids: PackedVector3Array, areas: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var tris: PackedInt32Array = bins[key]
	var kind := key.w
	var total := 0.0
	var centre := Vector3.ZERO
	var colour := Color(0,0,0,0)
	var leafy := Color(0,0,0,0)
	var leafy_w := 0.0
	var face := Vector2.ZERO
	# The leafy vertices: index, weight.
	var leaves: Array = []
	for t: int in tris:
		var w := areas[t]
		total += w
		centre += mids[t]*w
		for k in range(3):
			var i := order[t*3+k]
			colour += c[i]*(w/3.0)
			face += Vector2(cu[i*4],cu[i*4+1])*(w/3.0)
			# The leaves' own green (the stems and moss averaged in turned
			# the cards yellow beside the code ivy).
			if c[i].g > c[i].r*1.15:
				leafy += c[i]*(w/3.0)
				leafy_w += w/3.0
				leaves.append([i,w/3.0])
	centre /= total
	colour = leafy/leafy_w if leafy_w > total*0.1 else colour/total
	# A card on a face or a top: the brighter half of its leaves' green, and
	# their mean root-to-tip share on every corner. The mean of all of them
	# and the corners' nearest vertices (often a root) turned the stump's
	# cards near black beside the code ivy, whose bright leaves are what
	# shows. A curtain's cards keep the mean and each corner's share (dark at
	# the root, lit to the tip).
	var along := -1.0
	if kind != HANGING and leafy_w > total*0.1:
		leaves.sort_custom(func(x: Array, y: Array) -> bool: return c[x[0]].g > c[y[0]].g)
		var bright := Color(0,0,0,0)
		var bright_w := 0.0
		var sum_along := 0.0
		for e: Array in leaves:
			if bright_w >= leafy_w*0.5: break
			bright += c[e[0]]*e[1]
			sum_along += cu[e[0]*4+3]*e[1]
			bright_w += e[1]
		colour = bright/bright_w
		along = sum_along/bright_w
	# Its plane: (across, down) and the way it faces.
	var normal: Vector3
	var across: Vector3
	var axis := Vector3.DOWN
	match kind:
		PRESSED:
			normal = Vector3(face.x,0.0,face.y).normalized()
			if normal.length() < 0.5: normal = Vector3.FORWARD
			across = axis.cross(normal).normalized()
		HANGING:
			across = _spread_xz(tris,order,v,centre)
			normal = across.cross(axis).normalized()
		_:
			normal = Vector3.UP
			across = _spread_xz(tris,order,v,centre)
			axis = normal.cross(across).normalized()
	# Its spread on the plane.
	var a0 := INF
	var a1 := -INF
	var b0 := INF
	var b1 := -INF
	for t: int in tris:
		for k in range(3):
			var d := v[order[t*3+k]]-centre
			a0 = minf(a0,d.dot(across))
			a1 = maxf(a1,d.dot(across))
			b0 = minf(b0,d.dot(axis))
			b1 = maxf(b1,d.dot(axis))
	# At least FILL of the cube across: the clumps of a run of growth meet.
	var wa := maxf(maxf(a1-a0,LEAST)*(1.0+PAD*2.0),cube*FILL)
	var wb := maxf(maxf(b1-b0,LEAST)*(1.0+PAD*2.0),cube*FILL)
	var cell := rng.randi_range(0,3)
	var pick := rng.randf()
	if kind == HANGING:
		# A curtain's cards meet at the cube's edges: from the top edge if
		# growth hangs above, to the bottom edge (through vines) if below.
		var above := bins.has(key+Vector4i(0,1,0,0))
		var below := bins.has(key-Vector4i(0,1,0,0))
		var top := centre.y-(key.y+1)*cube if above else b0
		var bottom := centre.y-key.y*cube if below else maxf(b1,top+cube*FILL)
		b0 = top
		b1 = bottom
		wb = maxf(b1-b0,LEAST)
		wa = maxf(wa,wb*HANG_ASPECT)
		cell = THROUGH if below else (ENDS if pick < 0.6 else ENDS_SPARSE)
	elif kind == PRESSED:
		cell = MAT if pick < 0.5 else (ENDS if pick < 0.7 else (ENDS_SPARSE if pick < 0.85 else cell))
	else:
		cell = MAT if pick < 0.8 else cell
	wa = maxf(wa,wb*ASPECT)
	wb = maxf(wb,wa*ASPECT)
	var mid := centre+across*(a0+a1)*0.5+axis*(b0+b1)*0.5
	if kind == HANGING: mid = centre+across*(a0+a1)*0.5+axis*(b0+wb*0.5)
	if kind == PRESSED: mid += normal*LIFT
	var flip := rng.randf() < 0.5
	# A hanging bin's second card crossed (tilted out of the plane) so the
	# clump keeps some depth from the side; pressed and lying ones one card.
	for pass_i in range(2 if kind == HANGING and crossed else 1):
		var acr := across
		var nrm := normal
		var ax := axis
		var ka := 1.0
		if pass_i == 1:
			var tilt := Basis(axis,deg_to_rad(rng.randf_range(35.0,55.0)*(1.0 if rng.randf() < 0.5 else -1.0)))
			acr = tilt*across
			nrm = tilt*normal
			ka = 0.85
			if cell < THROUGH: cell = (cell+1+rng.randi_range(0,2))%4
			elif cell != THROUGH: cell = ENDS_SPARSE if cell == ENDS else ENDS
			flip = not flip
		var top := mid-ax*wb*0.5
		var corners := PackedVector3Array([top-acr*wa*0.5*ka,top+acr*wa*0.5*ka,top+acr*wa*0.5*ka+ax*wb,top-acr*wa*0.5*ka+ax*wb])
		var uvs := PackedVector2Array([Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)])
		if flip:
			for i in range(4): uvs[i].x = 1.0-uvs[i].x
		_emit(out,corners,uvs,cell,nrm,colour,along,tris,order,v,uv,uv2,cu)

## The way the bin's points spread most across x, z (unit, horizontal).
static func _spread_xz(tris: PackedInt32Array, order: PackedInt32Array, v: PackedVector3Array, centre: Vector3) -> Vector3:
	var sxx := 0.0
	var sxz := 0.0
	var szz := 0.0
	for t: int in tris:
		for k in range(3):
			var d := v[order[t*3+k]]-centre
			sxx += d.x*d.x
			sxz += d.x*d.z
			szz += d.z*d.z
	var angle := 0.5*atan2(2.0*sxz,sxx-szz)
	return Vector3(cos(angle),0.0,sin(angle))

## A card's two triangles, each corner the sway data of the nearest growth
## vertex of its bin (its root-to-tip share `along` if that is not negative).
static func _emit(out: RefCounted, corners: PackedVector3Array, uvs: PackedVector2Array, cell: int, normal: Vector3, colour: Color, along: float, tris: PackedInt32Array,
		order: PackedInt32Array, v: PackedVector3Array, uv: PackedVector2Array, uv2: PackedVector2Array, cu: PackedFloat32Array) -> void:
	var near := PackedInt32Array()
	for p: Vector3 in corners:
		var best := -1
		var best_d := INF
		for t: int in tris:
			for k in range(3):
				var i := order[t*3+k]
				var d := v[i].distance_squared_to(p)
				if d < best_d:
					best_d = d
					best = i
		near.append(best)
	var f = out
	f.cd.resize(f.v.size()*2)
	for i: int in [0,1,2,0,2,3]:
		var src := near[i]
		f.v.append(corners[i])
		f.n.append(normal)
		f.c.append(colour)
		f.uv.append(uv[src])
		f.uv2.append(uv2[src])
		f.cu.append_array([cu[src*4],cu[src*4+1],cu[src*4+2],along if along >= 0.0 else cu[src*4+3]])
		f.cd.append_array([uvs[i].x+2.0+2.0*cell,uvs[i].y])
