extends RefCounted
## The villagers' table: needs, ages, day clock, and the GOAP actions and
## goals they plan with (goap.gd). Every number villagers.gd reads comes from
## here, so tuning is one file. No scene, renderer or input dependencies.
##
## Time is sim days (city_sim.gd's `day`); the hour is fract(day).

## --- The day -------------------------------------------------------------

const DAWN := 0.25          ## lamps go out, sleepers wake
const WORK_START := 0.28
const WORK_END := 0.72
const DUSK := 0.72          ## lamps want lighting from here
const BED := 0.88           ## everyone wants bed from here till dawn

static func hour(day: float) -> float:
	return day - floorf(day)

static func is_night(day: float) -> bool:
	var h := hour(day)
	return h >= BED or h < DAWN

static func is_dusk(day: float) -> bool:
	var h := hour(day)
	return h >= DUSK or h < DAWN

static func is_workday(day: float) -> bool:
	var h := hour(day)
	return h >= WORK_START and h < WORK_END

## --- Needs (0..1), per sim day ------------------------------------------

const HUNGER_RATE := 1.25       ## two meals a day keep it down
const MEAL_HUNGER := 0.65       ## hunger one meal takes off
const MEAL_FOOD := 0.5          ## town food one meal eats (FOOD_PER_RESIDENT 1.0)
const ENERGY_DRAIN := 0.95
const SLEEP_GAIN := 2.6
const ROUGH_SHARE := 0.45       ## sleeping without a home restores this share
const SOCIAL_DRAIN := 0.5
const CHAT_GAIN := 6.0
## Health falls while starving, exhausted, or out at night on a dark street.
const STARVE_AT := 0.85
const STARVE_HURT := 0.55
const EXHAUST_AT := 0.08
const EXHAUST_HURT := 0.4
const DARK_HURT := 0.25
## Health mends slowly while fed and rested, fast while recovering at home.
const MEND := 0.12
const RECOVER_GAIN := 2.5

## --- Ages, in sim days ------------------------------------------------

const ADULT_AGE := 6.0
const OLD_AGE := 70.0           ## death from age starts here
const OLD_AGE_SPREAD := 20.0
const START_AGE_MIN := 8.0
const START_AGE_MAX := 40.0
const CHILD_COOLDOWN := 4.0     ## days between a couple's children
const MAX_CHILDREN := 3
const HOMELESS_LEAVE := 2.5     ## days homeless before they leave the island
## Cells from home to work past which a new hire moves nearer, if a house can take them.
const NEAR_WORK := 40.0
## Days of food in store for each villager before children or settlers come.
const FOOD_DAYS_SPARE := 4.0
## A settler arrives this often (days) while there are spare homes and food.
const SETTLER_EVERY := 1.5

## --- Moving ------------------------------------------------------------

## Road cells walked per sim day. The city's day is short (island_city.gd
## DAY_SECONDS), so this is a time-lapse pace: 700 cells (2.1 km) a day, a
## cross-town walk in a twentieth of a day.
const WALK_CELLS_PER_DAY := 700.0
const STAIRS_SLOW := 0.5        ## speed share on stairs
const CHILD_SLOW := 0.8

## --- Lamps -----------------------------------------------------------

const LAMP_OIL := 0.03          ## oil a lamp burns a night
const LAMP_WOOD := 0.08         ## wood instead when there is no oil
const LAMP_REACH := 4           ## road cells a lit lamp lights
const FALLBACK_LAMP_SPACING := 8
## Lamps one fetch of fuel lights.
const FUEL_LAMPS := 12
## One villager in this many is a lamplighter.
const LAMPLIGHTERS := 3

## --- Thinking budget -----------------------------------------------------

## Villagers that may (re)plan in one step; the rest wait their turn.
const THINK_BUDGET := 128
## Distance fields (one per destination) that may be built in one step.
const FIELD_BUDGET := 2
## Fields kept; the least recently used go first.
const FIELD_CACHE := 512
## How often (days) a busy villager looks up to see if something matters more.
const RECHECK := 0.1
## How often an idle villager looks for something to do.
const IDLE_RECHECK := 0.015
## A full crew over this share of a day makes a day's goods (commutes and
## meals take the rest of the shift).
const SHIFT_SHARE := 0.3
## Needs are brought up to date for 1 in NEED_STRIDE villagers a step.
const NEED_STRIDE := 4

## --- World state bits (GOAP facts) ---------------------------------------

