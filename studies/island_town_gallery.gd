extends Node3D
## The island town's buildings on a hillside down to the sea
## (scripts/island_town/med_architecture.gd, med_kit.gd, med_town.gd): rows
## of plots stepping up the slope, Cycladic, Hydra, Amalfi and Ligurian
## from west to east, harbour sheds on the shore row and a chapel up top, every
## building laid out by the passes and drawn as one town of MultiMeshes.
##   ./run-island-town.command   (flags: --seed=N, --flat, --shot=res://x.png)
##
## `--shot=PATH` saves a still after a few frames and quits (rendered runs).

const Dresser = preload("res://scripts/island_town/med_dresser.gd")
const Town = preload("res://scripts/island_town/med_town.gd")
const LaunchArgs = preload("res://scripts/launch_args.gd")

const CELL := 4.0
const PLOT := 3
const LANE := 1
const COLS := 8
const ROWS := 5
## The hill: this much rise a metre inland, from the shore at z = 0.
const GRADE := 0.32

var seed_value := 1
var flat := false
var town: Node3D
var built := 0
var usec := 0
var plain := false

func _ready() -> void:
	var args := LaunchArgs.user_args()
	var shot := ""
	for a in args:
		if a.begins_with("--seed="): seed_value = int(a.get_slice("=",1))
		if a == "--flat": flat = true
		if a.begins_with("--shot="): shot = a.get_slice("=",1)
		if a == "--plain": plain = true
	_world()
	town = Town.new()
	add_child(town)
	_lay_out()
	if plain:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		if "--unshaded" in args: m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for c in town.get_children(): (c as GeometryInstance3D).material_override = m
	if shot != "": _shoot(shot)

func ground(x: float, z: float) -> float:
	if flat: return 2.0
	var inland := maxf(-z-6.0,0.0)
	return 1.0+inland*GRADE+sin(x*0.045)*2.5+sin(x*0.11+z*0.07)*1.2

func _lay_out() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var step := (PLOT+LANE)*CELL
	for row in range(ROWS):
		for col in range(COLS):
			var corner := Vector3((col-COLS*0.5)*step+CELL*0.5,0.0,-12.0-row*step-PLOT*CELL+CELL*0.5)
			var hs := []
			for y in range(PLOT):
				for x in range(PLOT): hs.append(ground(corner.x+x*CELL,corner.z+y*CELL))
			var style: String = ["greek_cycladic","hydra_stone","italian_amalfi","italian_ligurian"][col*4/COLS]
			var kind := "house"
			if row == 0: kind = "harbor_shed" if r.randf() < 0.6 else "workshop"
			elif row == ROWS-1 and col%4 == 1: kind = "chapel"
			elif r.randf() < 0.12: kind = "farmhouse"
			elif r.randf() < 0.1: kind = "workshop"
			elif r.randf() < 0.08: kind = "market"
			var plot := {"id":"g%d_%d" % [col,row],"rect":{"x":0,"y":0,"w":PLOT,"h":PLOT},"entranceEdge":"S",
				"roadCell":{"x":1,"y":PLOT},"baseHeight":hs[0],"style":style,"seed":hash([seed_value,col,row]),
				"edgeHints":{"N":"road","E":"road","S":"sea" if row == 0 else "road","W":"road"},
				"heights":hs,"cellSize":CELL,"buildingType":kind}
			var b := Dresser.dress(plot)
			usec += int(b.stats.usec)
			built += 1
			town.add(b,corner)
	town.commit()
	print("island town: %d buildings in %.1f ms (%.2f ms each), %s" % [built,usec/1000.0,usec/1000.0/built,town.counts()])

func _world() -> void:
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
	sun.rotation_degrees = Vector3(-38.0,-140.0,0.0)
	sun.light_energy = 1.25
	sun.light_color = Color("fff1dc")
	sun.shadow_enabled = true
	add_child(sun)
	# The hill: a plain heightfield, dry earth and scrub.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var size := 2.0
	var nx := 110
	var nz := 70
	var x0 := -nx*size*0.5
	for j in range(nz):
		for i in range(nx):
			var q := []
			for c in [Vector2(i,j),Vector2(i+1,j),Vector2(i+1,j+1),Vector2(i,j+1)]:
				var x: float = x0+c.x*size
				var z: float = 20.0-c.y*size*2.0
				q.append(Vector3(x,ground(x,z),z))
			var shade := 0.9+0.1*sin(i*1.7+j*2.3)
			st.set_color(Color("a39270").darkened(0.1*shade) if q[0].y > 0.5 else Color("d8c9a3"))
			for k in [0,2,1,0,3,2]: st.add_vertex(q[k])
	st.generate_normals()
	var land := MeshInstance3D.new()
	land.mesh = st.commit()
	var lm := StandardMaterial3D.new()
	lm.vertex_color_use_as_albedo = true
	lm.vertex_color_is_srgb = true
	lm.albedo_color = Color(0.55,0.5,0.42)
	lm.roughness = 1.0
	land.material_override = lm
	add_child(land)
	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(600,300)
	sea.mesh = plane
	sea.position = Vector3(0,0.6,160)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color("1f6f9a")
	sm.roughness = 0.45
	sea.material_override = sm
	add_child(sea)
	var cam := Camera3D.new()
	cam.position = Vector3(-10.0,46.0,62.0)
	var look := Vector3(0.0,14.0,-40.0)
	for a in LaunchArgs.user_args():
		if a.begins_with("--cam="): cam.position = _vec(a)
		if a.begins_with("--look="): look = _vec(a)
	cam.fov = 55.0
	add_child(cam)
	cam.look_at(look)
	cam.current = true

static func _vec(a: String) -> Vector3:
	var p := a.get_slice("=",1).split(",")
	return Vector3(float(p[0]),float(p[1]),float(p[2]))

func _shoot(path: String) -> void:
	for i in range(8): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ",path)
	get_tree().quit()
