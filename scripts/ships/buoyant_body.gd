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
##   waves      the sea is sampled at a coarse grid over the hull (WATER_NX by
##              WATER_NF) and spread to the columns, so the swell lifts the bow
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
const WATER_NX := 3
const WATER_NF := 9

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
var _wsample := PackedVector3Array()   # body-frame sample points
var _wh := PackedFloat32Array()        # their water heights
var _col_w := PackedInt32Array()       # per column: 4 sample indices
var _col_t := PackedVector2Array()     # per column: bilinear weights
var _water_n := 0
var water_every := 1
## With water_budget > 0, only that many of the sea samples are read again
## each step, in turn (the sea's height_at is costly in GDScript: ~0.3 ms a
## call), so the hull's whole grid is fresh every few steps.
var water_budget := 0
var _water_k := 0
var _ground_near := true
var _ground_n := 0
var _reach := 60.0              # half the hull's length, for the bed probe
var _ext_f := Vector3.ZERO
var _ext_t := Vector3.ZERO

## Fills the body from a hull: its columns, a mass that floats it at the design
## waterline, the centre of gravity `kg` m over the waterline (negative under),
## and radii of gyration as shares of beam (roll) and length (pitch, yaw).
func from_hull(hull: RefCounted, kg := 0.4, roll_k := 0.38, pitch_k := 0.26) -> void:
	var cols: Array[Dictionary] = hull.columns()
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
	_reach = hull.length * 0.5
	_water_grid(hull.beam, hull.length + hull.ram + hull.counter, (hull.counter - hull.ram) * 0.5)
	_ground_near = true

func _water_grid(width: float, along: float, mid_z: float) -> void:
	_wsample.clear()
	for j in WATER_NF:
		for i in WATER_NX:
			var x := (float(i) / (WATER_NX - 1) - 0.5) * width
			var z := mid_z + (float(j) / (WATER_NF - 1) - 0.5) * along
			_wsample.append(Vector3(x, 0.0, z))
	_wh.resize(_wsample.size())
	_col_w.clear()
	_col_t.clear()
	for b: Vector3 in col_base:
		var u := clampf((b.x / width + 0.5) * (WATER_NX - 1), 0.0, WATER_NX - 1.001)
		var v := clampf(((b.z - mid_z) / along + 0.5) * (WATER_NF - 1), 0.0, WATER_NF - 1.001)
		var i := int(u)
		var j := int(v)
		_col_w.append_array([j * WATER_NX + i, j * WATER_NX + i + 1, (j + 1) * WATER_NX + i, (j + 1) * WATER_NX + i + 1])
		_col_t.append(Vector2(u - i, v - j))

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
func step(dt: float, water: Callable, ground: Callable = Callable()) -> void:
	var b := basis()
	var bt := b.transposed()
	var o := pos - b * com
	if water_budget > 0 and _water_n > 0:
		for n in mini(water_budget, _wsample.size()):
			var k := _water_k % _wsample.size()
			_water_k += 1
			var wp := o + b * _wsample[k]
			_wh[k] = float(water.call(wp.x, wp.z))
	elif _water_n % maxi(water_every, 1) == 0 or _wh.is_empty():
		for k in _wsample.size():
			var wp := o + b * _wsample[k]
			_wh[k] = float(water.call(wp.x, wp.z))
	_water_n += 1
	var force := Vector3(0.0, -mass * G, 0.0) + _ext_f
	var torque := _ext_t
	_ext_f = Vector3.ZERO
	_ext_t = Vector3.ZERO
	var up := b.y
	var wet := 0.0
	var share := 1.0 / design_volume
	var check_ground := ground.is_valid() and _ground_near
	var on_bed := 0
	for c in col_base.size():
		var bot := o + b * col_base[c]
		var ln := col_len[c]
		var top := bot + up * ln
		var t := _col_t[c]
		var k := c * 4
		var h := lerpf(lerpf(_wh[_col_w[k]], _wh[_col_w[k + 1]], t.x), lerpf(_wh[_col_w[k + 2]], _wh[_col_w[k + 3]], t.x), t.y)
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
				var a := col_area[c]
				var vp := vel + ang.cross(bot - pos)
				var n := maxf(ground_k * pen * a - ground_c * a * vp.y, 0.0)
				var vh := Vector3(vp.x, 0.0, vp.z)
				var fr := Vector3.ZERO
				if vh.length() > 1e-4:
					fr = -vh.normalized() * minf(ground_mu * n, vh.length() * ground_c * a)
				var fg := Vector3(0.0, n, 0.0) + fr
				force += fg
				torque += (bot - pos).cross(fg)
		if frac <= 0.0: continue
		var wlen := ln * frac
		var vol := col_area[c] * wlen
		wet += vol
		var fb := Vector3(0.0, RHO * G * vol * (1.0 - flood[c]), 0.0)
		var r := cen - pos
		var vb := bt * (vel + ang.cross(r))
		var area := col_area[c]
		var side := col_side[c] * wlen
		var d := Vector3(
			-(0.5 * RHO * sway_quad * side * absf(vb.x) + sway_lin * side) * vb.x,
			-(0.5 * RHO * heave_quad * area * frac * absf(vb.y) + heave_lin * area * frac) * vb.y,
			-(surge_quad * absf(vb.z) + surge_lin) * vb.z * vol * share)
		var fw := fb + b * d
		force += fw
		torque += r.cross(fw)
	wet_volume = wet
	grounded = float(on_bed) / maxf(col_base.size(), 1.0)
	# Is the bed close enough to need the per-column check? (every 20 steps)
	if ground.is_valid():
		_ground_n += 1
		if _ground_n % 20 == 1:
			var deep := INF
			for zf: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
				var p := o + b * Vector3(0.0, 0.0, zf * 2.0 * _reach)
				deep = minf(deep, p.y - float(ground.call(p.x, p.z)))
			_ground_near = deep < 25.0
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
