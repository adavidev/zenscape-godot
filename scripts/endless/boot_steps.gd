class_name BootSteps
extends RefCounted
## The flight's `_ready` cut into steps under the loading screen
## (scripts/endless/ui/loading_screen.gd): between two steps a frame is drawn,
## so the propeller can animate between steps and the window
## keeps answering the system. While it builds, the scene doesn't process
## (what `_ready` has added so far waits for the rest); `finish` gives it back
## and hands the screen over to settling.
##
## Only under a loading screen the boot made (studies/boot.gd), or in a run
## that began with one (the pause menu's Quit to title stands the scene
## again). Headless, from a driver or a scene opened by path, `begin` gives
## null and `_ready` runs straight through as before.
##
## In studies/endless_flight.gd:
##     var boot := BootSteps.begin(self)
##     if boot != null: await boot.step("the land")
##     ...
##     if boot != null: boot.finish()

const LoadingScreen = preload("res://scripts/endless/ui/loading_screen.gd")

## How many `step` calls the flight's `_ready` makes: the track's whole.
const STEPS := 12

var scene: Node
var screen: Node
var _done := 0
var _mode := Node.PROCESS_MODE_INHERIT
var _warmed := false
var _at := 0
var _times: Array = []

static func begin(host: Node) -> BootSteps:
	if DisplayServer.get_name() == "headless": return null
	if "--loading=0" in preload("res://scripts/launch_args.gd").user_args(): return null
	if LoadingScreen.current == null and not LoadingScreen.used: return null
	var b := BootSteps.new()
	b.scene = host
	b.screen = LoadingScreen.ensure(host.get_tree())
	b._mode = host.process_mode
	host.process_mode = Node.PROCESS_MODE_DISABLED
	b._at = Time.get_ticks_msec()
	return b

## Step `what` begins: one frame drawn, then the step's work runs.
func step(what: String) -> void:
	_lap()
	_warm()
	screen.building(_done,STEPS,what)
	_done += 1
	_times.append(what)
	await RenderingServer.frame_post_draw

func _lap() -> void:
	var now := Time.get_ticks_msec()
	if not _times.is_empty(): _times[-1] = "%s %.1f" % [_times[-1],(now-_at)/1000.0]
	_at = now

## The maps the first frame would make on the main thread (the sea's depth,
## the clouds' ground), begun on workers once the look stands; the screen
## holds till they are in.
func _warm() -> void:
	if _warmed: return
	var look: Node = scene.get("look")
	if look == null: return
	_warmed = true
	var start: Vector2 = scene.get("_start")
	var eye := Vector3(start.x,0.0,start.y)
	for part: Variant in [look.get("water"),look.get("clouds")]:
		if part != null and (part as Object).has_method("warm"):
			part.warm(eye)
			screen.holds.append(Callable(part,"warming"))

## The world stands: the scene processes again, the screen waits for its
## frames to settle.
func finish() -> void:
	_lap()
	if _done != STEPS: push_warning("BootSteps: %d steps made, STEPS is %d" % [_done,STEPS])
	scene.process_mode = _mode
	print("loading: steps (s) %s" % ", ".join(_times))
	screen.settle()
