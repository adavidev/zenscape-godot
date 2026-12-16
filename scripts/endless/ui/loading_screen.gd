extends CanvasLayer
## The boot overlay stays up through the world build and shader warmup.
## Its propeller keeps moving while the amount of work left is unknown.

const Kit = preload("res://scripts/endless/ui/ui_kit.gd")

const GAME_NAME: String = preload("res://scripts/endless/ui/menu_base.gd").GAME_NAME
const VALLEY := preload("res://assets/ui/loading_valley.svg")
const PROPELLER := preload("res://assets/ui/loading_propeller.svg")
## Settled: SETTLE_FRAMES frames running with none over SETTLE_MS and no
## pipeline compiled, after at least SETTLE_MIN s of frames.
const SETTLE_FRAMES := 30
const SETTLE_MS := 40.0
const SETTLE_MIN := 0.4
const SETTLE_CAP := 20.0
## The fade out, s.
const FADE := 0.45
## Progress shares: the load, then the build.
const LOAD_SHARE := 0.4

## The one standing, if any.
static var current: Node = null
## True once the boot made one: a scene stood again later in this run (the
## pause menu's Quit to title) is covered too (boot_steps.gd).
static var used := false

var phase := "load"
var label := "Loading"
var detail := ""
var progress := 0.0
var _spin_time := 0.0
var _fade := 1.0
var _leaving := false
var _settling := false
var _settle_age := 0.0
var _calm := 0
var _last_us := 0
var _compiled := 0.0
var _compiled_total := 0
var _born_ms := 0
var _times := {}
var _view: Control
## Callables that hold the screen up while any returns true (boot_steps.gd: the
## sea's and clouds' first maps still on their workers).
var holds: Array[Callable] = []

## The screen, made on the root if none stands.
static func ensure(tree: SceneTree) -> Node:
	if current != null and is_instance_valid(current): return current
	var s: CanvasLayer = load("res://scripts/endless/ui/loading_screen.gd").new()
	tree.root.add_child.call_deferred(s)
	current = s
	used = true
	return s

func _init() -> void:
	name = "LoadingScreen"
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_view = Control.new()
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.draw.connect(_draw_view)
	add_child(_view)
	_born_ms = Time.get_ticks_msec()

func _exit_tree() -> void:
	if current == self: current = null

## Phase "load": `f` of the game's resources loaded.
func loaded(f: float) -> void:
	phase = "load"
	label = "Loading"
	detail = "the game"
	progress = LOAD_SHARE*clampf(f,0.0,1.0)

## Phase "build": step `i` of `n` begun, `what` it makes.
func building(i: int, n: int, what: String) -> void:
	if phase != "build": _times["load"] = Time.get_ticks_msec()-_born_ms
	phase = "build"
	label = "Building the world"
	detail = what
	progress = LOAD_SHARE+(1.0-LOAD_SHARE)*clampf(float(i)/maxf(float(n),1.0),0.0,1.0)

## The world stands: from here it waits for the frames to settle.
func settle() -> void:
	if _settling: return
	_times["build"] = Time.get_ticks_msec()-_born_ms-int(_times.get("load",0))
	_settling = true
	_settle_age = 0.0
	_calm = 0
	_compiled = _compiles()
	phase = "settle"
	label = "Loading shaders"
	detail = "shaders"
	progress = 1.0
	# Above whatever the scene put on the root since: its input comes here first.
	if get_parent() != null: get_parent().move_child.call_deferred(self,-1)

func _compiles() -> float:
	return Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)+Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)+Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)+Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)+Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS)

func _input(event: InputEvent) -> void:
	# Nothing reaches the title under it (its rows would take a press).
	if visible and not _leaving: get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now-_last_us)/1000.0 if _last_us > 0 else 0.0
	_last_us = now
	# Keep the propeller from jumping ahead across long build frames.
	_spin_time += minf(ms/1000.0,0.05)
	if _settling and not _leaving:
		_settle_age += minf(delta,0.1)
		var c := _compiles()
		var fresh := int(c-_compiled)
		_compiled = c
		_compiled_total += fresh
		detail = "shaders · %d" % _compiled_total if _compiled_total > 0 else "shaders"
		_calm = _calm+1 if fresh == 0 and ms < SETTLE_MS and not _held() else 0
		var waited := (Time.get_ticks_msec()-_born_ms)/1000.0
		if _calm >= SETTLE_FRAMES and _settle_age >= SETTLE_MIN: _leave("settled")
		elif _settle_age >= SETTLE_CAP: _leave("cap of %.0f s reached" % SETTLE_CAP)
	if _leaving:
		_fade = maxf(0.0,_fade-delta/FADE)
		if _fade <= 0.0:
			queue_free()
			return
	_view.queue_redraw()

func _held() -> bool:
	for h: Callable in holds:
		if h.is_valid() and h.call(): return true
	return false

func _leave(why: String) -> void:
	_leaving = true
	var total := Time.get_ticks_msec()-_born_ms
	var load_ms := int(_times.get("load",0))
	var build_ms := int(_times.get("build",0))
	print("loading screen: %s after %.1f s (load %.1f s, build %.1f s, settle %.1f s, %d pipelines)" % [why,total/1000.0,load_ms/1000.0,build_ms/1000.0,(total-load_ms-build_ms)/1000.0,_compiled_total])

## Gone (or going): true once nothing is covered.
func leaving() -> bool:
	return _leaving

func _draw_view() -> void:
	var v := _view
	var size := v.size
	var s := Kit.scale_of(size)
	var a := _fade
	# Cover the viewport without stretching the sun. Keep the name aligned
	# with the menu that follows, independent of the illustration's crop.
	var art := VALLEY.get_size()
	art *= maxf(size.x/art.x,size.y/art.y)
	v.draw_texture_rect(VALLEY,Rect2((size-art)*0.5,art),false,Color(Color.WHITE,a))
	Kit.text(v,Kit.SERIF,GAME_NAME,Vector2(72,86)*s,46,s,0.2,Kit.CREAM,0.0,a)
	var center := size-Vector2(113,106)*s
	_draw_propeller(v,center,s,a)
	Kit.text(v,Kit.MED,label,center+Vector2(0,59)*s,15,s,0.04,Kit.CREAM,0.5,a)

func _draw_propeller(v: Control, center: Vector2, s: float, a: float) -> void:
	var t := _spin_time
	var spin := t*4.2
	v.draw_set_transform(center,spin,Vector2.ONE*s)
	# Thin wakes follow the three tips.
	for i in 3:
		var tip := i*TAU/3.0-PI/2.0
		v.draw_arc(Vector2.ZERO,31,tip-0.95,tip-0.16,16,Color(Kit.GOLD,0.45*a),1.2,true)
	v.draw_texture_rect(PROPELLER,Rect2(-32,-32,64,64),false,Color(Color.WHITE,a))
	v.draw_set_transform(Vector2.ZERO)

	# Stagger the sparks. Each leaves a blade tip and falls behind as it drifts out.
	for i in 15:
		var age := fmod(t/0.72+i/15.0,1.0)
		var angle := spin+(i%3)*TAU/3.0-PI/2.0-age*(1.4+0.09*i)
		var pos := center+Vector2.from_angle(angle)*(29+age*(10+i%5*3))*s
		var radius := (1.2+0.4*(i%4))*(1.0-age)*s
		var ink := Kit.CREAM if i%3 == 0 else Color("ffbd62")
		v.draw_circle(pos,radius,Color(ink,a*(1.0-age)),true,-1.0,true)
