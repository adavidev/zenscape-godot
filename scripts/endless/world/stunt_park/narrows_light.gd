extends RefCounted
## The opening immediately upstream of the Narrows overhang.
const SILL := Vector2(7506,4624)

static func build(parent: Node3D, field: RefCounted) -> void:
	var level: float = field.river_y(SILL.x,SILL.y)
	if not is_finite(level): return
	var air := MeshInstance3D.new()
	air.name = "NarrowsLight"
	var box := BoxMesh.new()
	box.size = Vector3(700,290,650)
	air.mesh = box
	air.position = Vector3(SILL.x+74,level+100,SILL.y-36)
	var light := ShaderMaterial.new()
	light.shader = preload("res://shaders/narrows_light.gdshader")
	light.render_priority = 2 # After whitewater and spray.
	air.material_override = light
	air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	air.visibility_range_end = 1700.0
	parent.add_child(air)
	_drift(parent,field)

# Low streaks on either side of the sill, with a few rising off the foam.
static func _drift(parent: Node3D, field: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 75064624
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = 24
	for i in mm.instance_count:
		var high := i%4 == 0
		var x := rng.randf_range(-48.0,123.0)
		var z := -x*0.47+rng.randf_range(-18.0,17.0)
		var h := rng.randf_range(4.0,11.0) if high else rng.randf_range(1.0,4.0)
		var y: float = field.river_y(SILL.x+x,SILL.y+z)
		if not is_finite(y): y = field.river_y(SILL.x+x,SILL.y-x*0.47)
		var width := rng.randf_range(9.0,24.0)
		var thick := rng.randf_range(2.4,5.2) if not high else rng.randf_range(5.0,9.0)
		var axes := Basis(Vector3.RIGHT*width,Vector3.UP*thick,Vector3.BACK)
		mm.set_instance_transform(i,Transform3D(axes,Vector3(x,y+h,z)))
		mm.set_instance_custom_data(i,Color(0.145 if high else 0.22,rng.randf(),0,0))
	var wisps := MultiMeshInstance3D.new()
	wisps.name = "NarrowsMist"
	wisps.position = Vector3(SILL.x,0,SILL.y)
	wisps.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/sky_mist_wisp.gdshader")
	mat.set_shader_parameter("sway",5.0)
	mat.set_shader_parameter("rising_spray",true)
	mat.set_shader_parameter("soft_depth",6.0)
	mat.render_priority = 3
	wisps.material_override = mat
	wisps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wisps.custom_aabb = AABB(Vector3(-105,42,-130),Vector3(285,100,225))
	parent.add_child(wisps)
