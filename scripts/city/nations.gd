extends Node3D
## The island nations of a world map (island.json `nations`, baked by
## tools/islandgen/worldgen.js): each island cluster a nation with its own
## town (a CitySim of its own, the player's the full one with villagers, the
## rivals' counted-people towns that grow a house at a time), in one of two
## blocs. Nations of one bloc are allies; across the blocs they make war.
##
## Every so often (WAR_EVERY s of peace) one nation sends a landing force
## against a nation of the other bloc: an army raised from its people (more
## people, more squads and landships) comes ashore on the defender's island
## and fights the defender's own levy at its town (walkers.gd start_war; both
## sides under the AI commanders). The fallen come off each nation's people.
## F2 starts the next war at once; F4 shows the world map.
##
## Each town flies its nation's ensign, with its name over it.

const WalkerModel = preload("res://scripts/walkers/walker_model.gd")
const Types = preload("res://scripts/city/building_types.gd")

const BLOCS := ["the Concord", "the League"]
const WAR_FIRST := 60.0
const WAR_EVERY := 150.0
## Sim days between a rival town's building checks.
const GROW_EVERY := 0.5

signal said(text: String)

var map: RefCounted
var walkers: Node3D
## {id, name, bloc, colour, sim, home (Vector3, the town), harbour (Vector3),
##  wins, losses, fallen, people0}
var list: Array = []
var wars := 0
var auto := true
var last := ""
var _t := WAR_FIRST
var _war: Array = []      # [defender, attacker] while a war's battle is on
var _map_panel: Control
var _map_tex: Texture2D

## `towns`: a CitySim per nation (by id); `homes`: each town's centre cell.
func setup(m: RefCounted, towns: Array, homes: Array, army: Node3D, layer: CanvasLayer, preview_path: String) -> void:
	map = m
	walkers = army
	for q: Dictionary in map.nations:
		var id := int(q.id)
		var colour := Color(String(q.colour))
		var e := {"id": id, "name": String(q.name), "bloc": int(q.bloc), "colour": colour, "sim": towns[id],
			"home": map.world_at(homes[id]), "cell": homes[id], "wins": 0, "losses": 0, "fallen": 0, "grow_t": 0.0}
		var hc: Vector2i = map.harbor_of(id)
		e.harbour = map.world_at(hc) if hc.x >= 0 else e.home
		WalkerModel.add_livery("nation%d" % id, colour, "navy" if int(q.bloc) == 0 else "rival")
		list.append(e)
		_ensign(e)
	if walkers != null:
		walkers.battle_over.connect(_on_battle_over)
		walkers.on_f2 = func() -> void:
			if walkers.battle and walkers.war: said.emit("A war is on: %s" % last)
			else: next_war()
	_build_map(layer, preview_path)
	for e: Dictionary in list:
		print("nations: %s (%s), %d people, town at %s" % [e.name, BLOCS[e.bloc], people(e), e.cell])

func people(e: Dictionary) -> int:
	return int(e.sim.people)

func ally(a: Dictionary, b: Dictionary) -> bool:
	return int(a.bloc) == int(b.bloc)

## The army a nation raises from its people.
func force(e: Dictionary) -> Dictionary:
	var p := people(e)
	var walkers_n := clampi(1 + p / 25, 1, 5)
	return {"name": e.name, "livery": "nation%d" % int(e.id), "tunic": (e.colour as Color).darkened(0.35), "colour": e.colour,
		"walkers": walkers_n, "walker_cap": walkers_n + 1, "squads": clampi(1 + p / 14, 1, 3),
		"men": clampi(8 + p / 2, 8, 30)}

func _process(delta: float) -> void:
	if list.is_empty(): return
	_grow_rivals()
	if _map_panel != null and _map_panel.visible: _map_panel.queue_redraw()
	if walkers == null or not auto or walkers.battle: return
	_t -= delta
	if _t <= 0.0: next_war()