const AT_HOME := 1 << 0
const AT_WORK := 1 << 1
const AT_LAMP := 1 << 2
const AT_SQUARE := 1 << 3
const AT_FUEL := 1 << 4
const HAS_FUEL := 1 << 5
const FED := 1 << 6
const RESTED := 1 << 7
const HEALTHY := 1 << 8
const WORKED := 1 << 9
const LAMP_LIT := 1 << 10
const HAS_HOME := 1 << 11
const HAS_JOB := 1 << 12
const SOCIAL := 1 << 13
const PARTNERED := 1 << 14
const ROOM := 1 << 15
const CHILD := 1 << 16
## At an airship dock (scripts/city/airships/). HAS_HOME and HAS_JOB mean the
## home or job is on the island the villager stands on; one on another
## island is reached by riding an airship there (ride_home, ride_work).
const AT_DOCK := 1 << 17
## In one of their farm's fields (fields.gd), at the task they claimed.
const AT_FIELD := 1 << 19
## On the shore by the harbour piece they claimed (scripts/city/harbour/).
const AT_HARBOUR := 1 << 20
const LOCATION := AT_HOME | AT_WORK | AT_LAMP | AT_SQUARE | AT_FUEL | AT_DOCK | AT_FIELD | AT_HARBOUR
## A fact no state holds: actions the planner never picks.
const NEVER := 1 << 30
const HAS_MEAL := 1 << 18       ## a packed lunch, taken from home on the way to work

## --- Actions ---------------------------------------------------------------
## Each: name, pre (bits that must hold), add, del, cost. Their index is the
## action id; `avail` masks (one bit per action) say which the world allows.

enum {
	GO_HOME, GO_WORK, GO_LAMP, GO_SQUARE, GO_FUEL,
	EAT_HOME, EAT_WORK, SLEEP, SLEEP_ROUGH, RECOVER,
	WORK, TAKE_FUEL, TAKE_FUEL_HOME, LIGHT_LAMP, CHAT,
	COURT, FIND_HOME, MOVE_HOUSE, HAVE_CHILD,
	GO_DOCK, RIDE_HOME, RIDE_WORK, EAT_PACKED,
	GO_FIELD, FIELDWORK,
	GO_HARBOUR, HARBOURWORK,
	FLEE, SHELTER,
}

## The walking actions (GO_*): they move along the roads to a target node.
static func is_go(a: int) -> bool:
	return (a >= GO_HOME and a <= GO_FUEL) or a == GO_DOCK or a == GO_FIELD or a == GO_HARBOUR or a == FLEE

const ACTIONS := [
	["go_home", HAS_HOME, AT_HOME, LOCATION, 2],
	["go_work", HAS_JOB, AT_WORK, LOCATION, 2],
	["go_lamp", 0, AT_LAMP, LOCATION, 2],
	["go_square", 0, AT_SQUARE, LOCATION, 2],
	["go_fuel", 0, AT_FUEL, LOCATION, 2],
	["eat_home", AT_HOME, FED, 0, 1],
	["eat_work", AT_WORK, FED, 0, 1],
	["sleep", AT_HOME, RESTED, 0, 1],
	["sleep_rough", 0, RESTED, 0, 6],
	["recover", AT_HOME | FED | RESTED, HEALTHY, 0, 1],
	["work", AT_WORK | HAS_JOB, WORKED, 0, 1],
	["take_fuel", AT_FUEL, HAS_FUEL, 0, 2],
	["take_fuel_home", AT_HOME, HAS_FUEL, 0, 1],
	["light_lamp", AT_LAMP | HAS_FUEL, LAMP_LIT, HAS_FUEL, 1],
	["chat", AT_SQUARE, SOCIAL, 0, 1],
	["court", AT_SQUARE | SOCIAL, PARTNERED, 0, 1],
	["find_home", 0, HAS_HOME, 0, 1],
	["move_house", PARTNERED, ROOM | HAS_HOME, AT_HOME, 3],
	["have_child", PARTNERED | AT_HOME | ROOM | FED | HEALTHY, CHILD, 0, 1],
	# Airships: walk to a dock on this island, wait for a ship, fly to the
	# dock nearest home (or work) on its island. Dear, so walking wins.
	["go_dock", 0, AT_DOCK, LOCATION, 2],
	["ride_home", AT_DOCK, HAS_HOME, 0, 5],
	["ride_work", AT_DOCK, HAS_JOB, 0, 5],
	["eat_packed", HAS_MEAL, FED, HAS_MEAL, 0],
	# Farmhands: out through the gate to till, fence or harvest a field
	# cell. Cheaper than the farmyard, so field work goes first.
	["go_field", HAS_JOB, AT_FIELD, LOCATION, 1],
	["fieldwork", AT_FIELD | HAS_JOB, WORKED, 0, 1],
	# Harbour hands: down to the shore where the piece they claimed comes
	# off, out along what stands to build it (or reinforce it with cement).
	["go_harbour", HAS_JOB, AT_HARBOUR, LOCATION, 1],
	["harbourwork", AT_HARBOUR | HAS_JOB, WORKED, 0, 1],
	# Away from the fighting (scripts/city/danger.gd): never planned (NEVER
	# never holds); villagers.gd sends them, and lets them go once it's quiet.
	["flee", NEVER, 0, 0, 99],
	["shelter", NEVER, 0, 0, 99],
]

