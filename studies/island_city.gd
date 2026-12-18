extends Node3D
## Island city: a small city builder on the Mediterranean test island.
##
##   godot --path . res://studies/island_city.tscn -- [flags]
##
## The island is island.json (assets/islands/test_island/, the world lane's
## bake; contract in /mnt/project-files/contracts/island-contract.md). The sky,
## sun, sea and day come from the engine's EndlessLook. The ground is the
## engine's own LandStream when the world profile that stamps the island is
## in (--world=mediterranean), else a stand-in mesh over the island's heights
## (scripts/city/island_mesh.gd).
##
## Keys: WASD/arrows pan (Shift faster), Q/E turn, wheel (towards the cursor)
## or Z/C zoom, middle mouse drags, right mouse dragged turns and tilts, Tab
## flies to the next village, F takes the little plane up to fly round the
## islands (scripts/city/fly_mode.gd; F again lands back in the city view).
## 1 draws a street (click points, double click or Enter to finish, right
## click undoes a point; steep runs turn to stairs, lamps line it), T lays
## single road cells. 2-0 pick a building (2 house, 3 farm, 4 fishery, 5 woodcutter,
## 6 quarry, 7 olive grove, 8 press, 9 market, 0 chapel), R turns it, left
## click builds (hold to lay road), right click or Esc drops the tool, X then
## click demolishes. Space pauses, +/- the sim speed, F1 the frame numbers.
## H places an airship dock (scripts/city/airships/): its crew build an
## airship from wood, ride villagers between the islands and run trade. B
## over a dock orders another ship. G takes the helm of the nearest moored
## airship (scripts/city/airships/airship_pilot.gd; G again moors it at a
## dock in reach, or lets it fly itself home).
## Walking ironclads (scripts/walkers/): with no tool in hand, left drag
## selects yours, right click moves them or attacks an enemy, Ctrl+right
## click attack-moves, Ctrl+A selects all, V raises another at the town.
## I raises a squad of riflemen and sappers, O plans a trench line (drag it);
## the sappers dig it and free riflemen man it. Right click a trench with
## riflemen selected to man it. Raiders walk in from the far side now and
## then (--no-raids, --raid-now, --no-walkers, --no-front). F2 (or --battle)
## sets two AI armies fighting (scripts/walkers/commander.gd), the camera
## following the fighting (F3 lets go); --no-battle-smoke and --no-scars hide
## its smoke puffs and craters, for perf A/B.
##
## Flags: --world=ID (mediterranean by default), --stand-in (the stand-in
## ground mesh instead of LandStream), --island=NAME (a bake under assets/islands/:
## test_island, long_island, twin_peaks, caldera, or archipelago as the launcher bakes it with --archipelago[=SEED]; or a path to an island.json), --plain-look (no EndlessLook: a
## sun and a flat sea, for headless runs and slow machines), --days=N to step
## the sim N days before the first frame, --empty (no starter town: by
## default one is placed on the island's plots, so villagers have homes), --hour=H (EndlessLook's),
## --tour[=SECONDS] (the camera visits a close-up of each street style, a
## field, a dock and an airship in turn, every SECONDS, 8 by default), --shots=DIR
## (with --tour: each stop is saved as DIR/tour-NN-what.png, to prove a build),
## --no-villagers (the sim's counted people instead of walking villagers,
## scripts/city/villagers/), --no-lights (no lit windows, building_lights.gd),
## --sky=town (the sky keeps the town's clock: a whole day and night a town day).
##
## A world map (--island=world, baked by the launcher's --world-map[=SEED[:N]],
## tools/islandgen/worldgen.js): island clusters far apart over open sea, each
## a nation (scripts/city/nations.gd) in one of two blocs. Your town is on
## nation 0's islands; each rival has its own town, and nations of opposite
## blocs land armies on each other's shores now and then. F4 shows the world
## map, F2 starts the next war; --war-now (one in 5 s), --no-wars, --raids
## (the old raids too). --load-times prints the slow steps of the start.

const IslandMap = preload("res://scripts/city/island_map.gd")
const CitySim = preload("res://scripts/city/city_sim.gd")
const CityView = preload("res://scripts/city/city_view.gd")
const Types = preload("res://scripts/city/building_types.gd")
const RtsCamera = preload("res://scripts/city/rts_camera.gd")
const IslandMesh = preload("res://scripts/city/island_mesh.gd")
const LaunchArgs = preload("res://scripts/launch_args.gd")
const StreetNet = preload("res://scripts/city/street_net.gd")
const Villagers = preload("res://scripts/city/villagers/villagers.gd")
const TownPlanner = preload("res://scripts/city/villagers/town_planner.gd")
const FieldView = preload("res://scripts/city/villagers/field_view.gd")
const VillagerView = preload("res://scripts/city/villagers/villager_view.gd")
const StreetView = preload("res://scripts/city/street_view.gd")
const WorldProfile = preload("res://scripts/endless/world/world_profile.gd")
const FlyMode = preload("res://scripts/city/fly_mode.gd")
const IslandCover = preload("res://scripts/city/island_cover.gd")
const Airships = preload("res://scripts/city/airships/airships.gd")
const AirshipView = preload("res://scripts/city/airships/airship_view.gd")
const AirshipPilot = preload("res://scripts/city/airships/airship_pilot.gd")
const Harbours = preload("res://scripts/city/harbour/harbours.gd")
const HarbourView = preload("res://scripts/city/harbour/harbour_view.gd")
const Navy = preload("res://scripts/ships/navy.gd")
const Seaplanes = preload("res://scripts/city/seaplanes/seaplanes.gd")
const SeaplaneView = preload("res://scripts/city/seaplanes/seaplane_view.gd")
const Transit = preload("res://scripts/city/transit.gd")
const Ferries = preload("res://scripts/city/ferries/ferries.gd")
const FerryView = preload("res://scripts/city/ferries/ferry_view.gd")
const ShipHelm = preload("res://scripts/ships/ship_helm.gd")
const BuildingLights = preload("res://scripts/city/building_lights.gd")
const Hours = preload("res://scripts/city/building_hours.gd")
const Walkers = preload("res://scripts/walkers/walkers.gd")
const Nations = preload("res://scripts/city/nations.gd")
const Danger = preload("res://scripts/city/danger.gd")

## Real seconds per sim day at speed 1 (was 10: airships crossed the town in
## a blink). At 300 an airship flies about 22 m/s and a seaplane about 30.
## + speeds the town up to x32 (about the old pace). --day-seconds=N.
const DAY_SECONDS_DEFAULT := 300.0
var DAY_SECONDS := DAY_SECONDS_DEFAULT
var _day_s_read := false
const SPEEDS := [0.0, 1.0, 2.0, 4.0, 8.0, 16.0, 32.0]
const HOTKEYS := {
	KEY_1: "street", KEY_T: "road", KEY_2: "house", KEY_3: "farm", KEY_4: "fishery", KEY_5: "woodcutter",
	KEY_6: "quarry", KEY_7: "olive_grove", KEY_8: "press", KEY_9: "market", KEY_0: "chapel",
	KEY_H: "airship_dock", KEY_J: "harbour", KEY_K: "lime_kiln", KEY_P: "seaplane_slip",
	KEY_F5: "ferry_landing",
}

var map: RefCounted
var sim: RefCounted
var streets: RefCounted
var villagers: RefCounted
var street_view: Node3D
## The street being drawn: its clicked points (world).
var drawing := PackedVector3Array()
var view: Node3D
## Lit rooms (scripts/city/building_lights.gd), null with --no-lights.
var lights: RefCounted
## --sky=town: the sky keeps the town's clock (a sky day a town day).
var _sky_town := false
var cam: Camera3D
var look: Node3D
var land: Node3D
## The trees, scrub, crops and grass (scripts/city/island_cover.gd).
var cover: Node3D
var tool := ""
var rotation_q := 0
var demolishing := false
var speed_i := 1
var _hud: Label
var _tip: Label
var _numbers: Label
var _laying := false
var _last_cell := Vector2i(-1, -1)
var fly: Node3D
var _village_i := -1
## The airships (scripts/city/airships/), their view and the helm.
var fleet: RefCounted
var helm: Node3D
## The seaplanes (scripts/city/seaplanes/): slipways build them, villagers fly them.
var seaplanes: RefCounted
var seaplane_view: Node3D
## The ferries (scripts/city/ferries/): landings build passenger steamers that
## carry villagers between the islands by sea.
var ferries: RefCounted
var ferry_view: Node3D
## The harbours (scripts/city/harbour/): built out by the villagers, round by round.
var harbours: RefCounted
## The battleship squadron in the harbour (scripts/ships/) and its helm (N).
var navy: Node3D
## Frame pacing for the HUD and log: frames over HITCH_MS in the last minute.
const HITCH_MS := 50.0
var _frame_worst := 0.0
var _hitches: Array[float] = []
var _pace_log_t := 0.0
var _hud_t := 0.0
var ship_helm: Node3D
## Walking ironclads under RTS orders (scripts/walkers/), null with --no-walkers.
var walkers: Node3D
## The war zones civilians keep clear of (scripts/city/danger.gd); --no-flee off.
var danger: Node
## A world map's island nations (scripts/city/nations.gd), and the rival
## nations' own towns: {sim, streets, view, street_view, centre}.
var nations: Node3D
var rivals: Array = []
var _rival_i := 0
const RIVAL_EVERY := 4
## In a battle, the camera drifts to where the fighting is (F3 toggles).
var _battle_cam := true
var _flash := ""
var _flash_t := 0.0

