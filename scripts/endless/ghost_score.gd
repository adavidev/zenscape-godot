extends RefCounted
## Ghost lines' percent match (scripts/endless/ghost_lines.gd): how well a
## chase flew the line, one number 0-100 at its end. Forgiving on purpose:
## a faithful hand-flown repeat with normal wobble lands about 85-95.
##
## Three parts:
## - Tracing (W_TRACE): the share of the line the plane flew near the line's
##   own path, not only the ghost. Each frame: the nearest point of the line
##   from TRACE_BEHIND s before the line's clock to TRACE_AHEAD s after it,
##   its distance (full credit within TRACE_FULL m, eased to none at
##   TRACE_ZERO m) and its line time, the plane's own place along the line.
##   Each stretch of line the plane moves on along is credited at that
##   frame's distance, so trailing the ghost a few seconds (as after a pass
##   start) costs nothing.
## - Moves (W_MOVES): the moves the recording made (Watch: every move the
##   near misses' chain scores, game._events "near", by its kind; and a
##   "skim" for each SKIM_HOLD s held low and fast, then each SKIM_EVERY s on)
##   are kept with the line as the "moves" guest (MovesGuest, line_guests.gd).
##   Each is credited when the chase makes a move within MOVE_TIME s of it
##   along the line (by the plane's place on the line) and within MOVE_OFF m
##   of the line: in full for the same kind, MOVE_OTHER for another kind.
##   Extra moves cost nothing. MOVES_FULL of the credit counts as all of it.
## - Clean (W_CLEAN): HIT_COST off for each knock or scrape (a crash: all of
##   it) the recording didn't have within HIT_TIME s of it along the line;
##   scaled by the share of the line flown.
## A line with no moves kept (older lines, or a line with none) scores on
## tracing and clean only, weighed up to 100.
##
## Only the recorded line counts: `step` takes the line's clock and adds up
## only while it is within [begin, end] (`start`). Leaving early scores the
## part flown out of the whole line.

const TRACE_FULL := 8.0
const TRACE_ZERO := 35.0
const TRACE_BEHIND := 6.0
const TRACE_AHEAD := 3.0
const MOVE_TIME := 2.5
const MOVE_OFF := 25.0
const MOVE_OTHER := 0.6
## The share of the line's move credit that counts as all of it (not every move is caught again).
const MOVES_FULL := 0.9
const HIT_TIME := 2.0
const HIT_COST := 0.5
const W_TRACE := 0.5
const W_MOVES := 0.4
const W_CLEAN := 0.1
## The moves a line must keep for them to carry their whole weight.
const MOVES_MANY := 4.0
## Hits closer together than this (s) count once.
const HIT_GAP := 0.75
const SKIM_HOLD := 1.0
const SKIM_EVERY := 4.0

## This frame's moves and hits, from the game's frame events (read after the
## game's tick has filled them; ghost_lines steps after it).
class Watch:
	extends RefCounted
	var _skim := 0.0
	var _skim_next := SKIM_HOLD
	var _last_hit := -INF
	var _clock := 0.0

	## {moves: [kind...], hit: "" or what}
	func step(delta: float, game: Node) -> Dictionary:
		_clock += delta
		var out := {"moves":[],"hit":""}
		var events: Variant = game.get("_events")
		var ev: Dictionary = events if events is Dictionary else {}
		if ev.get("near") is Dictionary: (out.moves as Array).append(str(ev.near.get("kind","move")))
		var near: Variant = game.get("near")
		var skimming: bool = near != null and bool(near.get("skimming"))
		if skimming:
			_skim += delta
			if _skim >= _skim_next:
				(out.moves as Array).append("skim")
				_skim_next += SKIM_EVERY
		else:
			_skim = 0.0
			_skim_next = SKIM_HOLD
		var hit := ""
		if ev.has("crash"): hit = "crash"
		elif ev.has("knock"): hit = "knock"
		elif ev.has("scrape"): hit = "scrape"
		if hit != "":
			if _clock-_last_hit >= HIT_GAP or hit == "crash": out.hit = hit
			_last_hit = _clock
		return out