## Seconds-free durations (days) of the actions that take time in place.
const DURATION := {
	EAT_HOME: 0.025, EAT_WORK: 0.025, EAT_PACKED: 0.02, RECOVER: 0.12, WORK: 0.5,
	TAKE_FUEL: 0.01, TAKE_FUEL_HOME: 0.01, LIGHT_LAMP: 0.006, CHAT: 0.05,
	COURT: 0.01, FIND_HOME: 0.0, MOVE_HOUSE: 0.0, HAVE_CHILD: 0.02,
	RIDE_HOME: 0.0, RIDE_WORK: 0.0, FIELDWORK: 0.03, HARBOURWORK: 0.05,
}

## --- Fields and fences (fields.gd) ----------------------------------------

const FIELDS_PER_FARM := 2
## Property lines: the land is split into Voronoi parcels round seeds
## jittered on a grid PARCEL cells apart; a field is one parcel's open land.
const PARCEL := 6.0
const FIELD_MIN_CELLS := 10
const FIELD_MAX_CELLS := 64
## Cells from the farm a field may lie.
const FIELD_REACH := 8
const FIELD_MAX_SLOPE := 28.0
## Mean slope (degrees) past which a field is walled in dry stone.
const STONE_SLOPE := 12.0
## Days before a farm with no room for a field looks again.
const FIELD_RETRY := 2.0
## How often (days) farms look for land to lay out.
const FIELD_PLAN_EVERY := 0.25
const TILL_DAYS := 0.03
const HARVEST_DAYS := 0.025
const FENCE_DAYS := 0.04
## Days from sowing to a ripe crop, and the food one cell's harvest brings.
const GROW_DAYS := 3.0
const HARVEST_FOOD := 1.2
const WOOD_FENCE_WOOD := 0.4
const STONE_FENCE_STONE := 0.6
## Goods kept back from fencing, for building.
const FENCE_RESERVE := 12.0

## --- Airships ----------------------------------------------------------

## Days a villager waits at a dock for a ship before giving up.
const RIDE_WAIT := 0.35
## How much further (squared-distance factor) a home or job on another
## island looks, so villagers settle and work on their own island first.
const AWAY_PENALTY := 100.0
## Below this energy a villager whose home is on another island may sleep
## rough where they are rather than keep waiting for a ship.
const STRANDED_TIRED := 0.15
## Riders eat from the dock's (or ship's) stores when this hungry.
const RIDE_EAT_AT := 0.6

## --- War (scripts/city/danger.gd) -------------------------------------------

## Speed share of a villager running from the fighting.
const FLEE_RUN := 1.6
## m clear of a war zone a refuge must lie.
const REFUGE_CLEAR := 90.0
## Days at least in shelter, and m clear of the fighting the place they
## left must be, before they go back (no in-and-out as the fighting shifts).
const SHELTER_MIN := 0.05
const CALM_CLEAR := 120.0
## Days over which a sheltering town drifts home once it's quiet, and how
## many go a step at most (a war's end re-planned 300 at once on the Air).
const RETURN_SPREAD := 0.04
const CALMS_PER_STEP := 6
## Refuges picked per walk island (few: each is a route field).
const REFUGES := 3
## Villagers looked over per step while there's fighting (a sweep of a
## town of 350 every few steps).
const WAR_SLICE := 48

## --- Goals -------------------------------------------------------------
## The bits a goal wants. Which goal a villager takes is a utility score in
## villagers.gd (_score), health first.

enum { G_IDLE, G_HEALTH, G_FOOD, G_SLEEP, G_HOME, G_LAMP, G_WORK, G_PARTNER, G_CHILD, G_SOCIAL }

const GOALS := [
	AT_HOME,      # idle: go home
	HEALTHY,
	FED,
	RESTED,
	HAS_HOME,
	LAMP_LIT,
	WORKED,
	PARTNERED,
	CHILD,
	SOCIAL,
]

const GOAL_NAMES := ["idle", "health", "food", "sleep", "home", "lamp", "work", "partner", "child", "social"]
