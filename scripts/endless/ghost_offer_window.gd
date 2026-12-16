extends Control
## The ghost line's window (ghost_lines.gd `offer`): landed and stopped inside
## the ring round a waiting ghost (ghost_ring.gd), a cream slip slides in at the
## right of the screen, where the landing slip (ui/landing_slip.gd) hangs, in
## its kit: GHOST LINE over the line's title, its length, the best flown on it
## (or not flown yet), and under it the one prompt, Enter (pad A) fly this
## line. `accept` in ghost_lines.gd takes the key.
##
## While it is up, or fading, the landing slip is held back (its `held`);
## rolling out of the ring takes the window away and the slip comes back.
## Accepting drops the slip for good (ghost_lines.gd `accept`).

const Kit = preload("res://scripts/endless/ui/ui_kit.gd")
const Pad = preload("res://scripts/pad.gd")
## The prompt: [keys, pad, word].
const PROMPT := [["Enter","A","fly this line"]]
## Width, gap from the right, where its middle sits down the screen (the
## landing slip's own numbers).
const WIDTH := 300.0
const RIGHT := 28.0
const MIDDLE := 0.45
const FADE_OUT := 0.14
## Parts, mock px tall.
const H_TOP := 38.0
const H_TITLE := 30.0
const H_ROW := 23.0
const H_FOOT := 12.0
const STAGGER := 0.05

var _game: Node
var _info := {}
var _want := false
var _a := 0.0
var _t := 0.0

func _init() -> void:
	name = "GhostOfferWindow"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	# Its hiding under the pause menu holds while the tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	Pad.hub.device_changed.connect(_device_changed)

func _exit_tree() -> void:
	if Pad.hub.device_changed.is_connected(_device_changed): Pad.hub.device_changed.disconnect(_device_changed)

func _device_changed(_pad: bool) -> void:
	queue_redraw()

func _process(_delta: float) -> void:
	# Under the pause menu (or any overlay) it goes at once.
	if _a > 0.0 and _game != null and (_game.overlay != null or get_tree().paused):
		_a = 0.0
		_want = false
		visible = false
		_hold(false)

## Drawn now (for drivers).
func shown() -> bool:
	return visible and _a > 0.01

## What it says now (for drivers): {title, secs, best}.
func info() -> Dictionary:
	return _info

## One frame (ghost_lines.gd's step).
func step(delta: float, game: Node, lines: Node) -> void:
	_game = game
	var want: bool = lines.offer and game.overlay == null
	if want:
		if not _want: _t = 0.0
		_info = lines.offer_info()
		_a = 1.0
		_t += delta
	else: _a = maxf(_a-delta/FADE_OUT,0.0)
	_want = want
	visible = _a > 0.0
	_hold(visible)
	if visible: queue_redraw()

## The landing slip held back while this is up.
func _hold(on: bool) -> void:
	if _game == null: return
	var s: Object = _game.get("summary")
	if s != null and "held" in s: s.set("held",on)

func _draw() -> void:
	if _info.is_empty() or _a <= 0.003: return
	var k := Kit.scale_of(size)
	var h := H_TOP+H_TITLE+H_ROW*2.0+H_FOOT
	var w := WIDTH*k
	var arrive := Kit.slip_in(_t)
	var a := arrive.y*_a
	var x := size.x-RIGHT*k-w+arrive.x*k+(1.0-_a)*Kit.SLIP_CUT*k
	var r := Rect2(roundf(x),roundf(maxf((size.y-h*k)*MIDDLE,32.0*k)),w,h*k)
	Kit.slip(self,r,k,a)
	var left := r.position.x+Kit.LABEL_X*k
	var right := r.end.x-Kit.VALUE_PAD*k
	var y := r.position.y
	# GHOST LINE, and whose it is on the right.
	var pa := _part_a(0,a)
	var who := _who()
	var ww := Kit.text_w(Kit.MED,who,10.5,k,0.14)
	Kit.head(self,r,y+8.0*k,k,"Ghost line",30.0,0.0,Kit.VALUE_PAD+10.0+ww/k,pa)
	Kit.text(self,Kit.MED,who,Vector2(right,y+23.0*k),10.5,k,0.14,Kit.DIM,1.0,pa)
	y += H_TOP*k
	# The title.
	pa = _part_a(1,a)
	var title := _title()
	var tw := Kit.text_w(Kit.MED,title,15.0,k,0.06)
	Kit.text(self,Kit.MED,title,Vector2(left,y+H_TITLE*0.5*k),15.0*minf(1.0,(right-left)/maxf(tw,1.0)),k,0.06,Kit.INK,0.0,pa)
	y += H_TITLE*k
	# Its length and the best flown on it.
	pa = _part_a(2,a)
	var secs := roundi(float(_info.secs))
	_row(y,left,right,k,"LENGTH",("%d:%02d" % [secs/60,secs%60]) if secs >= 60 else ("%d s" % secs),true,pa)
	y += H_ROW*k
	pa = _part_a(3,a)
	var best := int(_info.best)
	if best >= 0: _row(y,left,right,k,"BEST",("%d%%" % best),true,pa)
	else: _row(y,left,right,k,"BEST","NOT FLOWN YET",false,pa)
	# The prompt under the slip, cut on its left like the landing slip's hint.
	var pairs := Kit.pick(PROMPT)
	if not pairs.is_empty(): Kit.prompts(self,pairs,Vector2(r.end.x-Kit.SLIP_CUT*k,r.end.y+10.0*k),k,true,true,_part_a(4,a))

func _part_a(i: int, a: float) -> float:
	return a*smoothstep(0.0,0.18,_t-0.06-STAGGER*i)

func _row(y: float, left: float, right: float, k: float, label: String, value: String, num: bool, a: float) -> void:
	var cy := y+H_ROW*0.5*k
	if num: Kit.text(self,Kit.NUM,value,Vector2(right,cy),15.0,k,0.0,Kit.INK,1.0,a)
	else: Kit.text(self,Kit.MED,value,Vector2(right,cy),11.0,k,0.12,Kit.DIM,1.0,a)
	Kit.text(self,Kit.MED,label,Vector2(left,cy),11.5,k,0.12,Kit.LAND,0.0,a)

## The title without its owner (shown in the head): "6 Dec 14:05", a
## sample's name.
func _title() -> String:
	var t := str(_info.title)
	var at := t.find(" · ")
	return t.substr(at+3) if at >= 0 else t

func _who() -> String:
	var t := str(_info.title)
	var at := t.find(" · ")
	return (t.left(at) if at >= 0 else "").to_upper()
