extends Control
## Ghost lines' HUD (scripts/endless/ghost_lines.gd): a small tilted tag
## by the plane, in the flight UI's kit (ui/ui_kit.gd), under where the near
## misses' plate hangs (near_miss_hud_plate.gd BLOCK_AT, ANGLE_P):
## - after a chase: the percent match (ghost_score.gd) big on the dark plate,
##   gilt when the line was flown to its end, coral when lost; under it on a
##   cream strip a short word (MATCHED, LOST IT...) and the three parts
##   ("trace 91 · moves 4/5 · clean");
## - a kept line: LINE KEPT and its length;
## - mid-chase only, while out of touch: a short bar under the plane's left
##   draining over the grace. Nothing else in the chase.

const Kit = preload("res://scripts/endless/ui/ui_kit.gd")
const Pad = preload("res://scripts/pad.gd")

## The tag's top left off the plane on screen (mock px), its tilt.
const AT := Vector2(-300.0,-18.0)
const ANGLE := -0.10472
const FOLLOW := 10.0
const HOLD := 4.5
const NOTE_HOLD := 2.6
const FADE := 0.4
const LOST_C := Color("ff8a6b")
const CLOTH := Color("f4eedc")

var _anchor := Vector2.ZERO
var _anchored := false
var _tag := {}
var _age := INF
var _hold := HOLD
## The draining bar: 0 hidden, else how much grace is left (0..1).
var _drain := 0.0
var _drain_a := 0.0
## The line being taped: its length (s), -1 with none.
var _taping := -1.0
## The hold toward scrapping it (0..1).
var _scrap := 0.0
var _fade := 0.0
var _game: Node

func _init() -> void:
	name = "GhostLinesHud"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Its hiding under an overlay holds while the tree is paused (the pause menu).
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	Pad.hub.device_changed.connect(_device_changed)

func _exit_tree() -> void:
	if Pad.hub.device_changed.is_connected(_device_changed): Pad.hub.device_changed.disconnect(_device_changed)

func _device_changed(_pad: bool) -> void:
	queue_redraw()

## Whether the offer is drawn now (for drivers): it is its own window now
## (ghost_offer_window.gd), kept here for the drivers that ask.
func offer_shown() -> bool:
	var w: Node = get_parent().get_node_or_null(^"GhostOfferWindow")
	return w != null and w.shown()

## A chase's end: the percent match big, under it a cream strip with the
## word (MATCHED and the like, or LOST IT) and the three parts.
func result(matched: bool, percent: int, word: String, parts: String) -> void:
	_tag = {"big":"%d%%" % percent,"col":Kit.GOLD if matched else LOST_C,"word":word,"parts":parts,"small":""}
	_age = 0.0
	_hold = HOLD

func note(big: String, small: String) -> void:
	_tag = {"big":big,"col":Kit.CREAM,"small":small}
	_age = 0.0
	_hold = NOTE_HOLD

func showing() -> String:
	return str(_tag.get("big","")) if _age < _hold+FADE else ""

func step(delta: float, game: Node, lines: Node) -> void:
	_age += delta
	_taping = float(lines.recording())
	_scrap = float(lines.scrapping())
	var chasing: bool = lines.state == "chase"
	var want := 0.0
	if chasing and float(lines.out) > 0.0: want = 1.0
	_drain_a = move_toward(_drain_a,want,delta/0.2)
	if want > 0.0: _drain = 1.0-clampf(float(lines.out)/float(lines.GRACE),0.0,1.0)
	var k := Kit.scale_of(size)
	var plane_at: Vector3 = game.plane.position
	var cam := get_viewport().get_camera_3d()
	var to := Vector2(size.x*0.5,size.y*0.62)
	if cam != null and not cam.is_position_behind(plane_at): to = cam.unproject_position(plane_at)
	to += AT*k
	to = Vector2(clampf(to.x,40.0*k,size.x*0.5),clampf(to.y,40.0*k,size.y-140.0*k))
	_anchor = to if not _anchored else _anchor.lerp(to,minf(1.0,delta*FOLLOW))
	_anchored = true
	_game = game
	_fade = float(lines.fade_amount())
	queue_redraw()

func _alpha() -> float:
	if _age < 0.15: return _age/0.15
	if _age < _hold: return 1.0
	return clampf(1.0-(_age-_hold)/FADE,0.0,1.0)

func _draw() -> void:
	var k := Kit.scale_of(size)
	draw_set_transform(_anchor,ANGLE,Vector2.ONE)
	if _drain_a > 0.01: _draw_drain(k)
	if _age < _hold+FADE and not _tag.is_empty(): _draw_tag(k,_alpha())
	elif _taping >= 0.0: _draw_taping(k)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if _fade > 0.003: draw_rect(Rect2(Vector2.ZERO,size),Color(Kit.NIGHT,_fade))