## The recorder's side: a line guest ("moves") that keeps the line's moves
## and hits, [t, kind, x, y, z] each, t on the line's clock.
class MovesGuest:
	extends RefCounted
	var line_guest_name := "moves"
	var game: Node
	var _watch: Watch
	var _moves: Array = []
	var _hits: Array = []
	var _last_t := 0.0

	func _init(g: Node) -> void:
		game = g

	func line_record_begin() -> void:
		_watch = Watch.new()
		_moves = []
		_hits = []
		_last_t = -1.0

	func line_record_step(t: float, p: Vector3) -> void:
		if _watch == null or game == null: return
		var delta := t-_last_t if _last_t >= 0.0 else 0.0
		_last_t = t
		var w := _watch.step(delta,game)
		for k: String in w.moves: _moves.append([t,k,p.x,p.y,p.z])
		if str(w.hit) != "": _hits.append([t,str(w.hit),p.x,p.y,p.z])

	func line_record_end(t0: float) -> Variant:
		if _watch == null: return null
		var out := {"moves":_less(_moves,t0),"hits":_less(_hits,t0)}
		_watch = null
		return out

	static func _less(list: Array, t0: float) -> Array:
		var out: Array = []
		for e: Array in list:
			if float(e[0]) < t0: continue
			out.append([snappedf(float(e[0])-t0,0.01),e[1],snappedf(float(e[2]),0.1),snappedf(float(e[3]),0.1),snappedf(float(e[4]),0.1)])
		return out

	func line_restore(_data: Variant, _t: float, _path: PackedVector3Array) -> void:
		pass

	func line_release() -> void:
		pass

# --- The chase's score --------------------------------------------------------------

var rows: Array = []
var begin_t := 0.0
var end_t := 0.0
## The line's moves within [begin, end]: [t, kind, Vector3]; and the best credit each has.
var moves: Array = []
var credit: PackedFloat32Array = PackedFloat32Array()
var hits: Array = []
## Whether the line kept moves at all (older lines didn't).
var has_moves := false
## Credit-seconds traced, and how far along the line the plane has come (line time; -1 before).
var traced := 0.0
var progress := -1.0
var faults := 0.0
var hit_count := 0
var done := false
var _watch := Watch.new()
## The last frame's distance to the line (m), and the line time of its
## nearest point there (where on the line the plane is: moves and hits are
## matched by it, so trailing the ghost a few seconds still matches).
var off := 0.0
var near_t := 0.0

## A chase of the line (`rows` as ghost_lines keeps them, `kept` its "moves"
## guest or null) begins: scored over the line's clock from `begin` to `end`.
func start(line_rows: Array, kept: Variant, begin: float, end: float) -> void:
	rows = line_rows
	begin_t = begin
	end_t = maxf(end,begin+0.1)
	var data: Dictionary = kept if kept is Dictionary else {}
	for e: Array in data.get("moves",[]):
		var t := float(e[0])
		if t < begin_t-MOVE_TIME*0.5 or t > end_t: continue
		moves.append([t,str(e[1]),Vector3(float(e[2]),float(e[3]),float(e[4]))])
	for e: Array in data.get("hits",[]):
		hits.append([float(e[0]),str(e[1]),Vector3(float(e[2]),float(e[3]),float(e[4]))])
	credit.resize(moves.size())
	credit.fill(0.0)
	has_moves = not moves.is_empty()

## A frame of the chase: `clock` the line's clock, `me` the plane. Counted
## only while the clock is within [begin, end]. Tracing goes by the plane's
## own way along the line (the line time of its nearest point, never back),
## so trailing the ghost costs nothing and coming in behind the start
## neither scores nor costs until the plane is on the line.
func step(delta: float, clock: float, me: Vector3, game: Node) -> void:
	var w := _watch.step(delta,game)
	if clock < begin_t or clock > end_t+0.25 or done: return
	off = distance(clock,me)
	var at := clampf(near_t,begin_t,end_t)
	if progress < 0.0: progress = begin_t
	if at > progress:
		traced += (at-progress)*_credit(off)
		progress = at
	for k: String in w.moves: _move(k,near_t,off)
	if str(w.hit) != "": _hit(str(w.hit),near_t)

## The chase ended: `matched` (with the ghost at its end), the stretch the
## plane has still to fly to the end is scored as it flies now, and the
## line's moves on it are left out (it would make them a moment later).
func finish(matched: bool) -> void:
	if done: return
	done = true
	if progress < 0.0: progress = begin_t
	if not matched: return
	traced += maxf(end_t-progress,0.0)*_credit(off)
	var keep_m: Array = []
	var keep_c := PackedFloat32Array()
	for i in moves.size():
		if float(moves[i][0]) > progress+0.5 and credit[i] <= 0.0: continue
		keep_m.append(moves[i])
		keep_c.append(credit[i])
	moves = keep_m
	credit = keep_c
	has_moves = not moves.is_empty()
	progress = end_t

static func _credit(d: float) -> float:
	if d <= TRACE_FULL: return 1.0
	return 1.0-smoothstep(TRACE_FULL,TRACE_ZERO,d)

