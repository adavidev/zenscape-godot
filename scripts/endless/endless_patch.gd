extends RefCounted
## The endless ground's patches in GDScript (shaders/endless_patch.gdshaderinc,
## the same integer-hashed value noise, and the grass colour of shaders/
## endless_ground.gdshader from its scales of 8 m up), so the grass carpet's
## tufts (scripts/endless/endless_grass.gd) take the painted ground's
## patches, its meadows' lusher turf, its dry ground and its tundra: `tint`
## is the painted grass there over its plain colour, which the tufts'
## instance colour carries. Keep it in step with the shader's grass.

const M := 0xffffffff

## The shader's greens (linear), as endless_ground.gdshader has them.
const GREEN := Vector3(0.1296,0.3563,0.1597)
const SUNLIT := Vector3(0.2012,0.4365,0.1964)
const DEEP := Vector3(0.1004,0.2565,0.1318)
const DRY := Vector3(0.2350,0.3800,0.1250)
const MEADOW := Vector3(0.2050,0.4500,0.1300)
const TUNDRA := Vector3(0.2050,0.2300,0.1300)
const OLIVE := Vector3(0.2300,0.2600,0.1200)
## Its uniforms' defaults: patch_strength, thin_up, rock_up, vertex_hue.
const PATCH_STRENGTH := 1.0
const THIN_UP := 0.93
const ROCK_UP := 0.80
const VERTEX_HUE := 0.2
## The fine dry patches' mean (the tufts draw their own).
const DRY_NEAR := 0.18

## a*b mod 2^32, in halves so no product passes 2^63.
static func _mul(a: int, b: int) -> int:
	return (a*(b & 0xffff)+(((a*(b >> 16)) & 0xffff) << 16)) & M

static func _hash(x: int, z: int) -> int:
	var h := _mul(x & M,1597334677) ^ _mul(z & M,3812015801)
	h ^= h >> 16
	h = _mul(h,2246822519)
	h ^= h >> 13
	h = _mul(h,3266489917)
	h ^= h >> 16
	return h

static func _lattice(x: int, z: int) -> float:
	return float(_hash(x,z) >> 8)/16777215.0

static func noise(px: float, pz: float) -> float:
	var ix := floori(px)
	var iz := floori(pz)
	var fx := px-ix
	var fz := pz-iz
	fx = fx*fx*(3.0-2.0*fx)
	fz = fz*fz*(3.0-2.0*fz)
	var a := lerpf(_lattice(ix,iz),_lattice(ix+1,iz),fx)
	var b := lerpf(_lattice(ix,iz+1),_lattice(ix+1,iz+1),fx)
	return lerpf(a,b,fz)

## A river bank's width of sand and stones past the water at a point (m),
## as the ground shader paints it (endless_ground `bank_w`, `river_bank`
## 3.5), so the grass stops where the stones start.
static func river_bank(x: float, z: float) -> float:
	var n := noise(x/55.0+11.0,z/55.0+11.0)*0.45+noise(x/19.0+5.0,z/19.0+5.0)*0.55
	var width := 3.5*lerpf(0.0,1.8,smoothstep(0.42,0.62,n))
	# Long Narrows gravel, mirrored by grass_cell.h and endless_ground.
	if upland_from_x > 0.0 and x > 7200.0 and x < 7460.0 and z > 4540.0 and z < 4694.0-0.25*(x-7300.0):
		var bar := smoothstep(7200.0,7225.0,x)*(1.0-smoothstep(7435.0,7460.0,x))
		width = lerpf(width,8.0+3.0*n,bar)
	# Gravel fans along the lower reaches. Broad patches run with the
	# valley, while bank noise splits their margins into narrow fingers.
	if in_braids(x,z):
		var k := smoothstep(5220.0,5460.0,x)*(1.0-smoothstep(6430.0,6680.0,x))
		k *= smoothstep(5970.0,6210.0,z)*(1.0-smoothstep(7050.0,7290.0,z))
		var fan := noise(x/163.0,(z+0.44*x)/78.0)
		width = lerpf(width,18.0+48.0*smoothstep(0.29,0.73,fan*0.69+n*0.31)+16.0*(n-0.5),k)
	return width

static func in_braids(x: float, z: float) -> bool:
	return upland_from_x > 0.0 and x > 5220.0 and x < 6680.0 and z > 5970.0 and z < 7290.0

