extends RefCounted
## Hanging Garden. One narrow chute crosses the shelf edge and fans out
## above the pool. Both shaders animate from the scene clock.
const Waterfall = preload("res://scripts/endless/world/wilderness/waterfall.gd")
const LIP := Vector2(9620,2410)
const OUT := Vector3(-0.28,0,-0.96)
const STREAM := 518.0
const POOL := 368.0
const HALF := 3.6
const FRONT := 3.3
const IMPACT := 24.0
const SPREAD := 2.35

static func build(parent: Node3D, field: RefCounted) -> void:
	var lip := Vector3(LIP.x,field.SEA_Y+STREAM,LIP.y)
	var drop := STREAM-POOL
	var pool := lip-Vector3.UP*drop+OUT*IMPACT
	var root := Node3D.new()
	root.name = "GardenFall"
	parent.add_child(root)
	Waterfall.dress(root,{"lip":lip,"out":OUT,"pool":pool,"drop":drop,"half":HALF},
		{"handle":"park/garden_fall","params":{
			"chute_width":0.63,"thread_gaps":0.34,"lip_notch":0.15,"spread":SPREAD,
			"fall":{
				"front_z":FRONT,"throw_out":IMPACT-FRONT,"wall_lean":12.0,
				"thickness":3.0,"curve_radius":3.7,"plume_round":1.15,
				"lip_unevenness":0.32,"lip_glass":1.4,"thread_spacing":1.45,
				"edge_break":1.02,"edge_wobble":0.47,"surge_width":2.7,
				"surge_bulge":0.73,"fall_speed":14.0,"fall_accel":2.9,
				"mist":0.65,"mist_reach":2.8,"base_mist_height":18.0,
				"base_mist_reach":13.0,"base_mist_side":7.5,
			},
		}})
	# A 150 m drop carries the stream beyond the stock foam. Extend both
	# meshes from their back edges and keep their shader frames in sync.
	var fall: MeshInstance3D = root.get_node("Fall")
	var box := fall.mesh as BoxMesh
	var old_depth := box.size.z
	box.size = Vector3(34.0,box.size.y,IMPACT+18.0-Waterfall.BOX_BACK)
	fall.position += OUT*((box.size.z-old_depth)*0.5)
	fall.custom_aabb = AABB(-box.size*0.5,box.size)
	(fall.material_override as ShaderMaterial).set_shader_parameter("box_size",box.size)
	var foam: MeshInstance3D = root.get_node("FallFrame/PoolFoam")
	var sheet := foam.mesh as PlaneMesh
	sheet.size = Vector2(44.0,IMPACT+17.0)
	foam.position.z = sheet.size.y*0.5
	var material := sheet.material as ShaderMaterial
	material.set_shader_parameter("fall_offset",foam.position)
	material.set_shader_parameter("front_z",IMPACT)
	material.set_shader_parameter("reach",7.0)
	material.set_shader_parameter("coverage",0.43)
