extends RefCounted
## Batched spruce for the river corridor. Each row gives XZ endpoints,
## half spread, attempted count and mature height and optionally a finer crown for close passes.
const Bank = preload("res://scripts/endless/world/stunt_park/narrows_bank.gd")
const Hero = preload("res://scripts/hero_trees.gd")

static func build(root: Node3D, field: RefCounted, spruce: Array, green: Color, rows: Array, seed_base: int, landing_bar := false) -> void:
	var crown: Mesh = spruce[1]
	var near_crown := crown
	if Hero.enabled() and Hero.spruce_has_far():
		if not landing_bar:
			near_crown = Hero.spruce_far_mesh(0,crown.surface_get_material(0))
		crown = Hero.spruce_low_mesh(0,crown.surface_get_material(0))
	var rng := RandomNumberGenerator.new()
	var clearings := FastNoiseLite.new()
	clearings.seed = 46529
	clearings.frequency = 0.016
	clearings.fractal_octaves = 2
	for index in rows.size():
		rng.seed = seed_base+index
		var q: Array = rows[index]
		var leaves: Mesh = near_crown if q.size()>7 and q[7] else crown
		var top := leaves.get_aabb().end.y
		var a := Vector2(q[0],q[1])
		var b := Vector2(q[2],q[3])
		var side := (b-a).normalized().orthogonal()
		var phase := rng.randf()*TAU
		var trees: Array[Transform3D] = []
		var bark: Array[Color] = []
		var needles: Array[Color] = []
		for i in int(q[5]):
			var t := rng.randf()
			var spread := rng.randf_range(-1,1)
			var edge := sin(PI*t)
			var across := spread*(0.32+0.68*edge)+0.34*sin(8.0*t+phase)
			var p := a.lerp(b,t)+side*across*float(q[4])
			if landing_bar and absf(p.x-5920)<198 and absf(p.y-6630+0.68*(p.x-5900))<44: continue
			var pocket := clearings.get_noise_2d(p.x,p.y)
			if pocket < -0.48+0.32*absf(spread): continue
			var y: float = field.sample(p.x,p.y).x
			if y < -38.5 or field.last_river < 13.0: continue
			var h: float = q[6]*(0.58+0.42*edge)*(0.93+0.24*pocket)*rng.randf_range(0.56,1.20)
			var k := h/top
			var w := k*rng.randf_range(1.28,1.95)
			var turn := Basis(Vector3.UP,rng.randf()*TAU)
			var place := Vector3(p.x,y-minf(0.78,h*0.075),p.y)
			trees.append(Transform3D(turn.scaled_local(Vector3(w,k,w)),place))
			bark.append(Color("674936").srgb_to_linear())
			needles.append(green*rng.randf_range(0.55,1.14))
		Bank._batch(root,"Timber%d"%index,spruce[0],trees,bark,2070)
		Bank._batch(root,"Needles%d"%index,leaves,trees,needles,2070)
