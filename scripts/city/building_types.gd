extends RefCounted
## The island city's building table: what each kind costs, holds, makes and
## eats. Every number the city sim reads comes from here, so tuning is one file.
## No scene, renderer or input dependencies.
##
## Fields:
##   size        footprint in island cells [w, h] (3 m cells, island.json)
##   cost        goods spent when placed
##   residents   people it houses
##   jobs        workers it takes
##   makes       goods a full crew makes per sim day
##   eats        goods it uses per sim day while working (inputs)
##   needs       terrain it must stand on (all cells), or "" for any buildable
##   near        terrain one footprint edge must touch ("sea" for a harbour)
##   max_slope   steepest cell slope in degrees it accepts
##   wfc         the building type handed to the WFC pass (contract), or ""
##   color       greybox colour until the WFC pass dresses it

const ROAD := "road"

const KINDS := {
	"road": {
		"size": [1, 1], "cost": {"stone": 1}, "residents": 0, "jobs": 0,
		"makes": {}, "eats": {}, "needs": "", "near": "", "max_slope": 24.0,
		"wfc": "", "color": Color(0.72, 0.66, 0.56),
	},
	"house": {
		"size": [2, 2], "cost": {"wood": 8, "stone": 4}, "residents": 5, "jobs": 0,
		"makes": {}, "eats": {}, "needs": "", "near": "", "max_slope": 22.0,
		"wfc": "house", "color": Color(0.95, 0.93, 0.88),
	},
	"farm": {
		"size": [3, 3], "cost": {"wood": 10}, "residents": 0, "jobs": 3,
		"makes": {"food": 18}, "eats": {}, "needs": "", "near": "", "max_slope": 14.0,
		"wfc": "farmhouse", "color": Color(0.78, 0.70, 0.38),
	},
	"olive_grove": {
		"size": [3, 3], "cost": {"wood": 6}, "residents": 0, "jobs": 2,
		"makes": {"olives": 12}, "eats": {}, "needs": "", "near": "", "max_slope": 26.0,
		"wfc": "", "color": Color(0.52, 0.58, 0.36),
	},
	"press": {
		"size": [2, 2], "cost": {"wood": 10, "stone": 10}, "residents": 0, "jobs": 2,
		"makes": {"oil": 6}, "eats": {"olives": 12}, "needs": "", "near": "", "max_slope": 18.0,
		"wfc": "workshop", "color": Color(0.82, 0.62, 0.42),
	},
	"fishery": {
		"size": [2, 2], "cost": {"wood": 12}, "residents": 0, "jobs": 3,
		"makes": {"food": 16}, "eats": {}, "needs": "", "near": "sea", "max_slope": 14.0,
		"wfc": "harbor_shed", "color": Color(0.46, 0.62, 0.74),
	},
	"woodcutter": {
		"size": [2, 2], "cost": {"stone": 4}, "residents": 0, "jobs": 2,
		"makes": {"wood": 10}, "eats": {}, "needs": "", "near": "", "max_slope": 24.0,
		"wfc": "workshop", "color": Color(0.55, 0.40, 0.28),
	},
	"quarry": {
		"size": [2, 2], "cost": {"wood": 8}, "residents": 0, "jobs": 3,
		"makes": {"stone": 8}, "eats": {}, "needs": "", "near": "", "max_slope": 34.0,
		"wfc": "", "color": Color(0.66, 0.66, 0.64),
	},
	"market": {
		"size": [3, 2], "cost": {"wood": 14, "stone": 14}, "residents": 0, "jobs": 2,
		"makes": {"coin": 10}, "eats": {"oil": 2}, "needs": "", "near": "", "max_slope": 10.0,
		"wfc": "market", "color": Color(0.86, 0.54, 0.40),
	},
	"chapel": {
		"size": [2, 3], "cost": {"stone": 24, "coin": 20}, "residents": 0, "jobs": 1,
		"makes": {}, "eats": {}, "needs": "", "near": "", "max_slope": 16.0,
		"wfc": "chapel", "color": Color(0.96, 0.96, 1.0),
	},
	# Builds airships (scripts/city/airships/airships.gd: a hull is 40 wood and
	# 8 coin) and crews them; villagers ride them between islands. A mast on
	# a timber deck, so it takes hillsides (at 12 degrees, steep archipelago
	# islands had nowhere to put one).
	"airship_dock": {
		"size": [3, 3], "cost": {"wood": 30, "stone": 12}, "residents": 0, "jobs": 2,
		"makes": {}, "eats": {}, "needs": "", "near": "", "max_slope": 26.0,
		"wfc": "", "color": Color(0.62, 0.48, 0.34),
	},
	# A seaplane station (scripts/city/seaplanes/seaplanes.gd: a seaplane is
	# 16 wood and 6 coin for the engine): a timber shed and a slipway down to
	# the water, buoys off it; its crew build and fly the seaplanes.
	"seaplane_slip": {
		"size": [3, 2], "cost": {"wood": 20, "stone": 6}, "residents": 0, "jobs": 2,
		"makes": {}, "eats": {}, "needs": "", "near": "sea", "max_slope": 30.0,
		# On a cliff coast the shed stands on the clifftop and the slip runs
		# down the face to the water; the shed is timber on piles, so it takes
		# a steep shore.
		"near_reach": 8,
		"wfc": "", "color": Color(0.58, 0.50, 0.40),
	},
	# A ferry landing (scripts/city/ferries/ferries.gd: a steamer is 34 wood
	# and 14 coin for her boiler and engine): a booking office and waiting
	# shelter on the shore, a timber stage on piles out to deep water with a
	# T-head the ferry lies along; its crew build and work the ferries.
	"ferry_landing": {
		"size": [2, 2], "cost": {"wood": 24, "stone": 8}, "residents": 0, "jobs": 3,
		"makes": {}, "eats": {}, "needs": "", "near": "sea", "max_slope": 30.0,
		"near_reach": 8,
		"wfc": "", "color": Color(0.70, 0.62, 0.50),
	},
	# The harbour works yard (scripts/city/harbour/harbours.gd): its crew
	# build the harbour out into the sea round by round (quays, timber
	# jetties, slipways, rubble breakwaters) and reinforce it with cement.
	"harbour": {
		"size": [2, 2], "cost": {"wood": 20, "stone": 12}, "residents": 0, "jobs": 6,
		"makes": {}, "eats": {}, "needs": "", "near": "sea", "max_slope": 20.0,
		# On a cliff coast the sheds stand back on the clifftop, a few cells
		# from the water, and the works start at the cliff foot.
		"near_reach": 6,
		"wfc": "harbor_shed", "color": Color(0.44, 0.52, 0.60),
	},
	# Burns limestone with wood into lime and cement (Portland, from the
	# 1880s) for the harbour's concrete quays, piers and breakwater caps.
	"lime_kiln": {
		"size": [2, 2], "cost": {"stone": 16, "wood": 6}, "residents": 0, "jobs": 2,
		"makes": {"cement": 5}, "eats": {"stone": 4, "wood": 2}, "needs": "", "near": "", "max_slope": 20.0,
		"wfc": "workshop", "color": Color(0.86, 0.84, 0.78),
	},
}

