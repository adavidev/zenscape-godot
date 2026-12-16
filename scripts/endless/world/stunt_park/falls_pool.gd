extends RefCounted
## Two offset lines of standing waves leave a clean approach up the pool.
const F = preload("res://scripts/endless/world/stunt_park/great_falls.gd")
const Rapid = preload("res://scripts/endless/world/nahanni/rapid.gd")

# Rapid coordinates are positive to river left, then downstream,
# followed by boulder radius and height.
const SHOAL := [
	Vector4(23,8,3.5,1.5),Vector4(15,13,2.7,1.05),
	Vector4(10,16,1.7,0.48),Vector4(18,24,4.9,1.86),
	Vector4(13,25,2.4,0.8),Vector4(-12,22,1.45,0.38),
	Vector4(4,33,1.65,0.43),Vector4(-8,37,4.1,1.30),
	Vector4(-14,40,2.1,0.62),Vector4(-25,49,2.3,0.67),
	Vector4(20,53,5.7,1.58),Vector4(13,56,3.1,1.24),
]
const TAIL := [
	Vector4(-13,12,2.8,0.98),Vector4(-9,12,1.4,0.5),
	Vector4(-18,16,1.3,0.69),Vector4(9,24,3.5,0.95),
	Vector4(4,25,1.8,0.55),Vector4(17,31,1.8,0.38),
	Vector4(-21,36,2.2,0.68),Vector4(-16,40,4.4,1.93),
	Vector4(-11,42,2.9,0.81),Vector4(12,44,1.3,0.42),
	Vector4(5,53,2.8,0.62),Vector4(-5,57,1.1,0.38),
]

static func build(parent: Node3D, field: RefCounted, grain: Texture2D) -> void:
	if grain != null:
		for row: Array in [[-30,105,35,SHOAL],[32,83,29,TAIL]]:
			var rapid := Rapid.new()
			rapid.limestone = true
			rapid.shoal = true
			rapid.name = "FallsShoal" if row[0]<0 else "FallsTail"
			parent.add_child(rapid)
			rapid.setup_reach(field,grain,F.CENTRE+F.RIGHT*row[0]+F.DOWN*row[1],
				F.DOWN,row[3],row[2],3,0.68)
	_spray(parent)
	var air := MeshInstance3D.new()
	air.name = "FallsMist"
	var box := BoxMesh.new()
	box.size = Vector3(332,190,320)
	air.mesh = box
	air.transform = Transform3D(F.basis(),F.pos(0,205,26))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/falls_mist.gdshader")
	mat.render_priority = 6
	air.material_override = mat
	air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	air.visibility_range_end = 1800.0
	parent.add_child(air)

static func _spray(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7170
	var mm := MultiMesh.new()
	mm.mesh = QuadMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.instance_count = 156
	for i in mm.instance_count:
		var left := i%3 != 0
		var x := rng.randf_range(-61.0,1.0) if left else rng.randf_range(21.0,58.0)
		var z := rng.randf_range(21.0,39.0) if left else rng.randf_range(14.0,29.0)
		var scale := rng.randf_range(0.57,1.3)
		var at := F.pos(x,156,z)-F.pos(0,156,27)
		mm.set_instance_transform(i,Transform3D(Basis.IDENTITY,at))
		mm.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),scale,signf(x-10.0)))
	var spray := MultiMeshInstance3D.new()
	spray.name = "FallsSpray"
	spray.multimesh = mm
	spray.position = F.pos(0,156,27)
	spray.custom_aabb = AABB(Vector3(-122,-24,-80),Vector3(244,106,170))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/falls_spray.gdshader")
	mat.render_priority = 5
	spray.material_override = mat
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.visibility_range_end = 1350.0
	parent.add_child(spray)
