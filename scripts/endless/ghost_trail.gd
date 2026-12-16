extends MeshInstance3D
## The ghost's trail (ghost_lines.gd; on with the ghost lines, `--ghost-trail=0`
## off): a thin soft ribbon out of the flying ghost's tail along where it has
## been, SECONDS long (`--ghost-trail-secs=`), fading to nothing at its old end,
## so the chaser sees the turn it is taking and can find the line again.
##
## Built from the line's taped rows, not sampled per frame: points every DT s
## of the line's time, the position a Catmull-Rom through the rows, the pose
## (heading, pitch, bank, spin, size) between them as the ghost's own. Two
## strips in one mesh: a wide faint one across the wings at each point (so
## banks, rolls and knife-edges read) and a narrow core that faces the eye (so
## it never goes edge-on and thin), both a little wider with the eye's
## distance so they don't go sub-pixel far off. Peeling away (off the line),
## the ghost lays points as it flies; done, the trail ages out where it lies.
## Rebuilt each frame only while there is a trail; nothing else.
##
## On the line (ghost_lines.gd `on_line`): the trail near the chaser (full
## within LIT_NEAR m of the plane, none past LIT_FAR) turns LIT_COLOR and
## LIT_BOOST brighter by it, in the vertex colours the rebuild writes anyway.

const LaunchArgs = preload("res://scripts/launch_args.gd")
const PlaneGroundScale = preload("res://scripts/plane_ground_scale.gd")

## Seconds of the line behind the ghost.
const SECONDS := 5.0
## Line time between points (s): the rows are 1/20 s apart.
const DT := 0.025
## Past this many seconds back, every other point (the bends are far and faded there).
const FINE := 1.5
## The wing strip's width (m) near, and its growth per m of the eye's distance.
const WIDTH := 0.55
const WIDTH_GROW := 0.002
## The core's width (m) near, and at the least this share of the eye's distance
## (about two pixels at 1440p).
const CORE := 0.14
const CORE_PX := 0.006
const COLOR := Color(1.0,0.74,0.36)
## On the line: the colour it turns, how much brighter (a share of its alpha),
## and the stretch round the chaser it reaches (m: full within x, none past y).
const LIT_COLOR := Color(0.5,1.0,0.8)
const LIT_BOOST := 0.45
const LIT_NEAR := 90.0
const LIT_FAR := 260.0
## Fades out nearer the eye than this (m, from nothing to whole), so the
## stretch under the chaser's own plane doesn't paint the view.
const NEAR_FADE := Vector2(6.0,28.0)
const WING_ALPHA := 0.42
const CORE_ALPHA := 0.85
## Over the first HEAD_IN s out of the tail it comes up from HEAD_ALPHA of itself.
const HEAD_IN := 0.25
const HEAD_ALPHA := 0.15
## The old end narrows to this share of the width.
const TAPER := 0.5
## Starts this long before the wheels leave (so not along the runway roll).
const LIFT_LEAD := 0.2
## The tail post, in the figure's frame (plane_figure.gd: the tail skid's top).
const TAIL := Vector3(0.0,0.05,0.7)

var seconds := SECONDS
var _clock := 0.0
var _flying := false
## The line time it started from and its head now; the clock when the ghost
## left the line (-1 while on it).
var _from := 0.0
var _head := -1.0
var _left := -1.0
## Off the line (peeling): [tail, wing, born].
var _peel: Array = []
var _mesh: ArrayMesh
var _index := PackedInt32Array()
## The line's grid points (k*DT s): tail, wing axis, filled.
var _cache_id := ""
var _cp := PackedVector3Array()
var _cw := PackedVector3Array()
var _cf := PackedByteArray()
## For drivers' stills from a camera of their own: the eye it is sized for (null: the viewport's camera).
var eye_at: Variant = null

static func wanted() -> bool:
	for a: String in LaunchArgs.user_args():
		if a == "--ghost-trail=0" or a == "--ghost-trail=off": return false
	return true

func _ready() -> void:
	name = "GhostTrail"
	top_level = true
	for a: String in LaunchArgs.user_args():
		if a.begins_with("--ghost-trail-secs="): seconds = maxf(0.5,float(a.get_slice("=",1)))
	_mesh = ArrayMesh.new()
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color.WHITE
	material_override = m
	visible = false