static func on_river_bank(x: float, z: float, outside: float) -> bool:
	if in_braids(x,z):
		# Raised shingle between the channels, including the landing line.
		var tip := maxf(absf(x-5920.0)-130.0,0.0)
		var across := absf(z-6630.0+0.68*(x-5900.0))+0.68*tip
		if across < 28.0+12.0*noise(x/42.0,z/31.0): return true
		if outside >= 74.0: return false
	elif outside >= 12.0: return false
	return outside < river_bank(x,z)*0.85

## ep_fade and ep_patch near the eye (no fade).
static func fade(x: float, z: float, scale: float) -> float:
	return noise(x/scale,z/scale)-0.5

static func patch(x: float, z: float, scale: float) -> float:
	return smoothstep(0.43,0.57,noise(x/scale,z/scale))-0.5

static func _luma(c: Vector3) -> float:
	return c.dot(Vector3(0.2126,0.7152,0.0722))

## The painted grass's colour (linear) at a world point: its scales of 8 m
## up, `meadow` 0..1, `over` m over the sea, `up` the normal's, `hue` the
## land's vertex colour (linear; zero: none).
static func grass(x: float, z: float, meadow: float, over: float, up: float, hue := Vector3.ZERO) -> Vector3:
	var vast := fade(x+311.0,z+97.0,900.0)
	var broad := fade(x+71.0,z+13.0,260.0)
	var wide := fade(x+5.0,z+211.0,70.0)
	var mid := fade(x+133.0,z+41.0,19.0)
	var clump := patch(x+57.0,z+19.0,34.0)*0.7+patch(x+3.0,z+77.0,8.0)*0.5
	var sunny := clampf((broad*1.3+wide*1.5+mid*0.9+clump*0.9)*PATCH_STRENGTH,-1.0,1.0)
	var g := GREEN.lerp(SUNLIT if sunny > 0.0 else DEEP*0.82,absf(sunny))
	g = g.lerp(MEADOW*(1.0+mid*0.5),meadow*0.75)
	var warm := clampf(broad*2.4+vast*1.8,-1.0,1.0)*PATCH_STRENGTH
	g *= Vector3.ONE.lerp(Vector3(1.32,1.05,0.62) if warm > 0.0 else Vector3(0.80,0.97,1.16),absf(warm)*0.5)
	# The regions, and the areas at the grass's own light (ep_area).
	var areas := minf(area_amount,1.6)
	if region_amount > 0.0 or areas > 0.0:
		var q := Vector2(x,z)+offset
		var ab := _ab(q)
		var ar := area(q,x,ab.x,ab.y,areas)
		g *= _region(q,ab,over,ar.w)
		g = g*(1.0-ar.w)+Vector3(ar.x,ar.y,ar.z)*_luma(g)
	if hue != Vector3.ZERO: g = g.lerp(hue/maxf(_luma(hue),0.01)*_luma(g),VERTEX_HUE*0.6)
	var dry_far := smoothstep(0.05,0.32,broad+wide*0.6+0.1)
	var dry := clampf(DRY_NEAR*0.6+dry_far*0.55,0.0,1.0)*(1.0-meadow*0.6)
	g = g.lerp(DRY,dry*0.4)
	var alpine := alpine_of(over,broad,x,z)
	g = g.lerp(TUNDRA*(1.0+mid*0.6),alpine*0.8)
	var thin := smoothstep(THIN_UP,ROCK_UP,up)
	g = g.lerp(OLIVE,thin*0.7)
	return g

## The rock's hash and value noise (shaders/endless_rock.gdshaderinc
## er_hash3's x, er_vnoise), for the rock's ragged edge.
static func _rock_hash(x: int, y: int, z: int) -> float:
	var vx := (_mul(x & M,1664525)+1013904223) & M
	var vy := (_mul(y & M,1664525)+1013904223) & M
	var vz := (_mul(z & M,1664525)+1013904223) & M
	vx = (vx+_mul(vy,vz)) & M
	vy = (vy+_mul(vz,vx)) & M
	vz = (vz+_mul(vx,vy)) & M
	vx ^= vx >> 16
	vy ^= vy >> 16
	vz ^= vz >> 16
	vx = (vx+_mul(vy,vz)) & M
	return float(vx & 65535)/65535.0

