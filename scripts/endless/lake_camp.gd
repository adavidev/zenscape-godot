extends Node3D
## The meadow above Hidden Lake's south shore. All props are decorative.
const Runner = preload("res://scripts/endless/bridge_visitor.gd")
const Ring = preload("res://scripts/campfire.gd")
const Flame = preload("res://scripts/flame.gd")
const Soft = preload("res://scripts/soft_mesh.gd")
const Canvas = preload("res://shaders/balloon_canvas.gdshader")
const SITE := Vector2(-1455,7760)
const CREAM := Color("fff0c8")
const RUBBER := Color("252530")
const PAINT := Color("378981")
var flame := Flame.new()
var lamps: Array[OmniLight3D] = []
var campers: Array[Node3D] = []
var window := StandardMaterial3D.new()
var palette := {}
var cloth := ShaderMaterial.new()

func setup(field) -> void:
	position = Vector3(SITE.x,field.height(SITE.x,SITE.y),SITE.y)
	cloth.shader = Canvas
	cloth.set_shader_parameter("gores",8.0)
	cloth.set_shader_parameter("panels",4.0)
	cloth.set_shader_parameter("lantern",3.2)
	_tent(_spot(field,-2,-4,0.3),true,Color("e77832"),Color("ffca69"))
	_tent(_spot(field,5,-1,-0.65),false,Color("ffb52f"),Color("ffe09d"))
	_van(_spot(field,-10,-0.4,1.12))
	var fire := _spot(field,0,3,0)
	var stones := _mesh(fire,Ring.mesh(),Vector3.ZERO,Color.WHITE)
	stones.material_override = StandardMaterial3D.new()
	stones.material_override.vertex_color_use_as_albedo = true
	stones.scale = Vector3.ONE*1.85
	flame.kind = "bonfire"
	flame.scale_by = 0.78
	flame.position.y = Ring.FLAME_FOOT*1.85
	flame.vis_end = 260.0
	fire.add_child(flame)
	for i in 2:
		var person := Runner.new()
		add_child(person)
		person.position = Vector3(-2.55,0,2.0) if i == 0 else Vector3(2.1,0,3.6)
		person.position.y = field.height(position.x+person.position.x,position.z+person.position.z)-position.y
		person.scale = Vector3.ONE*(0.0096 if i == 0 else 0.0086)
		person.time = i*1.14
		if i == 1:
			person.shell_color = Color("df5136")
			person.trim_color = Color("92352d")
		person.build()
		campers.append(person)

func step(plane: Vector3, daylight: float, dt: float) -> void:
	var offset := plane-position
	visible = offset.length_squared() < 1150.0*1150.0
	flame.set_process(visible)
	if not visible: return
	var dark := smoothstep(0.62,0.04,daylight)
	flame.night = dark
	window.emission_energy_multiplier = 1.0*dark
	for lamp in lamps:
		lamp.light_energy = 3.6*dark
	for person in campers:
		person.watch(offset,dt)

func _spot(field, x: float, z: float, yaw: float) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	root.position = Vector3(x,field.height(position.x+x,position.z+z)-position.y,z)
	root.rotation.y = yaw
	return root

