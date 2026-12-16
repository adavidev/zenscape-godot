extends Node3D
## A gate faces local +Z. "bunting" leaves the rope ends for stone piers.
const CLOTH := preload("res://shaders/flight_flags.gdshader")
const HALF_SPAN := 12.0
const TIE := 19.0
const SAG := 3.0
const COLORS := ["ce3828","e9ab30","197978","f4dea6","9d3857","355c8d"]
const ROPE := Color("be8a4d")

func setup(kind: String, wind: Vector2) -> void:
	var sock := kind == "sock"
	var line := kind in ["line","bunting"]
	var direction := wind.normalized() if not wind.is_zero_approx() else Vector2.RIGHT
	var frame := SurfaceTool.new()
	var flags := SurfaceTool.new()
	frame.begin(Mesh.PRIMITIVE_TRIANGLES)
	flags.begin(Mesh.PRIMITIVE_TRIANGLES)
	if sock:
		_post(frame,0,false)
		_sock(frame,flags,direction)
	elif kind != "bunting":
		for side in [-1,1]:
			_post(frame,side,line)
	if line:
		var path := PackedVector3Array()
		for i in 49:
			path.append(_point(i/48.0))
		_tube(frame,path,0.15,ROPE,8)
		for i in 15:
			_panel(flags,i,true,direction)
	elif not sock:
		for i in 2:
			_panel(flags,i,false,direction)
	var wood := StandardMaterial3D.new()
	wood.vertex_color_use_as_albedo = true
	wood.roughness = 0.96
	wood.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add(frame,wood)
	var dye := ShaderMaterial.new()
	dye.shader = CLOTH
	dye.set_shader_parameter("line",line)
	dye.set_shader_parameter("sock",sock)
	dye.set_shader_parameter("wind",direction)
	_add(flags,dye).extra_cull_margin = 4.0

func _add(st: SurfaceTool, mat: Material) -> MeshInstance3D:
	st.generate_normals()
	var part := MeshInstance3D.new()
	part.mesh = st.commit()
	part.material_override = mat
	add_child(part)
	return part

func _point(t: float) -> Vector3:
	return Vector3((2.0*t-1.0)*HALF_SPAN,TIE-4.0*SAG*t*(1.0-t),0.0)

# A tapered trunk with a split top, wound lashings and crossed stays.
func _post(st: SurfaceTool, side: int, line: bool) -> void:
	var base := Vector3(side*HALF_SPAN,0,0)
	var top := 20.2 if line else 21.0
	var ring := PackedVector3Array()
	for h in [-4.0,0.0,6.0,13.0,top]:
		var next := PackedVector3Array()
		for k in 10:
			var a := TAU*k/10.0
			var r: float = (0.68-0.013*h)*(1.0+0.075*sin(k*23.6))
			var tip := 0.34*sin(k*17.1+side) if h == top else 0.0
			next.append(base+Vector3(r*cos(a),h+tip,r*sin(a)))
		for k in 10:
			var j := (k+1)%10
			var tone := Color("895234").darkened(0.16*sin(k*8.2+side)).srgb_to_linear()
			st.set_color(tone)
			if not ring.is_empty():
				for p in [ring[k],ring[j],next[j],ring[k],next[j],next[k]]:
					st.add_vertex(p)
			if h == top:
				for p in [next[k],next[j],base+Vector3.UP*h]:
					st.add_vertex(p)
		ring = next
	var ties := [1.8,11.4,TIE] if line else [1.8,11.4,14.8,TIE]
	for h in ties:
		var coil := PackedVector3Array()
		for j in 49:
			var a := TAU*j/12.0
			var r: float = 0.76-0.013*h
			coil.append(base+Vector3(r*cos(a),h+(j-24)*0.016,r*sin(a)))
		_tube(st,coil,0.108,ROPE,6)
		_tube(st,PackedVector3Array([coil[0],coil[1]+Vector3(0.13,0.35,0.1),coil[38]]),0.1,ROPE,6)

