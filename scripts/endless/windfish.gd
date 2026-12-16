extends Node3D
## A fixed festival above the launch point. Local -Z follows the flight.
const Balloons = preload("res://scripts/endless/endless_balloons.gd")
const CLOTH = preload("res://shaders/windfish.gdshader")
const DYES := [["ed3126","ffbf50"],["049995","f85a80"],["ff8921","fff196"]]
const LENGTH := 110.0
const HEAD_LENGTH := 14.0
const STREAMER_SCALE := 1.3
const MOUTH := 21.0
const SIDES := 128
const ROWS := 104
# Keep the original turning room after the longest streamer.
const ROUTE := [Vector3(0,0,-155),Vector3(17,3,-410),Vector3(-6,-2,-675)]

var _canvas := ShaderMaterial.new()
var _gear := ShaderMaterial.new()
var _model: Node
var _rope := StandardMaterial3D.new()
var _drifters: Dictionary[Node3D,float] = {}
var _count: int = ROUTE.size()
var _time := 0.0

func setup(plane) -> void:
	name = "Windfish"
	position = plane.position
	rotation.y = plane.heading
	for arg in preload("res://scripts/launch_args.gd").user_args():
		if arg.begins_with("--windfish="):
			_count = clampi(int(arg.get_slice("=",1)),1,ROUTE.size())
	_build_route()

static func build(site: Dictionary) -> Node3D:
	if site.field.isles() == null: return null
	var group = new()
	group._count = clampi(site.params.count,1,ROUTE.size())
	group._build_route()
	return group

func _build_route() -> void:
	_model = (load(Balloons.MODEL) as PackedScene).instantiate()
	_canvas.shader = preload("res://shaders/balloon_canvas.gdshader")
	_gear.shader = preload("res://shaders/balloon_gear.gdshader")
	_rope.albedo_color = Color("ae7139")
	for i in _count:
		var fish := Node3D.new()
		fish.name = ["Koi","Trout","Goldfish"][i]
		add_child(fish)
		fish.position = ROUTE[i]
		_build(fish,i)
	for p in [Vector3(-26,4,-53),Vector3(24,-9,-96),Vector3(-36,-22,-206),
			Vector3(52,12,-306),Vector3(-19,14,-339),Vector3(42,-21,-450),
			Vector3(-41,8,-505),Vector3(61,4,-608),Vector3(40,-14,-787),
			Vector3(-35,15,-830)]:
		if p.z > ROUTE[_count-1].z-170.0:
			_balloon(self,p,get_child_count())
	_model.free()

func _process(delta: float) -> void:
	_time += delta
	for i in _count:
		get_child(i).position.y = ROUTE[i].y + 0.85*sin(_time*0.65+i*2.0)

	for b in _drifters:
		b.position.y = _drifters[b] + 1.7*sin(_time*0.52+b.position.x)

