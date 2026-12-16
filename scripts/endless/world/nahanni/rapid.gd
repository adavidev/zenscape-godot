extends Node3D
## Seed 1, the upper main channel. Coordinates are metres across the reach
## and metres downstream. The bank mask and elevations come from LandField.
const START := Vector2(-540,3398)
const LENGTH := 72
const HALF := 11
const SUB := 7
# Cross-stream position, distance downstream, boulder radius, exposed height.
const ROCKS := [
	Vector4(-4.7,13,1.85,1.32), Vector4(-2.75,14.8,1.12,0.61),
	Vector4(5.6,21,2.3,1.6), Vector4(3.2,21.4,1.2,0.75),
	Vector4(-1.8,28,1.4,0.85), Vector4(-6.2,32,2.7,1.7),
	Vector4(4.1,39,1.75,1.15), Vector4(5.85,40,1.2,0.75),
	Vector4(-3.8,47,1.8,1.4), Vector4(0.8,52,1.35,0.75),
	Vector4(6.7,56,2.2,1.2), Vector4(-4.5,61,1.25,0.68),
]
const WATER = preload("res://shaders/nahanni_rapid.gdshader")

## A broken, water-worn section with pale blue-grey faces for limestone reaches.
var limestone := false
var shoal := false
var valley := false
var _start := START
var _across := Vector2.RIGHT
var _down := Vector2.UP
var _skew := 0.045

func point(x: float, s: float) -> Vector2:
	return _start+_across*(x+_skew*s)+_down*s

func _offset(x: float, y: float, s: float) -> Vector3:
	var d := _across*x+_down*s
	return Vector3(d.x,y,d.y)

func setup(game: Node) -> void:
	name = "UpperRapids"
	var field: RefCounted = game.field
	var grain: Texture2D = game.look.ground.get_shader_parameter("river_live_height")
	if grain != null: _build(field,grain,ROCKS,HALF,SUB,1.0,false)

## A rotated reach can stop in mid-channel. Feather both sides there,
## unlike the original upper rapid where terrain clips the sheet.
func setup_reach(field: RefCounted, grain: Texture2D, origin: Vector2, downstream: Vector2,
		layout: Array, half_width: int, subdivisions: int, energy: float) -> void:
	_start = origin
	_down = downstream.normalized()
	_across = Vector2(-_down.y,_down.x)
	_skew = 0.0
	_build(field,grain,layout,half_width,subdivisions,energy,true)

func _build(field: RefCounted, grain: Texture2D, layout: Array, half_width: int,
		subdivisions: int, energy: float, feather: bool) -> void:
	assert(layout.size() == 12) # Uniform array and hydraulic loop in nahanni_rapid.
	var mat := ShaderMaterial.new()
	mat.shader = WATER
	mat.set_shader_parameter("grain",grain)
	mat.set_shader_parameter("rocks",PackedVector4Array(layout))
	mat.set_shader_parameter("downstream",_down)
	mat.set_shader_parameter("wave_scale",energy)
	mat.set_shader_parameter("shoal",shoal)
	mat.set_shader_parameter("valley",valley)
	var patch := MeshInstance3D.new()
	patch.mesh = _sheet(field,half_width,subdivisions,feather)
	patch.material_override = mat
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.extra_cull_margin = 3.0
	patch.visibility_range_end = 850.0
	add_child(patch)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7451
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shoulders := PackedVector4Array()
	for r: Vector4 in layout:
		var at := point(r.x,r.y)
		var y: float = field.river_y(at.x,at.y)
		if not is_finite(y): continue
		var center := Vector3(at.x,y,at.y)
		_rock(stone,rng,center,r.z,r.w*1.32)
		_rock(stone,rng,center+_offset(signf(r.x)*r.z*0.88,0,0.55),r.z*0.52,r.w*0.59)
		if r.z > 1.6:
			_rock(stone,rng,center+_offset(-signf(r.x)*r.z*0.58,0,r.z*0.64),r.z*0.57,r.w*0.87)
		for side in [-1,1]:
			var launch := center+_offset(side*r.z*0.88,0.88*energy,-r.z*0.48)
			shoulders.append(Vector4(launch.x,launch.y,launch.z,r.y))
	var group := MeshInstance3D.new()
	group.mesh = stone.commit()
	var rock_mat := ShaderMaterial.new()
	rock_mat.shader = preload("res://shaders/nahanni_rapid_rock.gdshader")
	rock_mat.set_shader_parameter("grain",grain)
	rock_mat.set_shader_parameter("valley",valley)
	group.material_override = rock_mat
	add_child(group)
	_spray(shoulders,rng,grain)
	_roar(field)

func _spray(shoulders: PackedVector4Array, rng: RandomNumberGenerator, grain: Texture2D) -> void:
	const COUNT := 144
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = QuadMesh.new()
	batch.instance_count = shoulders.size()*COUNT
	for i in batch.instance_count:
		var source := shoulders[i/COUNT]
		var at := Vector3(source.x,source.y,source.z)+Vector3(rng.randf_range(-0.34,0.34),0,rng.randf_range(-0.35,0.35))
		batch.set_instance_transform(i,Transform3D(Basis(),at))
		batch.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),-source.w if i%COUNT<7 else source.w))
	var spray := MultiMeshInstance3D.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/nahanni_rapid_spray.gdshader")
	mat.render_priority = 1
	mat.set_shader_parameter("downstream",_down)
	mat.set_shader_parameter("grain",grain)
	spray.multimesh = batch
	spray.material_override = mat
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.extra_cull_margin = 10.0
	spray.visibility_range_end = 210.0
	add_child(spray)

