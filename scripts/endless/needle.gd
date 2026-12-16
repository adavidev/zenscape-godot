extends RefCounted
## The Needle follows an ordinary flight or a marked line, without taking control.
const Runner = preload("res://scripts/endless/bridge_visitor.gd")
const BRIDGE := Vector3(-705,69,7500)
const STAMP := "needle_fans"
const REWARDS := [1,3]
const SEATS := [Vector3(-538,69,7506.7),Vector3(-542,69,7506.3),Vector3(-523,69,7506.6)]
var earned := 0
var pending := 0
var _book
var _visitors: Node3D
var _message := ""
var _remaining := 0.0
var _nearby := false

func setup(book, visitors: Node3D) -> void:
	_book = book
	_visitors = visitors
	_gather(clampi(int(book.tally.get(STAMP,0)),0,SEATS.size()))

func _gather(total: int) -> void:
	while earned < total:
		var person := Runner.new()
		_visitors.add_child(person)
		person.position = SEATS[earned]
		person.scale = Vector3.ONE*[0.009,0.0104,0.0086][earned]
		person.shell_color = Color(["df5136","e4a331","477db7"][earned])
		person.trim_color = person.shell_color.darkened(0.38)
		person.time = 1.8+earned*2.35
		person.build()
		earned += 1

func reset() -> void:
	pending = 0
	_nearby = false
	_remaining = 0.0

func thread() -> void:
	if pending != 0 or earned == REWARDS.back(): return
	pending = REWARDS[0]
	_show("Arch cleared   ·   Land and stop for 1 fan   ·   Breach for 2 more" if earned == 0 else "Arch cleared   ·   Breach the wall for 2 more fans",6.0)

func _show(text: String, duration: float) -> void:
	_message = text
	_remaining = duration

func hint() -> String:
	return _message if _remaining > 0.0 else ""

func step(dt: float, p: Vector3, events: Dictionary, landed: bool) -> void:
	_remaining -= dt
	if events.has("crash"):
		reset()
		return
	var close := absf(p.z-BRIDGE.z)<345 and p.x>BRIDGE.x-20 and p.x<BRIDGE.x+404 and absf(p.y-BRIDGE.y)<110
	if close and not _nearby and pending == 0 and _remaining <= 0:
		if earned == 0:
			_show("Thread an arch, then land and stop   ·   +1 fan",6.0)
		elif earned == 1:
			_show("1 fan   ·   Thread, breach, then stop   ·   +2 fans",6.0)
		else:
			_show("Complete   ·   3 fans at the aqueduct",3.0)
	_nearby = close
	if events.has("breach") and pending == REWARDS[0]:
		pending = REWARDS[1]
		_show("Land and stop   ·   +%d fans"%[pending-earned],9.0)
	if not landed: return
	var gain := pending-earned
	pending = 0
	if gain <= 0: return
	_book.count(STAMP,gain)
	_book.count("fans",gain)
	_book.save()
	_gather(earned+gain)
	var reward := "+1 fan" if gain == 1 else "+%d fans"%gain
	_show("%s   ·   %s at the aqueduct"%[reward,"Your first spectator" if earned == 1 else "3 fans"],8.0)
