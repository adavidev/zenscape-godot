extends RefCounted
## A rigid body that floats by Archimedes, for anything in the water: ships,
## boats, wrecks, crates. Six degrees of freedom (heave, sway, surge, roll,
## pitch, yaw) integrated from real forces, no canned bobbing:
##
##   buoyancy   the hull is a set of vertical columns (HullForm.columns). Each
##              is cut by the sea surface under it, and the water it displaces
##              pushes up at the middle of its wet part (rho g V). Columns
##              spread across the beam and along the length give the righting
##              moment in roll and pitch on their own, so stability, list and
##              trim come out of the shape and the centre of gravity.
##   waves      the sea is read at three points (bow, stern, the beam), each
##              kept with its rate of rise so it runs on between reads, and
##              fitted to a plane the columns are cut by (the swell is far
##              longer than a hull's beam), so the swell lifts the bow
##              before the stern and rolls her as it passes.
##   drag       on each wet column, in the hull's frame: quadratic plus linear
##              in heave (bilge keels and radiation damping), quadratic in sway
##              on its side area (the hull's grip on the water when turning), and
##              the hull's resistance ahead spread by displaced volume.
##   ground     column bottoms that go under the sea bed get a spring, a damper
##              and friction, so a ship that steers onto a shoal runs aground.
##   flooding   `flood[i]` (0..1) takes buoyancy off column i: the hook for
##              damage, a list, and sinking later.
##
## Frame: as HullForm (origin on the design waterline amidships, -z ahead). The
## state is the centre of mass `pos`, its velocity `vel`, the orientation `rot`
## and angular velocity `ang`, all in the world. Units are SI (kg, m, s, N).
##
## The sea is a Callable (x, z) -> world height of the surface; the ground a
## Callable (x, z) -> world height of the bed (or null for none).

const RHO := 1025.0
const G := 9.81

var mass := 1.0
## Principal moments of inertia in the body frame (pitch about x, yaw about y,
## roll about z, since the keel runs along z), kg m^2.
var inertia := Vector3.ONE
## Centre of mass in the body frame.
var com := Vector3.ZERO
## Added mass in heave (share of mass): water that moves with the hull.
var heave_added := 0.5

var pos := Vector3.ZERO
var rot := Quaternion.IDENTITY
var vel := Vector3.ZERO
var ang := Vector3.ZERO

## Columns (body frame).
var col_base := PackedVector3Array()
var col_len := PackedFloat32Array()
var col_area := PackedFloat32Array()
var col_side := PackedFloat32Array()   # side area per metre wet (m), for sway
var flood := PackedFloat32Array()
var design_volume := 1.0

## Drag knobs.
var heave_lin := 2500.0        # N s/m per m^2 of column plan area
var heave_quad := 0.6          # Cd on plan area
var sway_quad := 1.1           # Cd on side area
var sway_lin := 4000.0         # N s/m per m^2 of side area
var surge_quad := 8000.0       # whole-hull resistance ahead, N/(m/s)^2
var surge_lin := 2.0e4         # N s/m, so she comes to rest
var yaw_lin := 0.0             # extra yaw damping N m s

## Ground contact.
var ground_k := 7.0e5          # N/m per m^2 of column
var ground_c := 1.2e5
var ground_mu := 0.45
var grounded := 0.0            # share of columns on the bed last step

## Last step's numbers, for the HUD and tests.
var wet_volume := 0.0
## The sea's samples: body-frame points, and per sample its height, rate of
## rise (m/s), world x/z and the clock when last read. `auto_sample` reads all
## of them every step (tests); a navy turns it off and reads a few of the
## whole fleet's each frame (`refresh`), since the sea's height_at costs
## ~0.3 ms a call in GDScript.
var _sp := PackedVector3Array()
var _sv := PackedFloat32Array()
var _sr := PackedFloat32Array()
var _sxz := PackedVector2Array()
var _st := PackedFloat32Array()
var auto_sample := true
var clock := 0.0
var _ground_near := true
var _ground_n := 0
var _reach := 60.0
var _probe_depth := 25.0              # half the hull's length, for the bed probe
var _ext_f := Vector3.ZERO
var _ext_t := Vector3.ZERO