func _ready() -> void:
	# The Mediterranean world (its isle stamp, look and flora) unless a world is named.
	if WorldProfile.ids().has("mediterranean") and not "--world=" in " ".join(LaunchArgs.user_args()):
		LaunchArgs.defaults.append("--world=mediterranean")
	# A tour shoots at early afternoon light unless an hour is named, so its proof is readable.
	var given := " ".join(LaunchArgs.user_args())
	if "--tour" in given and not "--hour=" in given: LaunchArgs.defaults.append("--hour=13")
	# The city's own trades on the engine look (measured on an M5 Air: 22 to
	# 29 fps): no MSAA and a 2048 shadow map. Named flags win. David's clouds
	# (formations, lit fringes, sunbeams, their shadows sweeping the island
	# and the sea) stay on, so his sky shows in the city; --no-clouds to trade
	# them for frame time.
	# A slow frame runs up to 8 physics steps by default, and the fleet's step
	# (its sea reads) is heavy: on the M5 Air a slow frame made the next one
	# slower. Two at most (--physics-steps=N); the sim slows a little instead.
	Engine.max_physics_steps_per_frame = 2
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--physics-steps="): Engine.max_physics_steps_per_frame = clampi(int(a.get_slice("=", 1)), 1, 8)
	for d: String in ["--msaa=0", "--shadow-size=2048"]:
		if not d.get_slice("=", 0) in given: LaunchArgs.defaults.append(d)
	var args: PackedStringArray = LaunchArgs.user_args()
	var path := IslandMap.DEFAULT_PATH
	var days := 0.0
	var plain := "--plain-look" in args or DisplayServer.get_name() == "headless"
	for a: String in args:
		if a.begins_with("--island="):
			# A bake's directory under assets/islands/ (as the world stamp reads it), or a full path.
			var want := a.get_slice("=", 1)
			path = want if want.ends_with(".json") else "res://assets/islands/%s/island.json" % want
		elif a.begins_with("--days="): days = float(a.get_slice("=", 1))
		elif a == "--tour": _tour_every = 8.0
		elif a == "--perf-tour":
			_tour_every = 7.0
			_perf_tour = true
		elif a == "--perf-pan": _pan_on = true
		elif a == "--perf-pan=strip":
			_pan_on = true
			_pan_strip = true
		elif a.begins_with("--perf-strip="):
			_tour_every = 7.0
			_perf_tour = true
			_strip_view = a.get_slice("=", 1)
		elif a.begins_with("--tour="): _tour_every = maxf(float(a.get_slice("=", 1)), 3.0)
		elif a.begins_with("--shots="):
			_tour_dir = a.get_slice("=", 1)
			DirAccess.make_dir_recursive_absolute(_tour_dir)
	_lap("")
	map = IslandMap.load_file(path)
	_lap("island.json")
	if map == null:
		push_error("island city: no island at %s (bake one: node run.mjs <seed> assets/islands/test_island)" % path)
		return
	sim = CitySim.new(map)
	if not map.nations.is_empty(): sim.region = map.nation_rect(0)
	_build_world(plain)
	_lap("world")
	view = CityView.new()
	view.name = "City"
	add_child(view)
	view.setup(sim)
	_hook_dresser()
	streets = StreetNet.new(sim)
	sim.set_meta("streets", streets)
	street_view = StreetView.new()
	street_view.name = "Streets"
	add_child(street_view)
	street_view.setup(streets)
	cover = IslandCover.new()
	add_child(cover)
	cover.setup(map, sim, streets, look, land != null)
	_lap("cover")
	fleet = Airships.new(sim)
	sim.set_meta("airships", fleet)
	var av := AirshipView.new()
	av.name = "Airships"
	add_child(av)
	av.setup(fleet)
	seaplanes = Seaplanes.new(sim)
	sim.set_meta("seaplanes", seaplanes)
	ferries = Ferries.new(sim)
	sim.set_meta("ferries", ferries)
	sim.set_meta("transit", Transit.new([fleet, seaplanes, ferries]))
	seaplane_view = SeaplaneView.new()
	seaplane_view.name = "Seaplanes"
	add_child(seaplane_view)
	var sea_obj: RefCounted = look.get("water") if look != null else null
	var sea_fn := Callable()
	if sea_obj != null and sea_obj.has_method("height_at"):
		sea_fn = func(x: float, z: float) -> float: return map.sea_y + sea_obj.height_at(x, z)
	seaplane_view.setup(seaplanes, sea_fn)
	if sea_obj != null and sea_obj.get("material") is ShaderMaterial: seaplane_view.sea_material = sea_obj.material
	ferry_view = FerryView.new()
	ferry_view.name = "Ferries"
	if sea_obj != null and sea_obj.get("material") is ShaderMaterial: ferry_view.sea_material = sea_obj.material
	add_child(ferry_view)
	ferry_view.setup(ferries, sea_fn)
	harbours = Harbours.new(sim)
	harbours.sync = DisplayServer.get_name() == "headless" or "--days=" in " ".join(args)
	sim.set_meta("harbours", harbours)
	var hv := HarbourView.new()
	hv.name = "Harbours"
	add_child(hv)
	hv.setup(harbours, look.water if look != null else null)
	if "--no-harbour-view" in args: hv.visible = false   # debug: hide the harbour pieces, keep the land
	if not "--empty" in args: starter_town()
	_lap("starter town")
	if not map.nations.is_empty() and not "--empty" in args: _build_rivals()
	_lap("rival towns")
	if not "--no-villagers" in args: _hook_villagers()
	_lap("villagers")
	if not "--no-lights" in args:
		lights = BuildingLights.new(sim)
		view.lights = lights.lights
		# Rooms light by the sky's hour, so dusk on screen is dusk in town.
		if look != null and look.get("celestial") != null:
			lights.hour = func() -> float: return float(look.celestial.phase)
	_sky_town = "--sky=town" in args and look != null and look.get("cycle") != null
	_build_camera()
	fly = FlyMode.new()
	fly.name = "Fly"
	add_child(fly)
	fly.setup(map)
	helm = AirshipPilot.new()
	helm.name = "Helm"
	add_child(helm)
	helm.setup(map)
	if not "--no-ships" in args: _build_navy()
	_lap("navy")
	_build_hud()
	if not "--no-walkers" in args: _build_walkers(args)
	_lap("walkers")
	if walkers != null and not "--no-flee" in args: _build_danger()
	if not map.nations.is_empty(): _build_nations(args)
	# Villagers walk step by step, so a long skip goes in small steps.
	while days > 0.0:
		sim.step(minf(days, 0.01))
		days -= 0.01
	harbours.sync = false
	# The harbour's boats lie alongside its quays from the start.
	if navy != null: print("island city: %d boats alongside" % navy.fill_quays(true))
	print("island city: %dx%d cells at %.0f m, %d plots, ground %s, look %s" % [map.width, map.height, map.cell_size, map.plots.size(), "LandStream" if land != null else "stand-in mesh", "plain" if look == null else "EndlessLook"])

var _lap_t := 0
## --load-times: how long each step of the start takes (ms), to find slow loads.
func _lap(what: String) -> void:
	var now := Time.get_ticks_msec()
	if _lap_t > 0 and now - _lap_t > 150 and "--load-times" in OS.get_cmdline_user_args(): print("load: %5d ms  %s" % [now - _lap_t, what])
	_lap_t = now

func _build_world(plain: bool) -> void:
	var stamped := WorldProfile.wanted_id() == "mediterranean" and "mediterranean" in WorldProfile.ids() and not "--stand-in" in LaunchArgs.user_args()
	if not plain:
		look = preload("res://scripts/endless/endless_look.gd").new()
		add_child(look)
		look.setup(map.seed)
		# The flight's sun shadows reach 900 m in four splits: from the city
		# camera every tree is drawn into all four (about 2.5M extra triangles a
		# frame on the M5 Air). Two splits, reaching only as far as the view
		# needs (_fit_shadows), unless --city-shadows=flight.
		# The sea floor out to the horizon took the ground's full paint under
		# the clear water: about half the frame on the M5 Air (--perf-strip).
		# Painted plain deeper than 12 m (--seabed-cut=M), unless --seabed=full.
		if look.ground != null and not "--seabed=full" in LaunchArgs.user_args():
			_cheap_seabed(look.ground)
		if look.sun != null and not "--city-shadows=flight" in LaunchArgs.user_args():
			look.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			_fit_shadow = true
		# The 3D drawn at a share of the window's pixels and scaled up with FSR
		# (--scale3d=X, 0.25 to 1; 1 is full size): the engine's sea and sky shade
		# every pixel, and the Air's window is 3420x2146 at Retina.
		_dyn = not "--dyn-scale=0" in LaunchArgs.user_args()
		for a: String in LaunchArgs.user_args():
			if a.begins_with("--scale3d="):
				_dyn = false
				var vp := get_viewport()
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
				vp.scaling_3d_scale = clampf(a.get_slice("=", 1).to_float(), 0.25, 1.0)
				print("island city: 3D at %d%% (FSR)" % roundi(vp.scaling_3d_scale * 100.0))
	else:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-50, 35, 0)
		sun.shadow_enabled = true
		sun.light_energy = 1.25
		add_child(sun)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color(0.62, 0.78, 0.92)
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.75, 0.78, 0.82)
		env.environment.ambient_light_energy = 0.45
		env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.environment.tonemap_exposure = 0.7
		add_child(env)
		var sea := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(6000, 6000)
		sea.mesh = plane
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.12, 0.52, 0.62)
		sm.roughness = 0.2
		sea.material_override = sm
		sea.position.y = map.sea_y
		sea.name = "Sea"
		add_child(sea)
	if stamped:
		land = preload("res://scripts/endless/land_stream.gd").new()
		land.name = "Land"
		add_child(land)
		land.setup(map.seed, look.ground if look != null else null)
		land.prime(Vector3.ZERO)
	else:
		var ground := IslandMesh.new()
		add_child(ground)
		ground.build(map)

## The ground's shader compiled with ZS_SEABED_CHEAP (shaders/endless_ground.gdshader),
## its uniforms carried over.
func _cheap_seabed(ground: ShaderMaterial) -> void:
	var base := ground.shader
	var keep := {}
	for u: Dictionary in base.get_shader_uniform_list():
		keep[u.name] = ground.get_shader_parameter(u.name)
	var sh := Shader.new()
	var at := base.code.find("\n")
	sh.code = base.code.substr(0, at + 1) + "#define ZS_SEABED_CHEAP\n" + base.code.substr(at + 1)
	ground.shader = sh
	for k: String in keep:
		if keep[k] != null: ground.set_shader_parameter(k, keep[k])
	# 12 m: where the full paint has itself turned to SEABED. (A pale band off
	# the moles sits in the same place at 12, 20 and 30 m: not this cut.)
	var cut := 12.0
	for a: String in LaunchArgs.user_args():
		if a.begins_with("--seabed-cut="): cut = maxf(a.get_slice("=", 1).to_float(), 0.0)
	ground.set_shader_parameter("seabed_cut", cut)

## Walking villagers (scripts/city/villagers/): they take over the sim's
## people, eating and crews, and light the street lamps at dusk.
## A squadron of pre-dreadnought battleships steaming round open water off
## the starter town, on real buoyancy (scripts/ships/navy.gd); N takes command.
func _build_navy() -> void:
	navy = Navy.new()
	navy.name = "Navy"
	add_child(navy)
	navy.setup(map, look)
	navy.eye = cam
	if sim.has_meta("harbours"): navy.harbours = sim.get_meta("harbours")
	print("island city: %d ships in the roads" % navy.spawn_fleet(cam.pivot))
	ship_helm = ShipHelm.new()
	ship_helm.name = "ShipHelm"
	add_child(ship_helm)
	ship_helm.setup(navy)