func _mesh(parent: Node3D, shape: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = shape
	m.material_override = mat
	parent.add_child(m)
	return m

func _balloon(parent: Node3D, at: Vector3, index: int) -> void:
	var b := Node3D.new()
	parent.add_child(b)
	b.position = at
	if parent == self: _drifters[b] = at.y
	b.scale = Vector3.ONE*Balloons.SIZE
	var env := _mesh(b,_model.get_node("Envelope").mesh,_canvas)
	var tones: Array = Balloons.FESTIVAL[index%Balloons.FESTIVAL.size()]
	for k in 3:
		env.set_instance_shader_parameter([&"tone_a",&"tone_b",&"tone_c"][k],tones[k])
	env.set_instance_shader_parameter(&"pattern",float(index%Balloons.PATTERNS))
	env.set_instance_shader_parameter(&"wear",0.24)
	env.set_instance_shader_parameter(&"seed",float(index))
	_mesh(b,_model.get_node("Gondola").mesh,_gear).position.y = Balloons.MOUTH_Y

# The upper jaw projects, the cheeks draw back at the lashings, and the
# lower lip hangs below the center. The binding and ropes follow this edge.
func _lip(a: float) -> Vector3:
	var x := sin(a)
	var y := cos(a)
	return Vector3(MOUTH*x*(1.0-0.11*y), 16.0*y+3.8*x*x-1.6, 2.8*y*y+1.2*y)

func _binding(fish: Node3D) -> void:
	var tube := SurfaceTool.new()
	tube.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 13:
		var b := TAU*j/12.0
		for k in SIDES+1:
			var a := TAU*k/SIDES
			var lip := _lip(a)
			var tangent := (_lip(a+0.01)-_lip(a-0.01)).normalized()
			var outward := Vector3.BACK.cross(tangent).normalized()
			var offset := outward*cos(b)+tangent.cross(outward)*sin(b)
			tube.add_vertex(lip+offset*(0.73+0.16*cos(a)))
	_grid_indices(tube,SIDES,12,0)
	tube.generate_normals()
	var binding := StandardMaterial3D.new()
	binding.albedo_color = Color("ffdea0")
	binding.emission_enabled = true
	binding.emission = Color("916238")
	_mesh(fish,tube.commit(),binding)

func _build(fish: Node3D, species: int) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = CLOTH
	mat.set_shader_parameter("species",species)
	mat.set_shader_parameter("body_length",LENGTH)
	mat.set_shader_parameter("dye",Color(DYES[species][0]))
	mat.set_shader_parameter("trim",Color(DYES[species][1]))
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in ROWS+1:
		var t := float(j)/ROWS
		# Keep the original 68 m pattern through the head and draw out the back.
		var distance := t*LENGTH
		var profile := (minf(distance,HEAD_LENGTH) + 54.0*maxf(distance-HEAD_LENGTH,0.0)/(LENGTH-HEAD_LENGTH))/68.0
		var flare := sin(minf(profile*10.0,PI/2))
		var taper := pow(profile,1.23)
		for k in SIDES+1:
			var u := float(k)/SIDES
			var a := u*TAU
			var s := sin(a)
			var c := cos(a)
			var brow := exp(-pow((absf(s)-0.72)*4.8,2.0))*maxf(c,0.0)
			var head := Vector3(30.0*s,24.0*c+1.6+4.0*brow,0)
			var tail := Vector3(13.5*s,13.5*c,0)
			var point := _lip(a).lerp(head,flare).lerp(tail,taper)
			point.z -= distance
			body.set_uv(Vector2(u,t))
			body.add_vertex(point)
	_grid_indices(body,SIDES,ROWS,0)
	body.generate_normals()
	_mesh(fish,body.commit(),mat).extra_cull_margin = 8.0

	var silk := mat.duplicate() as ShaderMaterial
	silk.set_shader_parameter("ribbon",true)
	var strips := SurfaceTool.new()
	strips.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1,1]:
		_strip(strips,Vector3(13.5*side,0,-LENGTH),Vector3(9*side,0,-36)*STREAMER_SCALE,Vector3.UP*8.0)
		_strip(strips,Vector3(0,13.5*side,-LENGTH),Vector3(0,12*side,-42)*STREAMER_SCALE,Vector3.RIGHT*9.0)
		_strip(strips,Vector3(25*side,-6,-15),Vector3(24*side,-9,-24),Vector3.UP*8.0)
		_strip(strips,Vector3(20*side,16,-7),Vector3(34*side,16,-43),Vector3.UP*2.2)
		_strip(strips,_lip(side*1.92),Vector3(23*side,-18,-23),Vector3.UP*1.25)
	for i in 10: _grid_indices(strips,8,32,i*33*9)
	strips.generate_normals()
	_mesh(fish,strips.commit(),silk).extra_cull_margin = 22.0

	_binding(fish)
	for side in [-1,1]:
		var at := Vector3(36*side,24,0)
		_balloon(fish,at,2*species+(1 if side>0 else 0))
		var start := _lip(PI*0.5*side)
		var end := at+Vector3.UP*Balloons.FLOOR_Y*Balloons.SIZE
		var cord := CylinderMesh.new()
		cord.top_radius = 0.24
		cord.bottom_radius = 0.24
		cord.height = start.distance_to(end)
		var rope := _mesh(fish,cord,_rope)
		rope.position = (start+end)*0.5
		rope.quaternion = Quaternion(Vector3.UP,(end-start).normalized())

# A curved strip attached along its root, tapering to a split tip.
func _strip(st: SurfaceTool, root: Vector3, run: Vector3, width: Vector3) -> void:
	for j in 33:
		var t := j/32.0
		for k in 9:
			var u := k/8.0
			var v := u*2.0-1.0
			var along := t-0.18*pow(t,4.0)*(1.0-absf(v))
			var p := root+run*along+width*v*(0.32+0.68*sin(t*2.7))
			p += width.normalized()*sin(t*7.0+v)*t*1.6
			st.set_uv(Vector2(u,t))
			st.add_vertex(p)

func _grid_indices(st: SurfaceTool, cols: int, rows: int, offset: int) -> void:
	for j in rows:
		for k in cols:
			var a := offset+j*(cols+1)+k
			var b := a+cols+1
			for idx in [a,b,a+1,a+1,b,b+1]:
				st.add_index(idx)
