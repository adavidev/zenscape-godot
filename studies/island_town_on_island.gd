extends Node3D
## The island town's buildings on a baked island (the world thread's
## islandgen bake, island.json: grid, layers, plots): the land as a mesh
## coloured by its terrain, the sea, the olives and cypresses, and on every
## plot a building laid out by scripts/island_town/med_dresser.gd, turned by
## the plot's `yaw` about its middle so the houses run along the contours
## and face down the hill. A quick look, not the game: the city builder
## (studies/island_city.tscn) is where plots are placed.
##   --island=NAME|PATH (a bake under assets/islands/, test_island by
##   default, or an island.json), --village=N (frame village N; --near=K
##   brings the camera K of the way in, --lift=K raises it K times),
##   --cam=x,y,z --look=x,y,z, --shot=PATH (save a still and quit),
##   --export=DIR (write DIR/<shape>.json, the pieces' poses for the web
##   preview, and DIR/kit.glb, the pieces, then quit; `_export`).

const Dresser = preload("res://scripts/island_town/med_dresser.gd")
const Town = preload("res://scripts/island_town/med_town.gd")
const LaunchArgs = preload("res://scripts/launch_args.gd")

## Land mesh: every STRIDE-th grid cell.
const STRIDE := 2
const TERRAIN_COLOURS := {"sea":Color("cdbf98"),"beach":Color("e6d6a8"),"cliff":Color("9c9280"),
	"terrace":Color("9a9a5c"),"buildable":Color("b3a46e"),"rock":Color("a39885"),"harbor":Color("b9b2a2")}

var grid: Dictionary
var heights: Array
var w := 0
var h := 0
var cell := 3.0
var ox := 0.0
var oz := 0.0
var sea_y := -40.0
var town: Node3D
var placed := []   # [building, corner] for --export

func _ready() -> void:
	var path := "res://assets/islands/test_island/island.json"
	var village := 0
	var near := 1.0
	var lift := 1.0
	var shot := ""
	var export_dir := ""
	var cam_at = null
	var look_at_p = null
	for a in LaunchArgs.user_args():
		if a.begins_with("--island="):
			path = a.get_slice("=",1)
			# A bake's name under assets/islands/, as the world stamp takes it.
			if not path.ends_with(".json"): path = "res://assets/islands/%s/island.json" % path
		if a.begins_with("--village="): village = int(a.get_slice("=",1))
		if a.begins_with("--near="): near = float(a.get_slice("=",1))
		if a.begins_with("--lift="): lift = float(a.get_slice("=",1))
		if a.begins_with("--shot="): shot = a.get_slice("=",1)
		if a.begins_with("--export="): export_dir = a.get_slice("=",1)
		if a.begins_with("--cam="): cam_at = _vec(a)
		if a.begins_with("--look="): look_at_p = _vec(a)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	grid = data.grid
	w = int(grid.width)
	h = int(grid.height)
	cell = float(grid.cellSize)
	ox = float(grid.engine.worldOriginX)
	oz = float(grid.engine.worldOriginZ)
	sea_y = float(grid.engine.seaY)
	heights = data.layers.height
	_light()
	_land(data)
	_trees(data)
	town = Town.new()
	add_child(town)
	var t0 := Time.get_ticks_msec()
	var n := _plots(data)
	print("island %s: %d buildings in %d ms, %s" % [data.get("shape",""),n,Time.get_ticks_msec()-t0,town.counts()])
	if export_dir != "":
		_export(data,export_dir)
		get_tree().quit()
		return
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.far = 6000.0
	add_child(cam)
	var vs: Array = data.get("villages",[])
	var focus := Vector3.ZERO
	if not vs.is_empty():
		var v: Dictionary = vs[clampi(village,0,vs.size()-1)]
		focus = Vector3(ox+v.x*cell,height_at(ox+v.x*cell,oz+v.y*cell)+sea_y,oz+v.y*cell)
	# A village is seen from down its hill, looking up at its houses.
	var fx := focus.x
	var fz := focus.z
	var grad := Vector2(height_at(fx+6,fz)-height_at(fx-6,fz),height_at(fx,fz+6)-height_at(fx,fz-6))
	var down := -grad.normalized() if grad.length() > 0.01 else Vector2(0,1)
	var view := focus+Vector3(down.x*95.0,48.0*lift,down.y*95.0)*near
	cam.position = cam_at if cam_at != null else (view if village >= 0 else Vector3(380,420,700))
	cam.look_at(look_at_p if look_at_p != null else (focus+Vector3(0,6,0) if village >= 0 else Vector3(0,0,0)))
	cam.current = true
	if shot != "": _shoot(shot)

func height_at(x: float, z: float) -> float:
	var gx := clampf((x-ox)/cell,0.0,w-1.001)
	var gz := clampf((z-oz)/cell,0.0,h-1.001)
	var i := int(gx)
	var j := int(gz)
	var u := gx-i
	var v := gz-j
	var a: float = heights[j*w+i]
	var b: float = heights[j*w+i+1]
	var c: float = heights[(j+1)*w+i]
	var d: float = heights[(j+1)*w+i+1]
	return lerpf(lerpf(a,b,u),lerpf(c,d,u),v)

