extends RefCounted
## A stepped cirque with a south-facing beach. The west headwall feeds
## the lake. Its foot meets the fixed west shore at local x = -160.
const CENTER := Vector2(-1530,7590)
const WATER := 49.0
const RADIUS := 160.0

static func row(layout_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = layout_seed ^ 17391
	var lobe := rng.randf_range(0.09,0.16)
	var pond := PackedFloat32Array([CENTER.x,CENTER.y,RADIUS,WATER,2.4,
		lobe,0.0,0.08,0.0,0.045,0.0,RADIUS*(1.0+lobe+0.08+0.045),12.0,
		rng.randf_range(15,42),rng.randf_range(-44,-18),33.0])
	return {"piece":load("res://scripts/endless/world/wilderness/hidden_lake.gd"),
		"at":CENTER,"level":WATER+3.0,"pond":pond}

static func reach() -> Rect2:
	return Rect2(-450,-450,900,900)

static func terrace(x: float, z: float) -> Vector2:
	var r := sqrt(x*x+z*z)
	if r >= 445.0: return Vector2.ZERO
	var fold := x+32.0*sin(z*0.021)+12.0*cos(x*0.045)
	var ribs := sin(fold*0.031+z*0.023)+0.52*sin(z*0.069-x*0.051)+0.20*cos(x*0.117+z*0.091)
	var edge := r+17.0*ribs
	var rim := smoothstep(211.0,305.0,edge)*smoothstep(0.0,160.0,430.0-edge)
	var saddle := smoothstep(0.0,170.0,absf(x-65.0))
	var crest := smoothstep(-50.0,170.0,-z-0.38*x)*(56.0+79.0*saddle+25.0*ribs)
	var bluff := smoothstep(162.0,167.0,-x)*smoothstep(0.0,125.0,146.0-absf(z))
	var relief := maxf(crest*rim,bluff*(71.0+9.0*ribs))
	var grass := 1.25*sin(x*0.021)+1.1*cos(z*0.029)
	return Vector2(1.0-smoothstep(290.0,405.0,edge),grass+relief)

static func dressing() -> Array:
	return [{"kind":"waterfall","lip":Vector3(-167,0,0),"out":Vector3.RIGHT,
		"pool":Vector2(-149,0),"lake":true}]
