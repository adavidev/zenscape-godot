extends Node3D
## Ghost lines (on by default, --ghost-lines=0 turns them off): chase a recorded line and
## score a percent match, offline. A test of whether chasing a line is fun.
##
## - Setting a line. `fly_keep_line` (Y, the pad's d-pad up) starts a line
##   where the plane is, in the air or on the ground; from then the flight is
##   taped (RATE rows a second: position, heading, pitch, bank, spin, speed,
##   engine and the figure's drawn size). Parking (stood still on the ground
##   after flying) ends it and keeps it; so do the button again and MOST s in
##   the air. A kept line is
##   saved under the ghost dir (user://ghost_lines/, `--ghost-dir=`) with the
##   world's id, its map version (MAPS) and the land's height under the line
##   every PROBE_EVERY rows: a line is only flown again on the world and map it
##   was flown on, and only while the land under it is still that land. It
##   waits at its start at once and stays the one parked for the session.
## - The ghost. One line at a time is parked at its start (picked at random
##   among the world's lines, the samples in SAMPLES too; `--ghost-line=ID`
##   pins one), a pale plane with its owner's name over it, built within REACH
##   of the eye like a placed site. No collision. It waits on the ground
##   wherever it can: a line taped in the air gets a run-in searched when it
##   parks (ghost_runin.gd, spread over frames) and stands at the start of
##   its strip; with no strip it waits hung in the air at its start.
## - The start. On the ground: a soft ring of OFFER_R round it (ghost_ring.gd);
##   land and stop inside and its window slides in on the right
##   (ghost_offer_window.gd, the landing slip held back): Enter (the pad's A) moves you beside it, wingtip
##   to wingtip, and both take off when you throttle up ("Land beside it"
##   below). Hung in the air: a pass by it (within PASS_UP above or below it:
##   within APPROACH m and flying straight at it, or within PASS_R across
##   whatever the way) starts it, and it flies the line at its taped pace.
##   Chosen on the Lines page: the player is parked beside it and both take
##   off together ("Start beside it" below, ghost_runin.gd).
## - Stay close. The plane is "with" the ghost while it is within NEAR m of
##   where the ghost is, was up to BEHIND s ago, or will be up to AHEAD s on
##   (so trailing it on its line, or a little ahead of it on its line, both
##   count). Out of that for GRACE s running and the ghost peels away: LOST
##   IT. Nothing counts until SETTLE s after the ghost's wheels leave.
## - The percent match (ghost_score.gd): tracing the line, its moves made
##   again (kept with the line as the "moves" guest), clean; scored over the
##   recorded line only and out of the whole line (so losing it early scores
##   low). The best per line is kept in the ghost dir's scores.json. (An old
##   letters.json is left alone and not read.)
## - On the line (`on_line`, 0..1): while chasing, how near the plane is to
##   the line by the score's own trace distance (ghost_score.gd `_credit`),
##   times how nearly it flies the line's way (ON_ALIGN), eased over ON_EASE
##   s. The trail lights up with it (ghost_trail.gd); `--ghost-glow` adds a
##   soft glow round the player's plane that swells with it (ghost_glow.gd).
## The HUD (ghost_lines_hud.gd) shows the result in a small tilted tag by the
## plane, and while out of touch only a short draining bar.
## - Guests (line_guests.gd): what moves in the world (the balloons) and the
##   light (hour, weather; --ghost-light=0 not put back) are taped with the
##   line under "guests" and put back while it is out: from when the plane
##   comes within GUEST_NEAR of its start (or it is chosen) through the chase.

const PlaneFigure = preload("res://scripts/plane_figure.gd")
const PlaneGroundScale = preload("res://scripts/plane_ground_scale.gd")
const LaunchArgs = preload("res://scripts/launch_args.gd")
const Hud = preload("res://scripts/endless/ghost_lines_hud.gd")
const Ring = preload("res://scripts/endless/ghost_ring.gd")
const OfferWindow = preload("res://scripts/endless/ghost_offer_window.gd")
const Trail = preload("res://scripts/endless/ghost_trail.gd")
const LineGuests = preload("res://scripts/endless/line_guests.gd")
const Score = preload("res://scripts/endless/ghost_score.gd")
const Runin = preload("res://scripts/endless/ghost_runin.gd")
const Glow = preload("res://scripts/endless/ghost_glow.gd")

const SAMPLES := "res://assets/ghost_lines/"
const FORMAT := 1
## Each world's map version: bump it when a world's land is reshaped and
## its old lines should go. (The land probe catches the rest.)
const MAPS := {"nahanni":1}
const RATE := 20.0
const MOST := 300.0
## The longest ground roll kept before the lift, from the last stop (s).
const ROLL_MOST := 20.0
## A plane slower than this on the ground stands still (m/s).
const STOP := 0.8
## A line shorter than this in the air is not kept (s).
const SHORTEST := 3.0
const PROBE_EVERY := 20
## How far the land under a line may have moved before it is dropped (m).
const PROBE_SLACK := 1.5
## The columns of a row.
const COLS := ["t","x","y","z","heading","pitch","bank","spin","speed","engine","size","ground"]

## The parked plane is built within REACH of the eye and freed past REACH+SLACK.
const REACH := 2600.0
const SLACK := 300.0
## The low pass: within PASS_R across and up to PASS_UP over the parked plane.
const PASS_R := 45.0
const PASS_UP := 45.0
## Coming in low at it: it goes from APPROACH m out when you are aimed within
## acos(APPROACH_AIM) of it.
const APPROACH := 150.0
const APPROACH_AIM := 0.97
## After a park the player must have been this far away before a pass counts.
const AWAY := 160.0
## The ghost's wheels leave at most this long after the start (s).
const LIFT_SOON := 3.0
## Holding the button this long while a line is taped scraps it (s).
const SCRAP_HOLD := 0.9

## Stay close.
const NEAR := 45.0
const BEHIND := 3.0
const AHEAD := 2.0
const GRACE := 3.0
const SETTLE := 3.0
## Losing it: how long it takes to peel away and go (s); then how long until
## the next line is parked.
const PEEL := 4.0
const SIT := 5.0
## On the line: the cosine between the plane's way and the line's from which
## it starts counting and at which it counts in full (about 57 and 32 degrees);
## the easing's time constant (s).
const ON_ALIGN := Vector2(0.55,0.85)
const ON_EASE := 0.18

