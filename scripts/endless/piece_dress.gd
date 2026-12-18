extends Node3D
## The dressing on the world's greybox pieces (land_pieces.gd): each piece's
## `dressing()` list hung where the stamp put it on the map's ground. Only
## the waterfall so far: the wilderness's curtain skin (waterfall.gd `dress`)
## from the piece's lip into its pool, and the pool's water. The same for the
## waterfalls on the land's fins (the recipe's `vale_fins` rows with a fall:
## LandField `_fin`, which cuts their face sheer and digs their pool).

const Waterfall = preload("res://scripts/endless/world/wilderness/waterfall.gd")
const WATER := Color("3d6a7a")
## LandField's fin row: its size and the fall's columns (fall at, half-width,
## side, pool radius); the pool's depth (LandField FIN_POOL_DEEP).
const FIN_ROW := 16
const FIN_POOL_DEEP := 4.0
## A fin's fall: the sheet's half-width (m), and its pool's water this far
## (m) under the pool's rim.
const FIN_FALL_HALF := 6.0
const FIN_POOL_UNDER := 0.8
## A fall down a valley's line (LandField `vale_falls`, rows of 5): its sheet's
## half-width (m, about the river's).
const VALE_FALL_ROW := 5
const VALE_FALL_HALF := 8.0
const Gorge = preload("res://scripts/endless/world/nahanni/gorge.gd")

## Whether the world's land has fins with a waterfall, or falls down its
## valleys' lines (endless_flight.gd adds this node for them as for the pieces).
static func has_fin_falls(field: RefCounted) -> bool:
	if not _fin_falls_of(field).is_empty(): return true
	var world: Variant = field.get("world")
	return world != null and not ((world.get("land") as Dictionary).get("vale_falls",PackedFloat32Array()) as PackedFloat32Array).is_empty()

static func _fin_falls_of(field: RefCounted) -> Array:
	var out: Array = []
	var world: Variant = field.get("world")
	if world == null: return out
	var rows: PackedFloat32Array = (world.get("land") as Dictionary).get("vale_fins",PackedFloat32Array())
	for i in rows.size()/FIN_ROW:
		if float(rows[i*FIN_ROW+12]) < 1.5: out.append(i)
	return out

func setup(game: Node) -> void:
	var field: RefCounted = game.field
	if field.world.land.get("long_narrows",0.0) > 0.0:
		preload("res://scripts/endless/world/stunt_park/far_side.gd").build(self,field,game.look.clouds if game.look != null else null)
		preload("res://scripts/endless/world/stunt_park/braids.gd").build(self,field)
		if field.seed == 1:
			preload("res://scripts/endless/world/stunt_park/valley.gd").build(self,field)
		preload("res://scripts/endless/world/stunt_park/narrows_bank.gd").build(self,field)
		preload("res://scripts/endless/world/stunt_park/narrows_light.gd").build(self,field)
		if game.look != null and game.look.ground != null:
			preload("res://scripts/endless/world/stunt_park/narrows_rapid.gd").build(self,field,game.look.ground.get_shader_parameter("river_live_height"))
			if field.seed == 1:
				preload("res://scripts/endless/world/stunt_park/valley_rapids.gd").build(self,field,game.look.ground.get_shader_parameter("river_live_height"))
	if field.world.land.get("hidden_lake",0.0) > 0.0:
		preload("res://scripts/endless/world/stunt_park/hidden_isle.gd").build(self,field,game.look.ground if game.look != null else null)
		preload("res://scripts/endless/world/stunt_park/hidden_lake.gd").dress(self,field)
		preload("res://scripts/endless/world/stunt_park/hidden_spill.gd").build(self,field)
	if field.world.land.get("hanging_garden",0.0) > 0.0:
		preload("res://scripts/endless/world/stunt_park/garden_fall.gd").build(self,field)
	if field.has_method("pieces"):
		var ps: RefCounted = field.pieces()
		if ps != null:
			for i: int in ps.count():
				var s: Script = ps.script_of(i)
				if not s.has_method("dressing"): continue
				for d: Dictionary in s.dressing():
					if String(d.get("kind","")) == "waterfall": _fall(field,ps,i,d)
	var rows: PackedFloat32Array = (field.world.land as Dictionary).get("vale_fins",PackedFloat32Array())
	for i: int in _fin_falls_of(field): _fin_fall(field,rows,i)
	var falls: PackedFloat32Array = (field.world.land as Dictionary).get("vale_falls",PackedFloat32Array())
	if field.world.id == "stunt_park" and field.seed == 1 and not falls.is_empty():
		var grain: Texture2D
		if game.look != null and game.look.ground != null:
			grain = game.look.ground.get_shader_parameter("river_live_height")
		preload("res://scripts/endless/world/stunt_park/falls_spire.gd").dress(self,field)
		preload("res://scripts/endless/world/stunt_park/falls_banks.gd").dress(self,field)
		preload("res://scripts/endless/world/stunt_park/falls_torrent.gd").build(self,field,grain)
		preload("res://scripts/endless/world/stunt_park/falls_pool.gd").build(self,field,grain)
	else:
		for i in falls.size()/VALE_FALL_ROW: _vale_fall(field,falls,i)
	if field.world.id == "nahanni" and field.seed == 1 and game.look != null and game.look.ground != null:
		var rapid := preload("res://scripts/endless/world/nahanni/rapid.gd").new()
		add_child(rapid)
		rapid.setup(game)

