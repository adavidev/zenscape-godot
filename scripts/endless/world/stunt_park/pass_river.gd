extends RefCounted
## The eastern watershed in Stunt Park. Rows run downstream as in Nahanni:
## x, z, floor above sea, floor half-width, left wall, right wall, spurs,
## then the water's own half-width. All distances are metres.
const Nahanni = preload("res://scripts/endless/world/profiles/nahanni.gd")
const MAIN := [
	[8720,150,620,305,0.06,0.18,0,14],
	[8590,480,592,180,0.26,0.46,0.18,18],
	[8820,700,517,152,0.48,0.57,0.06,27],
	[9060,880,500,191,0.23,0.44,0,65],
	[9170,1160,500,305,0.15,0.12,0,188],
	[8930,1350,500,237,0.34,0.20,0,108],
	[8730,1430,498,142,0.53,0.15,0,35],
	# The lake feeds a westward sweep behind the headwall.
	[8340,1590,452,151,0.20,0.62,0.31,30],
	[7900,1400,414,182,0.58,0.26,0.42,24],
	[7490,1830,388,236,0.16,0.11,0.08,29],
	[7410,2180,362,157,0.35,0.70,0.31,24],
	[7820,2400,330,121,0.80,0.30,0.27,29],
	[8090,2530,316,158,0.37,0.26,0.17,36],
	[8290,2790,300,205,0.49,0.12,0.05,44],
	# The two controls either side of the step carry its full drop.
	[8360,3075,273,110,1.60,1.55,0,66],
	[8420,3245,197,105,1.65,1.78,0,72],
	[8550,3470,191,147,0.45,0.36,0.08,56],
	[8720,3650,185,154,0.38,0.09,0.08,38],
	# Long Narrows. The wall shares above one give the gorge its tighter bends.
	[8490,3880,176,96,1.47,1.20,0,33],
	[8130,4000,165,63,1.82,1.94,0,26],
	[7880,3920,156,79,1.67,1.88,0,27],
	[7660,4100,151,54,1.87,1.72,0,23],
	[7730,4450,137,69,1.62,1.92,0,28],
	[7370,4650,120,58,1.86,1.82,0,25],
	[7030,4730,111,104,1.56,1.80,0.01,30],
	[7080,5080,96,144,0.86,0.71,0.07,36],
	# The valley widens into a landing meadow on the outside of the turn.
	[7440,5260,87,290,0.17,0.36,0.23,44],
	[7800,5400,75,312,0.38,0.26,0.21,37],
	[8010,5700,68,298,0.30,0.02,0.07,45],
	[7900,6030,57,465,0.04,0.03,0.03,60],
	[7590,6160,48,380,0.02,0.30,0.14,43],
	[7280,6460,38,284,0.49,0.14,0.24,29],
	[6910,6550,28,249,0.17,0.51,0.18,31],
	# The main channel between the two bars, down to the sound.
	[6570,6380,24,334,0.13,0.16,0.04,36],
	[6380,6370,21,370,0.02,0.07,0,38],
	[6200,6440,18,410,0,0,0,44],
	[6050,6428,14,420,0,0,0,26],
	[5910,6510,11,421,0,0,0,34],
	[5770,6612,9,417,0,0,0,27],
	[5670,6770,7,402,0,0,0,47],
	[5470,6840,5,392,0,0,0,34],
	[5310,6990,0,414,0,0,0,60],
	[4950,7040,-10,460,0,0,0,80],
]

# The high, dry head sets the elevation behind the tarn. The short
# descent and outlet are cut precisely by LandField._garden. Resume
# the valley spline under the fall, winding through the spruce below.
const GARDEN := [
	[10480,2050,560,260,0.37,0.25,0,0],
	[10130,2350,536,255,0.30,0.21,0,0],
	[9810,2530,524,205,0.20,0.10,0,0],
	[9650,2498,520,162,0.14,0.06,0,0],
	[9613,2385,368,87,0.08,0.05,0,17],
	[9533,2362,367.1,78,0.14,0.03,0,17],
	[9476,2337,366,88,0.11,0.10,0,17],
	[9379,2297,364,90,0.43,0.19,0.26,15],
	[9254,2225,362,108,0.49,0.21,0.13,18],
	[9114,2230,355,95,0.26,0.35,0.06,20],
	[8991,2362,351,114,0.30,0.49,0,16],
	[8824,2368,345,111,0.32,0.13,0.11,15],
	[8654,2308,336,142,0.26,0.44,0,21],
	[8476,2415,332,117,0.17,0.12,0,18],
	[8413,2594,328,131,0.30,0.11,0,18],
	[8290,2790,322,112,0.04,0.04,0,20],
]
const HIDDEN := [
	[10340,4480,330,418,0.62,0.23,0,134],
	[10220,4490,330,453,0.36,0.17,0,234],
	[10000,4420,330,540,0.51,0.06,0,359],
	[9730,4330,330,421,0.20,0.13,0,46],
	[9470,4350,329,225,0.49,0.32,0.05,18],
	[9170,4210,310,117,0.83,0.65,0.18,25],
	[8970,3910,240,88,1.19,1.37,0,21],
	[8720,3650,208,126,0.13,0.10,0,24],
]