## Pale silver-blue all over, a sky-blue trim: never the player's
## terracotta, cream and teal, and light enough to read against the valley.
const LIVERY := {"body":Color("dfe8ee"),"dark":Color("9fb6c4"),"trim":Color("4fb0d9"),"wing":Color("f4f8fa"),"wear":0.0}

## What a PlaneFigure reads of a flight.
class Pose extends RefCounted:
	var position := Vector3.ZERO
	var heading := 0.0
	var pitch := 0.0
	var bank := 0.0
	var spin := 0.0
	var speed := 0.0
	var engine := 1.0
	var roofed := false
	var size := 1.0
	var ground := false

var game: Node
var dir := "user://ghost_lines/"
## The lines for this world: {id, owner, sample, rows (Array of PackedFloat32Array), lift, end, path}.
var lines: Array = []
## The line parked or flying now ({} with none).
var line := {}
## parked, roll, chase, peel, sit, none
var state := "none"
## The ghost's time along its line (s), and its clock's rate before the lift.
var t := 0.0
var _pre_rate := 1.0
var pose := Pose.new()
var figure: Node3D
var label: Label3D
var _away := false
var _wait := 0.0
var _peel_turn := 1.0
## How it is going: the gap now (m, to the nearest of the line's window), the
## time out of touch, lost or not.
var gap := 0.0
var out := 0.0
var lost := false
## For drivers: how the last start went {how, wait (s from the start to the
## lift), at (s on the flight clock)} and the last result {line, matched,
## percent, word, parts, best, new_best, at, and the score's summary}.
var last_start := {}
var last_result := {}
var started := 0
var finished := 0
## The chase's percent match (ghost_score.gd; null before the first start).
var score: RefCounted
## The best percent per line id, {id: {best, tries}}, in the ghost dir's scores.json.
var bests := {}
var _clock := 0.0
var _pinned := ""
var _hud: Control
## The ring round a ghost waiting on the ground, and the window landing in it brings.
var _ring: MeshInstance3D
var _window: Control
## The trail out of the flying ghost's tail (ghost_trail.gd; null with --ghost-trail=0).
var trail: MeshInstance3D
## On the line, 0..1 (eased), and its target this frame; the glow (--ghost-glow, else null).
var on_line := 0.0
var on_target := 0.0
var glow: MeshInstance3D

# The recorder.
var _rec: Array = []         # rows since the button
var _rec_live := false
## The button's hold while a line is taped (s), -1 when not held.
var _hold := -1.0
var _rec_lift := 0.0
var _rec_clock := 0.0
var _next_row := 0.0
var kept := 0

# Guests (line_guests.gd): put back from GUEST_NEAR of a parked line's start
# (again only once the plane has been GUEST_NEAR+GUEST_SLACK off, or the line
# is chosen) and through its chase; put away after it.
const GUEST_NEAR := 1200.0
const GUEST_SLACK := 400.0
var line_guests := LineGuests.new()
var guests_out := false
var _guest_armed := true

static func wanted() -> bool:
	var args := LaunchArgs.user_args()
	return not ("--ghost-lines=0" in args)

func setup(g: Node) -> void:
	name = "GhostLines"
	game = g
	for a: String in LaunchArgs.user_args():
		if a.begins_with("--ghost-dir="):
			dir = a.get_slice("=",1)
			if not dir.ends_with("/"): dir += "/"
		elif a.begins_with("--ghost-line="): _pinned = a.get_slice("=",1)
	DirAccess.make_dir_recursive_absolute(dir)
	if not InputMap.has_action(&"fly_keep_line"):
		InputMap.add_action(&"fly_keep_line",0.5)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_Y
		InputMap.action_add_event(&"fly_keep_line",key)
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_DPAD_UP
		InputMap.action_add_event(&"fly_keep_line",pad)
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Hud.new()
	layer.add_child(_hud)
	_window = OfferWindow.new()
	layer.add_child(_window)
	_ring = Ring.new()
	_ring.radius = OFFER_R
	add_child(_ring)
	if Trail.wanted():
		trail = Trail.new()
		add_child(trail)
	if Glow.wanted():
		glow = Glow.new()
		add_child(glow)
	line_guests.setup(self,g)
	# The line's moves and hits are kept as a guest, for the percent match.
	line_guests.own(Score.MovesGuest.new(g))
	_load_bests()
	load_lines()
	_make_spare()
	park_next()

func world_id() -> String:
	return str(game.world.id) if game.world != null else "wilderness"

# --- The lines on disk --------------------------------------------------------------

## Every line for this world and map whose land is still the land it was flown on.
func load_lines() -> void:
	lines.clear()
	for folder in [SAMPLES,dir]:
		var d := DirAccess.open(folder)
		if d == null: continue
		for f in d.get_files():
			if not f.ends_with(".json") or f in ["letters.json","scores.json"]: continue
			var l := _read(folder+f)
			if not l.is_empty(): lines.append(l)
	lines.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))