## One frame, after the ghost moved (`gl` the GhostLines).
func step(delta: float, gl: Node) -> void:
	_clock += delta
	var state := str(gl.state)
	var flying := state == "roll" or state == "chase"
	if flying:
		if not _flying:
			_from = maxf(float(gl.t),float(gl.line.lift)-LIFT_LEAD)
			_peel.clear()
		_head = minf(float(gl.t),float(gl.line.end))
		_left = -1.0
	elif state == "parked" or state == "none" or gl.line.is_empty():
		_head = -1.0
		_peel.clear()
	elif _head >= 0.0 and _left < 0.0:
		_left = _clock
	_flying = flying
	if state == "peel" and gl.figure != null:
		var p: RefCounted = gl.pose
		var b := _basis(p.pitch,p.heading,p.bank,p.spin)
		_peel.append([_tail(p.position,b,p.pitch,p.heading,p.bank,p.spin,p.size),b.x,_clock])
	_draw(gl)

func _draw(gl: Node) -> void:
	# Newest first: where, the wing axis, how old.
	var pts := PackedVector3Array()
	var wings := PackedVector3Array()
	var ages := PackedFloat32Array()
	for i in range(_peel.size()-1,-1,-1):
		var age := _clock-float(_peel[i][2])
		if age > seconds: break
		pts.append(_peel[i][0])
		wings.append(_peel[i][1])
		ages.append(age)
	if _head >= 0.0:
		var extra := _clock-_left if _left >= 0.0 else 0.0
		var lo := maxf(_from,_head-(seconds-extra))
		if _head > lo:
			_cache_for(gl)
			var r := _at(gl,_head)
			pts.append(r[0])
			wings.append(r[1])
			ages.append(extra)
			# The grid points between, from the cache; every other one
			# past FINE s back.
			var k := ceili(_head/DT)-1
			var k_lo := floori(lo/DT)+1
			while k >= k_lo:
				if k < _cf.size() and _cf[k] == 0: _fill(gl,k)
				pts.append(_cp[k])
				wings.append(_cw[k])
				ages.append(extra+_head-k*DT)
				k -= 1 if _head-k*DT < FINE else 2
			r = _at(gl,lo)
			pts.append(r[0])
			wings.append(r[1])
			ages.append(extra+_head-lo)
	var n := pts.size()
	_mesh.clear_surfaces()
	if n < 2:
		visible = false
		if _head >= 0.0 and _left >= 0.0 and _clock-_left > seconds: _head = -1.0
		return
	visible = true
	var cam := get_viewport().get_camera_3d()
	var eye: Vector3 = cam.global_position if cam != null else Vector3.ZERO
	if eye_at != null: eye = eye_at
	var on := float(gl.get("on_line")) if gl.get("on_line") != null else 0.0
	var me: Vector3 = gl.game.plane.position if on > 0.0 and gl.game != null else Vector3.ZERO
	# Four corners a point (the wing strip's two, the core's two), two quads a stretch.
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(n*4)
	cols.resize(n*4)
	for i in n:
		var at := pts[i]
		var wing := wings[i]
		var age := ages[i]
		var k := clampf(age/seconds,0.0,1.0)
		var far := at.distance_to(eye)
		var fade := (1.0-k)*(1.0-k)*clampf(lerpf(HEAD_ALPHA,1.0,age/HEAD_IN),0.0,1.0)*smoothstep(NEAR_FADE.x,NEAR_FADE.y,far)
		var narrow := lerpf(1.0,TAPER,k)
		var face := (pts[maxi(i-1,0)]-pts[mini(i+1,n-1)]).cross(eye-at)
		face = face.normalized() if face.length_squared() > 1e-8 else wing
		var w := wing*((WIDTH+far*WIDTH_GROW)*0.5*narrow)
		var c := face*(maxf(CORE,far*CORE_PX)*0.5*narrow)
		var j := i*4
		verts[j] = at-w
		verts[j+1] = at+w
		verts[j+2] = at-c
		verts[j+3] = at+c
		var lit := on*(1.0-smoothstep(LIT_NEAR,LIT_FAR,at.distance_to(me))) if on > 0.0 else 0.0
		var tint := COLOR.lerp(LIT_COLOR,lit)
		var up := 1.0+LIT_BOOST*lit
		var cw := Color(tint.r,tint.g,tint.b,minf(fade*WING_ALPHA*up,1.0))
		var cc := Color(tint.r,tint.g,tint.b,minf(fade*CORE_ALPHA*up,1.0))
		cols[j] = cw
		cols[j+1] = cw
		cols[j+2] = cc
		cols[j+3] = cc
	if _index.size() < (n-1)*12: _grow_index(n)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = _index.slice(0,(n-1)*12)
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)