## Fills the body from a hull: its columns, a mass that floats it at the design
## waterline, the centre of gravity `kg` m over the waterline (negative under),
## and radii of gyration as shares of beam (roll) and length (pitch, yaw).
func from_hull(hull: RefCounted, kg := 0.4, roll_k := 0.38, pitch_k := 0.26) -> void:
	# Few columns: each costs a little GDScript every step, and a fleet steps
	# dozens of hulls. Big hulls get more across and along than boats.
	var big: bool = hull.length > 45.0
	var cols: Array[Dictionary] = hull.columns(hull.beam / (6.0 if big else 4.0), (hull.length + hull.ram + hull.counter + hull.bow_rake) / (16.0 if big else 10.0), maxf(hull.draught / 32.0, 0.04))
	col_base.clear(); col_len.clear(); col_area.clear(); col_side.clear(); flood.clear()
	var across := {}
	for c: Dictionary in cols:
		var key := snappedf((c.base as Vector3).z, 0.01)
		across[key] = int(across.get(key, 0)) + 1
	for c: Dictionary in cols:
		col_base.append(c.base)
		col_len.append(float(c.len))
		col_area.append(float(c.area))
		col_side.append(float(c.df) / float(across[snappedf((c.base as Vector3).z, 0.01)]))
		flood.append(0.0)
	design_volume = hull.volume_below(cols, 0.0)
	mass = RHO * design_volume
	# The centre of buoyancy's fore and aft place, so she floats level.
	var m := Vector3.ZERO
	for c: Dictionary in cols:
		var b: Vector3 = c.base
		var wet := clampf(-b.y, 0.0, float(c.len))
		m += Vector3(0.0, 0.0, b.z) * float(c.area) * wet
	com = Vector3(0.0, kg, m.z / design_volume)
	var bk: float = hull.beam * roll_k
	var lk: float = hull.length * pitch_k
	inertia = Vector3(mass * lk * lk * 1.4, mass * lk * lk, mass * bk * bk * 1.2)
	# Resistance ahead by wetted surface (a 0.0046 coefficient: the
	# battleship's 8000 N/(m/s)^2), and a slow creep to rest by mass.
	surge_quad = 0.5 * RHO * 0.0046 * hull.length * (hull.beam + 2.0 * hull.draught) * 0.75
	surge_lin = mass * 0.0015
	_probe_depth = hull.draught * 3.0 + 5.0
	_reach = hull.length * 0.5
	_water_points(hull.length + hull.ram + hull.counter, (hull.counter - hull.ram) * 0.5, hull.beam)
	_ground_near = true

func _water_points(along: float, mid_z: float, width: float) -> void:
	# Bow, stern, amidships and out on the beam: a curve along her (the swell
	# can be shorter than a big hull) and a slope across.
	# On a boat the points stand off her a little (9 m along, 6 m across), so
	# a read a moment old can't make a steep slope out of a short baseline.
	var a := maxf(along * 0.42, 9.0)
	_sp = PackedVector3Array([Vector3(0.0, 0.0, mid_z - a), Vector3(0.0, 0.0, mid_z + a), Vector3(0.0, 0.0, mid_z), Vector3(maxf(width * 0.45, 6.0), 0.0, mid_z)])
	_sv.resize(4); _sr.resize(4); _sxz.resize(4); _st.resize(4)
	_sv.fill(0.0); _sr.fill(0.0)
	_st.fill(-1.0)
	_cw.clear()
	var z0 := _sp[0].z
	var z1 := _sp[1].z
	var zm := _sp[2].z
	for b: Vector3 in col_base:
		var z := b.z
		_cw.append(Vector4((z - zm) * (z - z1) / ((z0 - zm) * (z0 - z1)), (z - z0) * (z - zm) / ((z1 - z0) * (z1 - zm)),
			(z - z0) * (z - z1) / ((zm - z0) * (zm - z1)), b.x / _sp[3].x))

func sample_count() -> int:
	return _sp.size()

## Reads the sea again at sample k (its height and how fast it is rising).
func refresh(k: int, water: Callable) -> void:
	var wp := transform() * _sp[k]
	var h := float(water.call(wp.x, wp.z))
	if _st[k] >= 0.0 and clock - _st[k] > 1e-3:
		_sr[k] = clampf((h - _sv[k]) / (clock - _st[k]), -1.5, 1.5)
	_sv[k] = h
	_sxz[k] = Vector2(wp.x, wp.z)
	_st[k] = clock

## How long ago sample k was read (s); INF if never.
func sample_age(k: int) -> float:
	return INF if _st[k] < 0.0 else clock - _st[k]

