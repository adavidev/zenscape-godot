extends RefCounted
## Line guests (ghost lines, scripts/endless/ghost_lines.gd): what of the
## world a ghost line keeps besides its plane, so a chase meets the world the
## line was flown in.
##
## The rule:
## - Things placed by the seed (land, trees, rocks, ruins) need nothing.
## - A thing that moves, or comes and goes on its own clock, joins as a
##   guest: a node in the group GROUP with a `line_guest_name` (its key in
##   the line's file) and these methods:
##     line_record_begin()                  a line starts being taped
##     line_record_step(t, plane_pos)       each frame of it (t: the taping's clock, s)
##     line_record_end(t0) -> Variant       the line kept: what was near the
##                                          plane, with times less `t0` (the
##                                          line's 0); plain JSON-able data,
##                                          or null for nothing
##     line_restore(data, t, path)          each frame the line is out: data
##                                          as kept (null: none in this line),
##                                          t the line's clock (0 while it is
##                                          parked), path its points a second
##                                          apart (PackedVector3Array)
##     line_release()                       the line put away: back to its own
##                                          ways, faded, never popped
##   Saved in the line's JSON under "guests", by name. A line without it
##   (older lines) loads as before, and each guest gets null.
## - A thing not in the contract that should not get in the way holds itself
##   back near `path` in line_restore (and keeps nothing: line_record_end
##   gives null). That is the safe default for the next moving thing.
## The balloons (endless_balloons.gd, "Line guests") are the first guest.
## The light (here, LineLight) is the second: the hour and the weather.

const LaunchArgs = preload("res://scripts/launch_args.gd")

const GROUP := &"line_guests"

var _host: Node
var _own: Array = []
var _taping: Array = []
var light: LineLight

func setup(host: Node, game: Node) -> void:
	_host = host
	light = LineLight.new()
	light.game = game
	light.restoring = not ("--ghost-light=0" in LaunchArgs.user_args())
	_own = [light]

## A guest kept here (not a node in the group), e.g. the line's moves (ghost_score.gd).
func own(guest: Object) -> void:
	_own.append(guest)

## Every guest now: the group's nodes and the ones kept here.
func all() -> Array:
	var out: Array = _own.duplicate()
	if _host != null and _host.is_inside_tree():
		for n in _host.get_tree().get_nodes_in_group(GROUP): out.append(n)
	return out

func begin() -> void:
	_taping = all()
	for g: Object in _taping: g.line_record_begin()

func step(t: float, plane_pos: Vector3) -> void:
	for g: Object in _taping:
		if is_instance_valid(g): g.line_record_step(t,plane_pos)

## {name: data} of the guests with something to keep ({} if none or not taping).
func end(t0: float) -> Dictionary:
	var out := {}
	for g: Object in _taping:
		if not is_instance_valid(g): continue
		var d: Variant = g.line_record_end(t0)
		if d != null: out[str(g.get("line_guest_name"))] = d
	_taping = []
	return out

func cancel() -> void:
	end(0.0)

func restore(guests: Dictionary, t: float, path: PackedVector3Array) -> void:
	for g: Object in all():
		g.line_restore(guests.get(str(g.get("line_guest_name"))),t,path)

func release() -> void:
	for g: Object in all(): g.line_release()

## Each frame (the light eases back after a line).
func tick(delta: float) -> void:
	light.tick(delta)