func _fall(field: RefCounted, ps: RefCounted, i: int, d: Dictionary) -> void:
	var tall: float = ps.tall_of(i)
	var sc: float = ps.scale_of(i)
	var lip_l: Vector3 = d.lip
	var lip_w: Vector2 = ps.to_world(i,Vector2(lip_l.x,lip_l.z))
	var lip := Vector3(lip_w.x,float(field.height(lip_w.x,lip_w.y)),lip_w.y)
	var pool_w: Vector2 = ps.to_world(i,d.pool)
	# The pool's water over the map's own ground at its middle (the stamp's
	# rise taken off).
	var lake := bool(d.get("lake",false))
	var y: float
	if lake:
		y = field.river_y(pool_w.x,pool_w.y)
		if is_nan(y) or y >= lip.y: return
	else:
		var ground := float(field.height(pool_w.x,pool_w.y))-float(ps.rise(pool_w.x,pool_w.y))
		y = ground+float(d.pool_y)*tall
	var pool := Vector3(pool_w.x,y,pool_w.y)
	var o: Vector3 = d.out
	var out2: Vector2 = ps.dir_to_world(i,Vector2(o.x,o.z))
	var root := Node3D.new()
	root.name = "Waterfall%d" % i
	add_child(root)
	Waterfall.dress(root,{"lip": lip, "out": Vector3(out2.x,0.0,out2.y), "pool": pool,
		"drop": lip.y-pool.y, "half": 6.0*sc},{})
	if not lake: _pool_water("PoolWater%d" % i,pool,float(d.pool_r)*1.05*sc)

## Fin `i`'s waterfall: its lip found on the face's top edge across from the
## fin's spine at the fall, its pool's middle the lowest ground out from there.
func _fin_fall(field: RefCounted, rows: PackedFloat32Array, i: int) -> void:
	var o := i*FIN_ROW
	var c := Vector2(rows[o],rows[o+1])
	var hd := deg_to_rad(float(rows[o+2]))
	var ca := cos(hd)
	var sa := sin(hd)
	var t := float(rows[o+12])
	var lz := t*float(rows[o+3])*0.5
	var side := float(rows[o+14])
	var pool_r := float(rows[o+15])
	var at := func(lx: float) -> Vector2: return c+Vector2(lx*ca-lz*sa,lx*sa+lz*ca)
	var spine := float(rows[o+7])*sin(PI*t)
	var crest := float(field.height(at.call(spine).x,at.call(spine).y))
	# Out from the spine to where the face drops away.
	var lx := spine
	var reach := float(rows[o+4])
	while absf(lx-spine) < reach:
		var p: Vector2 = at.call(lx+side)
		if float(field.height(p.x,p.y)) < crest-float(rows[o+6])*0.08: break
		lx += side
	var lip_w: Vector2 = at.call(lx)
	var lip := Vector3(lip_w.x,float(field.height(lip_w.x,lip_w.y)),lip_w.y)
	# The pool: the lowest ground within its reach out from the face.
	var low := INF
	var low_w := lip_w
	var k := 2.0
	while k < pool_r*3.0:
		var p: Vector2 = at.call(lx+side*k)
		var y := float(field.height(p.x,p.y))
		if y < low:
			low = y
			low_w = p
		k += 1.0
	var pool := Vector3(low_w.x,low+FIN_POOL_DEEP-FIN_POOL_UNDER,low_w.y)
	var root := Node3D.new()
	root.name = "FinFall%d" % i
	add_child(root)
	var out := Vector2(ca,sa)*side
	Waterfall.dress(root,{"lip": lip, "out": Vector3(out.x,0.0,out.y), "pool": pool,
		"drop": lip.y-pool.y, "half": FIN_FALL_HALF},{})
	_pool_water("FinPoolWater%d" % i,pool,pool_r*0.8)