## The sea's height at body-frame (x, z) as her samples have it now.
func surface_body(x: float, z: float) -> float:
	var z0 := _sp[0].z
	var z1 := _sp[1].z
	var zm := _sp[2].z
	var l0 := (z - zm) * (z - z1) / ((z0 - zm) * (z0 - z1))
	var l1 := (z - z0) * (z - zm) / ((z1 - z0) * (z1 - zm))
	var lm := (z - z0) * (z - z1) / ((zm - z0) * (zm - z1))
	return _h[0] * l0 + _h[1] * l1 + _h[2] * lm + (_h[3] - _h[2]) / _sp[3].x * x

## The sea's height under world (x, z) as her samples have it (no sea read).
func surface_at(x: float, z: float) -> float:
	var p := transform().affine_inverse() * Vector3(x, 0.0, z)
	return surface_body(p.x, p.z)

var _h := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
## Per column, its weights on the four samples (bow, stern, mid; beam slope).
var _cw := PackedVector4Array()
func _fit_plane() -> void:
	for k in 4: _h[k] = _sv[k] + _sr[k] * clampf(clock - _st[k], 0.0, 0.6)

func basis() -> Basis:
	return Basis(rot)

## The body frame's origin (waterline amidships) in the world.
func origin() -> Vector3:
	return pos - basis() * com

func transform() -> Transform3D:
	var b := basis()
	return Transform3D(b, pos - b * com)

## Places the body with its origin at `at`, heading `yaw` (0 = bow to -z).
func place(at: Vector3, yaw: float) -> void:
	rot = Quaternion(Vector3.UP, yaw)
	pos = at + basis() * com
	vel = Vector3.ZERO
	ang = Vector3.ZERO

func to_world(p: Vector3) -> Vector3:
	return pos + basis() * (p - com)

func point_velocity(world_p: Vector3) -> Vector3:
	return vel + ang.cross(world_p - pos)

## Speed through the water ahead (m/s, body -z), and sideways (+x).
func speed_ahead() -> float:
	return -(basis().z.dot(vel))

func speed_across() -> float:
	return basis().x.dot(vel)

func yaw() -> float:
	var f := -basis().z
	return atan2(-f.x, -f.z)

## Heel (rad, + to starboard) and trim (rad, + bow up).
func heel() -> float:
	var b := basis()
	return asin(clampf(-b.x.y, -1.0, 1.0))

func trim() -> float:
	return asin(clampf(-basis().z.y, -1.0, 1.0))

## A force (N) through a world point for the next step (thrust, rudder, a hit).
func add_force_at(f: Vector3, world_p: Vector3) -> void:
	_ext_f += f
	_ext_t += (world_p - pos).cross(f)

## A blow (N s) through a world point, now (a shell, a collision).
func apply_impulse(j: Vector3, world_p: Vector3) -> void:
	vel += j / mass
	ang += _inv_inertia_world((world_p - pos).cross(j))

func _inertia_world(v: Vector3) -> Vector3:
	var b := basis()
	var l := b.transposed() * v
	return b * (l * inertia)

func _inv_inertia_world(v: Vector3) -> Vector3:
	var b := basis()
	var l := b.transposed() * v
	return b * (l / inertia)

## One step of dt seconds against the sea `water` and bed `ground`.
var _touch := PackedVector4Array()
var _touch_a := PackedFloat32Array()

## The bed's push on the columns touching it ([force, torque]): a stiff
## spring and damper, held to what stops each contact's sinking (and its
## sliding) within the step, shared among the contacts. Left as a bare
## spring, a light hull stepped long (far off, every 4th step) touching
## bottom was flung up the shore and over.
func _bed_forces(dt: float, count: int) -> Array:
	var f := Vector3.ZERO
	var tq := Vector3.ZERO
	for i in _touch.size():
		var q := _touch[i]
		var bot := Vector3(q.x, q.y, q.z)
		var pen := q.w
		var a := _touch_a[i]
		var r := bot - pos
		var vp := vel + ang.cross(r)
		# Her mass as felt at this contact, for a push straight up.
		var rn := r.cross(Vector3.UP)
		var m_eff := 1.0 / (1.0 / mass + rn.dot(_inv_inertia_world(rn)))
		var share := m_eff / float(count)
		var n := maxf(ground_k * pen * a - ground_c * a * vp.y, 0.0)
		n = minf(n, maxf(share * (pen * 0.25 / dt - vp.y) / dt, 0.0))
		var vh := Vector3(vp.x, 0.0, vp.z)
		var fr := Vector3.ZERO
		var sp := vh.length()
		if sp > 1e-4:
			fr = -vh / sp * minf(minf(ground_mu * n, sp * ground_c * a), share * sp / dt * 0.5)
		var fg := Vector3(0.0, n, 0.0) + fr
		f += fg
		tq += r.cross(fg)
	return [f, tq]

