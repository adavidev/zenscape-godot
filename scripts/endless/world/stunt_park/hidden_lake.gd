extends RefCounted
## Meadows on the southern approach and small groups rooting along the rim.
const Bank = preload("res://scripts/endless/world/stunt_park/narrows_bank.gd")

static func plant(fields: Array) -> void:
	# Run across the grade and let the colours separate at the near end.
	for q: Array in [
		["pink",9575,4788,9746,4712,4],["lupine",9591,4793,9772,4745,9],
		["buttercup",9615,4770,9808,4704,7],["daisy",9667,4794,9835,4751,6],
		["lupine",9615,4761,9701,4724,7],["pink",9710,4768,9860,4729,6],
		["buttercup",9712,4824,9893,4768,10],["pink",9848,4843,10086,4808,9],
	]:
		fields.append({"kind":q[0],"heart":1.3,"feather":5.0,"keep":0.81,"paint":1.8,
			"spine":[Vector3(q[1],q[2],q[5]),Vector3(q[3],q[4],q[5]*0.48)]})

	# Broken drifts along the lakeside shoulder, leaving the middle of
	# the landing meadow open. Widths taper into the surrounding grass.
	fields.append_array([
		{"kind":"lupine","heart":1.31,"feather":5.0,"keep":0.63,"paint":1.5,
			"spine":[Vector3(9822,4744,3),Vector3(9875,4764,10),Vector3(9921,4768,5),Vector3(9965,4782,9),Vector3(10008,4777,4)]},
		{"kind":"buttercup","heart":1.34,"feather":5.0,"keep":0.67,"paint":1.4,
			"spine":[Vector3(9870,4740,3),Vector3(9914,4754,9),Vector3(9940,4752,6),Vector3(9985,4769,3)]},
		{"kind":"daisy","heart":1.22,"feather":3.5,"keep":0.54,"paint":1.1,
			"spine":[Vector3(9913,4776,3),Vector3(9944,4784,6),Vector3(9967,4788,2)]},
		{"kind":"pink","heart":1.20,"feather":4.5,"keep":0.55,"paint":1.18,
			"spine":[Vector3(9942,4731,2),Vector3(9976,4748,6),Vector3(10025,4756,3)]},
		{"kind":"buttercup","heart":1.23,"feather":5.0,"keep":0.61,"paint":1.3,
			"spine":[Vector3(9991,4784,3),Vector3(10035,4775,9),Vector3(10074,4744,4)]},
		{"kind":"daisy","heart":1.15,"feather":4.0,"keep":0.49,"paint":1.1,
			"spine":[Vector3(9822,4816,2),Vector3(9867,4825,6),Vector3(9938,4809,3)]},
	])

static func dress(parent: Node3D,field: RefCounted) -> void:
	var sky: GDScript = load("res://scripts/sky_islets.gd")
	var parts: Array = sky.call("_tree_parts",0)
	var pine: Mesh = parts[1]
	var tint: Color = sky.get("_canopy_tint")
	var rng := RandomNumberGenerator.new()
	rng.seed = 66822
	var trees: Array[Transform3D] = []
	var bark: Array[Color] = []
	var crowns: Array[Color] = []
	for group: Array in [
		[9598,4274,21,29,27],[9617,4314,17,9,12],[9663,4448,13,11,8],[9725,4522,19,16,12],
		[9656,4186,24,42,31],[9798,4084,26,51,52],[9950,4064,22,46,46],[10082,4047,28,45,46],
		[10154,4143,27,36,35],[10192,4258,26,46,43],[10225,4425,28,44,38],[10182,4552,24,53,29],
		[10087,4614,19,44,24],[9530,4427,19,51,30],[9483,4287,29,51,44],[9438,4500,25,83,65],
		[9360,4386,25,95,52],[9789,4730,19,9,5],[10080,4741,20,9,8],
	]:
		for j in int(group[4]):
			var d: Vector2 = Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(0.05,1.0)*group[3]
			var p := Vector2(group[0],group[1])+d
			var y: float = field.height(p.x,p.y)
			if field.river_y(p.x,p.y)>y-0.8:continue
			if absf(field.height(p.x+2,p.y)-field.height(p.x-2,p.y))>3.4:continue
			if absf(field.height(p.x,p.y+2)-field.height(p.x,p.y-2))>3.4:continue
			var k: float = group[2]*rng.randf_range(0.42,1.18)/pine.get_aabb().end.y
			var w := k*rng.randf_range(1.27,1.79)
			var turn := Basis(Vector3.UP,rng.randf()*TAU)
			trees.append(Transform3D(turn.scaled_local(Vector3(w,k,w)),Vector3(p.x,y-0.8,p.y)))
			bark.append(Color("634932").srgb_to_linear())
			crowns.append(tint*rng.randf_range(0.57,0.94))
	Bank._batch(parent,"HiddenPines",parts[0],trees,bark,1780)
	Bank._batch(parent,"HiddenCrowns",pine,trees,crowns,1780)
