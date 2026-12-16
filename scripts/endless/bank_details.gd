extends RefCounted
## Small shoreline details share the near grass cells. Only placement runs
## on workers, using their existing one-metre terrain grid.
const Field = preload("res://scripts/endless/land_field.gd")
const Wood = preload("res://shaders/layered_tree_wood.gdshader")
const STONE := 0
const SEDGE := 1
const RUSH := 2
var meshes: Array[Mesh] = []

func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3481
	for kind in [STONE, SEDGE, RUSH]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if kind == STONE: _stone(st,rng)
		else: _plant(st,rng,kind == RUSH)
		var mat := ShaderMaterial.new()
		mat.shader = Wood
		mat.set_shader_parameter("detail_fade",Vector2(34,52))
		if kind != STONE:
			mat.set_shader_parameter("sway_enabled",true)
			mat.set_shader_parameter("sway_shape",Vector4(0.0,1.25,0.12,0.06))
			mat.set_shader_parameter("foliage_transmission",0.42)
			mat.set_shader_parameter("emissive_color",Vector3(0.026,0.036,0.009))
		else:
			mat.set_shader_parameter("flat_faces",true)
			mat.set_shader_parameter("wet_ground",true)
			mat.set_shader_parameter("roughness_value",0.68)
		st.set_material(mat)
		st.index()
		meshes.append(st.commit())

static func _point(st: SurfaceTool, p: Vector3, normal: Vector3, tint: Color) -> void:
	st.set_color(tint)
	st.set_normal(normal)
	st.add_vertex(p)