## Walking ironclads (scripts/walkers/walkers.gd): a platoon by the town under
## your orders, and raiders that come in from the far side of the island.
## --no-raids keeps the raiders away, --raid-now sends one in 5 s in.
func _build_walkers(args: PackedStringArray) -> void:
	walkers = Walkers.new()
	walkers.name = "Walkers"
	add_child(walkers)
	# On a world map the army keeps to your nation's islands, and the wars
	# between nations stand in for raids (--raids to have them too).
	if not map.nations.is_empty(): walkers.land_box = map.nation_rect(0)
	var centre: Vector3 = cam.pivot if town_centre.x < 0 else map.world_at(town_centre)
	walkers.setup(map, sim, cam, centre)
	walkers.view = view
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	walkers.set_overlay_layer(layer)
	walkers.raids = not "--no-raids" in args and (map.nations.is_empty() or "--raids" in args)
	walkers.muster = not "--no-muster" in args
	if "--raid-now" in args: walkers._raid_t = 5.0
	walkers.log_events = true
	walkers.said.connect(_say)
	# Dug trenches clear the plants and grass over them.
	if cover != null: walkers.trenches.opened.connect(cover.clear_cells)
	if cover != null: walkers.scars.opened.connect(cover.clear_cells)
	# Perf A/B for the battles: hide the smoke puffs, or the craters.
	if args.has("--no-battle-smoke"): walkers.puffs.visible = false
	if args.has("--no-scars"): walkers.scars.visible = false
	# The men-of-war join the battles (scripts/ships/gunnery.gd).
	if navy != null and not "--no-fleet-battle" in args: navy.join_battles(walkers)
	print("island city: %d walkers by the town, %d raid spots" % [walkers.spawn_platoon(4), walkers._raid_spots.size()])
	# A squad of riflemen and sappers, and (--no-front to leave it to you) a
	# first trench line the sappers plan facing the way raids come in.
	var squad: Array = walkers.spawn_squad(0, centre + Vector3(0, 0, 30))
	var front: Dictionary = {} if "--no-front" in args else walkers.plan_front()
	print("island city: a squad of %d, a front of %d m planned" % [squad.size(), roundi((front.get("segs", []) as Array).size() * 1.6)])
	# --battle: two AI armies fight it out (F2 starts or stops one), and the
	# camera follows the fighting (F3 lets go or follows again).
	# The air arm (scripts/walkers/air_wing.gd): a seaplane station on the
	# town's shore with its service seaplanes (--no-air-wing; --no-air-auto:
	# only your orders send them up).
	if seaplane_view != null: walkers.air.sea = seaplane_view.water
	walkers.air.auto = not "--no-air-auto" in args
	if not "--no-air-wing" in args:
		var t0 := Time.get_ticks_msec()
		var ok: bool = walkers.air.find_station(walkers.home)
		print("island city: seaplane station %s (%d ms)" % [str(walkers.air.station.get("top", "none")) if ok else "none (no shore)", Time.get_ticks_msec() - t0])
	if "--battle" in args: walkers.start_battle()
	# The army's troop-carrier airship at her mast by the town (--no-troopship);
	# --carrier-demo runs her through an island hop on her own, the camera after her.
	if not "--no-troopship" in args:
		var ship: Dictionary = walkers.carriers.spawn_at_mast()
		print("island city: a troopship at her mast, %s" % str(ship.pos))
		if "--carrier-demo" in args:
			walkers.carriers.demo = true
			walkers.carriers.follow = true

## The war zones (scripts/city/danger.gd): the townsfolk, the airships and
## seaplanes, and the shipping in the roads keep clear of the fighting and go
## back once it has been quiet there a while.
func _build_danger() -> void:
	danger = Danger.new()
	danger.name = "Danger"
	add_child(danger)
	var guns: Node = navy.gunnery if navy != null and navy.get("gunnery") != null else null
	danger.setup(walkers, guns)
	danger.said.connect(_say)
	sim.set_meta("danger", danger)
	if navy != null: navy.danger = danger

## The war line (HUD, and the log every 10 s while it lasts): "" in peace.
func _war_line() -> String:
	if danger == null or not (danger.any() or (villagers != null and not villagers.fled_from.is_empty())): return ""
	var held := 0
	for f: RefCounted in [fleet, seaplanes]:
		if f == null: continue
		for sp: Dictionary in f.ships:
			if sp.has("hold_for") or String(sp.get("job", "")) == "refuge": held += 1
	var out := 0
	if navy != null:
		for sp: Dictionary in navy.ships:
			if sp.has("war_home"): out += 1
	return "War zones %d   Townsfolk sheltering %d   Air craft holding off %d   Shipping put out %d" % [
		danger.spots.size(), villagers.fleeing() if villagers != null else 0, held, out]

var _war_log_t := 0.0
var _war_thinks := 0
func _war_log(delta: float) -> void:
	_war_log_t -= delta
	if _war_log_t > 0.0: return
	_war_log_t = 10.0
	var l := _war_line()
	if l == "":
		# Peace: the count starts afresh, or the next war's first line would
		# carry every think since the last one.
		if villagers != null: _war_thinks = int(villagers.thinks)
		return
	# What it costs: ms a frame over the last 10 s (villagers per sim step).
	var frames := maxf(Engine.get_frames_per_second() * 10.0, 1.0)
	var vm := 0.0
	if villagers != null and int(villagers.war_steps) > 0: vm = float(villagers.war_usec) / float(villagers.war_steps) / 1000.0
	var nm := float(navy.war_usec) / frames / 1000.0 if navy != null else 0.0
	var dm := float(danger.usec) / frames / 1000.0
	if villagers != null:
		villagers.war_usec = 0
		villagers.war_steps = 0
	if navy != null: navy.war_usec = 0
	danger.usec = 0
	var th := int(villagers.thinks) - _war_thinks if villagers != null else 0
	_war_thinks = int(villagers.thinks) if villagers != null else 0
	print("war: %s   (ms: villagers %.2f/step, shipping %.2f/frame, zones %.2f/frame; %d thinks in 10 s)" % [l, vm, nm, dm, th])

func _hook_villagers() -> void:
	villagers = Villagers.new(sim, map.seed)
	sim.villagers = villagers
	villagers.populate(sim.people)
	var vv := VillagerView.new()
	vv.name = "Villagers"
	add_child(vv)
	vv.setup(villagers)
	var fv := FieldView.new()
	fv.name = "Fields"
	add_child(fv)
	fv.setup(villagers.fields)
	# The villagers plan and build their own town (--no-council: only the player builds).
	if not "--no-council" in LaunchArgs.user_args(): villagers.council = TownPlanner.new(sim, villagers)

## The WFC lane's dresser (scripts/island_town/med_dresser.gd), when it is in:
## placed buildings get its modules, the rest stay greybox. --greybox skips it.
const DRESSER := "res://scripts/island_town/med_dresser.gd"

func _hook_dresser(v: Node3D = null) -> void:
	if v == null: v = view
	if "--greybox" in LaunchArgs.user_args() or not ResourceLoader.exists(DRESSER): return
	var dresser: Script = load(DRESSER)
	# The batched kit (one MultiMesh a piece for every style) when the dresser has it.
	if dresser.has_method("batch_library"):
		v.modules_lib = dresser.batch_library(map.cell_size)
		v.batch_key = func(id: String) -> String: return dresser.batch_key(id, map.cell_size)
		v.custom_of = func(tint: Color, id: String) -> Color: return dresser.custom(tint, id)
	else:
		v.modules_lib = dresser.library(map.cell_size)
	v.dresser = func(plot: Dictionary) -> Dictionary: return dresser.dress(plot)

func _build_camera() -> void:
	cam = RtsCamera.new()
	cam.name = "Camera"
	add_child(cam)
	var r: Rect2 = map.world_rect()
	cam.bounds = r
	cam.ground = func(x: float, z: float) -> float: return maxf(map.ground_y(x, z), map.sea_y)
	var start := Vector3.ZERO
	if town_centre.x >= 0:
		start = map.world_at(town_centre)
	elif not map.plots.is_empty():
		var p: Dictionary = map.plots[0]
		start = map.world_at(Vector2i(int(p.rect.x), int(p.rect.y)))
	cam.look_at_point(start, 260.0)
	cam.current = true

var _hud_layer: CanvasLayer

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud_layer = layer
	_hud = Label.new()
	_hud.position = Vector2(12, 10)
	_hud.add_theme_font_size_override("font_size", 16)
	_hud.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_hud.add_theme_constant_override("outline_size", 4)
	layer.add_child(_hud)
	_tip = Label.new()
	_tip.anchor_top = 1.0
	_tip.anchor_bottom = 1.0
	_tip.position = Vector2(12, -34)
	_tip.add_theme_font_size_override("font_size", 15)
	_tip.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_tip.add_theme_constant_override("outline_size", 4)
	layer.add_child(_tip)
	_numbers = Label.new()
	_numbers.anchor_left = 1.0
	_numbers.anchor_right = 1.0
	_numbers.position = Vector2(-220, 10)
	_numbers.visible = false
	layer.add_child(_numbers)

## The rival nations' towns on a world map: each a CitySim of its own (counted
## people, no villagers, airships or seaplanes) on its nation's tile, its
## starter town laid out as the player's is, drawn by its own city and
## street views.
func _build_rivals() -> void:
	var mine := [sim, streets, town_centre]
	for q: Dictionary in map.nations:
		var id := int(q.id)
		if id == 0: continue
		var rs: RefCounted = CitySim.new(map)
		rs.nation = id
		rs.region = map.nation_rect(id)
		var rn: RefCounted = StreetNet.new(rs)
		rs.set_meta("streets", rn)
		sim = rs
		streets = rn
		town_centre = Vector2i(-1, -1)
		starter_town(true)
		var r := {"sim": rs, "streets": rn, "centre": town_centre}
		sim = mine[0]
		streets = mine[1]
		town_centre = mine[2]
		var rv := CityView.new()
		rv.name = "City_%s" % q.name
		add_child(rv)
		rv.setup(rs)
		_hook_dresser(rv)
		var rsv := StreetView.new()
		rsv.name = "Streets_%s" % q.name
		add_child(rsv)
		rsv.setup(rn)
		r.view = rv
		r.street_view = rsv
		if cover != null: cover.watch_town(rs, rn)
		rivals.append(r)
		print("island city: %s's town, %d buildings, %d people" % [q.name, rs.buildings.size(), rs.people])

func _build_nations(_args: PackedStringArray) -> void:
	nations = Nations.new()
	nations.name = "Nations"
	add_child(nations)
	var towns: Array = [sim]
	var homes: Array = [town_centre if town_centre.x >= 0 else map.nation_rect(0).get_center()]
	for r: Dictionary in rivals:
		towns.append(r.sim)
		homes.append(r.centre if (r.centre as Vector2i).x >= 0 else (r.sim.region as Rect2i).get_center())
	var dir := ""
	for a: String in LaunchArgs.user_args():
		if a.begins_with("--island="): dir = a.get_slice("=", 1)
	var preview := "res://assets/islands/%s/island-preview.png" % (dir if dir != "" else "world")
	nations.setup(map, towns, homes, walkers, _hud_layer, preview)
	nations.said.connect(_say)
	if "--war-now" in LaunchArgs.user_args(): nations._t = 5.0
	if "--no-wars" in LaunchArgs.user_args(): nations.auto = false

## A small, compact starter town: the first farm as near the harbour (else
## the bake's first village, else its first plot) as one fits, then homes and
## the rest of the trades round that farm. Compact, because villagers walk to
## work and home for meals.
const STARTER := ["farm", "house", "house", "farm", "house", "fishery", "harbour", "house", "house", "woodcutter", "house", "quarry", "lime_kiln", "olive_grove", "press", "market", "chapel"]
var town_centre := Vector2i(-1, -1)

