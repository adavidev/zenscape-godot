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
##
## Flags: --world=ID (mediterranean by default), --stand-in (the stand-in
## ground mesh instead of LandStream), --island=NAME (a bake under assets/islands/:
## test_island, long_island, twin_peaks, caldera, or archipelago as the launcher bakes it with --archipelago[=SEED]; or a path to an island.json), --plain-look (no EndlessLook: a
## sun and a flat sea, for headless runs and slow machines), --days=N to step
## the sim N days before the first frame, --empty (no starter town: by
## default one is placed on the island's plots, so villagers have homes), --hour=H (EndlessLook's),
## --no-villagers (the sim's counted people instead of walking villagers,
## scripts/city/villagers/).

const IslandMap = preload("res://scripts/city/island_map.gd")
const CitySim = preload("res://scripts/city/city_sim.gd")
const CityView = preload("res://scripts/city/city_view.gd")
const Types = preload("res://scripts/city/building_types.gd")
const RtsCamera = preload("res://scripts/city/rts_camera.gd")
const IslandMesh = preload("res://scripts/city/island_mesh.gd")
const LaunchArgs = preload("res://scripts/launch_args.gd")
const StreetNet = preload("res://scripts/city/street_net.gd")
const Villagers = preload("res://scripts/city/villagers/villagers.gd")
const VillagerView = preload("res://scripts/city/villagers/villager_view.gd")
const StreetView = preload("res://scripts/city/street_view.gd")
const WorldProfile = preload("res://scripts/endless/world/world_profile.gd")
const FlyMode = preload("res://scripts/city/fly_mode.gd")
const IslandCover = preload("res://scripts/city/island_cover.gd")

## Real seconds per sim day at speed 1.
const DAY_SECONDS := 10.0
const SPEEDS := [0.0, 1.0, 2.0, 4.0, 8.0]
const HOTKEYS := {
	KEY_1: "street", KEY_T: "road", KEY_2: "house", KEY_3: "farm", KEY_4: "fishery", KEY_5: "woodcutter",
	KEY_6: "quarry", KEY_7: "olive_grove", KEY_8: "press", KEY_9: "market", KEY_0: "chapel",
}

var map: RefCounted
var sim: RefCounted
var streets: RefCounted
var villagers: RefCounted
var street_view: Node3D
## The street being drawn: its clicked points (world).
var drawing := PackedVector3Array()
var view: Node3D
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

func _ready() -> void:
	# The Mediterranean world (its isle stamp, look and flora) unless a world is named.
	if WorldProfile.ids().has("mediterranean") and not "--world=" in " ".join(LaunchArgs.user_args()):
		LaunchArgs.defaults.append("--world=mediterranean")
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
	map = IslandMap.load_file(path)
	if map == null:
		push_error("island city: no island at %s (bake one: node run.mjs <seed> assets/islands/test_island)" % path)
		return
	sim = CitySim.new(map)
	_build_world(plain)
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
	if not "--empty" in args: starter_town()
	if not "--no-villagers" in args: _hook_villagers()
	_build_camera()
	fly = FlyMode.new()
	fly.name = "Fly"
	add_child(fly)
	fly.setup(map)
	_build_hud()
	# Villagers walk step by step, so a long skip goes in small steps.
	while days > 0.0:
		sim.step(minf(days, 0.01))
		days -= 0.01
	print("island city: %dx%d cells at %.0f m, %d plots, ground %s, look %s" % [map.width, map.height, map.cell_size, map.plots.size(), "LandStream" if land != null else "stand-in mesh", "plain" if look == null else "EndlessLook"])

func _build_world(plain: bool) -> void:
	var stamped := WorldProfile.wanted_id() == "mediterranean" and "mediterranean" in WorldProfile.ids() and not "--stand-in" in LaunchArgs.user_args()
	if not plain:
		look = preload("res://scripts/endless/endless_look.gd").new()
		add_child(look)
		look.setup(map.seed)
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

## Walking villagers (scripts/city/villagers/): they take over the sim's
## people, eating and crews, and light the street lamps at dusk.
func _hook_villagers() -> void:
	villagers = Villagers.new(sim, map.seed)
	sim.villagers = villagers
	villagers.populate(sim.people)
	var vv := VillagerView.new()
	vv.name = "Villagers"
	add_child(vv)
	vv.setup(villagers)