## One nation sends a landing force against a nation of the other bloc: the
## nearest such pair to a random nation, the stronger of the two attacking
## more often than not.
func next_war() -> bool:
	if walkers == null or walkers.battle: return false
	_t = WAR_EVERY
	var a: Dictionary = list[randi() % list.size()]
	var b := {}
	var bd := INF
	for o: Dictionary in list:
		if ally(a, o): continue
		var d: float = (a.home as Vector3).distance_to(o.home)
		if d < bd:
			bd = d
			b = o
	if b.is_empty(): return false
	var att := a
	var def := b
	var pa := float(people(a)) + 4.0
	var pb := float(people(b)) + 4.0
	if randf() < pb / (pa + pb):
		att = b
		def = a
	var me := -1
	if int(def.id) == 0: me = 0
	elif int(att.id) == 0: me = 1
	if not walkers.start_war(def.home, att.harbour, force(def), force(att), map.nation_rect(int(def.id)), me):
		said.emit("%s found no shore to land on at %s" % [att.name, def.name])
		return false
	wars += 1
	_war = [def, att]
	last = "%s (%s) lands on %s (%s)" % [att.name, BLOCS[att.bloc], def.name, BLOCS[def.bloc]]
	print("nations: war %d: %s; forces %s vs %s" % [wars, last, force(att), force(def)])
	return true

func _on_battle_over(winner: int, fallen: Array) -> void:
	if _war.size() < 2: return
	var won: Dictionary = _war[winner]
	var lost: Dictionary = _war[1 - winner]
	won.wins = int(won.wins) + 1
	lost.losses = int(lost.losses) + 1
	for side in 2:
		var e: Dictionary = _war[side]
		var dead := int(fallen[side])
		e.fallen = int(e.fallen) + dead
		# The fallen come off a rival town's people (the player's villagers
		# keep their own count).
		if int(e.id) != 0 and e.sim.villagers == null:
			e.sim.people = maxi(int(e.sim.people) - dead / 4, 2)
	last = "%s won against %s" % [won.name, lost.name]
	said.emit("%s. %s" % [last, standings()])
	print("nations: %s (fallen %s)" % [last, fallen])
	_war = []
	_t = WAR_EVERY

func standings() -> String:
	var parts: Array = []
	for e: Dictionary in list: parts.append("%s %d-%d" % [e.name, e.wins, e.losses])
	return "   ".join(parts)

## One line for the HUD.
func summary() -> String:
	var parts: Array = []
	for e: Dictionary in list:
		parts.append("%s%s %d" % ["* " if int(e.id) == 0 else "", e.name, people(e)])
	var next := "war on" if walkers != null and walkers.battle and walkers.war else "next war in %d s" % maxi(int(_t), 0)
	return "Nations (people): %s   %s   F4 world map, F2 war now" % ["   ".join(parts), next]

## The rival towns grow: a house when their people fill the homes, a farm
## when food runs short, near the town's middle.
func _grow_rivals() -> void:
	for e: Dictionary in list:
		var s: RefCounted = e.sim
		if int(e.id) == 0 or s.villagers != null: continue
		if float(s.day) < float(e.grow_t): continue
		e.grow_t = float(s.day) + GROW_EVERY
		s.goods.wood = float(s.goods.get("wood", 0.0)) + 40.0
		s.goods.stone = float(s.goods.get("stone", 0.0)) + 40.0
		s.goods.coin = float(s.goods.get("coin", 0.0)) + 10.0
		var kind := ""
		if float(s.goods.get("food", 0.0)) < float(s.people) * 2.0: kind = "farm" if randf() < 0.6 else "fishery"
		elif s.housing() - int(s.people) < 2: kind = "house"
		if kind != "": _place_near(s, kind, e.cell, 50)

func _place_near(s: RefCounted, kind: String, at: Vector2i, reach: int) -> bool:
	for r in range(2, reach):
		for k in 8 * r:
			# Round the ring from a random start, so the town spreads all ways.
			var a := TAU * (float(k) / (8.0 * r)) + float(s.day)
			var c := at + Vector2i(roundi(cos(a) * r), roundi(sin(a) * r))
			if not map.inside(c) or s.occupied[map.index(c)] != 0: continue
			for rot in 4:
				if not s.place(kind, c, rot).is_empty(): return true
	return false

# --- ensigns and the world map -------------------------------------------------

