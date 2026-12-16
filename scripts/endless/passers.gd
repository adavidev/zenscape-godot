extends RefCounted
## Others flying past that the world reacts to as it does to the player's
## plane, for the look only: the grass and the trees under them (GrassReact
## `pass_wash`), the water under them (EndlessSea `passer_track`, WaterContact
## `passers_step`), perched birds flushed (EndlessBirds), the wash's kicked
## grass (EndlessMotes `extra_washes`). The player's plane is the first passer
## and keeps its own path through each of those; this list holds the rest.
## Nothing here scores, pays, counts as a near miss, knocks a tree, plays the
## player's contact sounds or touches the player's plane.
##
## A passer `put`s its pose each frame it flies (the ghost line's ghost,
## scripts/endless/ghost_lines.gd, while it rolls, chases or peels); one not
## put last frame or this one is gone. With none put, `list()` is empty and
## each system skips its passer work.
##
## --ghost-react=0 (or --passers=0): none are kept.

const LaunchArgs = preload("res://scripts/launch_args.gd")

var on := true
var _by := {}

func _init() -> void:
	var args: Array = LaunchArgs.user_args()
	on = not ("--ghost-react=0" in args or "--passers=0" in args)

## `id`'s pose this frame: where it is, its nose's way (unit), its speed (m/s),
## its engine (0..1), its ground scale (PlaneGroundScale size) and whether its
## wheels are down.
func put(id: StringName, position: Vector3, forward: Vector3, speed: float, engine := 1.0, size := 1.0, ground := false) -> void:
	if not on: return
	var frame := Engine.get_process_frames()
	var p: Dictionary = _by.get(id,{})
	if p.is_empty(): _by[id] = p
	var vel := forward*speed
	# Moved since its last put a frame ago: its true way, not its nose's.
	if p.has("frame") and frame-int(p.frame) == 1:
		var dt := float(Time.get_ticks_usec()-int(p.usec))/1.0e6
		if dt > 0.001 and dt < 0.2:
			var moved: Vector3 = (position-Vector3(p.position))/dt
			if moved.length() < speed*2.0+10.0: vel = moved
	p.id = id
	p.position = position
	p.forward = forward
	p.velocity = vel
	p.speed = speed
	p.engine = engine
	p.size = size
	p.ground = ground
	p.frame = frame
	p.usec = Time.get_ticks_usec()

## The passers flying now (put this frame or last): each a Dictionary of
## id, position, forward, velocity, speed, engine, size, ground.
func list() -> Array:
	if _by.is_empty(): return []
	var frame := Engine.get_process_frames()
	var out := []
	for id: StringName in _by.keys():
		var p: Dictionary = _by[id]
		if frame-int(p.frame) > 1: _by.erase(id)
		else: out.append(p)
	return out

## Whether any flies now.
func any() -> bool:
	return not list().is_empty()
