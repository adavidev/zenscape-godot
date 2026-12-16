extends Node3D
## A single decorative trail runner. Model space is centimetres, facing +Z.
var shell_color := Color("1fa29f")
var trim_color := Color("146669")
const SKIN := Color("925639")
const GLOVE := Color("48312e")
const HAIR := Color("29212b")
const GOLD := Color("ffb51c")
const INK := Color("303643")

var torso: Node3D
var head: Node3D
var shoulder: Node3D
var elbow: Node3D
var wrist: Node3D
var free_arm: Node3D
var wave := 0.0
var time := 0.0
var material := ShaderMaterial.new()
var mesh_builder := SurfaceTool.new()

static func gather(deck: Node3D) -> void:
	var runner = new()
	runner.name = "TrailRunner"
	deck.add_child(runner)
	runner.position = Vector3(-534,69,7506.4)
	runner.scale = Vector3.ONE*0.01
	runner.build()

func _joint(parent: Node3D, at: Vector3) -> Node3D:
	var pivot := Node3D.new()
	parent.add_child(pivot)
	pivot.position = at
	return pivot

func _finish(parent: Node3D) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh_builder.commit()
	part.material_override = material
	parent.add_child(part)
	mesh_builder.begin(Mesh.PRIMITIVE_TRIANGLES)

func _face(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (c-a).cross(b-a).normalized()
	# Soft sky fill keeps the facets readable with the sun behind the bridge.
	mesh_builder.set_color(color.srgb_to_linear()*(0.93+0.32*normal.y+0.28*normal.x))
	mesh_builder.set_normal(normal)
	for point in [a,b,c]:
		mesh_builder.add_vertex(point)

# Each horizontal section is [height, half width, half depth, x offset, z offset].
func _shape(color: Color, sections: Array, sides := 8) -> void:
	var previous: Array[Vector3] = []
	for j in sections.size():
		var row: Array = sections[j]
		var center := Vector3(row[3],row[0],row[4])
		var ring: Array[Vector3] = []
		for i in sides:
			var angle := TAU*(i+0.5)/sides
			ring.append(center+Vector3(row[1]*sin(angle),0,row[2]*cos(angle)))
		for i in sides:
			var k := (i+1)%sides
			if j == 0:
				_face(center,ring[i],ring[k],color)
			else:
				_face(previous[i],ring[i],previous[k],color)
				_face(previous[k],ring[i],ring[k],color)
			if j == sections.size()-1:
				_face(center,ring[k],ring[i],color)
		previous = ring

func build() -> void:
	material.shader = Shader.new()
	material.shader.code = """
shader_type spatial;
render_mode specular_disabled;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	EMISSION = COLOR.rgb * 0.52;
}
"""
	mesh_builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1,1]:
		var foot: int = 16*s-11
		var stride: int = 11*s
		_shape(INK,[[9,2,2,foot,stride],[55,4,4,15*s-8,stride-2],[83,3,4,13*s-5,stride*0.7+3],
			[121,6,7,10*s-2,3],[154,8,9,8*s,0]])
		_shape(HAIR,[[0,5,11,foot,stride+4],[2,6,12,foot,stride+4]])
		_shape(Color("ff6514"),[[2,6,12,foot,stride+4],[5,6,12,foot,stride+5],[10,5,6,foot,stride],[13,4,4,foot,stride-1]])
	_finish(self)
	torso = _joint(self,Vector3(0,147,0))
	_shape(trim_color,[[-3,19,15,0,0],[4,20,17,0,0]])
	_shape(shell_color,[[-1,20,16,0,0],[7,25,20,0,1],[35,21,16,0,0],
		[59,21,13,0,0],[68,14,11,0,0]],9)
	# Tucked hood, flared collar and short zipper.
	_shape(Color("198d90"),[[55,11,9,0,-9],[66,19,15,0,-13],[77,17,14,0,-12]])
	_shape(shell_color,[[61,14,12,0,0],[77,18,16,0,1]])
	_shape(trim_color,[[44,0.65,1,0,14],[60,0.65,1,0,12],[77,0.65,1,0,16]],4)
	_shape(SKIN,[[68,5,5,0,0],[87,5,5,0,1]])
	_finish(torso)
	head = _joint(torso,Vector3(0,81,1))
	_shape(SKIN,[[0,6,7,0,4],[6,10,11,0,2],[18,11,12,0,1],[23,8,9,0,1]])
	_shape(SKIN,[[8,2,2,0,13],[10,2,3,0,13],[14,1,1,0,12]],5)
	_shape(HAIR,[[1,7,5,0,-7],[12,12,9,0,-4],[23,11,12,0,0]])
	for s in [-1,1]:
		_shape(SKIN,[[6,1,2,s*10,0],[10,2,3,s*10,0],[13,1,2,s*10,0]],6)
		_shape(HAIR,[[12,0.8,0.9,s*4,11.5],[14,0.8,0.9,s*4,11.5]],5)
	_shape(GOLD,[[16,14,15,0,0],[24,14,15,0,-1],[30,10,10,0,-4],[33,5,5,0,-6]])
	_shape(Color("ff9712"),[[15,15,16,0,0],[21,15,16,0,0]])
	_shape(GOLD,[[30,4,4,0,-6],[35,6,6,0,-7],[39,3,3,0,-7]],6)
	_finish(head)
	shoulder = _joint(torso,Vector3(18,59,0))
	free_arm = _joint(torso,Vector3(-18,59,0))
	for arm in [shoulder,free_arm]:
		_shape(shell_color,[[-39,7,7,0,0],[-30,8,8,0,0],[-5,10,10,0,0],[4,7,7,0,0],[7,3,3,0,0]])
		_finish(arm)
		var lower := _joint(arm,Vector3(0,-36,0))
		_shape(shell_color,[[-33,6,6,0,0],[-28,9,9,0,0],[-6,7,8,0,0],[4,6,6,0,0]])
		_shape(trim_color,[[-38,4,4,0,0],[-32,5,5,0,0]])
		_finish(lower)
		var hand := _joint(lower,Vector3(0,-37,0))
		_shape(GLOVE,[[-18,3,2,0,0],[-14,6,3,0,0],[-5,5,3,0,0],[1,3,3,0,0]],6)
		var side := 1 if arm == shoulder else -1
		_shape(GLOVE,[[-11,1,1,7*side,1],[-8,2,2,6*side,1],[-4,2,2,4*side,1]],5)
		_finish(hand)
		if arm == shoulder:
			elbow = lower
			wrist = hand
		else:
			lower.rotation.x = -0.21

