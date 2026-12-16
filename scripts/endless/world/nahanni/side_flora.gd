extends RefCounted
## Southwest tributary, from the valley entrance uphill. Each spine point
## is (x, z, half-width) in metres. The flower drifts warp the edges.
const FIELDS := [
	{"kind":"buttercup","heart":1.06,"feather":26.0,"keep":0.24,
		"spine":[Vector3(-976,2214,17), Vector3(-1110,2228,49), Vector3(-1215,2286,26)]},
	{"kind":"pink","heart":0.92,"feather":22.0,"keep":0.22,
		"spine":[Vector3(-1328,2483,17), Vector3(-1378,2554,36), Vector3(-1395,2657,12)]},
	{"kind":"lupine","heart":1.15,"feather":31.0,"paint":1.2,"keep":0.26,
		"spine":[Vector3(-1540,2260,18), Vector3(-1655,2341,46), Vector3(-1782,2318,61), Vector3(-1880,2342,19)]},
	{"kind":"daisy","heart":0.94,"feather":27.0,"keep":0.23,
		"spine":[Vector3(-1982,2595,12), Vector3(-2055,2528,41), Vector3(-2162,2514,21)]},
	{"kind":"poppy","heart":1.0,"feather":21.0,"keep":0.22,
		"spine":[Vector3(-2267,2145,14), Vector3(-2380,2092,35), Vector3(-2432,2035,14)]},
]

static func apply(flora: Dictionary) -> void:
	flora["flower_fields"] = flora.get("flower_fields", []) + FIELDS

	# Clear the approach over the low shelf beside the largest pool.
	# The tree planner adds 18 m to either side of the centre line.
	flora["meadow_glide"] = [Vector2(-1850,2498),Vector2(-1470,2630)]