func step(dt: float, water: Callable, ground: Callable = Callable()) -> void:
	var b := basis()
	var o := pos - b * com
	var ax := Vector3(b.x.x, 0.0, b.x.z).normalized()     # her beam and keel, level
	var az := Vector3(b.z.x, 0.0, b.z.z).normalized()
	clock += dt
	for k in 4:
		if auto_sample or _st[k] < 0.0: refresh(k, water)
	_fit_plane()
	var force := Vector3(0.0, -mass * G, 0.0) + _ext_f
	var torque := _ext_t
	_ext_f = Vector3.ZERO
	_ext_t = Vector3.ZERO
	var up := b.y
	var wet := 0.0
	var share := 1.0 / design_volume
	var check_ground := ground.is_valid() and _ground_near
	var on_bed := 0
	_touch.clear()
	_touch_a.clear()
	for c in col_base.size():
		var bot := o + b * col_base[c]
		var ln := col_len[c]
		var top := bot + up * ln
		var h := _h[0] * _cw[c].x + _h[1] * _cw[c].y + _h[2] * _cw[c].z + (_h[3] - _h[2]) * _cw[c].w
		var frac := 0.0
		var cen := bot
		if top.y >= bot.y:
			frac = clampf((h - bot.y) / maxf(top.y - bot.y, 1e-3), 0.0, 1.0)
			cen = bot.lerp(top, frac * 0.5)
		else:
			frac = clampf((h - top.y) / maxf(bot.y - top.y, 1e-3), 0.0, 1.0)
			cen = top.lerp(bot, frac * 0.5)
		if check_ground:
			var gy := float(ground.call(bot.x, bot.z))
			var pen := gy - bot.y
			if pen > 0.0:
				on_bed += 1
				_touch.append(Vector4(bot.x, bot.y, bot.z, pen))
				_touch_a.append(col_area[c])
		if frac <= 0.0: continue
		var wlen := ln * frac
		var vol := col_area[c] * wlen
		wet += vol
		var fb := Vector3(0.0, RHO * G * vol * (1.0 - flood[c]), 0.0)
		var r := cen - pos
		# Drag on her motion through the water. Heave drag is on her motion
		# up and down against the sea's own rise and fall, and acts straight
		# up or down; sway and surge drag are on her motion across the water,
		# along her level beam and keel. (Taken in her tilted frame, a hull
		# riding a swell had her heaving leak into sideways pushes that did
		# not average out, and drove her along the swell at several knots,
		# anchor and all.)
		var rise := _sr[0] * _cw[c].x + _sr[1] * _cw[c].y + _sr[2] * _cw[c].z + (_sr[3] - _sr[2]) * _cw[c].w
		var vr := vel + ang.cross(r)
		var area := col_area[c]
		var side := col_side[c] * wlen
		var wz := vr.y - rise
		var vx := vr.dot(ax)
		var vz := vr.dot(az)
		var fw := fb + Vector3(0.0, -(0.5 * RHO * heave_quad * area * frac * absf(wz) + heave_lin * area * frac) * wz, 0.0) \
			+ ax * -(0.5 * RHO * sway_quad * side * absf(vx) + sway_lin * side) * vx \
			+ az * -(surge_quad * absf(vz) + surge_lin) * vz * vol * share
		force += fw
		torque += r.cross(fw)
	wet_volume = wet
	if on_bed > 0:
		var gf := _bed_forces(dt, on_bed)
		force += gf[0]
		torque += gf[1]
	grounded = float(on_bed) / maxf(col_base.size(), 1.0)
	# Is the bed close enough to need the per-column check? (every 20 steps)
	if ground.is_valid():
		_ground_n += 1
		if _ground_n % 20 == 1:
			var deep := INF
			for zf: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
				var p := o + b * Vector3(0.0, 0.0, zf * 2.0 * _reach)
				deep = minf(deep, p.y - float(ground.call(p.x, p.z)))
			_ground_near = deep < _probe_depth
	torque -= yaw_lin * up * ang.dot(up)
	# Semi-implicit Euler; heave carries the water that moves with her.
	var acc := force / mass
	acc.y /= 1.0 + heave_added
	vel += acc * dt
	pos += vel * dt
	var iw := _inertia_world(ang)
	ang += _inv_inertia_world(torque - ang.cross(iw)) * dt
	var a := ang.length()
	if a > 1e-7:
		rot = (Quaternion(ang / a, a * dt) * rot).normalized()
