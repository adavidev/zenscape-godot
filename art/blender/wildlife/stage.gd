extends "res://tools/harness/look_views.gd"
# Wilderness, seed 1, at 720,480. The river runs southwest here.
var animals: Node3D
const UPSTREAM := Vector3(0.83205,0,-0.5547)
const CROSS := Vector3(0.5547,0,0.83205)

func ground(x: float,z: float) -> Vector3:
	return Vector3(x,study.field.height(x,z),z)

func animal(id: String, pos: Vector3, facing: Vector3) -> void:
	var actor: Node3D = pose_mesh(id)
	animals.add_child(actor)
	actor.position = pos
	actor.rotation.y = atan2(-facing.z,facing.x)

func pair(at: Vector3) -> void:
	for sign_x in [-1.0,1.0]:
		var p := at + Vector3(0.33,0,0.085)*float(sign_x)
		p.y = study.field.river_y(p.x,p.z)
		animal("drake" if sign_x > 0 else "hen",p,UPSTREAM+CROSS*(0.45 if sign_x > 0 else 1.35))

		var patch := MeshInstance3D.new()
		var sheet := PlaneMesh.new()
		sheet.size = Vector2(1.16,0.72)
		patch.mesh = sheet
		animals.add_child(patch)
		patch.position = p + Vector3(-0.055,0.009,0)
		var dx: float = study.field.river_y(p.x+0.5,p.z)-study.field.river_y(p.x-0.5,p.z)
		var dz: float = study.field.river_y(p.x,p.z+0.5)-study.field.river_y(p.x,p.z-0.5)
		patch.rotation = Vector3(-dz,0,dx)
		var ripple := ShaderMaterial.new()
		ripple.shader = Shader.new()
		ripple.shader.code = """
shader_type spatial;
render_mode unshaded, depth_draw_never;
void fragment(){
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p) + 0.026*sin(12.0*p.x+3.0*p.y) + .018*cos(20.0*p.y);
	float rim = 1.0-smoothstep(.004,.043,abs(r-.56));
	rim += .48*(1.0-smoothstep(.006,.032,abs(r-.81)));
	float glint = rim * (.54+.43*sin(17.0*p.x+6.0*p.y));
	ALBEDO = mix(vec3(.009,.015,.008),vec3(.58,.65,.56),glint);
	ALPHA = .49*(1.0-smoothstep(.24,.56,r)) + .20*glint;
}
"""
		patch.material_override = ripple

func aim(n: String) -> void:
	if is_instance_valid(animals): animals.free()
	animals = Node3D.new()
	study.add_child(animals)
	var cam: Camera3D = study.camera
	var water := Vector3(722,study.field.river_y(722,482),482)
	var meadow := ground(713,464)
	var target := water
	var eye := water
	var lens := 32.0
	match n:
		"ducks":
			pair(water)
			target += Vector3(0.04,0.105,0)
			eye += Vector3(0.08,0.31,1.44)
		"elk":
			animal("elk",meadow,UPSTREAM+CROSS*0.27)
			target = meadow + Vector3(0.08,1.51,0)
			eye = meadow + CROSS*6.6 + UPSTREAM*1.85 + Vector3.UP*2.43
			lens = 34.0
		"flock":
			target = water + Vector3.UP*1.4
			animal("flight",target+Vector3(.31,.08,.26),UPSTREAM+CROSS*0.32)
			animal("henflight",target+Vector3(-.58,-.11,-.27),UPSTREAM+CROSS*.38)
			eye = target + Vector3(0.48,1.55,2.35)
			lens = 30.0
		"leap":
			animal("leap",meadow,UPSTREAM+CROSS*0.08)
			target = meadow + Vector3(0.15,2.04,0)
			eye = meadow + CROSS*7.7 + Vector3.UP*2.55
			lens = 32.0
		"portrait":
			animal("elk",meadow,UPSTREAM+CROSS*0.38)
			target = meadow + UPSTREAM*0.45 + Vector3.UP*2.1
			eye = meadow + CROSS*4.1 + UPSTREAM*2.5 + Vector3.UP*2.45
			lens = 33
		"rest":
			pair(water)
			eye += CROSS*1.83 - UPSTREAM*0.17 + Vector3.UP*0.165
			target += Vector3.UP*0.14
			lens = 24
		"start":
			target = water + Vector3.UP*0.28
			animal("launch",water+Vector3(0.29,0.15,0.13),UPSTREAM+CROSS*0.57)
			animal("henalert",water+Vector3(-0.45,0.0,-0.29),UPSTREAM+CROSS*0.12)
			eye = target + Vector3(0.28,0.45,1.68)
		"bend":
			meadow = ground(719,474)
			pair(water + Vector3(1.05,0,-0.5))
			animal("elk",meadow,UPSTREAM+CROSS*1.3)
			target = water + Vector3(-1.15,1.05,-2.65)
			eye = water + Vector3(5.0,1.3,1.25)
			lens = 52
		"wide":
			meadow = ground(719,474)
			pair(water)
			animal("elk",meadow,UPSTREAM+CROSS*0.58)
			target = water + Vector3(-0.75,1.42,-1.9)
			eye = water + Vector3(0.25,1.92,4.7)
			lens = 47.0
		_:
			super.aim(n)
			return
	cam.fov = lens
	cam.near = 0.04
	cam.global_position = eye
	cam.look_at(target,Vector3.UP)


static func pose_mesh(id: String) -> Node3D:
	var bytes := FileAccess.get_file_as_bytes("res://scratch/wildlife/"+id+".pose")
	assert(bytes.size() > 0 and bytes.size()%120 == 0, "Missing pose "+id)
	var n := bytes.size()/40
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = bytes.slice(0,n*12).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = bytes.slice(n*12,n*24).to_vector3_array()
	arrays[Mesh.ARRAY_COLOR] = bytes.slice(n*24).to_color_array()
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
render_mode diffuse_lambert_wrap,cull_disabled;
varying vec3 local;
void vertex(){ local = VERTEX; }
void fragment(){
	vec3 q = local * vec3(95.,305.,330.);
	q.yz += .41*q.x;
	vec3 f = floor(q);
	float grain = fract(sin(dot(f,vec3(35.2,73.6,10.4)))*438.53)-.5;
	float fade = 1.0-smoothstep(.55,2.0,length(fwidth(q)));
	ALBEDO = COLOR.rgb*(1.0+.30*grain*fade);
	ROUGHNESS = .91;
	BACKLIGHT = COLOR.rgb*.32;
	EMISSION = COLOR.rgb*.105;
}
"""
	var node := MeshInstance3D.new()
	node.mesh = m
	node.material_override = mat
	node.name = id
	return node