static func _rock_noise(p: Vector3, lattice: Dictionary) -> float:
	var i := p.floor()
	var f := p-i
	f = f*f*(Vector3(3.0,3.0,3.0)-2.0*f)
	var q := Vector3i(i)
	var h := PackedFloat32Array()
	h.resize(8)
	for k in 8:
		var at := q+Vector3i(k & 1,(k >> 1) & 1,k >> 2)
		if not lattice.has(at): lattice[at] = _rock_hash(at.x,at.y,at.z)
		h[k] = lattice[at]
	var a := lerpf(lerpf(h[0],h[1],f.x),lerpf(h[2],h[3],f.x),f.y)
	var b := lerpf(lerpf(h[4],h[5],f.x),lerpf(h[6],h[7],f.x),f.y)
	return lerpf(a,b,f.z)

## The most the rock's ragged edge swings the normal's up.
const RAGGED_MOST := 0.13

## The rock's ragged edge at a world point (the ground's `ragged`): the
## paint draws rock where the normal's up plus this is under ROCK_UP.
## `lattice` keeps the hashes for the next call (one per caller).
static func rock_ragged(p: Vector3, lattice := {}) -> float:
	return (_rock_noise(p/7.0,lattice)-0.5)*0.10+(_rock_noise(p/31.0+Vector3(4.0,4.0,4.0),lattice)-0.5)*0.16

## How far the paint has turned to tundra at a world point (0..1; the
## shader's `alpine`), `over` m over the sea.
static func alpine(x: float, z: float, over: float) -> float:
	return alpine_of(over,broad(x,z),x,z)

## The same from the broad patch there (`broad`).
static func alpine_of(over: float, broad_patch: float, x := INF, z := INF) -> float:
	# Match the coastal bands in endless_ground and the native grass grower.
	var lift := 180.0 if upland_from_x > 0.0 and x < upland_from_x else alpine_lift
	lift += 148.0*saddle(x,z)
	return smoothstep(42.0,78.0,over-lift+broad_patch*30.0)

static func saddle(x: float, z: float) -> float:
	if upland_from_x <= 0.0 or absf(x-8550.0)>=320.0 or absf(z+148.0)>=395.0: return 0.0
	var dx := (x-8550.0)/320.0
	var dz := (z+148.0)/395.0
	return 1.0-smoothstep(0.32,1.0,dx*dx+dz*dz)

## A world whose land stands higher: the turf turns to tundra this many m
## higher (the world's paint `alpine_lift`, set by EndlessLook.setup before
## any patch is asked; the ground shader's and the native grass's too).
static var alpine_lift := 0.0
static var upland_from_x := 0.0

## Under this over the sea (m) alpine is 0 whatever the broad patch.
const ALPINE_FROM := 42.0-15.0

## The paint's broad patch (260 m across, -0.5..0.5) at a world point.
static func broad(x: float, z: float) -> float:
	return fade(x+71.0,z+13.0,260.0)

## The plain grass every tint is over: no patches, half meadow, low, level.
static var _plain := Vector3.ZERO
static func plain() -> Vector3:
	if _plain == Vector3.ZERO:
		var g := GREEN.lerp(MEADOW,0.5*0.75)
		g = g.lerp(DRY,clampf(DRY_NEAR*0.6+smoothstep(0.05,0.32,0.1)*0.55,0.0,1.0)*(1.0-0.5*0.6)*0.4)
		_plain = g
	return _plain

## A tuft's tint at a world point: the painted grass there over the plain.
static func tint(x: float, z: float, meadow: float, over: float, up: float, hue := Vector3.ZERO) -> Color:
	var g := grass(x,z,meadow,over,up,hue)
	var p := plain()
	return Color(g.x/p.x,g.y/p.y,g.z/p.z)

# --- Grass colour regions and flower drifts (look round 5) ---------------------
# The shader's ep_region, ep_bloom (shaders/endless_patch.gdshaderinc): keep
# them in step.

## The land seed's offset (m) both read at, set once before any worker runs
## (scripts/endless/endless_grass.gd; the ground's `region_offset`).
static var offset := Vector2.ZERO
## How strongly the regions tint the grass (0: off; the ground's
## `region_amount`), how many flower drifts there are (0: none; its
## `bloom_amount`). Set once before any worker runs.
static var region_amount := 1.0
static var bloom_amount := 1.0