func _ensign(e: Dictionary) -> void:
	var at: Vector3 = e.home
	var root := Node3D.new()
	root.name = "Ensign_%s" % e.name
	add_child(root)
	root.position = at
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.18
	pm.bottom_radius = 0.25
	pm.height = 22.0
	pole.mesh = pm
	pole.position = Vector3(0, 11.0, 0)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.82, 0.78, 0.7)
	pole.material_override = wood
	root.add_child(pole)
	var flag := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(7.0, 4.5, 0.12)
	flag.mesh = fm
	flag.position = Vector3(3.6, 19.2, 0)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = e.colour
	cloth.roughness = 0.9
	flag.material_override = cloth
	root.add_child(flag)
	var label := Label3D.new()
	label.text = "%s\n%s" % [e.name, "your nation" if int(e.id) == 0 else ("ally" if int(e.bloc) == 0 else "rival")]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0012
	label.font_size = 26
	label.outline_size = 8
	label.modulate = (e.colour as Color).lerp(Color.WHITE, 0.55)
	label.no_depth_test = true
	label.position = Vector3(0, 30.0, 0)
	root.add_child(label)

func _build_map(layer: CanvasLayer, preview_path: String) -> void:
	if layer == null: return
	var img := Image.load_from_file(ProjectSettings.globalize_path(preview_path)) if FileAccess.file_exists(preview_path) else null
	if img != null: _map_tex = ImageTexture.create_from_image(img)
	_map_panel = Control.new()
	_map_panel.name = "WorldMap"
	_map_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_panel.visible = false
	_map_panel.draw.connect(_draw_map)
	layer.add_child(_map_panel)

func toggle_map() -> void:
	if _map_panel != null: _map_panel.visible = not _map_panel.visible

func _draw_map() -> void:
	var vs := _map_panel.get_viewport_rect().size
	var side := minf(vs.x, vs.y) * 0.86
	var o := (vs - Vector2(side, side)) * 0.5
	var k := side / float(map.width)
	_map_panel.draw_rect(Rect2(o - Vector2(8, 8), Vector2(side + 16, side + 16)), Color(0.1, 0.09, 0.08, 0.9))
	if _map_tex != null: _map_panel.draw_texture_rect(_map_tex, Rect2(o, Vector2(side, side)), false)
	else: _map_panel.draw_rect(Rect2(o, Vector2(side, side)), Color(0.05, 0.3, 0.42))
	var font := ThemeDB.fallback_font
	for e: Dictionary in list:
		var q: Dictionary = map.nations[int(e.id)]
		var c := o + Vector2(float(q.centre.x), float(q.centre.y)) * k
		var r := float(q.radius) * k
		_map_panel.draw_arc(c, r, 0, TAU, 64, e.colour, 3.0)
		var t := Vector2(e.cell) * k + o
		_map_panel.draw_circle(t, 6.0, e.colour)
		var lines := ["%s%s" % [e.name, "  (you)" if int(e.id) == 0 else ""], "%s, %d people" % [BLOCS[e.bloc], people(e)], "wars won %d, lost %d" % [e.wins, e.losses]]
		for i in lines.size():
			var p := c + Vector2(-r * 0.9, -r - 44 + i * 16)
			_map_panel.draw_string_outline(font, p, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.8))
			_map_panel.draw_string(font, p, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE if i == 0 else Color(0.9, 0.88, 0.8))
	# The war on, as an arrow from the landing to the town.
	if walkers != null and walkers.battle and walkers.war:
		var a := o + Vector2(map.cell_at(walkers.homes[1])) * k
		var b := o + Vector2(map.cell_at(walkers.homes[0])) * k
		_map_panel.draw_line(a, b, Color(1, 0.3, 0.2), 3.0)
		_map_panel.draw_circle(a, 5.0, Color(1, 0.3, 0.2))
	# Where you are looking.
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var p := o + Vector2(map.cell_at(cam.global_position)) * k
		_map_panel.draw_circle(p, 4.0, Color.WHITE)
	_map_panel.draw_string(font, o + Vector2(8, side - 10), "World map (F4)   %s" % (last if last != "" else "peace, for now"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