func _roar(field: RefCounted) -> void:
	if not preload("res://scripts/endless/flight_sound.gd").wanted(): return
	if not preload("res://scripts/endless/ambient_sound.gd").wanted(): return
	var stream := load("res://assets/audio/water-bed.wav").duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = roundi(stream.get_length()*stream.mix_rate)
	for s in [23,47]:
		var at := point(0,s)
		var roar := AudioStreamPlayer3D.new()
		roar.stream = stream
		roar.bus = &"Ambience"
		roar.position = Vector3(at.x,field.river_y(at.x,at.y),at.y)
		roar.pitch_scale = 0.61 if s == 23 else 1.15
		roar.unit_size = 12.0
		roar.max_distance = 95.0
		roar.volume_db = -6.0
		roar.max_db = -3.0
		add_child(roar)
		roar.play()

# Sample the same metre lattice as the close terrain, then subdivide it for
# the standing waves. UV2 carries distance inside the channel and bed depth.
func _sheet(field: RefCounted, half_width: int, subdivisions: int, feather: bool) -> ArrayMesh:
	var samples := PackedVector3Array()
	var stride := half_width*2+1
	for s in LENGTH+2:
		for x in range(-half_width,half_width+1):
			var p := point(x,s)
			var bed: float = field.height(p.x,p.y)
			var y: float = field.last_river_y
			samples.append(Vector3(y,field.last_river_w-absf(field.last_river_r),y-bed))
	var pos := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var tris := PackedInt32Array()
	var row := (stride-1)*subdivisions+1
	for j in LENGTH*subdivisions+1:
		for i in row:
			var s := float(j)/subdivisions
			var u := float(i)/subdivisions
			var k := mini(floori(u),stride-2)
			var a := floori(s)*stride+k
			var b := a+stride
			var v := samples[a].lerp(samples[a+1],u-k).lerp(samples[b].lerp(samples[b+1],u-k),s-floorf(s))
			var across := u-half_width
			var p := point(across,s)
			if feather:
				# Treat the outer 5–8 metres as a winding bank, using the
				# same mask that already softens height and alpha ashore.
				var reach := 6.7+1.2*sin(0.28*s+across*0.16)+0.65*sin(0.55*s)
				v.y = minf(v.y,1.8*(half_width-absf(across))/reach)
			pos.append(Vector3(p.x,v.x,p.y))
			uv.append(Vector2(across,s))
			uv2.append(Vector2(v.y,v.z))
			if i>0 and j>0:
				var end := pos.size()-1
				tris.append_array(PackedInt32Array([end-row-1,end-1,end,end-row-1,end,end-row]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pos
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_TEX_UV2]=uv2
	arrays[Mesh.ARRAY_INDEX]=tris
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func _rock(st: SurfaceTool, rng: RandomNumberGenerator, at: Vector3, width: float, height: float) -> void:
	var ring := PackedVector3Array()
	var rot := rng.randf()*TAU
	var lean := Vector3(rng.randf_range(-0.3,0.3),0,0.15)*width
	var variation := rng.randf()
	var tint := Color("605953").lerp(Color("495463"),variation).srgb_to_linear()
	var widths := [1.16,1.0,0.95,0.72,0.0]
	if limestone:
		tint = Color("77859a").lerp(Color("596880"),variation).srgb_to_linear()
		widths = [1.17,1.0,0.82,0.40,0.0]
	# Tilt a fractured slab, keeping its bedding continuous across the bevel.
	var tilt := rng.randf_range(-0.36,0.36)
	var outline := PackedVector3Array()
	for i in 8:
		var a := i*TAU/8.0+0.32
		var corner := Vector3(cos(a),0,sin(a))
		var bevel := maxf(absf(corner.x),absf(corner.z))
		corner /= lerpf(bevel,1.0,0.75) if limestone else bevel
		corner.z *= 0.75
		outline.append(corner.rotated(Vector3.UP,rot)*width*rng.randf_range(0.76,1.04))
	for level in 5:
		var next := PackedVector3Array()
		for i in 8:
			var r: float = widths[level]*rng.randf_range(0.88,1.10)
			var p := outline[i]*r
			p.y = [-2.2,0.17*height,0.64*height,0.94*height,height][level]
			p.y += (tilt*p.x+0.11*p.z)*height/width
			next.append(at+lean*float(level)/4.0+p)
		if level>0:
			for i in 8:
				var j := (i+1)%8
				_face(st,[ring[i],ring[j],next[i]],at,tint)
				if level<4: _face(st,[next[i],ring[j],next[j]],at,tint)
		ring=next

func _face(st: SurfaceTool, pts: Array, at: Vector3, tint: Color) -> void:
	var normal: Vector3 = (pts[2]-pts[0]).cross(pts[1]-pts[0]).normalized()
	for p: Vector3 in pts:
		var c := tint*lerpf(0.42,1.35,smoothstep(0.15,1.2,p.y-at.y))
		st.set_color(Color(c.r,c.g,c.b,1))
		st.set_uv(Vector2(p.y-at.y,0))
		var n := normal
		if limestone:
			# Keep the fracture planes, soften their corners in the spray.
			n = n.lerp((p-at).normalized(),0.32).normalized()
		st.set_normal(n)
		st.add_vertex(p)