## The line's points a second apart (rows at `rate` a second).
static func path_of(rows: Array, rate: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var every := maxi(int(rate),1)
	for i in range(0,rows.size(),every):
		var r: PackedFloat32Array = rows[i]
		out.append(Vector3(r[1],r[2],r[3]))
	var l: PackedFloat32Array = rows[-1]
	out.append(Vector3(l[1],l[2],l[3]))
	return out

## The hour and the weather (--ghost-light=0: kept, never put back). Taped
## every EVERY s: [t, sun phase, weather kind, build]. Put back, the day's
## clock is set to the line's (eased over EASE s from where it was, so the
## light sweeps rather than jumps, while the plane is parked) and the
## weather held at the line's; put away, both ease back over EASE s to the
## player's own clock and weather, which ran on meanwhile.
class LineLight:
	extends RefCounted
	const EVERY := 2.0
	const EASE := 2.0
	var line_guest_name := "light"
	var game: Node
	var restoring := true
	var _rows: Array = []
	var _last := -INF
	var _on := false
	var _back := false
	var _ease := 0.0
	var _from_phase := 0.0
	var _from_weather := Vector2.ZERO
	var _own_t := 0.0
	var _w_held := -1
	var _w_saved := {}
	## The light being shown now (phase, weather (kind, build)), for drivers.
	var phase_now := 0.0
	var weather_now := Vector2.ZERO

	func _look() -> Node:
		return game.look if game != null else null

	func _weather() -> RefCounted:
		return game.get("weather") if game != null else null

	func _sky_now() -> Vector2:
		var w := _weather()
		if w == null: return Vector2.ZERO
		return Vector2(float(w.kind),float(w.build()))

	func line_record_begin() -> void:
		_rows = []
		_last = -INF

	func line_record_step(t: float, _p: Vector3) -> void:
		var look := _look()
		if look == null or t-_last < EVERY: return
		_last = t
		var s := _sky_now()
		_rows.append([t,float(look.celestial.phase),s.x,s.y])

	func line_record_end(t0: float) -> Variant:
		if _rows.is_empty(): return null
		var out: Array = []
		for j in _rows.size():
			var r: Array = _rows[j]
			if float(r[0]) < t0 and j+1 < _rows.size() and float(_rows[j+1][0]) <= t0: continue
			out.append([snappedf(float(r[0])-t0,0.01),snappedf(float(r[1]),0.00001),int(r[2]),snappedf(float(r[3]),0.001)])
		_rows = []
		return {"rows":out}

	## [phase, kind, build] at line time `t`.
	func _at(rows: Array, t: float) -> Array:
		var a: Array = rows[0]
		var b: Array = a
		for r: Array in rows:
			if float(r[0]) <= t: a = r
			else:
				b = r
				break
		if float(b[0]) <= float(a[0]): b = a
		var f := clampf((t-float(a[0]))/maxf(float(b[0])-float(a[0]),0.001),0.0,1.0) if b != a else 0.0
		var p := float(a[1])+wrapf(float(b[1])-float(a[1]),-0.5,0.5)*f
		var near: Array = a if f < 0.5 else b
		var build := lerpf(float(a[3]),float(b[3]),f) if int(a[2]) == int(b[2]) else float(near[3])
		return [fposmod(p,1.0),int(near[2]),build]

	func line_restore(data: Variant, t: float, _path: PackedVector3Array) -> void:
		var look := _look()
		if not restoring or look == null or not (data is Dictionary): return
		var rows: Array = data.get("rows",[])
		if rows.is_empty(): return
		if not _on:
			if not _back:
				_own_t = float(look.cycle.t)
				var w := _weather()
				if w != null:
					_w_held = int(w.held)
					_w_saved = {"kind":w.kind,"state":w.state,"build":w._build,"sev":w._kind_severity}
			_on = true
			_back = false
			_ease = 0.0
			_from_phase = float(look.celestial.phase)
			_from_weather = _sky_now()
		var want := _at(rows,t)
		var k := smoothstep(0.0,1.0,_ease/EASE)
		_set_phase(look,float(_from_phase)+wrapf(float(want[0])-_from_phase,-0.5,0.5)*k)
		_set_sky(_blend(_from_weather,Vector2(float(want[1]),float(want[2])),k))

	func line_release() -> void:
		var look := _look()
		if not _on or look == null: return
		_on = false
		_back = true
		_ease = 0.0
		_from_phase = float(look.celestial.phase)
		_from_weather = _sky_now()

	func tick(delta: float) -> void:
		var look := _look()
		if look == null or not (_on or _back): return
		_ease += delta
		if look.cycle.running and not look.cycle.held: _own_t = fposmod(_own_t+delta*look.cycle.speed(),look.cycle.length)
		if not _back: return
		var k := smoothstep(0.0,1.0,_ease/EASE)
		var own_phase: float = look.cycle.phase_at(_own_t/look.cycle.length)
		var own := _own_sky()
		if k >= 1.0:
			_back = false
			look.cycle.t = _own_t
			look.celestial.phase = look.cycle.phase()
			var w := _weather()
			if w != null:
				w.held = _w_held
				if _w_held >= 0:
					w.kind = _w_saved.kind
					w.state = _w_saved.state
					w._build = _w_saved.build
					w._kind_severity = _w_saved.sev
			return
		_set_phase(look,_from_phase+wrapf(own_phase-_from_phase,-0.5,0.5)*k)
		_set_sky(_blend(_from_weather,own,k))

	## The player's own weather now: the cycle's (asked of it), or the flag's held one.
	func _own_sky() -> Vector2:
		var w := _weather()
		if w == null: return Vector2.ZERO
		if _w_held >= 0: return Vector2(float(_w_saved.kind),float(_w_saved.build))
		w.held = -1
		w._cycle()
		return Vector2(float(w.kind),float(w._build))

	func _set_phase(look: Node, p: float) -> void:
		p = fposmod(p,1.0)
		phase_now = p
		look.cycle.set_phase(p)
		look.celestial.phase = p

	## From sky `a` to `b` (kind, build) at `k`: the same kind (or either fair)
	## eased straight; two kinds, the first cleared and the second built.
	static func _blend(a: Vector2, b: Vector2, k: float) -> Vector2:
		var fair := float(Weather.FAIR)
		if a.y <= 0.0 or a.x == fair: return Vector2(b.x,b.y*k) if b.x != fair else Vector2(a.x,0.0)
		if b.y <= 0.0 or b.x == fair or a.x == b.x: return Vector2(a.x if b.x == fair or b.y <= 0.0 else b.x,lerpf(a.y,b.y if a.x == b.x else 0.0,k))
		if k < 0.5: return Vector2(a.x,lerpf(a.y,0.0,k*2.0))
		return Vector2(b.x,lerpf(0.0,b.y,k*2.0-1.0))

	func _set_sky(s: Vector2) -> void:
		weather_now = s
		var w := _weather()
		if w == null: return
		var kind := int(s.x) if s.y > 0.0 else Weather.FAIR
		w.held = kind
		w.kind = kind
		w.state = kind
		w._build = s.y if kind != Weather.FAIR else 0.0
		w._kind_severity = Weather._severity_of(kind)