func _plots(data: Dictionary) -> int:
	var r := RandomNumberGenerator.new()
	r.seed = int(data.get("seed",1))
	var terrain: Array = data.layers.terrain
	var legend: Array = data.legend.terrain
	var vs: Array = data.get("villages",[])
	var chapel_for := {}
	var n := 0
	for p: Dictionary in data.plots:
		var rect: Dictionary = p.rect
		var pw := int(rect.w)
		var ph := int(rect.h)
		var yaw := float(p.get("yaw",0.0))
		var turn := Basis(Vector3.UP,yaw)
		var mid := Vector3(ox+(rect.x+(pw-1)*0.5)*cell,0.0,oz+(rect.y+(ph-1)*0.5)*cell)
		var corner := mid-turn*Vector3((pw-1)*cell*0.5,0.0,(ph-1)*cell*0.5)
		var hs := []
		for y in range(ph):
			for x in range(pw):
				var c := Dresser.cell_at(corner,yaw,cell,x,y)
				hs.append(height_at(c.x,c.z))
		var plot := p.duplicate()
		plot.heights = hs
		plot.cellSize = cell
		# Turned, the plot's own N side looks up the hill (its S down it):
		# the lane is uphill, the view downhill.
		plot.entranceEdge = "N"
		plot.roadCell = {"x":rect.x+pw/2,"y":rect.y-1}
		plot.edgeHints = {"N":"road","S":"open","E":"plot","W":"plot"}
		var t := int(terrain[int(rect.y)*w+int(rect.x)])
		var kind := "house"
		var near_v := -1
		var best := 1e9
		for k in range(vs.size()):
			var dd := Vector2(vs[k].x-rect.x,vs[k].y-rect.y).length()
			if dd < best:
				best = dd
				near_v = k
		if legend[t] == "harbor" or float(p.baseHeight) < 4.0: kind = "harbor_shed"
		elif near_v >= 0 and not chapel_for.has(near_v) and best < 14.0:
			kind = "chapel"
			chapel_for[near_v] = true
		else:
			var roll := r.randf()
			if roll < 0.08: kind = "market"
			elif roll < 0.16: kind = "workshop"
			elif roll < 0.24 and best > 25.0: kind = "farmhouse"
		plot.buildingType = kind
		var b := Dresser.dress(plot)
		if b.is_empty(): continue
		town.add(b,corner+Vector3(0,sea_y,0))
		placed.append([b,corner+Vector3(0,sea_y,0)])
		n += 1
	town.commit()
	return n

func _land(data: Dictionary) -> void:
	var terrain: Array = data.layers.terrain
	var road: Array = data.layers.road
	var legend: Array = data.legend.terrain
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(0,h-STRIDE,STRIDE):
		for i in range(0,w-STRIDE,STRIDE):
			var k := j*w+i
			var col: Color = TERRAIN_COLOURS.get(legend[int(terrain[k])],Color.GRAY)
			if int(road[k]) != 0: col = Color("d9cfb8")
			col = col.darkened(0.04*sin(i*1.3+j*0.7))
			var q := []
			for c in [Vector2i(i,j),Vector2i(i+STRIDE,j),Vector2i(i+STRIDE,j+STRIDE),Vector2i(i,j+STRIDE)]:
				q.append(Vector3(ox+c.x*cell,float(heights[c.y*w+c.x])+sea_y,oz+c.y*cell))
			st.set_color(col)
			for n in [0,1,2,0,2,3]: st.add_vertex(q[n])
	st.generate_normals()
	var land := MeshInstance3D.new()
	land.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_color = Color(0.62,0.58,0.5)
	m.roughness = 1.0
	land.material_override = m
	add_child(land)
	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6000,6000)
	sea.mesh = plane
	sea.position = Vector3(0,sea_y+float(grid.get("seaLevel",0))+0.3,0)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color("0e4566")
	sm.roughness = 0.85
	sea.material_override = sm
	add_child(sea)