## The distance (m) from `p` to the line's path between `clock`-TRACE_BEHIND
## and `clock`+TRACE_AHEAD; `near_t` gets the line time of that nearest point.
func distance(clock: float, p: Vector3) -> float:
	var i0 := _index(clock-TRACE_BEHIND)
	var i1 := mini(_index(clock+TRACE_AHEAD)+1,rows.size()-1)
	var best := INF
	var a := _pos(i0)
	near_t = float((rows[i0] as PackedFloat32Array)[0])
	for i in range(i0+1,i1+1):
		var b := _pos(i)
		var ab := b-a
		var f := clampf((p-a).dot(ab)/maxf(ab.length_squared(),0.0001),0.0,1.0)
		var d := p.distance_to(a+ab*f)
		if d < best:
			best = d
			near_t = lerpf(float((rows[i-1] as PackedFloat32Array)[0]),float((rows[i] as PackedFloat32Array)[0]),f)
		a = b
	if i1 <= i0: best = p.distance_to(a)
	return best

func _pos(i: int) -> Vector3:
	var r := rows[i] as PackedFloat32Array
	return Vector3(r[1],r[2],r[3])

func _index(t: float) -> int:
	var lo := 0
	var hi := rows.size()-1
	if t <= float((rows[0] as PackedFloat32Array)[0]): return 0
	if t >= float((rows[hi] as PackedFloat32Array)[0]): return hi
	while hi-lo > 1:
		var mid := (lo+hi)/2
		if float((rows[mid] as PackedFloat32Array)[0]) <= t: lo = mid
		else: hi = mid
	return lo

## A move made at line time `at` (the plane's place along the line), `off`
## m from it: it credits the line's move it raises most (the same kind in
## full, another MOVE_OTHER). (The kept places are for looking at; the line
## time and the distance off the line stand for them.)
func _move(kind: String, at: float, off_line: float) -> void:
	if off_line > MOVE_OFF: return
	var best := -1
	var gain := 0.0
	for i in moves.size():
		var m: Array = moves[i]
		if absf(float(m[0])-at) > MOVE_TIME: continue
		var c := 1.0 if str(m[1]) == kind else MOVE_OTHER
		if c-credit[i] > gain+0.0001:
			gain = c-credit[i]
			best = i
	if best >= 0: credit[best] = credit[best]+gain

## A hit at line time `at`: free when the recording hit something there too.
func _hit(what: String, at: float) -> void:
	for h: Array in hits:
		if absf(float(h[0])-at) <= HIT_TIME: return
	hit_count += 1
	faults += 1.0 if what == "crash" else HIT_COST

# --- The result ---------------------------------------------------------------------

func length() -> float:
	return end_t-begin_t

## The share of the line flown (0..1).
func flown() -> float:
	return clampf((progress-begin_t)/length(),0.0,1.0) if progress >= 0.0 else 0.0

func trace() -> float:
	return clampf(traced/length(),0.0,1.0)

func moves_part() -> float:
	if moves.is_empty(): return 0.0
	var s := 0.0
	for c in credit: s += c
	return minf(s/moves.size()/MOVES_FULL,1.0)

## How many of the line's moves were matched at all.
func moves_got() -> int:
	var n := 0
	for c in credit: if c > 0.0: n += 1
	return n

func clean() -> float:
	return clampf(1.0-faults,0.0,1.0)*flown()

## 0..1.
func score() -> float:
	# A line with few moves leans less on them (one move is not 40% of a line):
	# the moves' weight grows to W_MOVES at MOVES_MANY kept, the rest shared out.
	var wm := W_MOVES*minf(1.0,float(moves.size())/MOVES_MANY) if has_moves else 0.0
	return (W_TRACE*trace()+wm*moves_part()+W_CLEAN*clean())/(W_TRACE+wm+W_CLEAN)

func percent() -> int:
	return clampi(roundi(score()*100.0),0,100)

## The small line under the percent: "trace 91 · moves 4/5 · clean".
func parts_text() -> String:
	var s := "trace %d" % roundi(trace()*100.0)
	if has_moves: s += "  ·  moves %d/%d" % [moves_got(),moves.size()]
	if hit_count == 0: s += "  ·  clean"
	else: s += "  ·  %d hit%s" % [hit_count,"" if hit_count == 1 else "s"]
	return s

## The short word under a line flown to its end.
static func word_for(pct: int) -> String:
	if pct >= 95: return "SPOT ON"
	if pct >= 85: return "MATCHED"
	if pct >= 70: return "CLOSE"
	return "LOOSE"

func summary() -> Dictionary:
	var each: Array = []
	for i in moves.size(): each.append("%s@%.1f:%.2f" % [moves[i][1],moves[i][0],credit[i]])
	return {"each":each,"percent":percent(),"trace":snappedf(trace(),0.001),"moves":snappedf(moves_part(),0.001),"moves_got":moves_got(),
		"moves_of":moves.size(),"clean":snappedf(clean(),0.001),"hits":hit_count,"covered":snappedf(flown(),0.001),"has_moves":has_moves}
