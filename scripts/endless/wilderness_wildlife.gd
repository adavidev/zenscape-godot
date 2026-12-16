extends Node3D
## Seeded habitat sites. Sample one new square per frame, retaining empty
## squares too so circling over the same meadow never rerolls the animals.
const Elk = preload("res://scripts/endless/meadow_elk.gd")
const Ducks = preload("res://scripts/endless/river_ducks.gd")
const CELL := 160.0
const KEEP := 430.0
var _sites := {}
var _pending: Array[Vector2i] = []
var _last := Vector2i.MAX

func step(dt: float, game: Node) -> void:
	if game.stage != null and game.stage.holding(): return
	var camera := get_viewport().get_camera_3d()
	var eye: Vector3 = camera.global_position if camera else game.plane.position
	var here := Vector2(eye.x,eye.z)
	var cell := Vector2i((here/CELL).floor())
	if cell != _last:
		_last = cell
		_pending.clear()
		for x in range(-2,3):
			for z in range(-2,3):
				var key := cell+Vector2i(x,z)
				if not _sites.has(key): _pending.append(key)
		_pending.sort_custom(func(a: Vector2i,b: Vector2i): return a.distance_squared_to(cell)>b.distance_squared_to(cell))
		for key: Vector2i in _sites.keys():
			if (Vector2(key)+Vector2(0.5,0.5)).distance_to(here/CELL)*CELL < KEEP: continue
			if absi(key.x-cell.x)<=2 and absi(key.y-cell.y)<=2: continue
			for animal: Node in _sites[key]: animal.queue_free()
			_sites.erase(key)
	if not _pending.is_empty():
		var next := _pending.pop_back() as Vector2i
		_sites[next] = _populate(game,next)
	for group: Array in _sites.values():
		for animal: Node in group:
			animal.step(dt,game)

func _wild(game: Node, p: Vector2) -> bool:
	if game.world.id == "wilderness": return true
	if game.world.id == "stunt_park":
		return Rect2(5300,6090,1310,1050).has_point(p)
	var weights: Dictionary = game.world.weights_at(p.x,p.y)
	for r: RefCounted in weights:
		if r.id == "wilderness" and weights[r] > 0.65: return true
	return false

func _populate(game: Node, key: Vector2i) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([game.seed,key,"wildlife"])
	var center := (Vector2(key)+Vector2(0.5,0.5))*CELL
	var group := []
	var water := rng.randf() < 0.52
	var meadow := rng.randf() < 0.34
	if not (water or meadow) or not _wild(game,center): return group
	if water:
		var site := _pool(game.field,center)
		if site.is_finite() and _wild(game,site):
			var ducks := Ducks.new()
			add_child(ducks)
			if ducks.setup(game.field,site,rng.randi_range(2,4)):
				group.append(ducks)
				return group
			ducks.queue_free()
	if not meadow: return group
	var p := center+Vector2(rng.randf_range(-57,57),rng.randf_range(-57,57))
	if not _clearing(game,p):
		p = center+Vector2(rng.randf_range(-57,57),rng.randf_range(-57,57))
		if not _clearing(game,p): return group
	var count := 1 if rng.randf()<0.56 else rng.randi_range(2,3)
	var facing := Vector2.from_angle(rng.randf_range(-PI,PI))
	for i in count:
		var q := p
		if i>0:
			q += facing.orthogonal()*(1 if i==1 else -1)*rng.randf_range(4.5,8.0)+facing*rng.randf_range(-3,3)
			if not _clearing(game,q): continue
		var bull := Elk.new()
		add_child(bull)
		if not bull.setup(game,q):
			bull.queue_free()
			continue
		bull.join_herd(group,facing.rotated(rng.randf_range(-0.72,0.72)),rng.randf_range(0.88,1.06))
		group.append(bull)
	return group

func _clearing(game: Node, p: Vector2) -> bool:
	if not _wild(game,p): return false
	if game.world.id == "stunt_park" and absf(p.x-5920.0)<190.0 and absf(p.y-6630.0+0.68*(p.x-5900.0))<42.0: return false
	var s: Dictionary = game.field.shape(p.x,p.y)
	if s.meadow<0.45 or s.river<6.0 or not is_finite(game._grass_at(p.x,p.y)): return false
	for dir in [Vector2.ZERO,Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		var q: Vector2 = p+dir*2.5
		var h: float = game.floor_at(q)
		if not is_finite(h) or absf(h-s.height)>0.44 or game._blocked(Vector3(q.x,h+0.85,q.y)): return false
	return true

func _pool(field: RefCounted, center: Vector2) -> Vector2:
	# Follow the signed distance gradient toward the nearer bank, stopping
	# inside the water. Reject narrow streams or sharp curves at the run-up.
	for offset in [Vector2.ZERO,Vector2(-40,-40),Vector2(40,40),Vector2(-40,40),Vector2(40,-40)]:
		var p: Vector2 = center+offset
		field.sample(p.x,p.y)
		var r: float = field.last_river_r
		var w: float = field.last_river_w
		if w<3.5 or absf(r)-w>34.0: continue
		if not is_finite(field.river_y(p.x,p.y)) or field.last_river > -2.8:
			field.sample(p.x+1,p.y)
			var dx: float = field.last_river_r-r
			field.sample(p.x,p.y+1)
			var normal := Vector2(dx,field.last_river_r-r).normalized()
			p -= normal*(r-signf(r)*maxf(0,w-4.0))
		if p.distance_to(center)>68.0: continue
		if is_finite(field.river_y(p.x,p.y)) and field.last_river < -2.8 and field.last_river_flow.length()<3.4:
			return p
	return Vector2.INF