const LUSH := Vector3(0.44,0.78,0.58)
const LIME := Vector3(1.33,1.20,0.30)
const SAGE := Vector3(0.92,0.90,1.65)
const STRAW := Vector3(2.05,1.22,0.48)
const HEATHER := Vector3(1.39,0.74,1.46)

## The land seed's offset for `seed`: a few kilometres, so each seed's
## regions and drifts are its own.
static func seed_offset(land_seed: int) -> Vector2:
	var h := _hash(land_seed,7717)
	return Vector2(float(h & 0xffff)/65535.0,float(h >> 16)/65535.0)*4000.0

static func _lerp3(a: Vector3, b: Vector3, t: float) -> Vector3:
	return a+(b-a)*t

static func _ss(a: float, b: float, x: float) -> float:
	# GLSL's smoothstep, which (unlike Godot's) takes a > b as a falling edge.
	var t := clampf((x-a)/(b-a),0.0,1.0)
	return t*t*(3.0-2.0*t)

## The grass areas (the shader's ep_area, look round 6): how strongly (0:
## none; the ground's `area_amount`, --grass-areas=) and the world x they
## fade out over (x..y; y <= x: nowhere; its `area_edge`). Set once before
## any worker runs.
static var area_amount := 1.0
static var area_edge := Vector2.ZERO
const AREA_LUSH := Vector3(0.24,1.36,0.39)
const AREA_SAGE := Vector3(0.50,1.18,0.62)
const AREA_AMBER := Vector3(1.21,1.04,0.50)
const AREA_MIX := Vector3(0.60,0.45,0.55)
const REGION_UNDER := 0.8
## The first noise's soft cut: lime past it (about 45% of the land).
const AREA_LIME := Vector2(0.47,0.65)
## Under it the second noise in three bands: lush below LOW (falling), amber
## past HIGH, sage between.
const AREA_LOW := Vector2(0.36,0.44)
const AREA_HIGH := Vector2(0.58,0.66)

## The areas at q (a world point plus the offset), px the point's x, a and b
## the regions' noises: xyz the areas' colours by their weights, w the
## weights' sum (the grass becomes grass*(1-w)+luma(grass)*xyz).
static func area(q: Vector2, px: float, a: float, b: float, areas: float) -> Vector4:
	if area_edge.y > area_edge.x: areas *= 1.0-_ss(area_edge.x,area_edge.y,px)
	if areas <= 0.0: return Vector4.ZERO
	var k := area_kinds(q,px,a,b)*AREA_MIX*areas
	var c := AREA_LUSH*k.x+AREA_SAGE*k.y+AREA_AMBER*k.z
	return Vector4(c.x,c.y,c.z,k.x+k.y+k.z)

## The areas' shares at q (lush, sage, amber; lime the rest), before their mix.
static func area_kinds(q: Vector2, _px: float, a: float, b: float) -> Vector3:
	var w := q+Vector2(a-0.5,b-0.5)*900.0
	var rest := 1.0-_ss(AREA_LIME.x,AREA_LIME.y,noise(w.x/2600.0-7.3,w.y/2600.0+4.1))
	var n2 := noise((w.x*0.6+w.y*0.8)/2100.0+2.6,(w.y*0.6-w.x*0.8)/2100.0-5.9)
	var lush := 1.0-_ss(AREA_LOW.x,AREA_LOW.y,n2)
	var amber := _ss(AREA_HIGH.x,AREA_HIGH.y,n2)
	return Vector3(lush,1.0-lush-amber,amber)*rest

## The regions' two broad noises (a, b) at q (a world point plus the offset).
static func _ab(q: Vector2) -> Vector2:
	var r := Vector2(q.x*0.8-q.y*0.6,q.x*0.6+q.y*0.8)
	var a := noise(r.x/380.0+3.7,r.y/380.0+1.3)*0.8+noise(r.x/130.0-4.1,r.y/130.0+2.2)*0.2
	var b := noise(q.y/300.0-2.1,q.x/300.0+8.4)*0.8+noise(q.x/110.0+6.3,q.y/110.0-1.7)*0.2
	return Vector2(a,b)

## The areas at a world point (`area`'s result; zero with them off).
static func area_at(x: float, z: float) -> Vector4:
	var areas := minf(area_amount,1.6)
	if areas <= 0.0: return Vector4.ZERO
	var q := Vector2(x,z)+offset
	var ab := _ab(q)
	return area(q,x,ab.x,ab.y,areas)