# LandField blends the lowest floors and uses the outer bank at forks. Keep the two
# arms' floors about 36 m above the floodplain to cut their channels into
# MAIN without the 40 m smooth join dropping the bars below sea level.
const NORTH_ARM := [
	[6570,6380,60,145,0,0,0,28],
	[6475,6238,57,156,0,0,0,29],
	[6400,6220,54,164,0,0,0,15],
	[6290,6242,53,160,0,0,0,23],
	[6200,6200,53,144,0,0,0,32],
	[6085,6215,51,166,0,0,0,16],
	[6010,6270,49,153,0,0,0,24],
	[5956,6365,48,141,0,0,0,13],
	[5840,6440,46,147,0,0,0,33],
	[5750,6452,45,143,0,0,0,16],
	[5600,6460,43,148,0,0,0,27],
	[5536,6540,41,151,0,0,0,13],
	[5470,6610,39,158,0,0,0,42],
	[5350,6705,38,150,0,0,0,18],
	[5330,6800,37,157,0,0,0,29],
	[5353,6890,36,156,0,0,0,16],
	[5310,6990,36,157,0,0,0,49],
]
const SOUTH_ARM := [
	[6380,6370,57,145,0,0,0,31],
	[6340,6480,55,154,0,0,0,16],
	[6270,6600,54,154,0,0,0,29],
	[6216,6621,53,149,0,0,0,15],
	[6130,6680,51,132,0,0,0,35],
	[6010,6730,49,145,0,0,0,13],
	[5930,6720,48,156,0,0,0,22],
	[5840,6795,46,153,0,0,0,13],
	[5760,6870,45,156,0,0,0,33],
	[5670,6873,43,149,0,0,0,15],
	[5580,6950,42,142,0,0,0,21],
	[5450,6980,40,141,0,0,0,12],
	[5350,6940,38,144,0,0,0,41],
]

# Short return channels carry no extra valley relief. Their raised
# reference floors leave MAIN in charge of the common water level.
const RUNS := [
	[[6400,6220,16],[6300,6270,10],[6225,6282,15],[6150,6390,13],[6050,6428,23]],
	[[6200,6440,32],[6135,6520,11],[6088,6570,14],[6020,6630,13],[5945,6678,10],[5930,6720,19]],
	[[5840,6440,29],[5760,6495,12],[5690,6590,18],[5607,6651,11],[5590,6730,20],[5540,6815,24]],
	[[5930,6720,19],[5952,6802,14],[5910,6870,25],[5785,6930,12],[5700,7040,26],[5610,7070,15],[5480,7060,22],[5270,7120,41]],
	[[5470,6610,23],[5450,6695,13],[5490,6770,9],[5470,6840,23]],
	# Intermittent splits. Narrow necks spread into pools, then sweep
	# back under the downstream end of the wooded gravel.
	[[6475,6238,15],[6420,6295,8],[6310,6334,13],[6260,6418,18]],
	[[6130,6680,22],[6038,6770,10],[6030,6810,14],[5960,6840,8],[5910,6870,16]],
	[[5600,6460,18],[5495,6505,10],[5442,6574,16],[5370,6616,9],[5350,6705,16]],
	[[5770,6612,18],[5719,6690,11],[5730,6766,13],[5710,6830,9],[5670,6873,12]],
]

static func apply(land: Dictionary) -> void:
	var widths := PackedFloat32Array()
	var vale := _channel(MAIN,widths)
	var lip := Nahanni._way_near(vale,Vector2(8390,3160))
	for line: Array in [GARDEN,HIDDEN,NORTH_ARM,SOUTH_ARM]:
		vale.append_array(_channel(line,widths))
	for run: Array in RUNS:
		var line: Array = []
		for q: Array in run:
			line.append([q[0],q[1],80,132,0,0,0,q[2]])
		vale.append_array(_channel(line,widths))
	land.merge({
		# The widest braid sets the common floodplain margin.
		"vale":vale,"vale_widths":widths,"vale_river":60.0,
		"vale_slope":0.36,"vale_ease":330.0,"vale_keep":0.06,"vale_warp":38.0,
		"vale_wall":95.0,"vale_relief":18.0,"vale_knoll":23.0,"vale_hummock":3.0,
		"vale_falls":PackedFloat32Array([0,lip,70,90,90]),
	},true)

## Only the main watercourse, in the field's frame before the valley warp.
static func route() -> PackedFloat32Array:
	return _channel(MAIN,PackedFloat32Array())

## Keep Nahanni's rounded plan and walls. Interpolate grade and water width
## by distance between the exact control rows so neither overshoots a bend
## and the level expanses stay level right up to their outlets.
static func _channel(line: Array, widths: PackedFloat32Array) -> PackedFloat32Array:
	var rows := Nahanni._curve(line)
	widths.append(float(line[0][7]))
	var start := 0
	for i in range(1,line.size()):
		var a: Array = line[i-1]
		var b: Array = line[i]
		var end := start+9
		while end < rows.size()-9 and (rows[end] != b[0] or rows[end+1] != b[1]):
			end += 9
		var length := rows[end+7]-rows[start+7]
		for j in range(start+9,end+1,9):
			var t := (rows[j+7]-rows[start+7])/length
			rows[j+2] = lerpf(a[2],b[2],t)
			widths.append(lerpf(a[7],b[7],t))
		start = end
	return rows