## The plate: the percent (or a note's word) in the numeral face; under a
## result a cream strip with its word and the three parts; under a note its
## small line.
func _draw_tag(k: float, a: float) -> void:
	var big := str(_tag.big)
	var scored := _tag.has("parts")
	var px := 30.0 if scored else 22.0
	var w := Kit.text_w(Kit.NUM,big,px,k,0.04)/k
	var small := str(_tag.small)
	var sw := Kit.text_w(Kit.MED,small,12.0,k,0.06)/k if small != "" else 0.0
	var plate_w := w+30.0 if scored else maxf(w+30.0,sw+30.0)
	var plate_h := 40.0 if scored else 32.0
	# The plate, its right foot cut in.
	_poly([Vector2(0,0),Vector2(plate_w,0),Vector2(plate_w-Kit.PLATE_CUT,plate_h),Vector2(0,plate_h)],k,Color(Kit.PLATE,Kit.PLATE.a*a))
	# A spine down its left edge in the word's colour.
	_poly([Vector2(0,0),Vector2(3,0),Vector2(3,plate_h),Vector2(0,plate_h)],k,Color(_tag.col,a))
	Kit.text(self,Kit.NUM,big,Vector2(14.0,plate_h*0.5)*k,px,k,0.04,_tag.col,0.0,a)
	var y := plate_h+4.0
	if scored:
		var word := str(_tag.word)
		var parts := str(_tag.parts)
		var ww := Kit.text_w(Kit.MED,word,12.0,k,0.1)/k
		var pw := Kit.text_w(Kit.MED,parts,11.0,k,0.04)/k
		var strip_w := 12.0+ww+12.0+pw+16.0
		_poly([Vector2(0,y),Vector2(strip_w,y),Vector2(strip_w-Kit.PLATE_CUT*0.6,y+20.0),Vector2(0,y+20.0)],k,Color(CLOTH,a))
		Kit.text(self,Kit.MED,word,Vector2(10.0,y+10.0)*k,12.0,k,0.1,Kit.HEAD if _tag.col == LOST_C else Kit.INK,0.0,a)
		Kit.text(self,Kit.MED,parts,Vector2(10.0+ww+12.0,y+10.0)*k,11.0,k,0.04,Kit.LAND,0.0,a)
	elif small != "":
		var cw := sw+20.0
		_poly([Vector2(0,y),Vector2(cw,y),Vector2(cw-Kit.PLATE_CUT*0.6,y+20.0),Vector2(0,y+20.0)],k,Color(Kit.PLATE,Kit.PLATE.a*a))
		Kit.text(self,Kit.MED,small,Vector2(10.0,y+10.0)*k,12.0,k,0.06,Kit.TOAST,0.0,a)

## A line is being taped: a coral dot and its length on a small plate.
func _draw_taping(k: float) -> void:
	var text := "%d:%02d" % [int(_taping)/60,int(_taping)%60]
	var w := Kit.text_w(Kit.NUM,text,15.0,k,0.04)/k+34.0
	_poly([Vector2(0,0),Vector2(w,0),Vector2(w-Kit.PLATE_CUT*0.6,22.0),Vector2(0,22.0)],k,Kit.PLATE)
	draw_circle(Vector2(12.0,11.0)*k,4.0*k,Color(LOST_C,0.55+0.45*absf(sin(_taping*3.0))))
	Kit.text(self,Kit.NUM,text,Vector2(24.0,11.0)*k,15.0,k,0.04,Kit.CREAM,0.0,1.0)
	# Held: a coral bar fills under it, and at full the line is scrapped.
	if _scrap > 0.0:
		_poly([Vector2(0,24.0),Vector2(w*_scrap,24.0),Vector2(w*_scrap,28.0),Vector2(0,28.0)],k,LOST_C)
		Kit.text(self,Kit.MED,"SCRAP",Vector2(w+8.0,11.0)*k,12.0,k,0.08,LOST_C,0.0,1.0)

## Out of touch: a short slanted bar draining as the grace runs out.
func _draw_drain(k: float) -> void:
	var a := _drain_a
	var len := 64.0
	var h := 5.0
	var y := -10.0
	var dx := Kit.SKEW*h*0.5
	_poly([Vector2(dx,y),Vector2(len+dx,y),Vector2(len-dx,y+h),Vector2(-dx,y+h)],k,Color(Kit.NIGHT,0.45*a))
	var lw := len*_drain
	if lw > 0.5: _poly([Vector2(dx,y),Vector2(lw+dx,y),Vector2(lw-dx,y+h),Vector2(-dx,y+h)],k,Color(LOST_C.lerp(Kit.CREAM,_drain),0.95*a))

func _poly(pts: Array, k: float, col: Color) -> void:
	if col.a <= 0.003: return
	var p := PackedVector2Array()
	for v: Vector2 in pts: p.append(v*k)
	draw_colored_polygon(p,col)
