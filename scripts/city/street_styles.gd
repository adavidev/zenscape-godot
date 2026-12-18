extends RefCounted
## How a street is paved, by the island style it runs through (island.json
## `style`), after the lanes of the 1890s-1900s Mediterranean
## (/mnt/project-files/airships/period-refs.md):
##
##   greek_cycladic   slate-grey flags pointed with whitewashed lime joints, the
##                    step edges limewashed white (Cycladic lanes).
##   hydra_stone      kalderimi: a mule path of big flat stones, warm grey and
##                    ochre, dark joints, a kerb of stones set on edge, and stair
##                    risers of upright stones.
##   italian_ligurian rissëu: sea pebbles set on edge in black and white
##                    diamonds with a red band, lime-bedded, slate steps.
##   dalmatian_stone  long slabs of pale Brač limestone, worn smooth and
##                    close-jointed, with a kerb of the same (Dalmatian kale).
##   italian_amalfi   basalt setts, small and dark, between pale limestone
##                    kerbs; a cordonata of low, deep limestone steps.
##
## Each street draws a joint bed, then stones (tiles) inset over it in the
## style's sizes and colours, chosen by `stone(u, v, seed)` for a point `u`
## m along the street and `v` m across it (0 at its middle).

const DEFAULT := "italian_amalfi"

const STYLES := {
	"greek_cycladic": {
		"name": "Cycladic flags", "tile": Vector2(0.85, 0.6), "joint": 0.06, "jitter": 0.35,
		"bed": Color(0.95, 0.94, 0.90), "stones": [Color(0.50, 0.52, 0.54), Color(0.56, 0.58, 0.60), Color(0.46, 0.47, 0.49)],
		"kerb": 0.0, "kerb_col": Color(0.95, 0.94, 0.90),
		"tread": Color(0.58, 0.59, 0.60), "riser": Color(0.97, 0.96, 0.93), "nose": Color(0.98, 0.97, 0.94),
	},
	"hydra_stone": {
		"name": "kalderimi", "tile": Vector2(0.75, 0.55), "joint": 0.07, "jitter": 0.6,
		"bed": Color(0.36, 0.33, 0.29), "stones": [Color(0.66, 0.61, 0.53), Color(0.72, 0.66, 0.55), Color(0.60, 0.57, 0.52), Color(0.70, 0.62, 0.48)],
		"kerb": 0.28, "kerb_col": Color(0.52, 0.48, 0.42),
		"tread": Color(0.68, 0.63, 0.55), "riser": Color(0.48, 0.44, 0.38), "nose": Color(0.58, 0.53, 0.46),
	},
	"italian_ligurian": {
		"name": "rissëu", "tile": Vector2(0.22, 0.22), "joint": 0.035, "jitter": 0.1, "mosaic": true,
		"bed": Color(0.70, 0.67, 0.60), "stones": [Color(0.80, 0.79, 0.75), Color(0.12, 0.12, 0.13), Color(0.60, 0.24, 0.18)],
		"kerb": 0.3, "kerb_col": Color(0.38, 0.38, 0.40),
		"tread": Color(0.40, 0.40, 0.42), "riser": Color(0.30, 0.30, 0.32), "nose": Color(0.46, 0.46, 0.48),
	},
	"dalmatian_stone": {
		"name": "Dalmatian limestone", "tile": Vector2(0.9, 0.5), "joint": 0.03, "jitter": 0.5,
		"bed": Color(0.62, 0.60, 0.55), "stones": [Color(0.88, 0.86, 0.80), Color(0.83, 0.81, 0.75), Color(0.92, 0.90, 0.85)],
		"kerb": 0.25, "kerb_col": Color(0.76, 0.74, 0.68),
		"tread": Color(0.86, 0.84, 0.78), "riser": Color(0.70, 0.68, 0.62), "nose": Color(0.92, 0.90, 0.85),
	},
	"italian_amalfi": {
		"name": "basalt setts", "tile": Vector2(0.36, 0.3), "joint": 0.045, "jitter": 0.15,
		"bed": Color(0.55, 0.53, 0.50), "stones": [Color(0.27, 0.27, 0.28), Color(0.31, 0.31, 0.32), Color(0.24, 0.24, 0.25)],
		"kerb": 0.32, "kerb_col": Color(0.86, 0.83, 0.76),
		"tread": Color(0.84, 0.81, 0.74), "riser": Color(0.66, 0.63, 0.57), "nose": Color(0.90, 0.88, 0.82),
	},
}

static func of(style: String) -> Dictionary:
	return STYLES.get(style, STYLES[DEFAULT])

## The style most of `cells` stand in, on `map` (an island_map).
static func style_for(map: RefCounted, cells: Array) -> String:
	var votes := {}
	for c: Vector2i in cells:
		var s: String = map.style_at(c)
		if s != "": votes[s] = int(votes.get(s, 0)) + 1
	var best := DEFAULT
	var most := 0
	for s: String in votes:
		if int(votes[s]) > most and STYLES.has(s):
			most = votes[s]
			best = s
	return best

static func _hash(a: int, b: int, seed: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (seed * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xffff) / 65535.0

## The stone colour for tile (i, j) of a street: rissëu lays black and white
## diamonds with a red band down the middle, the others a shade per stone.
static func stone(st: Dictionary, i: int, j: int, cols: int, seed: int) -> Color:
	var stones: Array = st.stones
	if st.get("mosaic", false):
		var mid := cols / 2
		if absi(j - mid) == 0 and i % 2 == 0: return stones[2]
		# A chequer of black and white diamonds (the grid turned 45 degrees).
		var c: Color = stones[1] if posmod(floori((i + j) / 3.0) + floori((i - j) / 3.0), 2) == 0 else stones[0]
		return c.lerp(Color(0.5, 0.5, 0.5), _hash(i, j, seed) * 0.12)
	var k := int(_hash(i, j, seed) * stones.size()) % stones.size()
	return (stones[k] as Color).lerp(Color.WHITE if _hash(j, i, seed) > 0.5 else Color.BLACK, _hash(i + 7, j, seed) * 0.08)
