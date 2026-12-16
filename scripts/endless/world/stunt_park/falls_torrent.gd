extends RefCounted
## The two channels of the Great Falls. Each column follows the water from
## the run-in over the lip, down its own ballistic arc and into the pool.
const Frame = preload("res://scripts/endless/world/stunt_park/great_falls.gd")
const FALL = preload("res://shaders/falls_torrent.gdshader")
const BOIL = preload("res://shaders/falls_torrent_pool.gdshader")
const RUN := 24
const FLIGHT := 104
const RETURN := 5

static func build(parent: Node3D, field: RefCounted, grain: Texture2D = null) -> void:
	var root := Node3D.new()
	root.name = "GreatFallsTorrent"
	root.transform = Transform3D(Frame.basis(),Frame.pos(0.0,0.0,0.0))
	parent.add_child(root)
	for west in [true,false]:
		var lip := Vector2(-62.0,3.0) if west else Vector2(18.5,59.0)
		var count := ceili(lip.y-lip.x)*2
		var side := "West" if west else "East"
		_add(root,side+"Pour",_pour(lip,count,west),FALL,grain,west)
		_add(root,side+"Impact",_impact(field,lip,count,west),BOIL,grain,west)

static func _add(parent: Node3D, label: String, mesh: Mesh, shader: Shader, grain: Texture2D, west: bool) -> void:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("broad",west)
	if grain != null: material.set_shader_parameter("grain",grain)
	if shader == BOIL: material.render_priority = 2
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.extra_cull_margin = 6.0
	parent.add_child(part)

# Rock ribs divide the lip into several currents with different momentum.
# The narrow inner edge of the east chute holds back in the spire's lee.
static func _throw(x: float, west: bool) -> float:
	var rough := 0.91*sin(1.3*x)+0.54*cos(2.31*x)+0.25*sin(4.5*x)
	if west:
		# The last current curls around the western toe. Keep its return
		# behind the rock as the wider sheet arcs out in front.
		var full := 21.0+2.52*sin(0.33*x+0.5)+1.26*sin(0.76*x)+rough
		return lerpf(full,7.4+0.48*rough,smoothstep(-6.0,3.0,x))
	return 10.3+7.1*smoothstep(23.0,33.0,x)+1.36*cos(0.56*x)+rough*0.68

static func _pour(lip: Vector2, count: int, west: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(-RETURN,count+RETURN+1):
		# Tuck the two end faces back into the bank to seal the sides.
		var back := float(maxi(0,maxi(-i,i-count)))/RETURN
		var u := clampf(float(i)/count,0.0,1.0)
		var x := lerpf(lip.x,lip.y,u)
		var side := signf(u-0.5)
		var d := _throw(x,west)
		var start := -0.052*x-1.4+0.68*sin(x*0.43)+0.29*cos(x*1.2)
		var h := 227.92+0.18*sin(x*0.47)+0.13*cos(x*1.28)
		var rib := d/22.0
		var fan := (2.0*u-1.0)*1.6+sin(x*0.36)*0.7
		if west: fan -= 6.8*smoothstep(-9.0,3.0,x)
		for j in range(-RUN,FLIGHT+1):
			# Time from crest. Increase row density with speed near the foot.
			var f := maxf(0.0,float(j)/FLIGHT)
			var t := 4.0*(1.5*f-0.5*f*f)
			var z := start+d*t/3.78
			var y := h-4.905*t*t
			var drift := fan*f+side*back*(1.2+0.8*f)
			var normal := Vector3(0.0,d/3.78,9.81*t).normalized()
			if j<0:
				z = start+j
				y = lerpf(227.45-0.052*z-0.5,h,smoothstep(-RUN,0,j))
				# Flatten the last few metres where the high water joins.
				y -= 0.05*j*smoothstep(-RUN,0,j)
				t = j/6.0
			z -= back*(maxf(0.0,z-start)+6.0*smoothstep(-RUN,0,j))
			st.set_normal(normal)
			st.set_uv(Vector2(x,t))
			st.set_uv2(Vector2(rib,back))
			st.add_vertex(Vector3(x+drift,y,z))
	return _grid(st,count+2*RETURN,RUN+FLIGHT)

static func _impact(field: RefCounted, lip: Vector2, count: int, west: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 44
	for i in count+1:
		var u := float(i)/count
		var x := lerpf(lip.x-4.0,lip.y+4.0,u)
		var plunge := _throw(clampf(x,lip.x,lip.y),west)-1.4-0.052*x
		for j in rows+1:
			var z := plunge-10.0+j
			# The foam apron reaches under the curtain. Keep those rows
			# down in the pool even under the steepest section of the lip.
			var at := Frame.pos(x,0.0,maxf(z,6.0))
			var y: float = field.river_y(at.x,at.z)
			if not is_finite(y): y = 158.0-z*0.045
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(x,z))
			st.set_uv2(Vector2(z-plunge,minf(u,1.0-u)*(lip.y-lip.x+8.0)))
			st.add_vertex(Vector3(x,y+0.16,z))
	return _grid(st,count,rows)

static func _grid(st: SurfaceTool, columns: int, rows: int) -> ArrayMesh:
	var stride := rows+1
	for i in columns:
		for j in rows:
			var a := i*stride+j
			for k in [a,a+stride,a+1,a+1,a+stride,a+stride+1]:
				st.add_index(k)
	return st.commit()
