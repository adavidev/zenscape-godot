extends RefCounted
## One row per frame near or on the ground, for finding what the wheels do at
## a touchdown: `--touch-log=FILE` on the game's command line. Heights are in
## metres to the millimetre. Frames higher than NEAR over the land are skipped.
const NEAR := 25.0
var _file: FileAccess
var _t := 0.0
var _rows := 0

## A log when the launch flags ask for one, else null.
static func open(args: PackedStringArray) -> RefCounted:
	for a in args:
		if a.begins_with("--touch-log="):
			var log_file := FileAccess.open(a.get_slice("=",1),FileAccess.WRITE)
			if log_file == null:
				push_warning("--touch-log: can't write %s" % a)
				return null
			var made = new()
			made._file = log_file
			log_file.store_line("t\tdt\tphase\tsince_phase\tx\ty\tz\tland\tclear\tvy\tspeed\tpitch\tbank\tjump_y\tgrace\tkick\tunstick\tboost\tbrake\tpitch_in\tturn_in\tsliding\tstrain\theave\ts_pitch\ts_roll\tfigure_y\tcam_y\tevents")
			return made
	return null

func frame(game: Node3D, delta: float, input: Dictionary, events: Dictionary) -> void:
	_t += delta
	var plane = game.plane
	var wheels = game.hand_landing
	var p: Vector3 = plane.position
	var land := float(game.floor_at(Vector2(p.x,p.z)))
	if not is_nan(land) and p.y-land > NEAR and events.is_empty(): return
	var s = game.plane_figure.suspension
	var cells := PackedStringArray()
	for v: float in [_t,delta]: cells.append("%.4f" % v)
	cells.append(str(wheels.NAMES[wheels.phase]))
	for v: float in [wheels.time,p.x,p.y,p.z,land,p.y-land,plane.velocity.y,plane.speed,plane.pitch,plane.bank,
			wheels.jump_y,wheels._grace,wheels._kick,wheels._unstick,float(input.get("boost",0.0)),float(input.get("brake",0.0)),
			float(input.get("pitch",0.0)),float(input.get("turn",0.0)),1.0 if wheels.sliding else 0.0,wheels.strain,
			s.heave if s != null else 0.0,s.pitch if s != null else 0.0,s.roll if s != null else 0.0,
			game.plane_figure.global_position.y,game.camera.global_position.y]: cells.append("%.4f" % v)
	var told := {}
	for k in ["touch","bounce","thump","greaser","settled","lifted","off_edge","hit","stopped","slide","wings","crash","scrape"]:
		if events.has(k): told[k] = events[k]
	cells.append(JSON.stringify(told) if not told.is_empty() else "")
	_file.store_line("\t".join(cells))
	_rows += 1
	if _rows % 120 == 0: _file.flush()