# Build each tube from rings perpendicular to its path.
func _tube(st: SurfaceTool, path: PackedVector3Array, radius: float, color: Color, sides: int) -> void:
	var prev := PackedVector3Array()
	var axis := Vector3.UP
	for j in path.size():
		var tangent := (path[mini(j+1,path.size()-1)]-path[maxi(0,j-1)]).normalized()
		var cross_axis := tangent.cross(axis).normalized()
		axis = cross_axis.cross(tangent).normalized()
		var ring := PackedVector3Array()
		for k in sides:
			var a := TAU*k/sides
			ring.append(path[j]+radius*(axis*cos(a)+cross_axis*sin(a)))
		if j > 0:
			for k in sides:
				var i := (k+1)%sides
				st.set_color(color.darkened(0.13*((j+k)%2)).srgb_to_linear())
				for p in [prev[k],ring[k],ring[i],prev[k],ring[i],prev[i]]:
					st.add_vertex(p)
		prev = ring

# Three bridle cords hold the open hoop. Keep the sleeve hollow at both ends.
func _sock(frame: SurfaceTool, cloth: SurfaceTool, wind: Vector2) -> void:
	var axis := Vector3(wind.x,0,wind.y)
	var across := axis.cross(Vector3.UP)
	var swivel := Vector3.UP*TIE
	var mouth := swivel+axis*3.2
	var rim := PackedVector3Array()
	const SIDES := 24
	const ROWS := 40
	for k in SIDES+1:
		var a := TAU*k/SIDES
		var point := mouth+2.25*(Vector3.UP*cos(a)+across*sin(a))
		rim.append(point)
		if k%8 == 0 and k<SIDES:
			_tube(frame,PackedVector3Array([swivel,point]),0.085,ROPE,6)
	_tube(frame,rim,0.14,ROPE,8)
	for j in ROWS+1:
		var u := float(j)/ROWS
		for k in SIDES+1:
			var v := float(k)/SIDES
			var p := mouth+axis*(u*16.0)+(rim[k]-mouth)*(1.0-0.62*u)
			p.y -= 2.2*u*u
			cloth.set_uv(Vector2(u,v))
			cloth.set_color(Color("e63e22").srgb_to_linear())
			cloth.add_vertex(p)
			if j>0 and k>0:
				var b := j*(SIDES+1)+k
				var a := b-SIDES-1
				for i in [a-1,b-1,b,a-1,b,a]:
					cloth.add_index(i)

func _panel(st: SurfaceTool, index: int, line: bool, wind: Vector2) -> void:
	var columns := 8 if line else 44
	var rows := 12
	var tone := Color(COLORS[(index*5+2)%COLORS.size()]) if line else Color("e03422")
	var offset := index*(columns+1)*(rows+1)
	for j in rows+1:
		var v := float(j)/rows
		for k in columns+1:
			var u := float(k)/columns
			var p: Vector3
			var uv := Vector2(u,v)
			if line:
				p = _point((index+0.06+0.88*u)/15.0)
				var drop := 2.7+0.47*sin(index*7.0)+0.16*sin(k*3.7+index)
				p.y -= drop*v
			else:
				var reach := 14.0-5.9*(1.0-absf(2.0*v-1.0))
				p = Vector3((2*index-1)*HALF_SPAN,TIE-4.2*v,0)
				uv.x *= reach/14.0
				p += Vector3(wind.x,0,wind.y)*(0.38+u*reach)
			st.set_color(tone.srgb_to_linear())
			st.set_uv(uv)
			st.set_uv2(Vector2(index,0))
			st.add_vertex(p)
	for j in rows:
		for k in columns:
			var a := offset+j*(columns+1)+k
			var b := a+columns+1
			for i in [a,b,b+1,a,b+1,a+1]:
				st.add_index(i)