## The region's hue at a world point (a multiplier over the grass).
static func region(x: float, z: float, over: float) -> Vector3:
	var amount := region_amount
	var areas := minf(area_amount,1.6)
	if amount <= 0.0 and areas <= 0.0: return Vector3.ONE
	var q := Vector2(x,z)+offset
	var ab := _ab(q)
	return _region(q,ab,over,area(q,x,ab.x,ab.y,areas).w)

## `region` from its noises (q, a and b) and the areas' weight there.
static func _region(q: Vector2, ab: Vector2, over: float, area_w: float) -> Vector3:
	var amount := region_amount*lerpf(1.0,REGION_UNDER,minf(area_w/0.55,1.0))
	if amount <= 0.0: return Vector3.ONE
	var r := Vector2(q.x*0.8-q.y*0.6,q.x*0.6+q.y*0.8)
	var a := ab.x
	var b := ab.y
	var c := noise(r.y/220.0+5.5,r.x/220.0-3.3)
	var m := _lerp3(Vector3.ONE,LUSH,_ss(0.42,0.30,a)*amount)
	m *= _lerp3(Vector3.ONE,LIME,_ss(0.58,0.70,a)*amount)
	m *= _lerp3(Vector3.ONE,SAGE,_ss(0.42,0.30,b)*amount)
	m *= _lerp3(Vector3.ONE,STRAW,_ss(0.60,0.72,b)*amount)
	m *= _lerp3(Vector3.ONE,HEATHER,_ss(0.55,0.68,c)*_ss(16.0,34.0,over)*amount)
	return m

## The drifts' kinds by ep_bloom's index: [the flower kind (scripts/
## meadow_types.gd FLOWER_KEYS), its colour variant, the wash (linear)].
const KINDS := [
	["buttercup",0.0,Vector3(0.815,0.509,0.018)],
	["oxeye_daisy",0.0,Vector3(0.900,0.880,0.780)],
	["poppy",0.0,Vector3(0.687,0.064,0.025)],
	["lupine",0.1,Vector3(0.254,0.238,0.413)],
	["cosmos",0.1,Vector3(0.610,0.314,0.279)],
	["cosmos",0.4,Vector3(0.386,0.145,0.198)],
	["dandelion",0.0,Vector3(0.800,0.480,0.012)],
]
const KIND_SLOTS := [0,0,0,1,1,6,6,2,2,3,3,3,4,5,0,4]

static func _layer(q: Vector2, cell: float, chance: float, rad: Vector2, salt: int, best: Vector2) -> Vector2:
	var cx := floori(q.x/cell-0.5)
	var cz := floori(q.y/cell-0.5)
	for j in range(0,2):
		for i in range(0,2):
			var c := Vector2i(cx+i,cz+j)
			var h := _hash(c.x+salt,c.y+salt*3)
			if float(h & 255)/255.0 >= chance: continue
			var centre := (Vector2(c)+Vector2(0.2,0.2)+0.6*Vector2(float((h >> 8) & 255),float((h >> 16) & 255))/255.0)*cell
			var radius := cell*lerpf(rad.x,rad.y,float((h >> 24) & 15)/15.0)
			var w := 1.0-_ss(0.35,1.0,q.distance_to(centre)/radius)
			if w > best.x: best = Vector2(w,float(KIND_SLOTS[(h >> 28) & 15]))
	return best

## The flower drifts at a world point: x their weight (0..1; up to a field's
## heart inside a placed field), y the kind (KINDS' index).
static func bloom(x: float, z: float) -> Vector2:
	var best := Vector2.ZERO
	var amount := bloom_amount
	if amount <= 0.0: return best
	var q := Vector2(x,z)+offset
	q += (Vector2(noise(q.x/41.0+4.2,q.y/41.0-2.6),noise(q.x/41.0-3.3,q.y/41.0+7.9))-Vector2(0.5,0.5))*30.0
	best = _layer(q,46.0,0.44*amount,Vector2(0.28,0.5),7151,best)
	best = _layer(q,15.0,0.16*amount,Vector2(0.2,0.38),9241,best)
	var clump := _ss(0.3,0.68,noise(q.x/6.5+2.9,q.y/6.5-8.1))
	best.x *= lerpf(0.45,1.0,clump)
	if not fields.is_empty(): best = _field(q-offset,clump,best)
	return best