## Fall `i` down a valley's line (LandField `vale_falls`): its middle found on
## the line at its way (the line's point moved into the world: Gorge
## `to_world`), then its lip the top of the steepest drop along the line's
## way down there, its pool the foot.
func _vale_fall(field: RefCounted, falls: PackedFloat32Array, i: int) -> void:
	var o := i*VALE_FALL_ROW
	var land: Dictionary = field.world.land
	var rows := Gorge.line_of(land.get("vale",PackedFloat32Array()),int(falls[o]))
	if rows.size() < 2: return
	var at_dir := Gorge.at_way(rows,float(falls[o+1]))
	var mid := Gorge.to_world(at_dir[0],int(field.seed),float(land.get("vale_warp",0.0)))
	var down: Vector2 = at_dir[1]
	# The lowest across (the river) at the middle, then along the way down: the steepest step.
	var across := Vector2(-down.y,down.x)
	var low := INF
	var on_line := mid
	for j in range(-30,31):
		var p := on_line+across*float(j)
		var y := float(field.height(p.x,p.y))
		if y < low:
			low = y
			mid = p
	var best := 0.0
	var lip_w := mid
	var k := -30.0
	while k < 30.0:
		var a := mid+down*k
		var b := mid+down*(k+1.0)
		var d := float(field.height(a.x,a.y))-float(field.height(b.x,b.y))
		if d > best:
			best = d
			lip_w = a
		k += 0.5
	# Back up to the face's top edge, and out to its foot.
	while float(field.height(lip_w.x,lip_w.y))-float(field.height(lip_w.x+down.x*1.5,lip_w.y+down.y*1.5)) > 0.4 and lip_w.distance_to(mid) < 40.0: lip_w -= down*0.5
	var lip := Vector3(lip_w.x,float(field.height(lip_w.x,lip_w.y)),lip_w.y)
	var foot := lip_w+down*2.0
	var foot_y := float(field.height(foot.x,foot.y))
	while foot.distance_to(lip_w) < 30.0:
		var n := foot+down
		var y := float(field.height(n.x,n.y))
		if foot_y-y < 0.3: break
		foot = n
		foot_y = y
	# The pool's water: the river's there (its level), else the foot's ground.
	var water := float(field.river_y(foot.x,foot.y))
	var pool := Vector3(foot.x,water if not is_nan(water) else foot_y,foot.y)
	var root := Node3D.new()
	root.name = "ValeFall%d" % i
	add_child(root)
	Waterfall.dress(root,{"lip": lip, "out": Vector3(down.x,0.0,down.y), "pool": pool,
		"drop": lip.y-pool.y, "half": VALE_FALL_HALF},{})

func _pool_water(name: String, at: Vector3, r: float) -> void:
	var water := MeshInstance3D.new()
	water.name = name
	var disc := CylinderMesh.new()
	disc.top_radius = r
	disc.bottom_radius = r
	disc.height = 0.05
	disc.radial_segments = 32
	water.mesh = disc
	var wm := StandardMaterial3D.new()
	wm.albedo_color = WATER
	wm.roughness = 0.15
	wm.metallic = 0.2
	water.material_override = wm
	water.position = at
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
