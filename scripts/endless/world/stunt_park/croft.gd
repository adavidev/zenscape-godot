extends RefCounted
## Strand crofts in metres. One vertex-coloured surface per house.

var _surface := SurfaceTool.new()

static func build(index: int, mat: Material) -> ArrayMesh:
	var house := new()
	house._surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	house._surface.set_material(mat)
	house._make(index)
	house._surface.index()
	return house._surface.commit()

func _make(index: int) -> void:
	var lime := Color(["fffbee","f5efdc","fff7e9"][index]).srgb_to_linear()
	var door := Color(["286063","984633","3b5769"][index]).srgb_to_linear()
	var slate := Color(["45505a","4f5658","404953"][index]).srgb_to_linear()
	var stone := Color("736f64").srgb_to_linear()
	_box(Vector3(0,1.41,0), Vector3(2.55,1.76,4.16), lime)
	_box(Vector3(0,0.04,0), Vector3(2.61,0.53,4.21), stone)
	for sign_side in [-1.0,1.0]:
		var s: float = sign_side
		var z := 4.16*s
		var peak := Vector3(0,5.32,z)
		_tri(Vector3(2.55*s,3.17,z), Vector3(-2.55*s,3.17,z), peak, lime)
		_window(Vector3(0,1.88,z), Basis(Vector3.UP, PI if s < 0 else 0.0))
		_box(Vector3(0,4.12,z), Vector3(0.17,0.29,0.02), slate)
		# Overlapping slate courses, mortared skews at the gable ends.
		var slope := Basis(Vector3.BACK,-s*atan2(2.15,2.55))
		for row in 9:
			var pos := Vector3(0,5.32,0)+slope*Vector3(s*(row+0.5)*0.39,0,0)
			var pitch := slope*Basis(Vector3.BACK,-s*0.065)
			_box(pos,Vector3(0.21,0.107,4.19),slate*0.74,pitch)
			# Stagger the lighter slate faces, keeping the underside continuous.
			for tile in 15:
				var centre := -4.06+0.58*tile+0.29*(row%2)
				var start := maxf(-4.06,centre-0.284)
				var end := minf(4.06,centre+0.284)
				if end <= start: continue
				var tone := 1.11+0.18*sin(tile*25.6+row*1.8+index)
				var a := pos+pitch*Vector3(-0.207,0.112,start)
				var b := pos+pitch*Vector3(0.207,0.112,start)
				var depth := Vector3.BACK*(end-start)
				_tri(a,b,b+depth,slate*tone)
				_tri(a,b+depth,a+depth,slate*tone)
		for end in [-4.15,4.15]:
			_box(Vector3(1.32*s,4.21,end),Vector3(1.75,0.16,0.11),lime*0.84,slope)
		_box(Vector3(0,5.5,3.91*s),Vector3(0.4,0.53,0.31),lime)
		_box(Vector3(0,6.04,3.91*s),Vector3(0.46,0.09,0.38),stone)
		_box(Vector3(0,6.31,3.91*s),Vector3(0.17,0.19,0.17),Color("814e39").srgb_to_linear())
		_box(Vector3(0,6.51,3.91*s),Vector3(0.20,0.06,0.20),slate)
		var wall := Basis(Vector3.UP,s*PI/2)
		var x := 2.55*s
		for dz in [-2.53,2.53]:
			_window(Vector3(x,1.88,dz),wall)
		if s > 0.0:
			_window(Vector3(x,1.88,0),wall)
			continue
		var offset := 0.35*(index-1)
		_box(Vector3(x,1.33,offset),Vector3(0.04,1.18,0.61),slate)
		_box(Vector3(x-0.05,1.30,offset),Vector3(0.04,1.13,0.53),door)
		for y in [0.67,1.62,2.33]:
			_box(Vector3(x-0.11,y,offset),Vector3(0.03,0.05,0.52),door*1.5)
		_box(Vector3(x-0.15,1.31,offset+0.39),Vector3(0.05,0.05,0.05),Color("d5a767").srgb_to_linear())
		_box(Vector3(x,2.57,offset),Vector3(0.14,0.08,0.72),lime*0.79)
		_box(Vector3(x,0.19,offset),Vector3(0.44,0.18,0.72),stone)
	_box(Vector3(0,5.43,0),Vector3(0.16,0.10,4.12),slate*1.5)

func _window(p: Vector3, wall: Basis) -> void:
	var trim := Color("cecabb").srgb_to_linear()
	_box(p,Vector3(0.50,0.69,0.018),Color("222e39").srgb_to_linear(),wall)
	_box(p+wall*Vector3(0,0.30,0.018),Vector3(0.43,0.29,0.01),Color("415662").srgb_to_linear(),wall)
	_box(p+wall*Vector3(0,0,0.038),Vector3(0.026,0.64,0.024),trim,wall)
	_box(p+wall*Vector3(0,0,0.038),Vector3(0.48,0.034,0.028),trim,wall)
	_box(p+wall*Vector3(0,-0.73,0),Vector3(0.59,0.064,0.15),trim,wall)

func _box(p: Vector3, half_size: Vector3, colour: Color, axes := Basis.IDENTITY) -> void:
	var edges := [axes.x*half_size.x,axes.y*half_size.y,axes.z*half_size.z]
	for i in 3:
		var u: Vector3 = edges[(i+1)%3]
		var v: Vector3 = edges[(i+2)%3]
		for s in [-1.0,1.0]:
			var q: Vector3 = p+edges[i]*s
			var w: Vector3 = v*s
			_tri(q-u-w,q-u+w,q+u+w,colour)
			_tri(q-u-w,q+u+w,q+u-w,colour)

func _tri(a: Vector3, b: Vector3, c: Vector3, colour: Color) -> void:
	_surface.set_normal((c-a).cross(b-a).normalized())
	_surface.set_color(colour)
	_surface.add_vertex(a)
	_surface.add_vertex(b)
	_surface.add_vertex(c)