## `rival`: a rival nation's town on a world map (a counted-people town with
## no airships or seaplanes, scripts/city/nations.gd): no docks or slipways.
func starter_town(rival := false) -> void:
	# The builder's purse for the starter town (the player's town keeps only
	# Types.START_AFTER_TOWN of it once it stands).
	sim.goods.wood = 2000.0
	sim.goods.stone = 2000.0
	sim.goods.coin = 500.0
	sim.goods.food = maxf(float(sim.goods.food), 120.0)
	town_centre = _starter_centre()
	var farmed := false
	# Cells round the centre, nearest first, out to REACH.
	const REACH := 160
	var ring: Array[Vector2i] = []
	for dy in range(-REACH, REACH + 1):
		for dx in range(-REACH, REACH + 1):
			if dx * dx + dy * dy <= REACH * REACH: ring.append(Vector2i(dx, dy))
	ring.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared())
	for kind: String in STARTER:
		var done := false
		for o: Vector2i in ring:
			var c := town_centre + o
			if not map.inside(c) or sim.occupied[map.index(c)] != 0 or sim.road_at(c): continue
			for r in 4:
				if not sim.place(kind, c, r).is_empty():
					done = true
					break
			if done: break
		# The town gathers round its first farm.
		if done and kind == "farm" and not farmed:
			farmed = true
			town_centre = sim.building_at(_last_placed(kind)).get("rect", Rect2i(town_centre, Vector2i.ONE)).get_center()
	_ensure_food(ring)
	starter_harbour()
	if rival:
		_pave_lanes()
		return
	starter_docks()
	_pave_lanes()
	# Slipways after the lanes: the island's shore paths reach the coves.
	var g := preload("res://scripts/city/villagers/walk_graph.gd").new(sim)
	var spots: Array = []
	spots.append_array(map.villages_of(sim.nation))
	if spots.is_empty():
		for b: Dictionary in sim.buildings.values(): spots.append(b.door)
	starter_slips(spots, g)
	starter_slips(spots, g, "ferry_landing")
	# The builder's purse paid for the starter town; the town keeps a few
	# houses' worth and lives on what it makes from here (Types.START_AFTER_TOWN).
	for k: String in Types.START_AFTER_TOWN: sim.goods[k] = float(Types.START_AFTER_TOWN[k])
	sim.ledger.clear()

## The island's own mule paths round each village, paved as streets in the
## village's style (street_styles.gd), so a town opens on its own lanes: the
## longest run of path cells from near the village, walked cell to cell.
func _pave_lanes() -> void:
	var spots: Array[Vector2i] = [town_centre]
	spots.append_array(map.villages_of(sim.nation))
	var paved := 0
	for at: Vector2i in spots:
		var start := _nearest_road(at, 20)
		if start.x < 0 or not map.inside(start) or map.road[map.index(start)] == 0: continue
		# Walk the path both ways from `start`, never back on itself, up to 70 cells.
		var line: Array[Vector2i] = [start]
		var seen := {start: true}
		for way in 2:
			var c := start
			var run: Array[Vector2i] = []
			for n in 70:
				var next := Vector2i(-1, -1)
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
					var k := c + d
					if map.inside(k) and map.road[map.index(k)] != 0 and not seen.has(k) and sim.building_at(k).is_empty():
						next = k
						break
				if next.x < 0: break
				seen[next] = true
				run.append(next)
				c = next
			if way == 0:
				run.reverse()
				line = run + line
			else:
				line += run
		if line.size() < 8: continue
		var pts := PackedVector3Array()
		for i in range(0, line.size(), 4): pts.append(map.world_at(line[i]))
		pts.append(map.world_at(line[-1]))
		if not streets.add(pts).is_empty(): paved += 1
	if paved > 0: print("island city: %d village lanes paved" % paved)

## A town with no farm or fishery starves, and on steep islands neither may
## fit beside a road. Then the nearest spot that only lacks a road gets a short
## street from the nearest road to its edge, and the farm (else a fishery)
## goes there.
func _ensure_food(ring: Array[Vector2i]) -> void:
	if sim.count("farm") + sim.count("fishery") > 0: return
	for kind: String in ["farm", "fishery"]:
		for i in mini(ring.size(), 30000):
			if _lane_to(kind, town_centre + ring[i]): return

## Places `kind` at `c` if the spot only lacks a road, after laying a short
## street to it from the nearest road. True when it went down.
func _lane_to(kind: String, c: Vector2i) -> bool:
	if not map.inside(c) or sim.occupied[map.index(c)] != 0 or sim.road_at(c): return false
	for r in 4:
		var f: Dictionary = sim.fit(kind, c, r)
		if String(f.why) != "needs a road": continue
		var rect: Rect2i = f.rect
		var mid := rect.get_center()
		for e: Vector2i in [Vector2i(mid.x, rect.end.y), Vector2i(mid.x, rect.position.y - 1), Vector2i(rect.end.x, mid.y), Vector2i(rect.position.x - 1, mid.y)]:
			var from := _nearest_road(e, 80)
			if from.x < 0 or rect.has_point(from): continue
			var plan: Dictionary = streets.plan(PackedVector3Array([map.world_at(from), map.world_at(e)]))
			if String(plan.why) != "": continue
			var crosses := false
			for k: Vector2i in plan.cells:
				if rect.has_point(k): crosses = true
			if crosses: continue
			streets.add(PackedVector3Array([map.world_at(from), map.world_at(e)]))
			if not sim.place(kind, c, r).is_empty():
				print("island city: the starter %s got its own lane (%d m)" % [kind, roundi(float(plan.length))])
				return true
	return false