func watch(p: Vector3, dt: float) -> void:
	var offset := p-position
	visible = offset.length_squared() < 420.0*420.0
	if not visible: return
	time += dt
	var distance := offset.length()
	var attention := 1.0-smoothstep(95,170,distance)
	wave = move_toward(wave,attention,dt*(2.3 if attention > wave else 0.85))
	var yaw := atan2(offset.x,offset.z)
	rotation.y = lerp_angle(rotation.y,lerp_angle(0.0,yaw,attention),1.0-exp(-dt*6.0))
	var beat := time*8.6
	var reach := wave*(1.0+0.08*sin(beat*0.5))
	torso.rotation.z = -0.035-0.07*reach
	torso.rotation.x = 0.035*sin(time*2.2)-0.10*reach
	head.rotation.x = -0.09-clampf((offset.y-2.3)/maxf(distance,1.0),-0.55,0.6)*wave
	head.rotation.y = 0.30*sin(time*1.3)*(1.0-wave)
	free_arm.rotation.z = -0.24-0.26*reach
	free_arm.rotation.x = 0.30*reach
	shoulder.rotation.x = -0.23*reach
	shoulder.rotation.z = lerpf(0.24,2.56+0.10*sin(beat),wave)
	elbow.rotation.z = wave*(0.40+0.39*sin(beat-0.35))
	wrist.rotation.z = 0.36*wave*sin(beat-0.82)