## The WFC lane's dresser (scripts/island_town/med_dresser.gd), when it is in:
## placed buildings get its modules, the rest stay greybox. --greybox skips it.
const DRESSER := "res://scripts/island_town/med_dresser.gd"

func _hook_dresser() -> void:
	if "--greybox" in LaunchArgs.user_args() or not ResourceLoader.exists(DRESSER): return
	var dresser: Script = load(DRESSER)
	# The batched kit (one MultiMesh a piece for every style) when the dresser has it.
	if dresser.has_method("batch_library"):
		view.modules_lib = dresser.batch_library(map.cell_size)
		view.batch_key = func(id: String) -> String: return dresser.batch_key(id, map.cell_size)
		view.custom_of = func(tint: Color, id: String) -> Color: return dresser.custom(tint, id)
	else:
		view.modules_lib = dresser.library(map.cell_size)
	view.dresser = func(plot: Dictionary) -> Dictionary: return dresser.dress(plot)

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
	cam.look_at_point(start, 140.0)
	cam.current = true

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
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

## A small, compact starter town: the first farm as near the harbour (else
## the bake's first village, else its first plot) as one fits, then homes and
## the rest of the trades round that farm. Compact, because villagers walk to
## work and home for meals.
const STARTER := ["farm", "house", "house", "farm", "house", "fishery", "house", "house", "woodcutter", "house", "quarry", "olive_grove", "press", "market", "chapel"]
var town_centre := Vector2i(-1, -1)

func starter_town() -> void:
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

func _last_placed(kind: String) -> Vector2i:
	var best := -1
	var at := town_centre
	for b: Dictionary in sim.buildings.values():
		if b.kind == kind and int(b.id) > best:
			best = int(b.id)
			at = (b.rect as Rect2i).position
	return at

func _starter_centre() -> Vector2i:
	var h: Variant = map.harbor
	if h is Dictionary and (h as Dictionary).has("center"):
		return Vector2i(int(h.center.x), int(h.center.y))
	if not map.villages.is_empty():
		return Vector2i(int(map.villages[0].x), int(map.villages[0].y))
	if not map.plots.is_empty():
		return Vector2i(int(map.plots[0].rect.x), int(map.plots[0].rect.y))
	return Vector2i(map.width / 2, map.height / 2)

func _unhandled_input(e: InputEvent) -> void:
	if sim == null: return
	if e is InputEventKey and e.pressed and not e.echo:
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
	if _flying(): return
	if e is InputEventKey and e.pressed and not e.echo:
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

func _process(delta: float) -> void:
	if sim == null or cam == null or fly == null: return
	var speed: float = SPEEDS[speed_i]
	sim.step(delta * speed / DAY_SECONDS)
	var eye: Camera3D = fly.camera if _flying() else cam
	if look != null: look.step(delta, eye.global_position, -eye.global_basis.z, eye)
	if land != null: land.step(eye.global_position)
	if cover != null: cover.step(eye)
	_update_ghost()
	_update_hud()

func _flying() -> bool:
	return fly != null and fly.active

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
		else: _tip.text = "1 street  T road cell  2 house  3 farm  4 fishery  5 woodcutter  6 quarry  7 olives  8 press  9 market  0 chapel  ·  X demolish  ·  Tab next village  ·  F fly"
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

func _update_hud() -> void:
	var g: Dictionary = sim.goods
	_hud.text = "Day %d   %s\nPeople %d / %d homes   Jobs %d   Happy %d%%\nFood %d   Wood %d   Stone %d   Olives %d   Oil %d   Coin %d" % [
		int(sim.day) + 1, "paused" if speed_i == 0 else "x%d" % int(SPEEDS[speed_i]),
		sim.people, sim.housing(), sim.jobs(), roundi(sim.happiness * 100.0),
		int(g.food), int(g.wood), int(g.stone), int(g.olives), int(g.oil), int(g.coin)]
	if villagers != null:
		_hud.text += "\nVillagers %d (%d children, %d families, %d homeless)   Lamps lit %d / %d" % [
			villagers.count, villagers.children(), villagers.families(), villagers.homeless(), villagers.lamps_lit, villagers.lamp_node.size()]
	if _numbers.visible:
		_numbers.text = "%d fps  %.1f ms\n%d buildings\ndraw calls %d\nprims %d" % [
			Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1.0), sim.buildings.size(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]
