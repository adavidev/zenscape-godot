extends Node3D
## Three Regions. The flight, the wheels and the opening score all use
## the same bay intervals. Vertical tests let a plane fly under a runway.
const Visitor = preload("res://scripts/endless/bridge_visitor.gd")
const Arcade = preload("res://scripts/ruin_kit_gorge_arcade.gd")
const Kit = preload("res://scripts/endless/eruptions.gd")
const Boxes = preload("res://scripts/endless/box_solid.gd")
const Walls = preload("res://scripts/endless/cracked_walls.gd")
const Ground = preload("res://scripts/endless/ground_native.gd")
const Hud = preload("res://scripts/endless/ui/flight_hud.gd")
const Pad = preload("res://scripts/pad.gd")
const WALL := Vector3(-537,-19,7360)
const PANEL := AABB(Vector3(-556,-31,7357),Vector3(38,74,6))
var needle := preload("res://scripts/endless/needle.gd").new()
var camp := preload("res://scripts/endless/lake_camp.gd").new()
var visitors := Node3D.new()
var decks: Array[AABB] = []
var gates: Array[Dictionary] = []
var wall: Node3D
var game: Node3D
var _debris: Array[MeshInstance3D] = []
var _age := 2.0
var _direction := 1.0
var _prompted := false

func setup(host: Node3D) -> void:
	game = host
	_arcade(needle.BRIDGE,8,48.0,96.0,6)
	add_child(visitors)
	Visitor.gather(visitors)
	needle.setup(game.book,visitors)
	add_child(camp)
	camp.setup(game.field)
	_arcade(Vector3(-561,57,7360),1,48.0,84.0)
	# The short lake approach doubles as a narrow stopping challenge.
	_arcade(Vector3(-1405,61,7605),4,32.0,32.0)
	Ground.bump_loose()
	wall = Walls.build_wall(57,0.42,16.0,30.0)
	Walls._drop_hulls(wall)
	game.arches._sunlit(wall,false,false,WALL)
	wall.position = WALL
	wall.scale = Vector3.ONE*2.0
	add_child(wall)
	var mesh := PrismMesh.new()
	mesh.left_to_right = 0.25
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("b79b72")
	mat.emission_enabled = true
	mat.emission = Color("695647")
	mesh.material = mat
	for i in 32:
		var chunk := MeshInstance3D.new()
		chunk.mesh = mesh
		chunk.visible = false
		add_child(chunk)
		_debris.append(chunk)

func _arcade(start: Vector3, count: int, bay: float, height: float, missing := -1) -> void:
	var root := Node3D.new()
	root.position = start
	add_child(root)
	var boxes: Array[AABB] = []
	# Nahanni's low arcade. One complete bay, then each following bay
	# shares its left pier with the preceding one (including the break).
	var size := Arcade.G*Vector3(bay/Arcade.BAY,height/Arcade.TIER.low,15.0/Arcade.PIER.low.y)
	var half := bay*Arcade.OPEN.low.x/(2.0*Arcade.BAY)
	var spring := height*(1.0-Arcade.OPEN.low.y/Arcade.TIER.low)
	for i in count:
		var center := Vector3((i+0.5)*bay,-height,0.0)
		var id := &"arcade_low_a" if i == 0 else &"arcade_low_r_a"
		if i == missing: id = &"arcade_low_broken_r_a"
		_stone(root,boxes,id,center,size)
		if i == missing: continue
		gates.append({"at":start+Vector3.RIGHT*center.x,"half":half,"spring":spring})
	var pier := 0.5*bay*Arcade.PIER.low.x/Arcade.BAY
	var end := count*bay+pier
	var left := -pier
	if missing >= 0:
		_runway(start,boxes,left,missing*bay+pier)
		left = (missing+1)*bay-pier
	_runway(start,boxes,left,end)
	var body := StaticBody3D.new()
	body.collision_layer = game.arches.LAYER
	body.collision_mask = 0
	root.add_child(body)
	for box in boxes:
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = box.size
		collider.shape = shape
		collider.position = box.get_center()
		body.add_child(collider)
	game.arches.loose.append({"name":"crossing/%d"%start.z,"kind":"way","node":root,
		"pos":start,"cos":1.0,"sin":0.0,"solid":Boxes.build(boxes),
		"reach":end+Boxes.grow_most()+10.0,"spec":{},"no_break":true})

