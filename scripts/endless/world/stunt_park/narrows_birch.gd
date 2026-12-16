extends RefCounted
## Two silver birch habits for the Narrows. Leaves are small folded blades
## along pendant twigs. A tree shares its stem and leaf sway at the same root.
const Wood = preload("res://shaders/layered_tree_wood.gdshader")
const GOLD := Color(1.0,0.675,0.048)
const AMBER := Color(0.94,0.37,0.016)
const LEMON := Color(1.0,0.87,0.18)
const BARK := Color(0.88,0.835,0.73)
const TWIG := Color(0.165,0.108,0.067)
const MARK := Color(0.064,0.054,0.044)

var _rng := RandomNumberGenerator.new()
var _wood_count := 0
var _leaf_count := 0
var _wood := SurfaceTool.new()
var _leaves := SurfaceTool.new()

func grow(variant: int) -> Array[Mesh]:
	_rng.seed = 24837 + variant*315
	_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	_leader(Vector3.ZERO,0.0,13.4,0.177,17)
	# The smaller stem forks off low in one habit, higher in the other.
	var y := 0.42 if variant==0 else 3.6
	var fork := _stem(Vector3.ZERO,Vector3.RIGHT,13.4,y/13.4)
	_leader(fork,2.65,10.8-y,0.107,8)
	return [_finish(_wood,false),_finish(_leaves,true)]

static func _finish(tool: SurfaceTool, foliage: bool) -> Mesh:
	var mat := ShaderMaterial.new()
	mat.shader = Wood
	mat.set_shader_parameter("conifer_sway",true)
	mat.set_shader_parameter("conifer_height",14.0)
	if foliage: mat.set_shader_parameter("foliage_transmission",0.58)
	tool.set_material(mat)
	return tool.commit()

static func _axis(a: float) -> Vector3:
	return Vector3(cos(a),0,sin(a))

static func _stem(root: Vector3, lean: Vector3, h: float, t: float) -> Vector3:
	return root+Vector3.UP*h*t+lean*1.53*pow(t,1.2)+lean.cross(Vector3.UP)*sin(t*6.5)*0.17

func _leader(root: Vector3, angle: float, h: float, radius: float, count: int) -> void:
	var lean := _axis(angle)
	var start := root
	for i in 16:
		var t := (i+1)/16.0
		var tip := _stem(root,lean,h,t)
		var r := radius*(1.0-0.93*t)
		var base := MARK if i==0 and root.y<1.0 else BARK
		_tube(start,tip,r+radius*0.062,r,base,BARK,8)
		if i<11:
			# Interrupted dark lenticels across the sunlit paper bark.
			for j in 3:
				var n := _axis(_rng.randf()*TAU)
				var tangent := n.cross(Vector3.UP)
				var pos := start.lerp(tip,_rng.randf_range(0.1,0.9))+n*r
				var arm := tangent*r*_rng.randf_range(0.31,0.85)
				_wood.set_normal(n)
				_wood.set_color(MARK)
				_wood.add_vertex(pos-arm-n*r*0.22)
				_wood.add_vertex(pos+Vector3.UP*r*0.39+n*r*0.08)
				_wood.add_vertex(pos+arm-n*r*0.25)
				for k in 3: _wood.add_index(_wood_count+k)
				_wood_count += 3
		start = tip
	for i in count:
		var f := (i+_rng.randf_range(0.0,0.6))/count
		var t := lerpf(0.36,0.96,f)
		var p := _stem(root,lean,h,t)
		var dir := _axis(angle+2.4*i+_rng.randf_range(-0.44,0.44))
		var width := (0.74+1.48*sin(PI*(0.24+0.76*f)))*_rng.randf_range(0.78,1.16)
		var shoulder := p+dir*width*0.53+Vector3.UP*_rng.randf_range(0.65,1.32)
		var tip := shoulder+dir*width*0.47+Vector3.UP*_rng.randf_range(0.24,0.83)
		var r := radius*(1.0-0.63*t)*0.43
		_tube(p,shoulder,r,r*0.61,BARK,TWIG,5)
		_tube(shoulder,tip,r*0.65,0.014,TWIG,TWIG,4)
		for j in 5:
			var turn := dir.rotated(Vector3.UP,(j-2)*0.71+_rng.randf_range(-0.21,0.21))
			var origin := shoulder.lerp(tip,1.0-0.41*absf(j-2))
			_spray(origin,turn)

func _tube(a: Vector3, b: Vector3, ra: float, rb: float, ca: Color, cb: Color, sides: int) -> void:
	var d := (b-a).normalized()
	var x := d.cross(Vector3.FORWARD if absf(d.z)<0.9 else Vector3.RIGHT).normalized()
	var z := d.cross(x)
	var offset := _wood_count
	_wood_count += sides*2
	for i in sides:
		var angle := i*TAU/sides
		var normal := x*cos(angle)+z*sin(angle)
		_wood.set_normal(normal)
		_wood.set_color(ca)
		_wood.add_vertex(a+normal*ra)
		_wood.set_color(cb)
		_wood.add_vertex(b+normal*rb)
	for i in sides:
		var u := offset+2*i
		var v := offset+2*((i+1)%sides)
		for k in [u,u+1,v,v,u+1,v+1]: _wood.add_index(k)

func _spray(start: Vector3, dir: Vector3) -> void:
	var mid := start+dir*_rng.randf_range(0.28,0.66)+Vector3.UP*_rng.randf_range(0.08,0.49)
	var end := mid+dir*_rng.randf_range(0.16,0.52)-Vector3.UP*_rng.randf_range(0.16,0.86)
	_tube(start,mid,0.019,0.013,TWIG,TWIG,3)
	_tube(mid,end,0.013,0.005,TWIG,TWIG,3)
	var light := clampf((mid.y-5.0)*0.084+_rng.randf_range(-0.16,0.34),0,1)
	for i in 17:
		var phase := _rng.randf()*TAU
		var reach := _axis(phase)
		var f := (i+_rng.randf())/17.0
		var p := start.lerp(mid,f*2.0) if f<0.5 else mid.lerp(end,f*2.0-1.0)
		var long := (reach+Vector3.UP*_rng.randf_range(-1.3,0.55)).normalized()*_rng.randf_range(0.265,0.46)
		var side := reach.cross(Vector3.UP)*long.length()*_rng.randf_range(0.37,0.56)
		var value := light+_rng.randf_range(-0.37,0.41)
		var tint := AMBER.lerp(GOLD,smoothstep(-0.2,0.54,value)).lerp(LEMON,smoothstep(0.61,1.38,value))
		# A raised vein catches light. Give both faces the soft normals of
		# the spray to retain colour when looking up through the tree.
		var vein := p+long*0.41+Vector3.UP*0.046
		var normal := (reach*0.5+Vector3.UP).normalized()
		var offset := _leaf_count
		_leaf_count += 5
		_leaves.set_normal(normal)
		_leaves.set_color(tint.darkened(0.08))
		_leaves.add_vertex(p)
		_leaves.set_color(tint)
		_leaves.add_vertex(p+long*0.36+side)
		_leaves.add_vertex(vein)
		_leaves.set_normal((normal+reach*0.33).normalized())
		_leaves.add_vertex(p+long*0.36-side)
		_leaves.add_vertex(p+long)
		for k in [0,1,2,0,2,3,1,4,2,2,4,3]: _leaves.add_index(offset+k)