## The triangles for `n` points (and more): per stretch, the wing strip's quad and the core's.
func _grow_index(n: int) -> void:
	var most := maxi(n,512)
	_index.resize((most-1)*12)
	for i in most-1:
		var a := i*4
		var b := a+4
		var o := i*12
		for q in 2:
			var a0 := a+q*2
			var b0 := b+q*2
			_index[o+q*6] = a0
			_index[o+q*6+1] = a0+1
			_index[o+q*6+2] = b0+1
			_index[o+q*6+3] = a0
			_index[o+q*6+4] = b0+1
			_index[o+q*6+5] = b0

## The grid points' cache (tail, wing at k*DT) for the line flying now.
func _cache_for(gl: Node) -> void:
	# A chosen line flies with a run-in ahead of it (ghost_runin.gd): its own grid.
	var id := "%s@%s" % [str(gl.line.get("id","")),str(gl.line.get("begin",0.0))]
	if id == _cache_id: return
	_cache_id = id
	var most := ceili(float(gl.line.end)/DT)+2
	_cp.resize(most)
	_cw.resize(most)
	_cf.resize(most)
	_cf.fill(0)

func _fill(gl: Node, k: int) -> void:
	var r := _at(gl,k*DT)
	_cp[k] = r[0]
	_cw[k] = r[1]
	_cf[k] = 1

## The tail and wing axis at line time `s`: [at, wing].
func _at(gl: Node, s: float) -> Array:
	var rows: Array = gl.line.rows
	var p: Array = gl._find(s)
	var i := int(p[0])
	var f := float(p[1])
	var a := rows[i] as PackedFloat32Array
	var b := rows[i+1] as PackedFloat32Array
	var a0 := rows[maxi(i-1,0)] as PackedFloat32Array
	var b1 := rows[mini(i+2,rows.size()-1)] as PackedFloat32Array
	var pos := _catmull(Vector3(a0[1],a0[2],a0[3]),Vector3(a[1],a[2],a[3]),Vector3(b[1],b[2],b[3]),Vector3(b1[1],b1[2],b1[3]),f)
	var heading := lerp_angle(a[4],b[4],f)
	var pitch := lerp_angle(a[5],b[5],f)
	var bank := lerp_angle(a[6],b[6],f)
	var spin := lerp_angle(a[7],b[7],f)
	var size := lerpf(a[10],b[10],f)
	var basis := _basis(pitch,heading,bank,spin)
	return [_tail(pos,basis,pitch,heading,bank,spin,size),basis.x]

static func _catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, f: float) -> Vector3:
	return p1.cubic_interpolate(p2,p0,p3,f)

static func _basis(pitch: float, heading: float, bank: float, spin: float) -> Basis:
	return Basis.from_euler(Vector3(pitch,heading,-(bank+spin)))

## Where the figure's tail is, posed as ghost_lines.gd draws it (plane_figure.gd
## pose, PlaneGroundScale.grow, the barrel roll's shaft).
static func _tail(pos: Vector3, basis: Basis, pitch: float, heading: float, bank: float, spin: float, size: float) -> Vector3:
	var origin := pos+Vector3.DOWN*0.2
	if spin != 0.0:
		var shaft := PlaneGroundScale.PIVOT*(1.0-size)
		origin += Basis.from_euler(Vector3(pitch,heading,0.0))*(shaft.rotated(Vector3.BACK,-bank)-shaft.rotated(Vector3.BACK,-bank-spin))
	return origin+basis*(PlaneGroundScale.PIVOT*(1.0-size)+TAIL*size)