# A worn cobble with a broad crown and a darker submerged base.
static func _stone(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	var row: Array[Vector3] = []
	for i in 9:
		var a := TAU*i/9.0
		row.append(Vector3(cos(a),0.0,sin(a)*0.76)*rng.randf_range(0.84,1.07))
	var prev: Array[Vector3] = []
	for ring in [Vector2(0.78,-0.55),Vector2(1.0,0.04),Vector2(0.79,0.36),Vector2(0.41,0.52),Vector2(0.0,0.56)]:
		var next: Array[Vector3] = []
		for v in row:
			next.append(v*ring.x + Vector3(ring.y*0.18,ring.y + rng.randf_range(-0.08,0.08)*ring.x,0.0))
		if not prev.is_empty():
			for j in row.size():
				var k := (j+1)%row.size()
				var pts := [prev[j],prev[k],next[j],next[j],prev[k],next[k]]
				for i in (3 if ring.x == 0.0 else 6):
					var p: Vector3 = pts[i]
					var norm := Vector3(p.x,p.y*2.5,p.z*1.6).normalized()
					_point(st,p,norm,Color.WHITE*(0.42+0.58*smoothstep(-0.12,0.39,p.y)))
		prev = next

static func _strip(st: SurfaceTool, a: Vector3, b: Vector3, side: Vector3, taper: float, c0: Color, c1: Color) -> void:
	var normal := (b-a).cross(side).normalized()
	if normal.y < 0.0: normal = -normal
	normal = (normal+Vector3.UP*0.75).normalized()
	var corners := [a-side,a+side,b-side*taper,b+side*taper]
	for i in [0,1,2,2,1,3]:
		_point(st,corners[i],normal,c0 if i < 2 else c1)

static func _plant(st: SurfaceTool, rng: RandomNumberGenerator, rush: bool) -> void:
	for i in 17:
		var a := TAU*i/17.0+rng.randf_range(-0.25,0.25)
		var way := Vector3(cos(a),0,sin(a))
		var out := rng.randf()
		var foot := way*(0.03+out*0.16)-Vector3.UP*0.18
		var h := rng.randf_range(0.86,1.38)*(1.0-out*0.44)
		var mid := foot + Vector3.UP*h*0.68 + way*out*0.18
		var tip := foot + Vector3.UP*h + way*(0.18+0.62*out)
		var side := way.cross(Vector3.UP)*rng.randf_range(0.034,0.068)
		var green := Color("8b9d56").lerp(Color("c1b75b"),rng.randf()*0.7).srgb_to_linear()
		_strip(st,foot,mid,side,0.76,Color("576136").srgb_to_linear(),green)
		_strip(st,mid,tip,side*0.76,0.03,green,green*1.4)
	if rush:
		for i in 3:
			var base := Vector3(rng.randf_range(-0.16,0.16),-0.1,rng.randf_range(-0.16,0.16))
			var top := base+Vector3(base.x*0.85,rng.randf_range(1.38,1.76),base.z*0.85)
			for axis in [Vector3.RIGHT,Vector3.BACK]:
				_strip(st,base,top,axis*0.013,0.72,Color("445326").srgb_to_linear(),Color("aea95b").srgb_to_linear())
				_strip(st,top,top+(top-base)*0.14,axis*0.036,0.75,Color("673f21").srgb_to_linear(),Color("a2703e").srgb_to_linear())

static func scatter(grid: Dictionary, key: Vector2i, seed_value: int, size: int, pad: int) -> Array:
	if not grid.has("heights"): return []
	var heights: PackedFloat32Array = grid.heights
	var river: PackedFloat32Array = grid.river
	var stride := size+1+2*pad
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value,key,911])
	var groups := [PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array()]
	var origin := Vector2(key)*size
	for z in size:
		for x in size:
			var i := (z+pad)*stride+x+pad
			var h := heights[i]
			var above := h-Field.SEA_Y
			if above < -0.55 or (above > 3.1 and river[i] > 15.0) or river[i] < -3.5: continue
			var dx := heights[i+1]-h
			var dz := heights[i+stride]-h
			if dx*dx+dz*dz > 2.8: continue
			var p := origin+Vector2(x,z)
			var patch := 0.5+0.23*sin(p.x*0.33+p.y*0.52)+0.17*sin(p.y*0.92-p.x*0.48)+0.1*sin(p.x*1.46+p.y)
			# Valley space stretches across bends. Convert the signed field
			# to local metres using its gradient on the grass grid.
			var slope := Vector2(river[i+1]-river[i-1],river[i+stride]-river[i-stride]).length()*0.5
			var width := clampf(slope,1.0,3.0)
			var coast := above < 1.55 or (above < 2.6 and river[i] > 4.0)
			var margin := above*1.9 if coast else river[i]/width
			if margin < -1.35 or margin > 4.8: continue
			var green := margin > 0.2 and patch + margin*0.055 > (0.67 if coast else 0.48)
			if not green and (margin > 3.6 or patch > (0.73 if coast else 0.54) or rng.randf() > (0.82 if coast else 0.7)): continue
			for j in (4 if green else 6):
				var fx := rng.randf()
				var fz := rng.randf()
				# Match the split of the terrain triangles at the bank.
				var y := h+fx*dx+fz*dz
				if fx+fz > 1.0: y += (fx+fz-1.0)*(heights[i+stride+1]-h-dx-dz)
				if coast:
					if y < Field.SEA_Y+(0.28 if green else -0.18): continue
				else:
					var dist := lerpf(lerpf(river[i],river[i+1],fx),lerpf(river[i+stride],river[i+stride+1],fx),fz)
					if dist < (0.05 if green else -0.48) or y < Field.SEA_Y: continue
				var kind := STONE
				var scale := rng.randf_range(0.07,0.26)
				var color := Color("69635c").lerp(Color("b8b3a5"),rng.randf()).srgb_to_linear()
				if green:
					kind = RUSH if j == 0 and patch > 0.66 and margin < 2.9 else SEDGE
					scale = rng.randf_range(0.65,1.26)*(0.7+0.4*patch)
					color = Color.WHITE*rng.randf_range(0.7,1.1)
				elif j == 0:
					scale = rng.randf_range(0.28,0.74)
					if coast and above < 1.55:
						scale *= 1.9
						color = color.lerp(Color("6a7579").srgb_to_linear(),0.5)
				var axes := Vector3(scale,rng.randf_range(0.75,1.3)*scale,scale)
				var turn := Basis(Vector3.UP,rng.randf()*TAU)
				if not green:
					axes.y *= 0.63
					axes.z *= rng.randf_range(0.58,1.12)
					turn = Basis(Quaternion(Vector3.UP,Vector3(-dx,1.0,-dz).normalized()))*turn
				var basis := turn.scaled_local(axes)
				# MultiMesh 3x4 rows followed by the instance colour. Pack
				# here so a whole group uploads once on the main thread.
				var data: PackedFloat32Array = groups[kind]
				data.append_array(PackedFloat32Array([
					basis.x.x,basis.y.x,basis.z.x,p.x+fx,
					basis.x.y,basis.y.y,basis.z.y,y,
					basis.x.z,basis.y.z,basis.z.z,p.y+fz,
					color.r,color.g,color.b,1.0]))
	return groups

func attach(cell: Node3D, groups: Array) -> void:
	for kind in groups.size():
		var instances: PackedFloat32Array = groups[kind]
		if instances.is_empty(): continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[kind]
		mm.instance_count = instances.size() >> 4
		mm.buffer = instances
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = mm
		batch.name = ["Cobbles","Sedges","Rushes"][kind]
		cell.add_child(batch)