func _stone(root: Node3D, boxes: Array[AABB], id: StringName, center: Vector3, size: Vector3) -> void:
	var spec := {"id":id,"kit":&"isle"}
	var model := Kit.kit_piece(spec)
	model.transform = Transform3D(Basis.from_scale(size),center)
	root.add_child(model)
	# The reduced hulls are voxelized. Trim the top cell to the apron
	# so flight and wheel probes agree at every seam.
	for box: AABB in Kit.kit_boxes(spec):
		var stone: AABB = model.transform*box
		stone.size.y = minf(stone.size.y,-stone.position.y)
		if stone.size.y > 0.0: boxes.append(stone)

func _runway(start: Vector3, boxes: Array[AABB], left: float, right: float) -> void:
	var apron := AABB(Vector3(left,-0.6,-7.5),Vector3(right-left,0.6,15.0))
	boxes.append(apron)
	decks.append(AABB(start+Vector3(left,0,-7.5),Vector3(right-left,0,15.0)))

func floor_y(p: Vector2, altitude: float) -> float:
	for deck in decks:
		if absf(p.y-deck.position.z-deck.size.z*0.5) > deck.size.z*0.5: continue
		if p.x >= deck.position.x and p.x <= deck.end.x and altitude >= deck.position.y-0.5:
			return deck.position.y
	return NAN

func crossed(a: Vector3, b: Vector3) -> Dictionary:
	if is_equal_approx(a.z,b.z): return {}
	for gate in gates:
		var at: Vector3 = gate.at
		if (a.z < at.z) == (b.z < at.z): continue
		var q := a.lerp(b,(at.z-a.z)/(b.z-a.z))
		var room := float(gate.half)-absf(q.x-at.x)
		if room <= 0.0 or q.y > at.y-float(gate.spring): continue
		if at.z == needle.BRIDGE.z: needle.thread()
		return {"name":"bay/%s"%at,"room":room,"half":gate.half}
	return {}

func reset() -> void:
	needle.reset()
	wall.show()
	_prompted = false
	_age = 2.0
	for chunk in _debris: chunk.hide()

func step(dt: float, was: Vector3, events: Dictionary) -> Dictionary:
	if _age < 1.5:
		_age += dt
		for i in _debris.size():
			var chunk := _debris[i]
			chunk.position += dt*Vector3(sin(i*8.0)*19.0,9.0+i%9-40.0*_age,_direction*(8.0+i%12))
			chunk.rotate_x(dt*(i%6+1))
			if _age >= 1.5: chunk.hide()
			else: chunk.scale = Vector3(1.5,0.85,1.0)*(0.55+float(i%5)*0.46)*maxf(0.01,1.0-smoothstep(0.65,1.5,_age))
	var p: Vector3 = game.plane.position
	for visitor in visitors.get_children(): visitor.watch(p,dt)
	camp.step(p,game.look.celestial.daylight,dt)
	if not wall.visible or not game.hand_landing.flying(): return {}
	if absf(p.z-WALL.z)>180.0: _prompted = false
	if not _prompted and absf(p.x-WALL.x)<21.0 and p.y<PANEL.end.y and absf(p.z-WALL.z)<108.0 and (p.z-WALL.z)*(p.z-was.z)<0.0:
		_prompted = true
		if game.flight_hud != null and Hud.hints_on():
			game.flight_hud.say("Roll just before impact   ·   "+("A" if Pad.using_pad() else "Z"))
	var hit: Variant = PANEL.intersects_segment(was,p)
	if hit == null: return {}
	var way := (p-was).normalized()
	if not game.plane.rolling and not game.smash.hot:
		return {"crash":{"what":"stone","at":hit,"normal":Vector3.FORWARD*signf(way.z)}}
	wall.hide()
	_age = 0.0
	_direction = signf(way.z)
	for i in _debris.size():
		var chunk := _debris[i]
		chunk.position = WALL+Vector3((i%8-3.5)*4.5,floori(i/8.0)*12.0+3.0,0)
		chunk.rotation = Vector3(i*0.7,i*0.41,i*0.18)
		chunk.scale = Vector3.ONE
		chunk.show()
	game.near.moves.smash(game,"breach",hit,hash(WALL))
	game.smash._felt(hit,way)
	if game.flight_hud != null and Hud.hints_on(): game.flight_hud.say("Breach!")
	events["breach"] = true
	return {}