func _mesh(parent: Node3D, shape: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.position = at
	if not palette.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.84
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.085
		palette[color] = mat
	node.material_override = palette[color]
	parent.add_child(node)
	return node

func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh(parent,box,at,color)

func _pole(parent: Node3D, a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var stick := _box(parent,(a+b)*0.5,Vector3(width,(b-a).length(),width),color)
	stick.quaternion = Quaternion(Vector3.UP,(b-a).normalized())

# Each meridian is a balloon gore. Keep the cloth above the shader's sooty mouth.
func _tent(base: Node3D, bell: bool, dye: Color, stripe: Color) -> void:
	var profile := [Vector2(0,4.0),Vector2(1.55,2.22),Vector2(3.3,1.17),Vector2(3.48,-0.14)] if bell else [
		Vector2(0,2.8),Vector2(1.45,2.51),Vector2(2.48,1.44),Vector2(2.92,-0.14)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var ray := Vector3(sin((i-0.5)*PI/4),0,cos((i-0.5)*PI/4))
		var next := ray.rotated(Vector3.UP,PI/4)
		for j in 3:
			var upper: Vector2 = profile[j]
			var lower: Vector2 = profile[j+1]
			var a := ray*upper.x+Vector3.UP*upper.y
			var b := ray*lower.x+Vector3.UP*lower.y
			var c := next*lower.x+Vector3.UP*lower.y
			var d := next*upper.x+Vector3.UP*upper.y
			for point in ([b,a,c] if j == 0 else [b,a,c,c,a,d]):
				var u := float(i) if point == a or point == b else float(i+1)
				st.set_uv(Vector2(u,0.05+0.79*(1.0-point.y/profile[0].y)))
				st.add_vertex(point)
		var edge: Vector2 = profile[2]
		var top := ray*edge.x+Vector3.UP*edge.y
		if bell:
			_pole(base,top,ray*4.3,0.035,CREAM)
		else:
			_pole(base,top,ray*2.92,0.055,RUBBER)
			_pole(base,top,ray*1.45+Vector3.UP*2.51,0.055,RUBBER)
	st.generate_normals()
	var fly := _mesh(base,st.commit(),Vector3.ZERO,dye)
	fly.material_override = cloth
	fly.set_instance_shader_parameter("tone_a",dye)
	fly.set_instance_shader_parameter("tone_b",stripe)
	fly.set_instance_shader_parameter("tone_c",stripe)
	fly.set_instance_shader_parameter("wear",0.22)
	fly.set_instance_shader_parameter("glow",0.85)
	fly.set_instance_shader_parameter("seed",base.position.x)
	var peak := Vector3(0,2.1,1.78) if bell else Vector3(0,2.12,1.88)
	var front := 3.32 if bell else 2.83
	var door := SurfaceTool.new()
	door.begin(Mesh.PRIMITIVE_TRIANGLES)
	for dir in [-1,1]:
		var foot := Vector3(dir*1.1,-0.07,front)
		var side := Vector3(dir*0.84,1.17 if bell else 1.44,3.12 if bell else 2.37)
		_pole(base,foot,side,0.08,CREAM)
		_pole(base,side,peak,0.08,CREAM)
		for p in [foot,side,Vector3(0,0,front),side,peak,Vector3(0,side.y,side.z),
			Vector3(0,0,front),side,Vector3(0,side.y,side.z)]:
			door.add_vertex(p)
	door.generate_normals()
	var lining := _mesh(base,door.commit(),Vector3.ZERO,RUBBER)
	lining.material_override = lining.material_override.duplicate()
	lining.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0,1.0,front+0.5)
	lamp.light_color = Color("ffab58")
	lamp.omni_range = 6
	base.add_child(lamp)
	lamps.append(lamp)

func _van(base: Node3D) -> void:
	window.albedo_color = Color("233640")
	window.emission_enabled = true
	window.emission = Color("ffad59")
	var shell := Soft.slab([Vector2(-3.55,0.5),Vector2(3.55,0.5),Vector2(3.55,1.8),
		Vector2(3.05,3.0),Vector2(-3.4,3.0)],2.96,0.19)
	_mesh(base,shell,Vector3.ZERO,CREAM)
	_box(base,Vector3(0,1.06,0),Vector3(3,1.01,7.1),PAINT)
	_box(base,Vector3(0,1.69,0),Vector3(3.02,0.105,7.12),Color("e8813e"))
	_box(base,Vector3(0,3.04,-0.14),Vector3(3.05,0.21,6.75),CREAM)
	_box(base,Vector3(0,3.29,-0.6),Vector3(2.05,0.34,3.65),Color("e4d6b8"))
	for y in [0.92,1.05,1.18]:
		_box(base,Vector3(0,y,3.56),Vector3(1.04,0.07,0.05),RUBBER)
	for s in [-1,1]:
		for i in 4:
			var pane := _box(base,Vector3(s*1.48,2.31,i*1.59-2.46),Vector3(0.06,0.94,1.39),RUBBER)
			pane.material_override = window
			if i < 3:
				_box(base,Vector3(s*1.52,2.31,i*1.59-2.46),Vector3(0.03,0.97,0.055),CREAM)
		for z in [-2.15,2.15]:
			for hub in [false,true]:
				var wheel := CylinderMesh.new()
				wheel.radial_segments = 16
				wheel.top_radius = 0.30 if hub else 0.62
				wheel.bottom_radius = wheel.top_radius
				wheel.height = 0.48 if hub else 0.4
				var tire := _mesh(base,wheel,Vector3(s*1.43,0.58,z),CREAM if hub else RUBBER)
				tire.rotation.z = PI/2
		var glass := _box(base,Vector3(s*0.69,2.31,3.36),Vector3(1.31,0.98,0.06),Color("273846"))
		glass.rotation.x = -0.395
		_box(base,Vector3(0,0.58,s*3.58),Vector3(3.09,0.23,0.25),CREAM)
		var light := _mesh(base,Soft.ball(0.22,12,Vector3(1,1,0.45)),Vector3(s*1.04,1.1,3.57),CREAM)
		light.material_override = window
		_box(base,Vector3(s*1.55,2.39,2.67),Vector3(0.31,0.41,0.19),RUBBER)