## The nearest road cell within `radius` of `c`, or (-1, -1).
func _nearest_road(c: Vector2i, radius: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd := INF
	for y in range(c.y - radius, c.y + radius + 1):
		for x in range(c.x - radius, c.x + radius + 1):
			var k := Vector2i(x, y)
			if not map.inside(k) or not sim.road_at(k): continue
			var d := float((k - c).length_squared())
			if d < bd:
				bd = d
				best = k
	return best

func _last_placed(kind: String) -> Vector2i:
	var best := -1
	var at := town_centre
	for b: Dictionary in sim.buildings.values():
		if b.kind == kind and int(b.id) > best:
			best = int(b.id)
			at = (b.rect as Rect2i).position
	return at

func _starter_centre() -> Vector2i:
	# The harbour or the village with the most land to build and farm on round it
	# (an archipelago's harbour can sit on a sheer islet).
	var spots: Array[Vector2i] = []
	var hc: Vector2i = map.harbor_of(sim.nation)
	if hc.x >= 0: spots.append(hc)
	spots.append_array(map.villages_of(sim.nation))
	var best := Vector2i(-1, -1)
	var most := -1
	for c: Vector2i in spots:
		var n := 0
		for y in range(c.y - 40, c.y + 41, 2):
			for x in range(c.x - 40, c.x + 41, 2):
				var k := Vector2i(x, y)
				if map.inside(k) and map.terrain_at(k) in ["buildable", "terrace"]: n += 1
		# The harbour wins a tie, for its quay.
		if n > most:
			most = n
			best = c
	if best.x >= 0: return best
	for p: Dictionary in map.plots:
		if int(p.get("nation", sim.nation)) == sim.nation: return Vector2i(int(p.rect.x), int(p.rect.y))
	return sim.region.get_center()

## The town's harbour works on the shore nearest it (the bake's harbour
## when that is near), with a lane down to it if it needs one; its crew
## build the harbour out from there (scripts/city/harbour/).
func starter_harbour() -> void:
	if sim.count("harbour") > 0: return
	var at := town_centre
	var hc: Vector2i = map.harbor_of(sim.nation)
	if hc.x >= 0 and (hc - town_centre).length() < 90.0: at = hc
	# The shore cell nearest that spot.
	var best := Vector2i(-1, -1)
	var bd := INF
	for dy in range(-60, 61):
		for dx in range(-60, 61):
			var c := at + Vector2i(dx, dy)
			if not map.inside(c) or not map.buildable(c): continue
			var wet := false
			for e: Vector2i in map.STEPS.values():
				if map.terrain_at(c + e) == "sea": wet = true
			if not wet: continue
			var d := float(dx * dx + dy * dy)
			if d < bd:
				bd = d
				best = c
	if best.x < 0:
		# A cliff coast: no buildable cell meets the sea near town. Take the
		# nearest buildable clifftop cell within a few cells of the water.
		best = _clifftop_near(at, 120, 5)
	if best.x < 0:
		print("island city: no shore for the harbour works near town")
		return
	if _place_near("harbour", best, 24).is_empty() and not _lane_near("harbour", best, 24):
		print("island city: no room on the shore for the harbour works")
		return
	# Fishermen beside it, when the town has none yet.
	if sim.count("fishery") == 0 and _place_near("fishery", best, 24).is_empty(): _lane_near("fishery", best, 24)

## The nearest buildable cell to `at` (within `radius`) that has sea within
## `reach` cells, nearest first; (-1, -1) when there is none.
func _clifftop_near(at: Vector2i, radius: int, reach: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd := INF
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var d := float(dx * dx + dy * dy)
			if d >= bd: continue
			var c := at + Vector2i(dx, dy)
			if not map.inside(c) or not map.buildable(c): continue
			var wet := false
			for oy in range(-reach, reach + 1):
				for ox in range(-reach, reach + 1):
					if not wet and map.terrain_at(c + Vector2i(ox, oy)) == "sea": wet = true
			if wet:
				bd = d
				best = c
	return best

## An airship dock on every island that has a village, beside its town.
func starter_docks() -> void:
	var g := preload("res://scripts/city/villagers/walk_graph.gd").new(sim)
	var done := {}
	var spots: Array = []
	spots.append_array(map.villages_of(sim.nation))
	if spots.is_empty():
		for b: Dictionary in sim.buildings.values(): spots.append(b.door)
	for at: Vector2i in spots:
		var isl: int = g.island_of(g.nearest(at, 30))
		if isl < 0 or done.has(isl): continue
		if not _place_near("airship_dock", at, 40).is_empty() or _lane_near("airship_dock", at, 40):
			done[isl] = true

## A seaplane slipway (or `kind`: a ferry landing) on every island with a village, on the shore nearest
## its village: the nearest spot that fits, else the nearest that only lacks
## a road and can be given a lane (steep island coasts have few of either).
func starter_slips(spots: Array, g: RefCounted, kind := "seaplane_slip") -> void:
	var want := {}       # island -> village cell
	for at: Vector2i in spots:
		var isl: int = g.island_of(g.nearest(at, 30))
		if isl >= 0 and not want.has(isl): want[isl] = at
	if want.is_empty(): return
	# One pass over the shore: where a slipway would stand, by island.
	var fits := {}
	var lanes := {}
	var isl_of := {}
	var reg: Rect2i = sim.region
	# Only cells with the sea in a slipway's reach are worth a fit.
	var wet := _near_sea(reg, 12)
	for y in range(reg.position.y, reg.end.y):
		for x in range(reg.position.x, reg.end.x):
			if wet[(y - reg.position.y) * reg.size.x + x - reg.position.x] == 0: continue
			var c := Vector2i(x, y)
			if not map.buildable(c) or map.height_at(c) > 14.0: continue
			for rot in 2:
				var why: String = sim.why_not(kind, c, rot)
				if why != "" and why != "needs a road": continue
				# The island by 6-cell blocks (a nearest-road search per cell was most of the start).
				var bk := Vector2i(x / 6, y / 6)
				if not isl_of.has(bk): isl_of[bk] = g.island_of(g.nearest(bk * 6 + Vector2i(3, 3), 43))
				var isl: int = isl_of[bk]
				if not want.has(isl): continue
				var d := Vector2(c - (want[isl] as Vector2i)).length()
				var list: Dictionary = fits if why == "" else lanes
				if not list.has(isl): list[isl] = []
				(list[isl] as Array).append([d, c, rot])
				break
	for isl: int in want:
		var placed := false
		var near: Array = fits.get(isl, [])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for f: Array in near:
			if not sim.place(kind, f[1], f[2]).is_empty():
				placed = true
				break
		if placed: continue
		var far: Array = lanes.get(isl, [])
		far.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var ok := false
		for k in mini(far.size(), 8):
			if _lane_to(kind, far[k][1]):
				ok = true
				break
		for k in mini(far.size(), 40):
			if ok: break
			ok = _road_to(kind, far[k][1], far[k][2])
	print("island city: %d %s (%d islands with a village)" % [sim.count(kind), kind, want.size()])

## Per cell of `reg` (row-major): 1 where open sea lies within `reach` cells
## (a square), by running counts along the rows, then down the columns.
func _near_sea(reg: Rect2i, reach: int) -> PackedByteArray:
	var w := reg.size.x
	var h := reg.size.y
	var sea_name: int = map.terrain_names.find("sea")
	var rows := PackedByteArray()
	rows.resize(w * h)
	for y in h:
		var run := PackedInt32Array()
		run.resize(w + 1)
		var base: int = (y + reg.position.y) * map.width + reg.position.x
		for x in w:
			run[x + 1] = run[x] + (1 if map.terrain[base + x] == sea_name else 0)
		for x in w:
			if run[mini(x + reach + 1, w)] - run[maxi(x - reach, 0)] > 0: rows[y * w + x] = 1
	var out := PackedByteArray()
	out.resize(w * h)
	var col := PackedInt32Array()
	col.resize(h + 1)
	for x in w:
		for y in h: col[y + 1] = col[y] + rows[y * w + x]
		for y in h:
			if col[mini(y + reach + 1, h)] - col[maxi(y - reach, 0)] > 0: out[y * w + x] = 1
	return out

## A slipway that only lacks a road gets a track of road cells (the T tool's)
## from its door side to the nearest road, found cell by cell over ground a
## road can take, up to 40 cells; then it's placed.
func _road_to(kind: String, c: Vector2i, rot: int) -> bool:
	var f: Dictionary = sim.fit(kind, c, rot)
	if String(f.why) != "needs a road": return false
	var rect: Rect2i = f.rect
	var start: Array[Vector2i] = []
	for e: String in map.EDGES:
		for k: Vector2i in map.edge_cells(rect, e):
			if map.inside(k) and sim.occupied[map.index(k)] == 0 and map.terrain_at(k) != "sea": start.append(k)
	var came := {}
	var q: Array[Vector2i] = []
	for k: Vector2i in start:
		came[k] = k
		q.append(k)
	var hit := Vector2i(-1, -1)
	var head := 0
	while head < q.size() and q.size() < 6000:
		var k: Vector2i = q[head]
		head += 1
		if Vector2(k - c).length() > 40.0: continue
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := k + o
			if came.has(n) or rect.has_point(n): continue
			if sim.road_at(n):
				came[n] = k
				hit = n
				break
			# A track goes down steep shore ground and cliffs too (steps cut in
			# the rock, as island landing stairs are), never through buildings
			# or over the water.
			if not map.inside(n) or sim.occupied[map.index(n)] != 0: continue
			if map.terrain_at(n) == "sea": continue
			came[n] = k
			q.append(n)
		if hit.x >= 0: break
	if hit.x < 0: return false
	var cell: Vector2i = came[hit]
	var laid := 0
	while true:
		sim.lay_track(cell)
		laid += 1
		if came[cell] == cell: break
		cell = came[cell]
	if sim.place(kind, c, rot).is_empty(): return false
	print("island city: the starter %s got a track of %d road cells" % [kind, laid])
	return true

## Like _place_near, but for a spot that only lacks a road: it gets a lane.
func _lane_near(kind: String, at: Vector2i, reach: int) -> bool:
	for r in range(0, reach):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r: continue
				if _lane_to(kind, at + Vector2i(dx, dy)): return true
	return false

## Places `kind` at the first spot that fits on rings round `at`, out to `reach` cells.
func _place_near(kind: String, at: Vector2i, reach: int) -> Dictionary:
	for r in range(0, reach):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r: continue
				for rot in 4:
					var b: Dictionary = sim.place(kind, at + Vector2i(dx, dy), rot)
					if not b.is_empty(): return b
	return {}

func _unhandled_input(e: InputEvent) -> void:
	if sim == null: return
	if nations != null and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F4:
		nations.toggle_map()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_N and not _flying() and not _at_helm():
			_toggle_ship()
			return
		if _at_ship():
			if e.physical_keycode == KEY_ESCAPE: _toggle_ship()
			elif e.physical_keycode == KEY_L: _liner_flight()
			elif e.physical_keycode == KEY_F1: _numbers.visible = not _numbers.visible
			return
		if e.physical_keycode == KEY_G and not _flying():
			_toggle_helm()
			return
		if _at_helm():
			if e.physical_keycode == KEY_ESCAPE: _toggle_helm()
			elif e.physical_keycode == KEY_F1: _numbers.visible = not _numbers.visible
			return
		if e.physical_keycode == KEY_F:
			_toggle_fly()
			return
		if _flying():
			if e.physical_keycode == KEY_ESCAPE: _toggle_fly()
			elif e.physical_keycode == KEY_F1: _numbers.visible = not _numbers.visible
			return
		if e.physical_keycode == KEY_TAB:
			_next_village()
			return
	if _flying() or _at_helm() or _at_ship(): return
	# With no tool in hand, the mouse commands the walkers.
	if walkers != null and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F3:
		if walkers.battle or not walkers.carriers.follow:
			_battle_cam = not _battle_cam
			_say("Battle camera follows the fighting" if _battle_cam else "Battle camera let go")
		if not walkers.battle and walkers.carriers.demo:
			walkers.carriers.follow = not walkers.carriers.follow
			_say("Camera follows the troopship" if walkers.carriers.follow else "Camera let go of the troopship")
		return
	if walkers != null and tool == "" and not demolishing and walkers.handle(e): return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_B:
			_order_ship()
			return
		if e.physical_keycode == KEY_L:
			_liner_flight()
			return
		if HOTKEYS.has(e.physical_keycode):
			tool = HOTKEYS[e.physical_keycode]
			demolishing = false
			drawing.clear()
		elif (e.physical_keycode == KEY_ENTER or e.physical_keycode == KEY_KP_ENTER) and tool == "street":
			_finish_street()
		elif e.physical_keycode == KEY_R: rotation_q = (rotation_q + 1) % 4
		elif e.physical_keycode == KEY_X:
			demolishing = true
			tool = ""
		elif e.physical_keycode == KEY_ESCAPE:
			if not drawing.is_empty():
				drawing.clear()
				return
			tool = ""
			demolishing = false
		elif e.physical_keycode == KEY_SPACE: speed_i = 0 if speed_i != 0 else 1
		elif e.physical_keycode == KEY_EQUAL or e.physical_keycode == KEY_KP_ADD: speed_i = mini(speed_i + 1, SPEEDS.size() - 1)
		elif e.physical_keycode == KEY_MINUS or e.physical_keycode == KEY_KP_SUBTRACT: speed_i = maxi(speed_i - 1, 1)
		elif e.physical_keycode == KEY_F1: _numbers.visible = not _numbers.visible
	if e is InputEventMouseButton:
		# A right click (not a drag, which turns the camera) undoes or drops the tool.
		if e.button_index == MOUSE_BUTTON_RIGHT and not e.pressed and not cam.orbited:
			if tool == "street" and not drawing.is_empty():
				drawing.remove_at(drawing.size() - 1)
				return
			tool = ""
			demolishing = false
		if e.button_index == MOUSE_BUTTON_LEFT:
			if tool == "street":
				if e.pressed: _street_click(e.position, e.double_click)
				return
			_laying = e.pressed and tool == Types.ROAD
			if e.pressed: _act(e.position)
	if e is InputEventMouseMotion and _laying:
		_act(e.position)

func _act(screen: Vector2) -> void:
	var c: Variant = _cell_under(screen)
	if c == null: return
	if c == _last_cell and _laying: return
	_last_cell = c
	if demolishing:
		if not streets.remove_at(c): sim.demolish(c)
	elif tool != "": sim.place(tool, _anchor(c), rotation_q)

## The rect's top-left for a building centred on cell `c`.
## A click while drawing a street: a point, or (double click) the last point.
func _street_click(screen: Vector2, last: bool) -> void:
	var hit: Variant = cam.ground_hit(screen)
	if hit == null: return
	var p: Vector3 = hit
	if drawing.is_empty() or Vector2(p.x - drawing[-1].x, p.z - drawing[-1].z).length() > 1.0:
		drawing.append(p)
	if last: _finish_street()

func _finish_street() -> void:
	if drawing.size() >= 2: streets.add(drawing)
	drawing.clear()
	street_view.hide_preview()

func _anchor(c: Vector2i) -> Vector2i:
	var s := Types.turned_size(tool, rotation_q)
	return c - Vector2i((s.x - 1) / 2, (s.y - 1) / 2)

func _cell_under(screen: Vector2) -> Variant:
	var hit: Variant = cam.ground_hit(screen)
	if hit == null: return null
	var c: Vector2i = map.cell_at(hit)
	return c if map.inside(c) else null

## --cam-at=X,Z[,BOOM[,TILT]]: three seconds in, put the camera over world
## X,Z (for looking at a spot named in the log, such as a landing).
var _cam_at_done := false
func _cam_at_step() -> void:
	if _cam_at_done or Time.get_ticks_msec() < 3000: return
	_cam_at_done = true
	for a: String in LaunchArgs.user_args():
		if not a.begins_with("--cam-at="): continue
		var v := a.get_slice("=", 1).split(",")
		if v.size() < 2: return
		cam.pivot = Vector3(float(v[0]), cam.pivot.y, float(v[1]))
		if v.size() > 2: cam._boom_to = float(v[2])
		if v.size() > 3: cam._tilt = float(v[3])
		print("island city: camera at ", cam.pivot)

## The airships fly in the sky's wind (EndlessLook's, as the sea's waves and
## the trees have it): m/s = AIR_WIND_BASE + AIR_WIND_PER x its strength.
const AIR_WIND_BASE := 2.0
const AIR_WIND_PER := 6.0
func _air_step() -> void:
	if fleet == null: return
	fleet.day_seconds = DAY_SECONDS
	if ferries != null: ferries.day_seconds = DAY_SECONDS
	if look != null and look.get("wind_direction") != null:
		var dir: Vector2 = look.wind_direction
		var w := float(look.get("_wind")) if look.get("_wind") != null else 0.75
		fleet.wind = dir.normalized() * (AIR_WIND_BASE + AIR_WIND_PER * w)
	if helm != null: helm.wind = fleet.wind
	if walkers != null and walkers.get("carriers") != null: walkers.carriers.wind = fleet.wind
	# The troopships are in the same sky: the airships keep clear of them.
	fleet.obstacles.clear()
	if walkers != null and walkers.get("carriers") != null:
		for c: Dictionary in walkers.carriers.list:
			fleet.obstacles.append([c.pos, 78.0, 28.0])
	if walkers != null and walkers.get("air") != null: walkers.air.wind = Vector3(fleet.wind.x, 0.0, fleet.wind.y)

func _process(delta: float) -> void:
	if sim == null or cam == null or fly == null: return
	var speed: float = SPEEDS[speed_i]
	if _day_s_read == false:
		_day_s_read = true
		for a: String in LaunchArgs.user_args():
			if a.begins_with("--day-seconds="): DAY_SECONDS = maxf(a.get_slice("=", 1).to_float(), 1.0)
	_air_step()
	if danger != null: _war_log(delta)
	sim.step(delta * speed / DAY_SECONDS)
	# The rival towns (counted people) step one a frame, every RIVAL_EVERY
	# frames, with the days they're owed: all three every frame was ~1 ms.
	for r: Dictionary in rivals: r.pend = float(r.get("pend", 0.0)) + delta * speed / DAY_SECONDS
	if not rivals.is_empty():
		_rival_i += 1
		if _rival_i % RIVAL_EVERY == 0:
			var r: Dictionary = rivals[(_rival_i / RIVAL_EVERY) % rivals.size()]
			(r.sim as RefCounted).step(float(r.pend))
			r.pend = 0.0
	_light_step()
	_tour_step(delta)
	_cam_at_step()
	if walkers != null and walkers.battle and _battle_cam and walkers.heat > 0.05 and cam.current:
		var k := clampf(delta * 0.5, 0.0, 1.0)
		var to: Vector3 = walkers.hot
		cam.pivot = cam.pivot.lerp(Vector3(to.x, cam.pivot.y, to.z), k)
		cam._boom_to = lerpf(cam._boom_to, 230.0, k * 0.5)
	elif walkers != null and walkers.carriers.follow and not walkers.carriers.list.is_empty() and cam.current:
		var k := clampf(delta * 0.6, 0.0, 1.0)
		var to: Vector3 = walkers.carriers.list[0].pos
		cam.pivot = cam.pivot.lerp(Vector3(to.x, cam.pivot.y, to.z), k)
		cam._boom_to = lerpf(cam._boom_to, 160.0, k * 0.5)
	var eye: Camera3D = fly.camera if _flying() else (helm.camera if _at_helm() else (ship_helm.camera if _at_ship() else cam))
	if navy != null: navy.eye = eye
	if seaplane_view != null: seaplane_view.eye = eye
	if ferry_view != null: ferry_view.eye = eye
	_flash_t = maxf(_flash_t - delta, 0.0)
	if _pan_on: _pan_move(delta)
	var t0 := Time.get_ticks_usec()
	if look != null: look.step(delta, eye.global_position, -eye.global_basis.z, eye)
	var t1 := Time.get_ticks_usec()
	if land != null: land.step(eye.global_position)
	var t2 := Time.get_ticks_usec()
	if cover != null: cover.step(eye)
	var t3 := Time.get_ticks_usec()
	_update_ghost()
	if _pan_on: _pan_log(delta, [t1 - t0, t2 - t1, t3 - t2])
	_pace(delta)
	if _fit_shadow: _fit_shadows(eye)
	# The HUD's counts walk the villagers, fleet and harbours (~6 ms at day 25),
	# so it is redrawn four times a second, not every frame.
	_hud_t -= delta
	if _hud_t <= 0.0:
		_hud_t = 0.25
		_update_hud()

## --tour: close-ups of what the town has, in turn (see the flags above).
var _tour: Array = []
var _tour_i := -1
var _tour_t := 0.0
var _tour_every := 0.0
var _tour_dir := ""

## --perf-tour: the camera over the town, far out, and close over each of the
## first ships (high and low), logging each stop's frame rate, worst frame,
## draw calls and primitives, to find what a view costs on the player's machine.
var _perf_tour := false
var _perf_ms: Array[float] = []
func _perf_stops() -> Array:
	if _strip_view != "": return _strip_stops()
	var out: Array = [{"what": "town", "at": cam.pivot, "boom": 260.0, "tilt": cam._tilt},
		{"what": "far", "at": cam.pivot, "boom": 1500.0, "tilt": 1.1}]
	if navy != null:
		for i in mini(navy.ships.size(), 6):
			var b: RefCounted = navy.ships[i].body
			out.append({"what": "ship %d %s high" % [i, b.name], "at": b.pos, "boom": 160.0, "tilt": 0.9})
			out.append({"what": "ship %d %s low" % [i, b.name], "at": b.pos, "boom": 50.0, "tilt": 0.35})
	out.append({"what": "sea low", "at": cam.pivot + Vector3(0, 0, 600), "boom": 40.0, "tilt": 0.25})
	return out

func _perf_note(what: String) -> void:
	if _perf_ms.is_empty(): return
	var sum := 0.0
	var worst := 0.0
	for m in _perf_ms:
		sum += m
		worst = maxf(worst, m)
	var vp := get_viewport()
	print("island city perf: %s: %.0f fps (mean %.1f ms, worst %.0f ms), 3D %dx%d at %d%% mode %d, draw calls %d, prims %d" % [what, 1000.0 / (sum / _perf_ms.size()), sum / _perf_ms.size(), worst,
		vp.get_visible_rect().size.x, vp.get_visible_rect().size.y, roundi(vp.scaling_3d_scale * 100.0), vp.scaling_3d_mode,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])

## --perf-pan: after 10 s the camera pans at PAN_SPEED round a PAN_RADIUS m
## circle about the town (boom 160), as a player sweeping the map does, and
## each second logs the frames (mean, worst, how many over 50 ms) and the
## worst ms of this frame's look, land and cover steps and of the whole
## process and physics passes, with the land chunks committed, to find what
## a moving camera hitches on.
const PAN_SPEED := 60.0
const PAN_RADIUS := 700.0
var _pan_on := false
var _pan_t := 0.0
var _pan_centre := Vector3.INF
var _pan_log_t := 0.0
var _pan_ms: Array[float] = []
var _pan_worst := [0.0, 0.0, 0.0, 0.0, 0.0]
var _pan_built := 0
## --perf-pan=strip: a tighter sweep (STRIP_RADIUS m) over the town itself,
## where the wide sweep hitched, with each child of the city stopped from
## processing in turn for STRIP_HOLD s (its last 4 s timed), to find whose
## per-frame work it is.
const STRIP_RADIUS := 150.0
const STRIP_HOLD := 7.0
var _pan_strip := false
var _pan_nodes: Array = []
var _pan_node_i := -1
var _pan_node_t := 0.0
var _pan_node_ms: Array[float] = []
var _pan_node_proc := 0.0
func _pan_move(delta: float) -> void:
	if Time.get_ticks_msec() < 10000: return
	if _pan_centre == Vector3.INF:
		_pan_centre = map.world_at(town_centre)
		cam._boom_to = 160.0
		cam._tilt = 0.6
		print("island city pan: from ", _pan_centre)
		if _pan_strip:
			_pan_nodes = [null]
			for n: Node in get_children():
				if n != cam and n.process_mode != Node.PROCESS_MODE_DISABLED: _pan_nodes.append(n)
			_pan_nodes.append(null)
	_pan_t += delta
	var r := STRIP_RADIUS if _pan_strip else PAN_RADIUS
	var a := _pan_t * PAN_SPEED / r
	cam.pivot = _pan_centre + Vector3(cos(a) - 1.0, 0.0, sin(a)) * r
	if not _pan_strip: return
	_pan_node_t -= delta
	if _pan_node_i >= 0 and _pan_node_t <= 4.0:
		_pan_node_ms.append(delta * 1000.0)
		_pan_node_proc = maxf(_pan_node_proc, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	if _pan_node_t > 0.0: return
	if _pan_node_i >= 0:
		var was: Variant = _pan_nodes[_pan_node_i]
		var sum := 0.0
		var worst := 0.0
		for m in _pan_node_ms:
			sum += m
			worst = maxf(worst, m)
		print("island city pan strip: %s stopped: mean %.1f ms, worst %.0f, worst process %.1f" % ["nothing" if was == null else String((was as Node).name), sum / maxi(_pan_node_ms.size(), 1), worst, _pan_node_proc])
		if was != null: (was as Node).process_mode = Node.PROCESS_MODE_INHERIT
	_pan_node_ms.clear()
	_pan_node_proc = 0.0
	_pan_node_i += 1
	if _pan_node_i >= _pan_nodes.size():
		_pan_strip = false
		print("island city pan strip: done")
		return
	_pan_node_t = STRIP_HOLD
	var next: Variant = _pan_nodes[_pan_node_i]
	if next != null: (next as Node).process_mode = Node.PROCESS_MODE_DISABLED

func _pan_log(delta: float, steps: Array) -> void:
	if _pan_centre == Vector3.INF: return
	_pan_ms.append(delta * 1000.0)
	for i in 3: _pan_worst[i] = maxf(_pan_worst[i], float(steps[i]) / 1000.0)
	_pan_worst[3] = maxf(_pan_worst[3], Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_pan_worst[4] = maxf(_pan_worst[4], Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_pan_log_t += delta
	if _pan_log_t < 1.0: return
	_pan_log_t = 0.0
	var sum := 0.0
	var worst := 0.0
	var slow := 0
	for m in _pan_ms:
		sum += m
		worst = maxf(worst, m)
		if m > 50.0: slow += 1
	var built := int(land.stats.committed) if land != null else 0
	print("island city pan: t %.0f  mean %.1f ms  worst %.0f  over50 %d  |  worst look %.1f land %.1f cover %.1f process %.1f physics %.1f  |  land chunks +%d  3D %d%%" % [_pan_t, sum / _pan_ms.size(), worst, slow,
		_pan_worst[0], _pan_worst[1], _pan_worst[2], _pan_worst[3], _pan_worst[4], built - _pan_built, roundi(get_viewport().scaling_3d_scale * 100.0)])
	_pan_built = built
	_pan_ms.clear()
	_pan_worst = [0.0, 0.0, 0.0, 0.0, 0.0]

## --perf-strip=town|sea|ship: the perf tour held on one view, with one part of
## the scene turned off at each stop (every child of the city and of the look
## hidden in turn, then the sky, fog, sun shadows and sky reflections), to
## find what that view's frame costs on a GPU whose timestamps read zero.
var _strip_view := ""
var _strip_undo := Callable()
func _strip_stops() -> Array:
	var at: Vector3 = cam.pivot
	var boom := 260.0
	var tilt: float = cam._tilt
	if _strip_view == "sea":
		at = cam.pivot + Vector3(0, 0, 600)
		boom = 40.0
		tilt = 0.25
	elif _strip_view == "ship" and navy != null and navy.ships.size() > 2:
		at = navy.ships[2].body.pos
		boom = 50.0
		tilt = 0.35
	var out: Array = [{"what": "strip base", "strip": ""}]
	for n: Node in get_children():
		if n is Node3D and (n as Node3D).visible: out.append({"what": "strip node " + String(n.name), "strip": n})
	if look != null:
		for n: Node in look.get_children():
			if n is Node3D and (n as Node3D).visible: out.append({"what": "strip look/" + String(n.name), "strip": n})
		if look.lighting != null:
			for n: Node in look.lighting.get_children():
				if n is Node3D and (n as Node3D).visible: out.append({"what": "strip lighting/" + String(n.name), "strip": n})
		for k: String in ["sky", "fog", "shadows", "reflections", "everything"]:
			out.append({"what": "strip " + k, "strip": k})
	out.append({"what": "strip base again", "strip": ""})
	for o: Dictionary in out:
		o["at"] = at
		o["boom"] = boom
		o["tilt"] = tilt
	return out

func _strip(what: Variant) -> void:
	if _strip_undo.is_valid(): _strip_undo.call()
	_strip_undo = Callable()
	if what is Node3D:
		var n := what as Node3D
		n.visible = false
		_strip_undo = func() -> void: n.visible = true
		return
	if look == null or String(what) == "": return
	var env: Environment = look.environment
	match String(what):
		"sky":
			var m := env.background_mode
			var c := env.background_color
			env.background_color = Color(0.62, 0.78, 0.92)
			env.background_mode = Environment.BG_COLOR
			_strip_undo = func() -> void:
				env.background_mode = m
				env.background_color = c
		"fog":
			env.fog_enabled = false
			_strip_undo = func() -> void: env.fog_enabled = true
		"shadows":
			look.sun.shadow_enabled = false
			_strip_undo = func() -> void: look.sun.shadow_enabled = true
		"reflections":
			var r := env.reflected_light_source
			env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
			_strip_undo = func() -> void: env.reflected_light_source = r
		"everything":
			var hidden: Array[Node3D] = []
			for n: Node in get_children():
				if n is Node3D and (n as Node3D).visible and n != cam and n != look:
					(n as Node3D).visible = false
					hidden.append(n)
			_strip_undo = func() -> void:
				for n: Node3D in hidden: n.visible = true

func _tour_stops() -> Array:
	if _perf_tour: return _perf_stops()
	var out: Array = []
	var seen := {}
	for st: Dictionary in streets.streets.values():
		var style := String(st.get("style", ""))
		if seen.has(style): continue
		var path: PackedVector3Array = st.path
		var stairs: PackedByteArray = st.stairs
		var idx := path.size() / 2
		for i in range(path.size() / 3, path.size() - 1):
			if stairs[i] == 0 and stairs[maxi(i - 1, 0)] == 0 and stairs[mini(i + 1, path.size() - 2)] == 0:
				idx = i
				break
		seen[style] = true
		out.append({"what": "street-" + style, "at": path[idx], "boom": 18.0, "tilt": 0.45})
	if villagers != null and villagers.get("fields") != null:
		for f: Dictionary in villagers.fields.fields.values():
			out.append({"what": "field", "at": map.world_at((f.rect as Rect2i).get_center()), "boom": 34.0, "tilt": 0.1})
			break
	for b: Dictionary in sim.buildings.values():
		if b.kind == "airship_dock":
			out.append({"what": "dock", "at": map.world_at((b.rect as Rect2i).get_center()), "boom": 45.0, "tilt": 0.0})
			break
	if harbours != null:
		for h: Dictionary in harbours.harbours.values():
			if (h.cells as Array).is_empty(): continue
			out.append({"what": "harbour", "at": map.world_at(h.anchor) + Vector3(0, 0, 0), "boom": 70.0 + 2.0 * float(h.reach), "tilt": 0.05})
			break
	if fleet != null and not fleet.ships.is_empty():
		out.append({"what": "airship", "ship": 0, "boom": 60.0, "tilt": -0.1})
	out.append({"what": "town", "at": map.world_at(town_centre), "boom": 160.0, "tilt": 0.0})
	return out

func _tour_step(delta: float) -> void:
	if _tour_every <= 0.0 or _flying() or _at_helm(): return
	_tour_t -= delta
	# Save the stop just before moving on, once the camera has settled.
	if _tour_i >= 0 and _tour_dir != "" and _tour_t <= 1.0 and _tour_t + delta > 1.0:
		var stop: Dictionary = _tour[_tour_i]
		var path := "%s/tour-%02d-%s.png" % [_tour_dir, _tour_i, stop.what]
		get_viewport().get_texture().get_image().save_png(path)
		print("island city tour: saved ", path)
	# The perf tour times the settled part of each stop (its last 4 s).
	if _perf_tour and _tour_i >= 0:
		if _tour_t <= 4.0: _perf_ms.append(delta * 1000.0)
		if _tour_t <= 0.0:
			_perf_note(String(_tour[_tour_i].what))
			_perf_ms.clear()
	if _tour_t > 0.0: return
	if _tour.is_empty() or _tour_i + 1 >= _tour.size():
		_tour = _tour_stops()
		_tour_i = -1
	_tour_i += 1
	_tour_t = _tour_every
	var stop: Dictionary = _tour[_tour_i]
	if stop.has("strip"): _strip(stop.strip)
	var at: Vector3 = stop.get("at", Vector3.ZERO)
	if stop.has("ship") and fleet.ships.size() > int(stop.ship):
		at = fleet.ships[int(stop.ship)].pos
	cam._tilt = float(stop.tilt)
	cam.glide_to(at, float(stop.boom))
	print("island city tour: ", stop.what)

func _flying() -> bool:
	return fly != null and fly.active

func _at_helm() -> bool:
	return helm != null and helm.active

func _at_ship() -> bool:
	return ship_helm != null and ship_helm.active

## N: command of the battleship nearest the camera, or (in command) hand her
## back to her captain, who takes her back to the squadron's patrol.
func _toggle_ship() -> void:
	if navy == null or navy.ships.is_empty():
		_say("No battleships here (no open water deep enough off this island)")
		return
	if not _at_ship():
		tool = ""
		demolishing = false
		drawing.clear()
		view.hide_ghost()
		street_view.hide_preview()
		ship_helm.begin(navy.nearest(cam.pivot))
		return
	var got: Array = ship_helm.end()
	cam.yaw = float(got[1])
	cam.look_at_point(got[0])
	cam.current = true

## G: the helm of the nearest moored airship to the city camera, or (at the
## helm) let go: moored at a dock in reach, else it flies itself to the nearest.
func _toggle_helm() -> void:
	if helm == null or fleet == null: return
	if not _at_helm():
		var s: Dictionary = fleet.nearest_free(cam.pivot, 260.0)
		if s.is_empty():
			_say("No airship near: build a dock (H), and its crew build one from wood" if fleet.docks().is_empty() else "No free airship near here (they're out flying, or still being built)")
			return
		fleet.take_helm(s)
		tool = ""
		demolishing = false
		drawing.clear()
		view.hide_ghost()
		street_view.hide_preview()
		helm.begin(s)
		return
	var s: Dictionary = helm.ship
	var got: Array = helm.end()
	fleet.leave_helm(s)
	_say("Moored" if s.state == "moored" else "Let go: she flies herself to the nearest dock")
	cam.yaw = float(got[1])
	cam.look_at_point(got[0])
	cam.current = true

## B over a dock: order one more airship there.
func _order_ship() -> void:
	var vp := get_viewport()
	var c: Variant = _cell_under(vp.get_mouse_position()) if vp != null else null
	var b: Dictionary = sim.building_at(c) if c != null else {}
	if not b.is_empty() and b.kind == "seaplane_slip" and seaplanes != null:
		if seaplanes.order(int(b.id)): _say("Seaplane ordered (%d wood, %d coin for the engine when the crew lay her down)" % [int(seaplanes.ship_cost.wood), int(seaplanes.ship_cost.coin)])
		else: _say("That slipway has enough orders")
		return
	if not b.is_empty() and b.kind == "ferry_landing" and ferries != null:
		if ferries.order(int(b.id)): _say("Ferry ordered (%d wood, %d coin for her boiler and engine when the crew lay her keel)" % [int(ferries.ship_cost.wood), int(ferries.ship_cost.coin)])
		else: _say("That landing has enough orders")
		return
	if b.is_empty() or b.kind != "airship_dock":
		_say("Point at an airship dock (or a seaplane slipway, or a ferry landing) and press B to order another")
		return
	if fleet.order(int(b.id)): _say("Airship ordered (%d wood, %d coin when the crew lay the hull)" % [int(fleet.SHIP_COST.wood), int(fleet.SHIP_COST.coin)])
	else: _say("That dock has enough orders")

## L: the nearest liner's seaplanes up (hoisted out, spread, off), or down
## and back aboard if they're up.
func _liner_flight() -> void:
	if navy == null: return
	var at: Vector3 = ship_helm.ship.body.pos if _at_ship() and not ship_helm.ship.is_empty() else cam.pivot
	var s: Dictionary = ship_helm.ship if _at_ship() and ship_helm.ship.has("air") else navy.nearest_flight(at)
	if s.is_empty():
		_say("No ship with seaplanes in the roads")
		return
	var air: Node = s.air
	if air.stowed() > 0 and air.launch():
		_say("%s: away seaplanes (the derrick hoists them out one by one)" % String(s.body.name))
	else:
		air.recall()
		_say("%s: seaplanes recalled (they land and are hoisted in once she lies still)" % String(s.body.name))

func _say(t: String) -> void:
	_flash = t
	_flash_t = 3.5

## F: up in the little plane from over the city camera's pivot, or back down
## to the city view under wherever the plane is.
func _toggle_fly() -> void:
	if fly == null: return
	if not _flying():
		tool = ""
		demolishing = false
		drawing.clear()
		view.hide_ghost()
		street_view.hide_preview()
		fly.begin(cam.pivot, cam.yaw)
		return
	var got: Array = fly.end()
	cam.yaw = float(got[1])
	cam.look_at_point(got[0])
	cam.current = true

## Tab: the camera flies to the next of the bake's villages.
func _next_village() -> void:
	if map.villages.is_empty(): return
	_village_i = (_village_i + 1) % map.villages.size()
	var v: Dictionary = map.villages[_village_i]
	cam.glide_to(map.world_at(Vector2i(int(v.x), int(v.y))), 220.0)

func _update_ghost() -> void:
	if _at_ship():
		_tip.text = "In command  ·  W/S ring the telegraph up/down, A/D rudder (hold Shift to leave it over), X stop engines, right mouse looks  ·  " + ship_helm.status() + "  ·  N or Esc hands her back"
		return
	if _at_helm():
		_tip.text = "At the helm  ·  W/S ahead and astern, A/D turn, Space rise, Shift sink, hold Ctrl for full speed, right mouse looks  ·  %d m/s  ·  G or Esc lets go (moors at a dock in reach)" % roundi(absf(helm.speed))
		if _flash_t > 0.0: _tip.text = _flash + "  ·  " + _tip.text
		return
	if _flash_t > 0.0 and tool == "":
		_tip.text = _flash
		view.hide_ghost()
		return
	if _flying():
		_tip.text = "Flying  ·  W/S pitch, A/D turn, Space boost, Shift brake, Q/E lean (double tap rolls), right mouse looks  ·  F or Esc lands"
		return
	var vp := get_viewport()
	if tool == "street" and vp != null:
		view.hide_ghost()
		var pts := drawing.duplicate()
		var hit: Variant = cam.ground_hit(vp.get_mouse_position())
		if hit != null: pts.append(hit)
		if pts.size() < 2:
			street_view.hide_preview()
			_tip.text = "Street: click to start, click to bend, double click or Enter to finish  ·  right click undoes a point"
			return
		var plan: Dictionary = streets.plan(pts)
		street_view.show_preview(plan.path, plan.stairs, String(plan.why) == "")
		var steps := 0
		for b: int in plan.stairs: steps += b
		_tip.text = "Street %d m%s, %d stone%s  ·  double click or Enter to finish, right click undoes" % [
			roundi(plan.length), "" if steps == 0 else " (stairs on the steep part)", int(plan.cost.get("stone", 0)),
			"" if String(plan.why) == "" else "  ·  " + String(plan.why)]
		return
	street_view.hide_preview()
	if tool == "" or vp == null:
		view.hide_ghost()
		if demolishing: _tip.text = "Demolish: click a building or road (Esc to stop)"
		else: _tip.text = "1 street  T road cell  2 house  3 farm  4 fishery  5 woodcutter  6 quarry  7 olives  8 press  9 market  0 chapel  H airship dock  P seaplane slipway  F5 ferry landing  J harbour  K lime kiln  ·  X demolish  ·  Tab next village  ·  F fly  ·  G airship helm, B order a ship, seaplane or ferry  ·  N command a ship  ·  L liner's seaplanes"
		return
	var c: Variant = _cell_under(vp.get_mouse_position())
	if c == null:
		view.hide_ghost()
		return
	var f: Dictionary = sim.fit(tool, _anchor(c), rotation_q)
	view.show_ghost(f.get("rect", Rect2i()), String(f.why) == "")
	var cost: Dictionary = Types.kind(tool).cost
	var parts: Array = []
	for g: String in cost: parts.append("%d %s" % [int(cost[g]), g])
	var near := ""
	var n: int = sim.nature_count(tool, f.door if tool == "woodcutter" and (f.door as Vector2i).x >= 0 else (f.get("rect", Rect2i(c, Vector2i.ONE)) as Rect2i).get_center())
	if n >= 0: near = "  ·  %d %s in reach" % [n, {"woodcutter": "trees", "olive_grove": "olive trees", "farm": "wheat fields"}[tool]]
	_tip.text = "%s (%s)%s%s  ·  R turn, right click to stop" % [tool.capitalize(), ", ".join(parts), near, "" if String(f.why) == "" else "  ·  " + String(f.why)]

var _fit_shadow := false
## The sun's shadows reach a little past what the camera looks at (its
## distance to the pivot, or the plane's chase), 160 to 650 m.
func _fit_shadows(eye: Camera3D) -> void:
	var reach := 300.0
	if eye == cam: reach = cam.global_position.distance_to(cam.pivot) * 1.5 + 60.0
	look.sun.directional_shadow_max_distance = clampf(reach, 160.0, 650.0)

## Keeps the last minute's hitches (frames over HITCH_MS) and the worst frame,
## and logs them every 30 s so a run can be checked for stutter from its log.
## The 3D's share of the window's pixels, held to the frame (the engine
## look only, unless --scale3d=X fixes it or --dyn-scale=0): on the M5 Air
## the town view is bound by its pixels (26 ms at 50%, 17 at 35%), the
## ships and the sea not. Over 2 s windows: a slow window steps the share
## down 5 points (to DYN_LOW); three at the frame cap step it back up (to
## where it started), and a step up that slows is undone and not tried
## again for 20 s.
const DYN_LOW := 0.35
const DYN_SLOW_MS := 18.0
const DYN_CAP_MS := 17.2
var _dyn := false
var _dyn_high := -1.0
var _dyn_t := 0.0
var _dyn_sum := 0.0
var _dyn_n := 0
var _dyn_fast := 0
var _dyn_rest := 0.0
var _dyn_stepped_up := false
func _dyn_scale(delta: float) -> void:
	if not _dyn or Time.get_ticks_msec() < 8000: return
	_dyn_sum += delta * 1000.0
	_dyn_n += 1
	_dyn_t += delta
	_dyn_rest = maxf(_dyn_rest - delta, 0.0)
	if _dyn_t < 2.0: return
	var mean := _dyn_sum / _dyn_n
	_dyn_t = 0.0
	_dyn_sum = 0.0
	_dyn_n = 0
	var vp := get_viewport()
	var was := vp.scaling_3d_scale
	if _dyn_high < 0.0: _dyn_high = was
	if mean > DYN_SLOW_MS:
		_dyn_fast = 0
		if _dyn_stepped_up: _dyn_rest = 20.0
		vp.scaling_3d_scale = maxf(was - 0.05, DYN_LOW)
	elif mean < DYN_CAP_MS:
		_dyn_fast += 1
		if _dyn_fast >= 3 and _dyn_rest <= 0.0 and was < _dyn_high - 0.001:
			vp.scaling_3d_scale = minf(was + 0.05, _dyn_high)
			_dyn_fast = 0
	_dyn_stepped_up = vp.scaling_3d_scale > was + 0.001
	if absf(vp.scaling_3d_scale - was) > 0.001:
		print("island city: 3D at %d%% (frames %.1f ms)" % [roundi(vp.scaling_3d_scale * 100.0), mean])

func _pace(delta: float) -> void:
	_dyn_scale(delta)
	var now := Time.get_ticks_msec() / 1000.0
	var ms := delta * 1000.0
	if now > 8.0:  # past the first loads
		_frame_worst = maxf(_frame_worst, ms)
		if ms > HITCH_MS: _hitches.append(now)
	while not _hitches.is_empty() and now - _hitches[0] > 60.0: _hitches.pop_front()
	_pace_log_t += delta
	if _pace_log_t >= 30.0:
		_pace_log_t = 0.0
		print("island city: frames %d fps, worst %.0f ms, %d hitches over %d ms in the last minute" % [Engine.get_frames_per_second(), _frame_worst, _hitches.size(), int(HITCH_MS)])
		_frame_worst = 0.0

## The town's lit rooms: which (the town's clock and who is in, building_
## lights.gd), and how much shows (the sky's dark, as the balloons' lanterns
## take it; with no sky, the town's own lamp hours).
func _light_step() -> void:
	if _sky_town:
		var h := fposmod(float(sim.day), 1.0)
		look.cycle.running = false
		look.cycle.set_phase(h)
		look.celestial.set_phase(h)
	if lights == null: return
	if lights.update(): view.apply_lights(lights.changed)
	var dark := 0.0
	if look != null and look.get("celestial") != null:
		dark = smoothstep(0.62, 0.04, float(look.celestial.daylight))
	else:
		dark = 1.0 if Hours.lamp_hours(float(sim.day)) else 0.0
	view.set_glow(dark)

## The hour on screen as a clock face (the sky's, else the town's).
func _clock_text() -> String:
	var h: float = lights.now() if lights != null else fposmod(float(sim.day), 1.0)
	var m := int(h * 24.0 * 60.0)
	return "%02d:%02d" % [m / 60, m % 60]

func _update_hud() -> void:
	var g: Dictionary = sim.goods
	# Each good: in store / what the store holds, and its change over the last day.
	var stock: Array = []
	for k: String in ["food", "wood", "stone", "olives", "oil", "cement", "coin"]:
		var cap: float = sim.store_cap(k)
		var d := roundi(float(sim.trend.get(k, 0.0)))
		stock.append("%s %d%s %s" % [k.capitalize(), int(g.get(k, 0.0)), "" if is_inf(cap) else "/%d" % int(cap), "%+d" % d if d != 0 else "="])
	_hud.text = "Day %d  %s   %s\nPeople %d / %d homes   Jobs %d   Happy %d%%\n%s" % [
		int(sim.day) + 1, _clock_text(), "paused" if speed_i == 0 else "x%d" % int(SPEEDS[speed_i]),
		sim.people, sim.housing(), sim.jobs(), roundi(sim.happiness * 100.0),
		"   ".join(stock)]
	if villagers != null:
		_hud.text += "\nVillagers %d (%d children, %d families, %d homeless)   Lamps lit %d / %d" % [
			villagers.count, villagers.children(), villagers.families(), villagers.homeless(), villagers.lamps_lit, villagers.lamp_node.size()]
	if lights != null:
		var shut: Array = []
		for k: String in ["market", "chapel", "fishery"]:
			if sim.count(k) > 0: shut.append("%s %s" % [k.capitalize(), "open" if Hours.is_open(k, lights.now()) else "shut"])
		_hud.text += "\nLit rooms %d   %s" % [lights.lit_count(), "   ".join(shut)]
	if villagers != null and villagers.council != null:
		var c: RefCounted = villagers.council
		var going: Array = []
		for b: Dictionary in c.sites():
			going.append("%s %s" % [String(b.kind).replace("_", " "), Types.STAGE_NAMES[int(b.stage)] if bool(b.get("done", true)) == false else "storey"])
		var tilled := ""
		if villagers.fields != null and not villagers.fields.fields.is_empty():
			tilled = "   Fields %d (%d cells tilled)" % [villagers.fields.fields.size(), villagers.fields.tilled_count()]
		_hud.text += "\nBuilding: %s   Council: %s   Built %d, streets %d, lanes %d cells%s" % [
			", ".join(going) if not going.is_empty() else "nothing", c.last if c.last != "" else "-", c.built, c.streets, c.alleys, tilled]
	if fleet != null and not fleet.docks().is_empty():
		_hud.text += "\nAirships %d (%d building, %d flying)   Docks %d   Waiting %d   Flown %d riders   Trade runs %d (+%d coin)" % [
			fleet.ships.size() - fleet.count_state("hull"), fleet.count_state("hull"), fleet.count_state("flying") + fleet.count_state("homing"),
			fleet.docks().size(), fleet.waiting.size(), fleet.riders_flown, fleet.trade_runs, int(fleet.coin_earned)]
	if seaplanes != null and not seaplanes.docks().is_empty():
		var up := 0
		for sp: Dictionary in seaplanes.ships:
			if Seaplanes.mode_of(sp) == "air": up += 1
		_hud.text += "\nSeaplanes %d (%d building, %d up)   Slipways %d   Waiting %d   Flown %d riders   Trade runs %d" % [
			seaplanes.ships.size() - seaplanes.count_state("hull"), seaplanes.count_state("hull"), up,
			seaplanes.docks().size(), seaplanes.waiting.size(), seaplanes.riders_flown, seaplanes.trade_runs]
	if ferries != null and not ferries.docks().is_empty():
		var under := 0
		for fs: Dictionary in ferries.ships:
			if fs.state == "flying" or fs.state == "homing": under += 1
		_hud.text += "\nFerries %d (%d building, %d under way)   Landings %d   Waiting %d   Carried %d   Timetable runs %d" % [
			ferries.ships.size() - ferries.count_state("hull"), ferries.count_state("hull"), under,
			ferries.docks().size(), ferries.waiting.size(), ferries.riders_flown, ferries.service_runs]
	if navy != null and not navy.ships.is_empty():
		_hud.text += "\n%s   N takes command of the nearest" % navy.summary()
	if walkers != null:
		_hud.text += "\n%s   drag to select, right click moves/attacks/mans a trench (Ctrl: attack-move), V walker, I squad, O trench planner, M troopship, Y all aboard, U set down, Shift+P service seaplanes, F2 AI battle, F3 battle camera" % walkers.summary()
	if nations != null: _hud.text += "\n" + nations.summary()
	var wl := _war_line()
	if wl != "": _hud.text += "\n" + wl
	_hud.text += "\nFrames %d fps   hitches %d in the last minute" % [Engine.get_frames_per_second(), _hitches.size()]
	if harbours != null and not harbours.harbours.is_empty():
		var planned: int = harbours.pieces_planned()
		_hud.text += "\nHarbours %d   Works %d / %d built (%d reinforced)   Sheltered water %d m²   Cement %d" % [
			harbours.harbours.size(), harbours.built_count, planned, harbours.reinforced_count,
			harbours.sheltered_cells() * int(map.cell_size * map.cell_size), int(g.get("cement", 0.0))]
	if _numbers.visible:
		_numbers.text = "%d fps  %.1f ms\n%d buildings\ndraw calls %d\nprims %d" % [
			Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1.0), sim.buildings.size(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]
