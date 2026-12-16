extends RefCounted
## One fixed valley in the north, Wilderness around its foothills, then
## Amberlands beyond a winding southern border. Region indices match
## profiles/three_regions.gd. Distances are in metres, north is -Z.
const HOME := Vector2(100,6600)
const SOUTH := 8450.0
var size := 3600.0
var blend: float
var seed := 1

func _init(band: float) -> void:
	blend = clampf(band,500.0,2200.0)

func count() -> int:
	return 3

func weights(x: float, z: float) -> PackedFloat32Array:
	# Round the watershed around both lakes. Bring the blend farther into
	# the south face at the pass, leaving a lower saddle on the way in.
	var edge := (Vector2(x,z).abs()-Vector2(2600,2650)).max(Vector2.ZERO).length()-2550.0
	if z > 2650.0:
		edge += 630.0*(1.0-smoothstep(0.0,1350.0,absf(x-100.0)))
	var north := 1.0-smoothstep(-blend*0.65,blend*0.65,edge)
	var line := SOUTH+290.0*sin(x/810.0)+95.0*sin(x/315.0)
	var south := smoothstep(line-blend*0.5,line+blend*0.5,z)
	return PackedFloat32Array([1.0-north-south,north,south])

func dominant(x: float, z: float) -> int:
	var w := weights(x,z)
	return 1 if w[1] > 0.5 else (2 if w[2] > 0.5 else 0)

func cell_at(x: float, z: float) -> Vector2i:
	return Vector2i(dominant(x,z),0)

func region_of(i: int, _j: int) -> int:
	return clampi(i,0,2)

func site(i: int, j: int) -> Vector2:
	return [HOME,Vector2.ZERO,Vector2(HOME.x,SOUTH+size*0.5)][region_of(i,j)]

func warp(x: float, z: float) -> Vector2:
	return Vector2(x,z)
