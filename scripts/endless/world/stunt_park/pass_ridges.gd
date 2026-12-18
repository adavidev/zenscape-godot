extends RefCounted
## Nahanni Pass. Only the local relief added to the river's valley slopes.
## Fin axes, one-sided faces and notches follow the Nahanni profile.
const Nahanni = preload("res://scripts/endless/world/profiles/nahanni.gd")

const FINS := [
	# The high west face retreats from the river above a sloping bench.
	# Both taper out toward the broad gravel bend at the foot of the wall.
	{"at":Vector2(8290,5740),"heading":352,"length":1230,"width":238,"top":85,
		"tall":275,"bend":29,"face":-1,"notch_at":0.37,"notch_half":45,"notch_floor":0.56},
	{"at":Vector2(8188,5700),"heading":349,"length":1000,"width":128,"top":61,
		"tall":67,"bend":14,"face":-1},

	# Offset spurs atop opposite walls of the Long Narrows. The notch
	# feeds a higher crossing from the sound, west of the river.
	{"at":Vector2(6660,4490),"heading":37,"length":1480,"width":345,"top":63,
		"tall":214,"bend":-67,"face":1,"notch_at":0.23,"notch_half":64,"notch_floor":0.14},
	{"at":Vector2(8220,4740),"heading":58,"length":1140,"width":256,"top":77,
		"tall":154,"bend":41,"face":-1},
	{"at":Vector2(7510,3210),"heading":333,"length":1030,"width":283,"top":49,
		"tall":186,"bend":-56,"face":1},

	# Hidden Lake. A broken arc to the north and east leaves the south
	# bank gently shelving into the lake and the outlet clear to the west.
	{"at":Vector2(9970,3740),"heading":76,"length":1110,"width":277,"top":121,
		"tall":128,"bend":28,"face":1},
	{"at":Vector2(10690,4030),"heading":139,"length":940,"width":247,"top":109,
		"tall":97,"bend":-35,"face":1},

	# Above the Garden's far bank, and on the high divide between the
	# two side basins. Leave the valley-facing shelf open.
	{"at":Vector2(10830,2100),"heading":34,"length":1270,"width":321,"top":79,
		"tall":156,"bend":48,"face":-1},
	{"at":Vector2(9730,3150),"heading":109,"length":1460,"width":318,"top":68,
		"tall":204,"bend":-46,"face":-1,"notch_at":0.29,"notch_half":42,"notch_floor":0.18},

	# Edge-on from the Garden, the taller slab rises above a broad shoulder
	# and breaks off into the saddle. The northern blade leans the other way.
	{"at":Vector2(6770,2390),"heading":54,"length":1030,"width":477,"top":78,
		"tall":588,"bend":-48,"face":0},
	{"at":Vector2(6420,1560),"heading":294,"length":915,"width":415,"top":52,
		"tall":516,"bend":25,"face":1},
	{"at":Vector2(7140,2690),"heading":308,"length":830,"width":202,"top":51,
		"tall":116,"bend":-22,"face":1},

	# Far Side. A forepeak hides the left horn until the last turn up
	# from the lake. Both horns fall away on the north of the saddle.
	{"at":Vector2(7680,775),"heading":44,"length":1090,"width":302,"top":66,
		"tall":155,"bend":31,"face":1},
	{"at":Vector2(8120,240),"heading":22,"length":1360,"width":387,"top":61,
		"tall":363,"bend":-42,"face":1},
	{"at":Vector2(9320,265),"heading":337,"length":1120,"width":337,"top":44,
		"tall":289,"bend":45,"face":-1},
	# Stepped ribs below the two summits. Keep the far pass indices fixed
	# since fin crown variation is seeded by row number.
	{"at":Vector2(6590,2650),"heading":16,"length":1210,"width":485,"top":132,
		"tall":402,"bend":46,"face":0},
	{"at":Vector2(6830,1530),"heading":335,"length":850,"width":389,"top":92,
		"tall":340,"bend":-32,"face":0},
	{"at":Vector2(6650,2020),"heading":21,"length":1150,"width":472,"top":83,
		"tall":232,"bend":-31,"face":0},
	{"at":Vector2(6780,2920),"heading":26,"length":1630,"width":417,"top":74,
		"tall":314,"bend":61,"face":1},
	{"at":Vector2(6550,1920),"heading":344,"length":1140,"width":312,"top":46,
		"tall":247,"bend":-35,"face":1},
]

# The heading points uphill. Gather the slope into ledges below the
# crests, set back from both the channels and the elevated lake floors.
const SCARPS := [
	{"at":Vector2(8270,5980),"heading":62,"half":402,"tall":69,"front":134,"back":410},
	{"at":Vector2(7014,4330),"heading":318,"half":242,"tall":83,"front":128,"back":344},
	{"at":Vector2(8080,4646),"heading":151,"half":229,"tall":62,"front":123,"back":293},
	{"at":Vector2(10000,3890),"heading":348,"half":253,"tall":49,"front":115,"back":321},
	{"at":Vector2(10130,2780),"heading":162,"half":240,"tall":81,"front":125,"back":347},
	{"at":Vector2(7010,2290),"heading":277,"half":727,"tall":169,"front":148,"back":650},
	{"at":Vector2(6770,1500),"heading":243,"half":411,"tall":95,"front":130,"back":540},
]

static func apply(land: Dictionary) -> void:
	land["vale_fins"] = Nahanni._fin_rows(FINS)
	land["vale_scarps"] = Nahanni._scarp_rows(SCARPS)
