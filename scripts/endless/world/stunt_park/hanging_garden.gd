extends RefCounted
## The Hanging Garden uses a local frame centred on the lip. The u axis
## points out of the cliff, v looks down-valley along the shelf.
const LIP := Vector2(9620,2410)
const OUT := Vector2(-0.28,-0.96)
const ALONG := Vector2(-0.96,0.28)

static func at(u: float, v: float) -> Vector2:
	return LIP+OUT*u+ALONG*v

static func _point(u: float, v: float, r: float) -> Vector3:
	var p := at(u,v)
	return Vector3(p.x,p.y,r)

static func plant(fields: Array) -> void:
	fields.append_array([
		{"kind":"pink","paint":2.0,"heart":1.32,"feather":4.5,"keep":0.73,"spine":[_point(-105,-102,9),_point(-42,-68,5)]},
		{"kind":"buttercup","paint":2.0,"heart":1.28,"feather":8.0,"keep":0.67,"spine":[_point(-115,-73,12),_point(-37,-55,7)]},
		{"kind":"pink","paint":2.0,"heart":1.30,"feather":6.0,"keep":0.8,"spine":[_point(-114,-51,7),_point(-23,-26,4)]},
		{"kind":"buttercup","paint":2.0,"heart":1.32,"feather":7.0,"keep":0.82,"spine":[_point(-112,-17,11),_point(-19,-9,5)]},
		{"kind":"lupine","paint":2.0,"heart":1.20,"feather":5.0,"keep":0.64,"spine":[_point(-130,12,6),_point(-63,21,4)]},
		{"kind":"pink","paint":2.0,"heart":1.30,"feather":6.0,"keep":0.71,"spine":[_point(-42,57,6),_point(12,46,4)]},
		{"kind":"buttercup","paint":2.0,"heart":1.28,"feather":6.0,"keep":0.75,"spine":[_point(-145,105,10),_point(-104,119,6)]},
	])

const Cliff = preload("res://scripts/endless/rocks/jointed_cliff.gd")
const Kit = preload("res://scripts/endless/rocks/coast_kit.gd")

# Follow the shelf's joints. Each cap is sunk into the turf, with a longer
# outer buttress below selected joints. Keep a gap for the plume's throw.
static func _edge(v: float) -> float:
	return smoothstep(5.0,29.0,absf(v))*(0.44*v-0.0016*v*v+4.2*sin(v*0.079)+1.4*sin(v*0.37)+0.51*sin(v*0.81))

static func banks(field: RefCounted) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90394
	var ribs := []
	for side in [-1.0,1.0]:
		var v: float = 10.8*side
		while absf(v) < 163.0:
			var u := _edge(v)
			var pos := at(u-2.3,v)
			var top: float = field.height(pos.x,pos.y)
			var wide := rng.randf_range(6.8,12.7) if absf(v)>16.0 else 5.8
			var radius := rng.randf_range(5.1,9.2)
			var cap := smoothstep(17.0,44.0,absf(v))
			ribs.append([u+2.5*cap,v,top+rng.randf_range(-1.15,0.3),radius*(0.75+0.33*cap),wide,
				rng.randf_range(12,26),side*rng.randf_range(0,5),rng.randf_range(-36,12)])
			if rng.randf()<0.52 and absf(v)>19.0:
				ribs.append([u+9*cap,v-3.0,top-rng.randf_range(16,68),radius*1.2,wide*1.13,
					rng.randf_range(15,33),-5,rng.randf_range(-31,16)])
			v += side*wide*1.17
	var wall := Cliff.bank(LIP,OUT,ALONG,ribs,321.0,1963,"garden/face")
	wall["mesher"] = Kit
	wall["pieces"] = Kit.crag_pieces()

	# Low groups on the bank, partly drowned stones through the runnel,
	# and a broken seam behind the turf edge.
	var rocks := []
	for group: Vector3 in [Vector3(-88,-71,3.1),Vector3(-64,-78,3.8),Vector3(-81,-39,2.1),
			Vector3(-55,-60,3.3),Vector3(-100,-28,1.6),Vector3(-115,33,2.2),
			Vector3(-118,100,3.7),Vector3(-68,119,3.1),Vector3(-48,76,2.2),
			Vector3(-30,58,1.6),Vector3(8,76,2.3),Vector3(-103,-65,1.1)]:
		for i in 6:
			var r := group.z*rng.randf_range(0.52,1.06)/(1.0+i*0.31)
			rocks.append(Vector3(group.x+rng.randf_range(-1,1)*i,group.y+i*group.z*0.68,r))
	for i in 43:
		var u := rng.randf_range(-55.0,-4.0)
		var t := -u/64.0
		var v := smoothstep(0,1,t)*48.0+sin(t*12.56)*6.2*sin(t*PI)
		var width := 3.6+1.2*sin(t*14.0)+1.8*t+2.6*smoothstep(0.0,0.26,t)
		var off := width*rng.randf_range(0.84,1.85)*(-1.0 if i%2==0 else 1.0)
		rocks.append(Vector3(u,v+off,rng.randf_range(0.62,1.94)))
	for i in 48:
		var v := rng.randf_range(-123,120)
		if absf(v)<7: continue
		rocks.append(Vector3(_edge(v)-rng.randf_range(2.6,6.5),v,rng.randf_range(1.05,3.25)))
	var rows := []
	for q: Vector3 in rocks:
		var p := at(q.x,q.y)
		var y: float = field.sample(p.x,p.y).x
		if y<475: continue
		if field.last_river < 0.0: y = maxf(y,field.last_river_y-0.32)
		rows.append([q.x,q.y,y+q.z*rng.randf_range(0.52,0.94),q.z,0.7*q.z,0,0,rng.randf_range(-65,57)])
	# Short blocks sit across the exposed ends of the turf triangles.
	# Sample on the inland side so their tops follow the shelf.
	for side in [-1.0,1.0]:
		var v: float = 19.0*side
		while absf(v)<136.0:
			var u := _edge(v)
			var p := at(u-2.0,v)
			var y: float = field.height(p.x,p.y)
			var r := rng.randf_range(2.4,4.2)
			rows.append([u+1.4,v,y+rng.randf_range(-0.85,0.25),r,r*1.31,0,0,rng.randf_range(-27,27)])
			v += side*r*rng.randf_range(1.07,1.55)
	var stones := Cliff.bank(LIP,OUT,ALONG,rows,465,2596,"garden/stones")
	for i in rows.size():
		var pillar: Dictionary = stones.pillars[i]
		pillar.profile[0][0] = rows[i][2]-465.0-rows[i][3]*1.31
		pillar["fallen"] = true
	stones["mesher"] = Kit
	stones["pieces"] = Kit.crag_pieces()
	return [wall,stones]