func _read(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if not (data is Dictionary): return {}
	var d := data as Dictionary
	if int(d.get("format",0)) != FORMAT: return {}
	if str(d.get("world","")) != world_id(): return {}
	if int(d.get("map",-1)) != int(MAPS.get(world_id(),1)): return {}
	for p: Array in d.get("probe",[]):
		var h := float(game.field.height(float(p[0]),float(p[1])))
		if absf(h-float(p[2])) > PROBE_SLACK:
			push_warning("ghost line %s: the land under it moved (%.1f m at %d,%d); left out" % [d.get("id",""),h-float(p[2]),int(p[0]),int(p[1])])
			return {}
	var rows: Array = []
	for r: Array in d.get("rows",[]): rows.append(PackedFloat32Array(r))
	if rows.size() < 4: return {}
	return {"id":str(d.id),"owner":str(d.get("owner","?")),"sample":bool(d.get("sample",false)),"name":str(d.get("name","")),
		"rows":rows,"lift":float(d.get("lift",0.0)),"end":float((rows[-1] as PackedFloat32Array)[0]),"path":path,
		"guests":d.get("guests",{}) if d.get("guests") is Dictionary else {},"points":LineGuests.path_of(rows,float(d.get("rate",RATE)))}

## Keeps the taped stretch since the last takeoff as a line. Returns its id ("" if there is none to keep).
func keep(owner := "You", sample := false, line_name := "") -> String:
	if _rec.is_empty() or _rec_clock-_rec_lift < SHORTEST or _rec_lift < 0.0: return ""
	var rows: Array = _trimmed(_rec)
	var t0 := float(rows[0][0])
	var out_rows: Array = []
	var probe: Array = []
	for i in rows.size():
		var r: Array = rows[i]
		var o: Array = [snappedf(float(r[0])-t0,0.001)]
		for c in range(1,r.size()): o.append(snappedf(float(r[c]),0.001))
		out_rows.append(o)
		if i%PROBE_EVERY == 0 or i == rows.size()-1:
			probe.append([snappedf(float(r[1]),0.01),snappedf(float(r[3]),0.01),snappedf(float(game.field.height(float(r[1]),float(r[3]))),0.01)])
	var stamp := Time.get_datetime_string_from_system(false,false).replace(":","").replace("-","").replace("T","-")
	var id := ("sample-" if sample else "")+world_id()+"-"+(line_name if line_name != "" else stamp)
	var d := {"format":FORMAT,"id":id,"world":world_id(),"map":int(MAPS.get(world_id(),1)),"owner":owner,"sample":sample,
		"name":line_name,"made":Time.get_datetime_string_from_system(),"rate":RATE,"lift":snappedf(_rec_lift-t0,0.001),"cols":COLS,"rows":out_rows,"probe":probe}
	var kept_guests := line_guests.end(t0)
	if not kept_guests.is_empty(): d["guests"] = kept_guests
	var path := dir+id+".json"
	var f := FileAccess.open(path,FileAccess.WRITE)
	if f == null:
		push_warning("ghost lines: can't write %s" % path)
		return ""
	f.store_string(JSON.stringify(d))
	f.close()
	kept += 1
	_rec.clear()
	_rec_live = false
	return id

## The taped rows with the standing still before the roll dropped (its last
## row kept, so the line starts where the plane stood).
func _trimmed(rows: Array) -> Array:
	var first := 0
	for i in rows.size():
		if float(rows[i][8]) < STOP and float(rows[i][11]) > 0.5: first = i
		else: break
	return rows.slice(first)

# --- Bests (the percent match, ghost_score.gd) --------------------------------------

func _load_bests() -> void:
	var path := dir+"scores.json"
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	bests = data if data is Dictionary else {}

func _save_bests() -> void:
	var f := FileAccess.open(dir+"scores.json",FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify(bests))
	f.close()

## The best percent flown on line `id`, -1 if none yet.
func best_of(id: String) -> int:
	var b: Variant = bests.get(id)
	return int((b as Dictionary).get("best",-1)) if b is Dictionary else -1

# --- Parking ------------------------------------------------------------------------

## The next line parked: the pinned one, else at random among the world's
## lines, not the one just flown when there are others.
func park_next() -> void:
	if state == "freestyle": _hud.show()
	var was := str(line.get("id",""))
	_guests_away()
	line = {}
	state = "none"
	_beside = false
	_bring_found = false
	offer = false
	runin = {}
	_seek = {}
	_drop_figure()
	if lines.is_empty(): return
	var pick: Array = []
	for l: Dictionary in lines:
		if _pinned != "" and str(l.id) != _pinned and not str(l.id).ends_with(_pinned): continue
		if _pinned == "" and lines.size() > 1 and str(l.id) == was: continue
		pick.append(l)
	if pick.is_empty(): pick = lines.duplicate()
	line = pick[randi()%pick.size()]
	park()
	_plan_park()

## The line's plane stood at its start.
func park() -> void:
	t = 0.0
	state = "parked"
	_away = false
	_pose_at(0.0)

## Where it waits: on the ground wherever it can (a run-in's strip for a line
## taped in the air), found by the search spread over frames, or at once from
## the plans already found this session.
func _plan_park() -> void:
	var id := str(line.id)
	if _plans.has(id):
		_apply_plan(_plans[id])
		return
	_seek = Runin.search(game,line)

## The plan found for the parked line: on the ground (its own start or a
## run-in's strip) it stands there; an air start leaves it hung at row 0
## until it is chosen (`bring`).
func _apply_plan(plan: Dictionary, bring := false) -> void:
	runin = plan
	if line.has("begin"): return
	if str(plan.kind) == "air" and not bring: return
	line = _flown(line,plan)
	park()
	_roll_table()

## Waiting on the ground (where the offer and the start beside it work).
func grounded() -> bool:
	return not line.is_empty() and float((line.rows[0] as PackedFloat32Array)[11]) > 0.5

func owner_label() -> String:
	if line.is_empty(): return ""
	if bool(line.sample): return "Sample · %s" % str(line.name).capitalize()
	return str(line.owner)

## The ghost's plane, made once at setup and kept (hidden) between parks:
## making a PlaneFigure is a 30-40 ms frame, which a park in flight must not cost.
var _spare: Node3D
var _spare_label: Label3D

func _build_figure() -> void:
	if _spare == null: _make_spare()
	figure = _spare
	label = _spare_label
	_spare = null
	_spare_label = null
	figure.visible = true
	label.visible = true
	_draw_pose(0.0)

func _make_spare() -> void:
	var f := PlaneFigure.new(LIVERY)
	f.name = "Ghost"
	f.visible = false
	add_child(f)
	_spare = f
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.font_size = 26
	l.outline_size = 8
	l.modulate = Color("f6f3ea")
	l.outline_modulate = Color(0.06,0.07,0.09,0.85)
	l.no_depth_test = true
	l.shaded = false
	l.double_sided = true
	l.render_priority = 10
	l.top_level = true
	l.visible = false
	var font := preload("res://scripts/endless/ui/ui_kit.gd").base(0)
	if font != null: l.font = font
	add_child(l)
	_spare_label = l

## Put away (hidden and kept for the next park).
func _drop_figure() -> void:
	if figure != null:
		figure.visible = false
		_spare = figure
	if label != null:
		label.visible = false
		_spare_label = label
	figure = null
	label = null

# --- A frame ------------------------------------------------------------------------

## Freestyle borrows this ghost and its interpolation, never its match score.
func guide(rows: Array) -> void:
	_guests_away()
	_drop_figure()
	offer = false
	_fade = -1.0
	_ring.hide()
	_hud.hide()
	_window.step(1.0,game,self)
	if trail != null: trail.hide()
	if glow != null: glow.hide()
	on_target = 0.0
	on_line = 0.0
	state = "freestyle"
	line = {"rows":rows,"sample":false,"owner":"Best"} if rows.size() >= 2 else {}

func guide_step(at: float, delta: float) -> void:
	if line.is_empty() or at > float(line.rows[-1][0]):
		_drop_figure()
		return
	_pose_at(at)
	if figure == null: _build_figure()
	# Don't obscure the player when both paths coincide.
	figure.visible = pose.position.distance_to(game.plane.position) > 3.0*pose.size
	if figure.visible: _draw_pose(delta)

func step(delta: float, g: Node) -> void:
	if state == "freestyle":
		line_guests.tick(delta)
		return
	game = g
	_clock += delta
	if game.replay != null: return
	var held: bool = game.stage != null and game.stage.holding()
	if not held: _record(delta)
	if not held and game.overlay == null: _button(delta)
	else: _hold = -1.0
	_guests_frame(delta)
	_seek_step()
	if not (state in ["roll","chase"]): on_target = 0.0
	on_line = lerpf(on_line,on_target,1.0-exp(-delta/ON_EASE))
	if on_line < 0.001 and on_target <= 0.0: on_line = 0.0
	if glow != null: glow.step(on_line,game)
	if line.is_empty():
		if trail != null: trail.step(delta,self)
		_hud.step(delta,game,self)
		_window.step(delta,game,self)
		_ring.visible = false
		return
	var me: Vector3 = game.plane.position
	var start: Vector3 = _row_pos(0)
	var eye: Vector3 = game.camera.global_position
	offer = false
	match state:
		"parked":
			# Not shown until the search has said where it waits.
			var far := Vector2(eye.x-start.x,eye.z-start.z).length()
			if figure == null and far < REACH and _seek.is_empty(): _build_figure()
			elif figure != null and far > REACH+SLACK: _drop_figure()
			var across := Vector2(me.x-start.x,me.z-start.z).length()
			if across > AWAY: _away = true
			if not held and _seek.is_empty():
				_starts(me,start,across)
				offer = _offer_wanted(across)
		"roll","chase":
			if figure == null: _build_figure()
			_fly(delta,me)
		"peel":
			_peel(delta)
		"sit":
			_wait -= delta
			if _wait <= 0.0: park_next()
	_fade_step(delta)
	if figure != null: _draw_pose(delta)
	if trail != null: trail.step(delta,self)
	# Flying, the world reacts to it as to the player's plane (scripts/endless/passers.gd).
	if figure != null and state in ["roll","chase","peel"] and game.get("passers") != null:
		game.passers.put(&"ghost",pose.position,Basis.from_euler(Vector3(pose.pitch,pose.heading,0.0))*Vector3.FORWARD,pose.speed,pose.engine,pose.size,pose.ground)
	_hud.step(delta,game,self)
	_window.step(delta,game,self)
	_ring.step(ring_wanted(),start,game.get("field"),offer)

## A pass by it starts one hung in the air; one on the ground waits for the
## offer (`accept`), so coming in to land beside it never sets it off.
func _starts(me: Vector3, start: Vector3, across: float) -> void:
	if _beside:
		_beside_starts()
		return
	if grounded(): return
	var flying: bool = game.hand_landing.flying()
	if flying and _away and absf(me.y-start.y) < PASS_UP:
		# Coming in low and straight at it, it goes before you are over it,
		# so you pass over it as it lifts and come out behind it; over it, it
		# goes anyway.
		var v: Vector3 = game.plane.velocity
		var to := Vector2(start.x-me.x,start.z-me.z)
		var at_it := Vector2(v.x,v.z).normalized().dot(to.normalized()) if to.length() > 1.0 else 1.0
		if across < PASS_R or (across < APPROACH and at_it > APPROACH_AIM):
			_start("pass")

func _start(how: String) -> void:
	state = "roll"
	t = 0.0
	offer = false
	var lift := float(line.lift)
	# A pass: the taped roll hurried into LIFT_SOON s.
	_pre_rate = maxf(1.0,lift/LIFT_SOON)
	_start_beside(how)
	gap = 0.0
	out = 0.0
	lost = false
	started += 1
	last_start = {"how":how,"lift_in":maxf(lift-t,0.0)/_pre_rate,"at":_clock,"line":str(line.id)}
	# The percent match: scored on the line's clock from its start (the lift
	# now) to its end. A run-in before the line hooks in here: pass the
	# moment the recorded line begins instead of the lift.
	score = Score.new()
	# A chosen line with a run-in: its rows and clock are shifted by begin(), so
	# its kept moves and hits (on the taped clock) are shifted to match.
	var kept: Variant = (line.guests as Dictionary).get("moves")
	var b0 := begin()
	if b0 > 0.0 and kept is Dictionary:
		var moved := {}
		for k: String in ["moves","hits"]:
			var list: Array = []
			for e: Array in (kept as Dictionary).get(k,[]):
				var e2 := e.duplicate()
				e2[0] = float(e[0])+b0
				list.append(e2)
			moved[k] = list
		kept = moved
	score.start(line.rows,kept,maxf(lift,b0),float(line.end))

func _fly(delta: float, me: Vector3) -> void:
	var lift := float(line.lift)
	if _follow and t < lift:
		t = _follow_clock(delta,lift)
	elif t < lift:
		t += delta*_pre_rate
		if t > lift: t = lift+(t-lift)/_pre_rate
	else:
		t += delta
		state = "chase"
	_begin_step()
	var end := float(line.end)
	_pose_at(minf(t,end))
	score.step(delta,t,me,game)
	on_target = _on_target()
	# Stay close: the nearest of where it is, was (BEHIND s) and will be (AHEAD s).
	gap = INF
	var from := maxf(t-BEHIND,0.0)
	var to := minf(t+AHEAD,end)
	var s := from
	while s <= to+0.001:
		gap = minf(gap,me.distance_to(_pos_at(s)))
		s += 0.2
	# Nothing counts through a run-in or an air start's lead-in.
	if t >= maxf(lift+SETTLE,begin()):
		if gap > NEAR: out += delta
		else: out = 0.0
		if out >= GRACE:
			_result(false)
			return
	else: out = 0.0
	if t >= end: _result(true)

## On the line this frame, before easing: the score's trace credit at its
## distance to the line, times how nearly the plane flies the line's way there.
func _on_target() -> float:
	if score == null or score.done or score.progress < 0.0 or t < score.begin_t or t > score.end_t: return 0.0
	var near := Score._credit(float(score.off))
	if near <= 0.0: return 0.0
	var v: Vector3 = game.plane.velocity
	var s := float(score.near_t)
	var way: Vector3 = _pos_at(minf(s+0.25,float(line.end)))-_pos_at(maxf(s-0.25,0.0))
	if v.length() < 3.0 or way.length() < 0.2: return 0.0
	return near*smoothstep(ON_ALIGN.x,ON_ALIGN.y,v.normalized().dot(way.normalized()))

func _result(matched: bool) -> void:
	lost = not matched
	finished += 1
	var id := str(line.id)
	# The percent match, out of the whole line; the best kept per line.
	score.finish(matched)
	var pct: int = score.percent()
	var word: String = Score.word_for(pct) if matched else "LOST IT"
	var parts: String = score.parts_text()
	var was := best_of(id)
	var b: Dictionary = bests.get(id) if bests.get(id) is Dictionary else {}
	bests[id] = {"best":maxi(pct,was),"tries":int(b.get("tries",0))+1}
	_save_bests()
	last_result = {"line":id,"matched":matched,"percent":pct,"word":word,"parts":parts,"best":maxi(pct,was),"new_best":pct > was,"at":_clock}
	last_result.merge(score.summary())
	print("ghost lines: %s %d%% (%s) on %s" % [word,pct,parts,id])
	_hud.result(matched,pct,word,parts)
	var last := line.rows[-1] as PackedFloat32Array
	if matched and float(last[11]) > 0.5 and float(last[8]) < 6.0:
		state = "sit"
		_wait = SIT
		return
	state = "peel"
	_wait = PEEL
	# Away from the player's side.
	var fwd := Vector3(-sin(pose.heading),0.0,-cos(pose.heading))
	var to_me: Vector3 = game.plane.position-pose.position
	_peel_turn = -1.0 if fwd.cross(Vector3.UP).dot(to_me) > 0.0 else 1.0
	pose.ground = false

## Peeling away: banked off the player's side and climbing, then gone.
func _peel(delta: float) -> void:
	_wait -= delta
	var k := 1.0-exp(-delta/0.6)
	pose.bank = lerpf(pose.bank,0.75*_peel_turn,k)
	pose.spin = lerp_angle(pose.spin,0.0,k)
	pose.pitch = lerpf(pose.pitch,0.18,k)
	pose.heading -= _peel_turn*0.45*delta
	pose.speed = maxf(pose.speed,28.0)
	var fwd := Basis.from_euler(Vector3(pose.pitch,pose.heading,0.0))*Vector3.FORWARD
	pose.position += fwd*pose.speed*delta
	if _wait <= 0.0:
		_drop_figure()
		state = "sit"
		_wait = 1.0

# --- The line's pose ----------------------------------------------------------------

func _row_pos(i: int) -> Vector3:
	var r := line.rows[i] as PackedFloat32Array
	return Vector3(r[1],r[2],r[3])

## The row pair round `at` (s) and how far between: [i, f].
func _find(at: float) -> Array:
	var rows: Array = line.rows
	var lo := 0
	var hi := rows.size()-1
	if at <= float((rows[0] as PackedFloat32Array)[0]): return [0,0.0]
	if at >= float((rows[hi] as PackedFloat32Array)[0]): return [hi-1,1.0]
	while hi-lo > 1:
		var mid := (lo+hi)/2
		if float((rows[mid] as PackedFloat32Array)[0]) <= at: lo = mid
		else: hi = mid
	var a := float((rows[lo] as PackedFloat32Array)[0])
	var b := float((rows[lo+1] as PackedFloat32Array)[0])
	return [lo,(at-a)/maxf(b-a,0.0001)]

func _pos_at(at: float) -> Vector3:
	var p := _find(at)
	var i := int(p[0])
	return _row_pos(i).lerp(_row_pos(i+1),float(p[1]))

func _pose_at(at: float) -> void:
	var p := _find(at)
	var a := line.rows[int(p[0])] as PackedFloat32Array
	var b := line.rows[int(p[0])+1] as PackedFloat32Array
	var f := float(p[1])
	pose.position = Vector3(a[1],a[2],a[3]).lerp(Vector3(b[1],b[2],b[3]),f)
	# An Immelmann (--loops) writes the same attitude the other way round
	# (pitch PI-p, heading +PI, a half turn of spin): read b a's way.
	var bh := b[4]
	var bp := b[5]
	var bs := b[7]
	if absf(angle_difference(a[5],bp)) > PI*0.5:
		bh += PI
		bp = PI-bp
		bs += PI
	pose.heading = lerp_angle(a[4],bh,f)
	pose.pitch = lerp_angle(a[5],bp,f)
	pose.bank = lerp_angle(a[6],b[6],f)
	pose.spin = lerp_angle(a[7],bs,f)
	pose.speed = lerpf(a[8],b[8],f)
	pose.engine = lerpf(a[9],b[9],f) if state != "parked" or a[11] < 0.5 else 0.0
	pose.size = lerpf(a[10],b[10],f)
	pose.ground = (a[11] if f < 0.5 else b[11]) > 0.5

func _draw_pose(delta: float) -> void:
	figure.update(delta,pose,0.0,Callable(),false)
	PlaneGroundScale.grow(figure,pose.size)
	# The barrel roll about the shaft, as the player's (PlaneGroundScale.hold_spin).
	if pose.spin != 0.0:
		var shaft := PlaneGroundScale.PIVOT*(1.0-pose.size)
		var level := Basis.from_euler(Vector3(pose.pitch,pose.heading,0.0))
		figure.transform.origin += level*(shaft.rotated(Vector3.BACK,-pose.bank)-shaft.rotated(Vector3.BACK,-pose.bank-pose.spin))
	if label != null:
		label.visible = state == "parked"
		label.text = owner_label()
		label.global_position = pose.position+Vector3.UP*(2.2*pose.size+0.6)

# --- The recorder -------------------------------------------------------------------

func _row() -> Array:
	return sample(_rec_clock)

func sample(at: float) -> Array:
	var p: RefCounted = game.plane
	var on: bool = game.hand_landing.on_ground()
	return [at,p.position.x,p.position.y,p.position.z,float(p.heading),float(p.pitch),float(p.bank),float(p.get("spin")),
		float(p.speed),float(p.engine),float(game.ground_scale.size()),1.0 if on else 0.0]

func _record(delta: float) -> void:
	_rec_clock += delta
	if not _rec_live: return
	var on: bool = game.hand_landing.on_ground()
	if _rec_clock >= _next_row:
		_next_row = _rec_clock+1.0/RATE
		_rec.append(_row())
	line_guests.step(_rec_clock,game.plane.position)
	# Started on the ground: the line's air time counts from the lift.
	if not on and _rec_lift < 0.0: _rec_lift = _rec_clock
	if _rec_lift < 0.0: return
	# Parked (stood still on the ground after flying), or the longest line: it ends and is kept.
	var parked: bool = on and float(game.plane.speed) < STOP
	if parked or _rec_clock-_rec_lift > MOST:
		if parked and float(_rec[-1][0]) < _rec_clock: _rec.append(_row())
		_finish()

## The button: starts a line here (in the air or on the ground); pressed
## again, ends it here and keeps it (as parking does).
## The button: a press starts a line; while one is taped, a tap (let go
## before SCRAP_HOLD) keeps it and holding it scraps it.
func _button(delta: float) -> void:
	if not _rec_live:
		_hold = -1.0
		if Input.is_action_just_pressed(&"fly_keep_line"): _keep_pressed()
		return
	if Input.is_action_just_pressed(&"fly_keep_line"): _hold = 0.0
	if _hold < 0.0: return
	if not Input.is_action_pressed(&"fly_keep_line"):
		_hold = -1.0
		_keep_pressed()
		return
	_hold += delta
	if _hold >= SCRAP_HOLD:
		_hold = -1.0
		scrap()

## The line being taped is thrown away.
func scrap() -> void:
	if not _rec_live: return
	_rec_live = false
	_rec.clear()
	line_guests.cancel()
	print("ghost lines: scrapped by holding the button")
	_hud.note("LINE SCRAPPED","nothing kept")

## How far the button's hold toward a scrap has got (0..1), 0 when not held.
func scrapping() -> float:
	return clampf(_hold/SCRAP_HOLD,0.0,1.0) if _rec_live and _hold > 0.15 else 0.0

## Deletes the player's kept line `id` from disk (never a sample). True if it went.
func remove(id: String) -> bool:
	for l: Dictionary in lines:
		if str(l.id) != id: continue
		if bool(l.sample) or not str(l.path).begins_with(dir): return false
		if DirAccess.remove_absolute(str(l.path)) != OK: return false
		bests.erase(id)
		_save_bests()
		if _pinned == id: _pinned = ""
		var was := str(line.get("id","")) == id
		load_lines()
		if was and state in ["parked","sit","none"]: park_next()
		print("ghost lines: deleted %s" % id)
		return true
	return false

func _keep_pressed() -> void:
	if _rec_live:
		if float(_rec[-1][0]) < _rec_clock: _rec.append(_row())
		print("ghost lines: ended by the button")
		_finish()
		return
	if state == "roll" or state == "chase":
		_hud.note("NO LINE","finish the chase first")
		return
	_rec = [_row()]
	_rec_live = true
	line_guests.begin()
	line_guests.step(_rec_clock,game.plane.position)
	_next_row = _rec_clock+1.0/RATE
	_rec_lift = -1.0 if game.hand_landing.on_ground() else _rec_clock
	print("ghost lines: started at %s, on ground %s" % [game.plane.position.round(),game.hand_landing.on_ground()])
	_hud.note("LINE STARTED","press again or park to save · hold to scrap")

## The line taped ends here: kept, and parked at its start to be chased.
func _finish() -> void:
	var length := _rec_clock-_rec_lift
	_rec_live = false
	var id := keep()
	if id == "":
		line_guests.cancel()
		_rec.clear()
		print("ghost lines: not kept (%.1f s in the air)" % length)
		_hud.note("NO LINE","too short to keep")
		return
	load_lines()
	_pinned = id
	print("ghost lines: kept %s, %.1f s, starts %s" % [id,length,state])
	park_next()
	# Its guests are put back once the plane has gone off and come again.
	_guest_armed = false
	_hud.note("LINE KEPT","%d s · waiting at its start" % roundi(length))

## The pause menu's Lines page picked line `id`: it waits at its start, and
## with `bring` the player is started beside it (`_bring`, ghost_runin.gd).
func choose(id: String, bring := true) -> bool:
	if state == "freestyle": game.freestyle.leave()
	_rec_live = false
	_rec.clear()
	line_guests.cancel()
	_pinned = id
	park_next()
	if line.is_empty() or str(line.id) != id: return false
	_guest_armed = true
	print("ghost lines: chose %s" % id)
	if not bring: return true
	_bring()
	return true

# --- Start beside it (a line chosen on the Lines page) ------------------------------
#
# The player is parked on the ground beside the ghost, wingtip to wingtip.
# A line taped from the ground stands where it stood; one taped in the air
# gets a run-in in front of it (a roll on a strip found behind it and a climb
# into row 0, ghost_runin.gd), kept in memory only: the line flown is the
# taped one with the run-in's rows ahead of it and its clock moved on by
# `begin()`, so the trail, the passers and the pose work on through it. With
# no strip in reach: an air start, the player just behind and aside, a
# LEAD s straight lead-in counted down 3-2-1.
#
# Waiting for the player: the ghost rolls when the player rolls. On the
# ground its clock follows the player along the roll (the later of where the
# player's rolled distance and where its speed are on the ghost's roll, never
# back, at most 3x real time, held short of its lift); it lifts when the
# player's wheels leave (hurried to its lift within about 0.8 s if behind),
# then flies its run-in and the line at their pace.
#
# The recorded line has begun when `t >= begin()` (`line_clock() >= 0`,
# `begun()`, signal `line_begun`): anything scored counts from there; the
# stay-close rule counts from the later of that and the lift+SETTLE.

signal line_begun(id: String)

## The plan the chosen line was started on (ghost_runin.gd `plan`; {} with none).
var runin := {}
var _beside := false
var _follow := false
var _rolled := 0.0
var _roll_s := PackedFloat32Array()
var _wheels_last := 0.0
var _begun := false
var _count := -1

## When the taped line's row 0 comes on the ghost's clock (s; 0 without a run-in).
func begin() -> float:
	return float(line.get("begin",0.0))

## The ghost's time on the taped line's own clock (negative through a run-in).
func line_clock() -> float:
	return t-begin()

func begun() -> bool:
	return state in ["roll","chase"] and t >= begin()

## The search for where to start (ghost_runin.gd), spread over frames at most
## SEEK_US a frame; the player is moved when it is done (a few frames).
const SEEK_US := 3000
var _seek := {}

## The plans found this session, by line id (the land under a line doesn't change).
var _plans := {}
## Chosen while its search still runs: the player is brought when it is done.
var _bring_found := false
## The last search's plan with its cost, for drivers ({} before one).
var last_search := {}

## The player is brought beside it now if its plan is known, else when the
## search parking it started is done.
func _bring() -> void:
	_beside = true
	if _seek.is_empty() and not runin.is_empty(): _bring_now()
	else: _bring_found = true

func _seek_step() -> void:
	if _seek.is_empty(): return
	if not Runin.advance(_seek,SEEK_US): return
	var plan: Dictionary = _seek.result
	_seek = {}
	last_search = plan
	_plans[str(line.id)] = plan
	_apply_plan(plan)
	print("ghost lines: parked %s, %s, run-in %.1f s, begin %.2f, side %+d, searched %d in %.1f ms (%d frames, slowest %.1f ms)" % [str(line.id),str(plan.kind),float(plan.secs),begin(),int(plan.side),int(plan.tried),float(plan.ms),int(plan.slices),float(plan.slowest_ms)])
	if _bring_found:
		_bring_found = false
		_bring_now()

## The player moved to where the plan starts them: parked on the ground beside
## it, or (an air start) flying just behind it.
func _bring_now() -> void:
	_apply_plan(runin,true)
	var p: Dictionary = runin.park
	var kind := str(runin.kind)
	# Moved, not landed: no landing card for it (PilotTallies).
	if game.get("tallies") != null and game.tallies.has_method("moved_parked"): game.tallies.moved_parked()
	if kind == "air":
		game._launch(p.at,float(p.heading),false)
		game.plane.resume(float(p.speed),float(p.pitch))
		_start("air")
	else:
		game._launch(p.at,float(p.heading),true)
		_beside = true
	_away = true

## The line with the run-in's rows ahead of it, its clock moved on by the run-in.
static func _flown(l: Dictionary, plan: Dictionary) -> Dictionary:
	var f := l.duplicate()
	var pre: Array = plan.get("rows",[])
	var b := float(plan.get("begin",0.0))
	f["begin"] = b
	f["lift"] = float(plan.get("lift",l.lift))
	f["runin"] = str(plan.get("kind",""))
	if pre.is_empty(): return f
	var rows: Array = pre.duplicate()
	for r: PackedFloat32Array in l.rows:
		var c := r.duplicate()
		c[0] += b
		rows.append(c)
	f["rows"] = rows
	f["end"] = float(l.end)+b
	return f

## The distance rolled at each row up to the lift (for following the player).
func _roll_table() -> void:
	_roll_s = PackedFloat32Array()
	_wheels_last = 0.0
	var acc := 0.0
	for i in line.rows.size():
		var r := line.rows[i] as PackedFloat32Array
		if i > 0:
			var q := line.rows[i-1] as PackedFloat32Array
			acc += Vector2(r[1]-q[1],r[3]-q[3]).length()
		_roll_s.append(acc)
		if r[0] > float(line.lift): break
		# The last moment its wheels are down (the pose reads the nearer row's).
		if r[11] > 0.5:
			var nxt := line.rows[mini(i+1,line.rows.size()-1)] as PackedFloat32Array
			_wheels_last = r[0]+maxf(nxt[0]-r[0],0.0)*0.45

## Parked beside it: the player's throttle (rolling) or a hop starts it.
func _beside_starts() -> void:
	if not _seek.is_empty(): return
	if game.hand_landing.flying() or (game.hand_landing.on_ground() and float(game.plane.speed) > 0.5):
		_start("beside")

func _start_beside(how: String) -> void:
	_follow = how == "beside"
	_rolled = 0.0
	_begun = false
	_count = -1
	if how == "beside" or how == "air":
		_pre_rate = 1.0
		_beside = false
	else:
		runin = {}

## The ghost's clock on the ground, following the player (see above).
func _follow_clock(delta: float, lift: float) -> float:
	if game.hand_landing.on_ground():
		var v := float(game.plane.speed)
		_rolled += v*delta
		var target := maxf(_t_rolled(_rolled),_t_at_speed(v))
		return clampf(target,t,minf(t+delta*3.0,_wheels_last))
	return minf(t+delta*clampf((lift-t)/0.8,1.0,6.0),lift)

func _t_rolled(d: float) -> float:
	for i in range(1,_roll_s.size()):
		if _roll_s[i] >= d:
			var a := line.rows[i-1] as PackedFloat32Array
			var b := line.rows[i] as PackedFloat32Array
			return lerpf(a[0],b[0],(d-_roll_s[i-1])/maxf(_roll_s[i]-_roll_s[i-1],0.0001))
	return float(line.lift)

func _t_at_speed(v: float) -> float:
	for i in _roll_s.size():
		var r := line.rows[i] as PackedFloat32Array
		if r[8] >= v: return r[0] if i == 0 else lerpf((line.rows[i-1] as PackedFloat32Array)[0],r[0],0.5)
	return float(line.lift)

## The begin moment, and an air start's count.
func _begin_step() -> void:
	if str(line.get("runin","")) == "air" and t < begin():
		var c := ceili(begin()-t)
		if c != _count:
			_count = c
			_hud.note(str(c),"hold straight")
	if not _begun and t >= begin():
		_begun = true
		if str(line.get("runin","")) == "air": _hud.note("GO","")
		line_begun.emit(str(line.id))

## A line's name on the Lines page, and when it was made ("" for a sample).
static func title_of(l: Dictionary) -> String:
	if bool(l.sample): return "Sample · %s" % str(l.name).capitalize()
	var stamp := str(l.id).get_slice("-",1)+str(l.id).get_slice("-",2)
	if stamp.length() < 12 or not stamp.is_valid_int(): return "%s · %s" % [str(l.owner),str(l.id)]
	const MONTHS := ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"]
	return "%s · %d %s %s:%s" % ["Your line" if str(l.owner) == "You" else str(l.owner),int(stamp.substr(6,2)),MONTHS[clampi(int(stamp.substr(4,2))-1,0,11)],stamp.substr(8,2),stamp.substr(10,2)]

# --- Land beside it ----------------------------------------------------------------
#
# A ghost waiting on the ground: land and stop within OFFER_R of it and the
# HUD offers its line (title, length, best) with one prompt. Enter (the pad's
# A, both free while stopped: Space and RT roll, Shift and LT back up, Y and
# the d-pad up tape a line) accepts: a short fade, the player is set down
# beside it as a Lines-page pick does (`_bring`), and both take off when the
# throttle opens. Rolling away hides it; stopping near again shows it. Never
# while an overlay (pause, shop, logbook, photo, map, a find) is up, the
# menu holds the flight, a line is taped, or one is being chased.

## Stopped within this of the waiting ghost (m, across), the offer shows: the
## ring's radius too (ghost_ring.gd), so inside the ring is the test.
const OFFER_R := 55.0
## The fade round the move (s, each way).
const FADE_OUT := 0.22
const FADE_IN := 0.35

## The offer is up (the HUD draws it; `accept` takes it).
var offer := false
## The fade: -1 none, else its time (s); the move is made at FADE_OUT.
var _fade := -1.0
var accepted := 0

func _offer_wanted(across: float) -> bool:
	if not grounded() or _beside or _rec_live or _fade >= 0.0: return false
	if game.overlay != null or get_tree().paused: return false
	if not game.hand_landing.can_exit(): return false
	return across < OFFER_R

## The ring shows round a ghost waiting on the ground (and shown), not once
## it is taken or while a line is taped; a chase isn't "parked".
func ring_wanted() -> bool:
	return state == "parked" and figure != null and grounded() and _seek.is_empty() and not _beside and not _rec_live and _fade < 0.0

## What the offer says: {title, secs, best}.
func offer_info() -> Dictionary:
	if line.is_empty(): return {}
	var secs := float(line.end)-float(line.lift)
	for l: Dictionary in lines:
		if str(l.id) == str(line.id): secs = float(l.end)-float(l.lift)
	return {"title":title_of(line),"secs":secs,"best":best_of(str(line.id))}

## The offer taken: fade, move beside it, fade back.
func accept() -> bool:
	if not offer: return false
	offer = false
	_fade = 0.0
	_guest_armed = true
	accepted += 1
	# The landing slip held back under the window goes for good.
	if game.get("summary") != null: game.summary.shown = false
	print("ghost lines: offer taken on %s" % str(line.id))
	return true

## How dark the fade is now (0..1), for the HUD.
func fade_amount() -> float:
	if _fade < 0.0: return 0.0
	if _fade < FADE_OUT: return smoothstep(0.0,FADE_OUT,_fade)
	return 1.0-smoothstep(FADE_OUT,FADE_OUT+FADE_IN,_fade)

func _fade_step(delta: float) -> void:
	if _fade < 0.0: return
	var was := _fade
	_fade += delta
	if was < FADE_OUT and _fade >= FADE_OUT and state == "parked" and grounded(): _bring()
	if _fade >= FADE_OUT+FADE_IN: _fade = -1.0

func _unhandled_input(event: InputEvent) -> void:
	if not offer: return
	var key := event as InputEventKey
	var pad := event as InputEventJoypadButton
	var yes := (key != null and key.pressed and not key.echo and key.keycode in [KEY_ENTER,KEY_KP_ENTER]) \
		or (pad != null and pad.pressed and pad.button_index == JOY_BUTTON_A)
	if yes and accept(): get_viewport().set_input_as_handled()

# --- Guests (line_guests.gd) -------------------------------------------------------

## The line's guests put back at its clock while it is out (0 while parked),
## put away when it is done or the plane has gone far from it.
func _guests_frame(delta: float) -> void:
	line_guests.tick(delta)
	var at := -1.0
	if not line.is_empty():
		match state:
			"parked":
				var start := _row_pos(0)
				var me: Vector3 = game.plane.position
				var far := Vector2(me.x-start.x,me.z-start.z).length()
				if far > GUEST_NEAR+GUEST_SLACK: _guest_armed = true
				elif guests_out or (_guest_armed and far < GUEST_NEAR): at = 0.0
			"roll","chase":
				# On the line's own clock: its start state through a run-in.
				at = clampf(t-begin(),0.0,float(line.end)-begin())
	if at >= 0.0:
		guests_out = true
		line_guests.restore(line.guests,at,line.points)
	elif guests_out:
		_guests_away()
		# Not again until the plane has gone off (or the line is chosen).
		_guest_armed = false

func _guests_away() -> void:
	if not guests_out: return
	guests_out = false
	line_guests.release()

## How long the line being taped is (s), -1 with none.
func recording() -> float:
	return _rec_clock-float(_rec[0][0]) if _rec_live and not _rec.is_empty() else -1.0

## Whether a line can be kept now, and how long it is (s in the air).
func taped() -> float:
	if _rec.is_empty(): return 0.0
	return float(_rec[-1][0])-_rec_lift