## --- Building in stages ---------------------------------------------------
## What the villagers put up (scripts/city/villagers/town_planner.gd, or a
## site the player orders) goes up a stage at a time: footings, walls (in
## scaffolding), roof, then finished. A site holds nobody and makes nothing;
## its jobs are BUILD_CREW builders. A finished house can take another
## storey (raised the same way, from the walls), for STOREY_RESIDENTS more.
const FOUNDATION := 0
const WALLS := 1
const ROOFED := 2
const FINISHED := 3
const STAGE_NAMES := ["foundations", "walls", "roof", "finished"]
const BUILD_CREW := 3
## Builder-days (a full crew's shift) a stage takes, per footprint cell.
const STAGE_WORK := 0.12
## The least a stage takes.
const STAGE_WORK_MIN := 0.3
const STOREY_RESIDENTS := 3
const MAX_EXTRA_STOREYS := 2
## What raising a storey costs.
const STOREY_COST := {"wood": 6, "stone": 6}

## Food each resident eats a sim day.
const FOOD_PER_RESIDENT := 1.0
## Goods the island starts with.
const START := {"food": 60.0, "wood": 60.0, "stone": 40.0, "olives": 0.0, "oil": 0.0, "coin": 20.0, "cement": 0.0}
## Settlers on the first day; they need houses or they leave.
const START_PEOPLE := 10

static func kind(id: String) -> Dictionary:
	return KINDS.get(id, {})

static func ids() -> Array:
	return KINDS.keys()

static func size(id: String) -> Vector2i:
	var s: Array = kind(id).get("size", [1, 1])
	return Vector2i(int(s[0]), int(s[1]))

## The footprint size once turned by a quarter `rotation` (0-3).
static func turned_size(id: String, rotation: int) -> Vector2i:
	var s := size(id)
	return Vector2i(s.y, s.x) if rotation % 2 == 1 else s