# --- Dandelions ----------------------------------------------------------------
# A share of the meadow's own flowers (the strays and a drift's companions,
# never a drift's own kind or a placed field's) come up as dandelions, and a
# share of those as seed clocks: grass_cell.h Patch::weed and weed_kind keep
# the same rule (the native grower applies it; endless_grass.gd sets these).
# Not painted on the ground: the strays never were.

## How many (0: none, --dandelions=0), the share of the meadow's flowers at
## most (in a weedy patch; WEED_LEAST of it elsewhere), and the share of those
## that are seed clocks. Set once before any worker runs.
static var weed_amount := 1.0
static var weed_share := 0.3
static var weed_clock := 0.4
const WEED_PATCH := 38.0
const WEED_LEAST := 0.25

## The share of the meadow's flowers that are dandelions at a world point.
static func weed(x: float, z: float) -> float:
	if weed_amount <= 0.0: return 0.0
	var n := noise((x+offset.x)/WEED_PATCH-6.7,(z+offset.y)/WEED_PATCH+3.1)
	return weed_share*weed_amount*lerpf(WEED_LEAST,1.0,_ss(0.35,0.65,n))

## What a meadow flower at a world point comes up as: 0 its own kind, 1 a
## dandelion, 2 a seed clock (a hash of the point under its share).
static func weed_kind(x: float, z: float) -> int:
	var w := weed(x,z)
	if w <= 0.0: return 0
	var u := float(hash(Vector2i(roundi(x*67.0),roundi(z*67.0)))%10007)/10007.0
	if u >= w: return 0
	return 2 if u < w*weed_clock else 1

# --- Placed flower fields ------------------------------------------------------
# A world's `flower_fields` (world profile flora; endless_grass.gd sets them,
# --flower-fields=0 none): wide fields of one kind laid along a spine, read in
# `bloom` over the drifts (the shader's ep_bloom with EP_FLOWER_FIELDS and
# grass_cell.h Patch::field keep the same rule).

## The kinds a field row may name, by KINDS' index.
const FIELD_KINDS := {"buttercup":0,"daisy":1,"poppy":2,"lupine":3,"pink":4,"magenta":5,"dandelion":6}
## Floats a field piece: a, b (x, z of its spine's two ends), their half-widths,
## the feather (m), the heart's weight, the kind (KINDS' index).
const FIELD_ROW := 9
## A field's weight at its edge's inner side, as a share of its heart's.
const FIELD_EDGE := 0.65
## How much the drifts' clumps thin a field (their share where thinnest).
const FIELD_CLUMP := 0.7
## The fields' pieces (FIELD_ROW floats each) and the box round them all
## (x0, z0, x1, z1). Set once before any worker runs.
static var fields := PackedFloat32Array()
static var field_box := Vector4.ZERO
## Each piece's paint strength (the row's `paint`, 1 by default): the ground's
## colour for it only, not the flowers (endless_grass.gd `_field_uniforms`);
## and the most of its flower tries kept (the row's `keep`; grass_cell.h
## Patch::field_cap). Neither is part of `bloom`.
static var field_paint := PackedFloat32Array()
static var field_keep := PackedFloat32Array()

