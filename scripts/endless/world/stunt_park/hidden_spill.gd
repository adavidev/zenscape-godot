extends RefCounted
## Hidden Lake. The water runs west. Coordinates along the rim increase
## southward, toward the landing meadow.
const Waterfall = preload("res://scripts/endless/world/wilderness/waterfall.gd")
const Cliff = preload("res://scripts/endless/rocks/jointed_cliff.gd")
const Kit = preload("res://scripts/endless/rocks/coast_kit.gd")
const LIP := Vector2(9610,4370)
const LAKE := 500.0
const POOL := 327.0
const HALF := 7.8
const FRONT := 4.5
const IMPACT := 31.0

static func build(parent: Node3D, field: RefCounted) -> void:
	var lip := Vector3(LIP.x,field.SEA_Y+LAKE,LIP.y)
	var pool := Vector3(LIP.x-IMPACT,field.SEA_Y+POOL,LIP.y)
	var root := Node3D.new()
	root.name = "HiddenSpill"
	parent.add_child(root)
	Waterfall.dress(root,{"lip":lip,"out":Vector3.LEFT,"pool":pool,"drop":LAKE-POOL,"half":HALF},
		{"handle":"park/hidden_spill","params":{
			"chute_width":0.71,"thread_gaps":0.26,"lip_notch":0.25,"spread":4.2,
			"fall":{
				"front_z":FRONT,"throw_out":IMPACT-FRONT,"wall_lean":16.0,
				"thickness":4.1,"curve_radius":5.4,"plume_round":1.6,
				"lip_unevenness":0.42,"lip_glass":2.0,"thread_spacing":1.86,
				"edge_break":1.39,"edge_wobble":0.72,"surge_width":3.6,
				"surge_bulge":0.98,"fall_speed":15.8,"fall_accel":3.3,
				"mist":0.78,"mist_reach":3.2,"base_mist_height":25.0,
				"base_mist_reach":16.0,"base_mist_side":11.5,
			},
		}})
	# Keep the volume's back plane pinned at the sill. Make room for
	# the plume to reach the surface of the pool and spread out there.
	var fall: MeshInstance3D = root.get_node("Fall")
	var box := fall.mesh as BoxMesh
	var depth := IMPACT+23.0-Waterfall.BOX_BACK
	fall.position += Vector3.LEFT*((depth-box.size.z)*0.5)
	box.size = Vector3(60.0,box.size.y,depth)
	fall.custom_aabb = AABB(-box.size*0.5,box.size)
	(fall.material_override as ShaderMaterial).set_shader_parameter("box_size",box.size)
	var foam: MeshInstance3D = root.get_node("FallFrame/PoolFoam")
	var sheet := foam.mesh as PlaneMesh
	sheet.size = Vector2(60.0,IMPACT+23.0)
	foam.position.z = sheet.size.y*0.5
	var material := sheet.material as ShaderMaterial
	material.set_shader_parameter("fall_offset",foam.position)
	material.set_shader_parameter("front_z",IMPACT)
	material.set_shader_parameter("reach",10.0)
	material.set_shader_parameter("coverage",0.50)

# The west-facing scarp in LandField. The first bank coordinate
# measures distance west, so negate the eastward displacement here.
static func _edge(v: float) -> float:
	return -smoothstep(11.0,45.0,absf(v))*(0.41*v+0.00145*v*v+5.0*sin(0.073*v)+2.0*sin(0.19*v))

static func banks(field: RefCounted) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 63821
	var ribs := []
	for side in [-1.0,1.0]:
		var v: float = side*17.0
		var limit := 192.0 if side<0 else 210.0
		while absf(v)<limit:
			var u := _edge(v)
			var top: float = field.height(LIP.x-u+3.0,LIP.y+v)
			var outer := smoothstep(18.0,60.0,absf(v))
			var wide := lerpf(6.5,rng.randf_range(9.0,17.0),outer)
			var deep := lerpf(4.4,rng.randf_range(7.5,13.0),outer)
			var yaw := rng.randf_range(-8,9)+rad_to_deg(atan((_edge(v+wide)-_edge(v-wide))/(2.0*wide)))
			# Rake the shoulders back on both sides of the spill. Keep the
			# foreground (south) corner inward so it never masks the lip.
			var rim := u+lerpf(-2.5*side,rng.randf_range(-1.0,4.0),outer)
			ribs.append([rim,v,top-rng.randf_range(0.3,2.4),deep,wide,
				lerpf(13.0,rng.randf_range(17.0,31.0),outer),side*rng.randf_range(3.0,7.0),yaw])
			if absf(v)>33.0 and rng.randf()<0.58:
				ribs.append([rim+deep,v+side*3.0,top-rng.randf_range(31.0,91.0),
					deep*1.25,wide*0.92,rng.randf_range(19.0,38.0),side*6.0,yaw+13.0])
			v += side*wide*rng.randf_range(1.07,1.39)
	var wall := Cliff.bank(LIP,Vector2.LEFT,Vector2.DOWN,ribs,field.SEA_Y+POOL-9.0,4083,"hidden/rim")
	wall["mesher"] = Kit
	wall["pieces"] = Kit.crag_pieces()
	return [wall]