## Olives, cypresses and pines from the vegetation layer, every third cell.
func _trees(data: Dictionary) -> void:
	var veg: Array = data.layers.vegetation
	var legend: Array = data.legend.vegetation
	var kinds := {"olive":[Color("7d8a5a"),1.4,2.2],"cypress":[Color("3c5a32"),0.7,7.0],"stone_pine":[Color("4f6b3a"),2.6,6.0],"maquis":[Color("6f7a48"),0.9,0.9]}
	var r := RandomNumberGenerator.new()
	r.seed = 9
	for name in kinds:
		var list := []
		for j in range(0,h,3):
			for i in range(0,w,3):
				var k := j*w+i
				if legend[int(veg[k])] != name: continue
				var x := ox+i*cell+r.randf_range(-1,1)
				var z := oz+j*cell+r.randf_range(-1,1)
				list.append(Vector3(x,height_at(x,z)+sea_y,z))
		if list.is_empty(): continue
		var spec: Array = kinds[name]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = spec[0]
		mat.roughness = 1.0
		var box: PrimitiveMesh
		if name == "cypress":
			var cone := CylinderMesh.new()
			cone.top_radius = 0.05
			cone.bottom_radius = spec[1]
			cone.height = spec[2]
			cone.radial_segments = 6
			cone.rings = 1
			box = cone
		else:
			var crown := SphereMesh.new()
			crown.radius = spec[1]
			crown.height = spec[2] if name != "stone_pine" else spec[2]*0.35
			crown.radial_segments = 7
			crown.rings = 3
			box = crown
		box.material = mat
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = box
		mm.instance_count = list.size()
		for n in range(list.size()):
			var s := r.randf_range(0.8,1.25)
			mm.set_instance_transform(n,Transform3D(Basis(Vector3.UP,r.randf()*TAU).scaled(Vector3.ONE*s),list[n]+Vector3(0,(spec[2]*0.5*s if name != "stone_pine" else spec[2]*0.8*s)+0.2,0)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		add_child(mmi)

func _light() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color("4f86c6")
	mat.sky_horizon_color = Color("c9dcea")
	mat.ground_horizon_color = Color("c9dcea")
	mat.ground_bottom_color = Color("2a4d6e")
	sky.sky_material = mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0,-140.0,0.0)
	sun.light_energy = 1.25
	sun.light_color = Color("fff1dc")
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 900.0
	add_child(sun)

## The web preview's files (three.js, one InstancedMesh a piece part):
## <shape>.json {island, seed, shape, cellSize, instances: [{m, p [x,y,z],
## r (yaw, radians about up, as three.js rotation.y), sy (y stretch, plinths
## only), c "#rrggbb" (the wall tint)}]} in engine world metres (y the
## engine's, the sea at seaY), to the cm; and kit.glb, a node a piece named
## by its id with "/" as "__", each holding "wall" (vertex colours, to take
## the tint by instance colour) and "trim" (vertex colours, untinted).
func _export(data: Dictionary, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var out := []
	for pair in placed:
		var b: Dictionary = pair[0]
		var corner: Vector3 = pair[1]
		var tint: Color = b.get("tint",Color.WHITE)
		for m in b.modules:
			var t := Dresser.pose(b,m,corner)
			var yaw := fposmod(float(b.get("yaw",0.0))+m.rotation*PI*0.5,TAU)
			var e := {"m":m.moduleId,"p":[snappedf(t.origin.x,0.01),snappedf(t.origin.y,0.01),snappedf(t.origin.z,0.01)],
				"r":snappedf(yaw,0.0001),"c":"#"+tint.to_html(false)}
			if m.has("scaleY"): e.sy = snappedf(m.scaleY,0.01)
			out.append(e)
	var doc := {"island":data.get("shape",""),"seed":data.get("seed",0),"shape":data.get("shape",""),"cellSize":cell,"instances":out}
	var name := str(data.get("shape","island"))
	var f := FileAccess.open(dir.path_join(name+".json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(doc,"",false))
	f.close()
	print("exported %d instances to %s" % [out.size(),dir.path_join(name+".json")])
	if FileAccess.file_exists(dir.path_join("kit.glb")): return
	var root := Node3D.new()
	root.name = "kit"
	var lib := Dresser.library(cell)
	for id: String in lib:
		var node := Node3D.new()
		node.name = id.replace("/","__")
		root.add_child(node)
		node.owner = root
		var arrays: Array = (lib[id] as ArrayMesh).surface_get_arrays(0)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var c: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for part in ["wall","trim"]:
			var pv := PackedVector3Array()
			var pn := PackedVector3Array()
			var pc := PackedColorArray()
			for i in range(0,v.size(),3):
				if (c[i].a > 0.5) != (part == "wall"): continue
				for k in range(3):
					pv.append(v[i+k])
					pn.append(n[i+k])
					pc.append(Color(c[i+k].r,c[i+k].g,c[i+k].b,1.0))
			if pv.is_empty(): continue
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = pv
			a[Mesh.ARRAY_NORMAL] = pn
			a[Mesh.ARRAY_COLOR] = pc
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
			var mat := StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true
			mat.roughness = 0.95
			mat.resource_name = part
			mesh.surface_set_material(0,mat)
			var mi := MeshInstance3D.new()
			mi.name = part
			mi.mesh = mesh
			node.add_child(mi)
			mi.owner = root
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	gltf.append_from_scene(root,state)
	var err := gltf.write_to_filesystem(state,dir.path_join("kit.glb"))
	print("kit.glb: ",error_string(err))
	root.free()

static func _vec(a: String) -> Vector3:
	var p := a.get_slice("=",1).split(",")
	return Vector3(float(p[0]),float(p[1]),float(p[2]))

func _shoot(path: String) -> void:
	for i in range(8): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ",path)
	get_tree().quit()