## A world's field rows ({"spine": [Vector3(x, z, half-width) ...], "kind":
## FIELD_KINDS' name, "heart", "feather"}) as pieces, one a spine's span.
static func field_rows(list: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for f: Dictionary in list:
		var spine: Array = f.spine
		var kind := float(FIELD_KINDS.get(String(f.get("kind","magenta")),5))
		for i in spine.size()-1:
			var a: Vector3 = spine[i]
			var b: Vector3 = spine[i+1]
			out.append_array([a.x,a.y,b.x,b.y,a.z,b.z,maxf(float(f.get("feather",40.0)),1.0),float(f.get("heart",1.0)),kind])
	return out

## Each piece's value of `key` (as `field_rows` lays the pieces out): the row's,
## else `fallback`; `fallback` for every row with `over`.
static func field_values(list: Array, key: String, fallback: float, over := false) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for f: Dictionary in list:
		var v := fallback if over else float(f.get(key,fallback))
		for i in (f.spine as Array).size()-1: out.append(v)
	return out

## Sets the fields (`field_rows`' pieces; empty: none) and their box.
static func set_fields(rows: PackedFloat32Array) -> void:
	fields = rows
	var box := Vector4(INF,INF,-INF,-INF)
	for s in range(0,fields.size(),FIELD_ROW):
		var reach := maxf(fields[s+4],fields[s+5])
		box = Vector4(minf(box.x,minf(fields[s],fields[s+2])-reach),minf(box.y,minf(fields[s+1],fields[s+3])-reach),
			maxf(box.z,maxf(fields[s],fields[s+2])+reach),maxf(box.w,maxf(fields[s+1],fields[s+3])+reach))
	field_box = box if not fields.is_empty() else Vector4.ZERO

	_build_field_grid()

## The point queried by all three samplers has already been warped. A span
## only needs to cover its tapered envelope, including both boundary tiles.
## Grid = first tile X/Z, inverse tile width and column count. Each list
## addresses the original rows so ties, keep and paint stay in author order.
static var field_grid := Vector4.ZERO
static var field_starts := PackedInt32Array()
static var field_ids := PackedInt32Array()

static func _build_field_grid() -> void:
	field_starts = PackedInt32Array()
	field_ids = PackedInt32Array()
	field_grid = Vector4.ZERO
	if fields.is_empty(): return
	var inv := 1.0/128.0
	var low := Vector2(field_box.x,field_box.y)
	var high := Vector2(field_box.z,field_box.w)
	# Bound the empty grid for very widely separated regions. Powers of
	# two also keep the tile boundaries exact in the ground shader.
	while maxf(high.x-low.x,high.y-low.y)*inv > 255.0:
		inv *= 0.5
	var first := Vector2i((low*inv).floor())
	var size := Vector2i((high*inv).floor())-first+Vector2i.ONE
	field_grid = Vector4(first.x,first.y,inv,size.x)
	var bins: Array[PackedInt32Array] = []
	bins.resize(size.x*size.y)
	for s in range(0,fields.size(),FIELD_ROW):
		var a := Vector2(fields[s],fields[s+1])
		var b := Vector2(fields[s+2],fields[s+3])
		var reach := Vector2.ONE*maxf(fields[s+4],fields[s+5])
		var start := Vector2i(((a.min(b)-reach)*inv).floor())-first
		var end := Vector2i(((a.max(b)+reach)*inv).floor())-first
		for z in range(start.y,end.y+1):
			for x in range(start.x,end.x+1):
				bins[z*size.x+x].append(s/FIELD_ROW)
	for bin: PackedInt32Array in bins:
		field_starts.append(field_ids.size())
		field_ids.append_array(bin)
	field_starts.append(field_ids.size())

static func field_tile(p: Vector2) -> int:
	var x := floori(p.x*field_grid.z)-int(field_grid.x)
	var z := floori(p.y*field_grid.z)-int(field_grid.y)
	return z*int(field_grid.w)+x

## The fields over `best` at the warped point p (q less the offset): each
## piece a tapered band round its span, full inside its half-width less the
## feather, its weight the heart's at the spine down to FIELD_EDGE of it at
## the edge, thinned a little by the drifts' clumps; the strongest of the
## drifts and the pieces kept.
static func _field(p: Vector2, clump: float, best: Vector2) -> Vector2:
	if p.x < field_box.x or p.y < field_box.y or p.x > field_box.z or p.y > field_box.w: return best
	var tile := field_tile(p)
	var thin := lerpf(FIELD_CLUMP,1.0,clump)
	for j in range(field_starts[tile],field_starts[tile+1]):
		var s := field_ids[j]*FIELD_ROW
		var a := Vector2(fields[s],fields[s+1])
		var ab := Vector2(fields[s+2],fields[s+3])-a
		var t := clampf((p-a).dot(ab)/maxf(ab.dot(ab),1e-6),0.0,1.0)
		var d := p.distance_to(a+ab*t)
		var r := lerpf(fields[s+4],fields[s+5],t)
		var f := 1.0-_ss(r-fields[s+6],r,d)
		if f <= 0.0: continue
		var w := fields[s+7]*f*lerpf(1.0,FIELD_EDGE,_ss(0.0,r,d))*thin
		if w > best.x: best = Vector2(w,fields[s+8])
	return best
