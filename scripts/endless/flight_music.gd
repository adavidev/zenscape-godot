extends AudioStreamPlayer
## One miniature at a time. Count silence only while flying, so the menu
## and a long stop on the ground never queue a burst of music on takeoff.
const OPEN := ["paper","lichen","drift","veil","rain"]
const HIGH := ["lift","halo"]
const COAST := ["shoal","tide"]
const STONE := ["hinge","hollow"]
const TRACKS := {
	"paper":preload("res://assets/audio/music/paper.ogg"),
	"lichen":preload("res://assets/audio/music/lichen.ogg"),
	"drift":preload("res://assets/audio/music/drift.ogg"),
	"veil":preload("res://assets/audio/music/veil.ogg"),
	"rain":preload("res://assets/audio/music/rain.ogg"),
	"lift":preload("res://assets/audio/music/lift.ogg"),
	"halo":preload("res://assets/audio/music/halo.ogg"),
	"shoal":preload("res://assets/audio/music/shoal.ogg"),
	"tide":preload("res://assets/audio/music/tide.ogg"),
	"hinge":preload("res://assets/audio/music/hinge.ogg"),
	"hollow":preload("res://assets/audio/music/hollow.ogg"),
}

var _rng := RandomNumberGenerator.new()
var _recent: Array[String] = []
var _silence := 6.0
var _stone_left := 0.0
var current := ""

func _ready() -> void:
	_rng.randomize()
	volume_db = -10.0

func step(delta: float, airborne: bool, enclosed: bool, clearance: float, water: float) -> void:
	if not airborne:
		_stone_left = 0.0
		return
	# A passage can be brief. Let its phrase arrive just beyond the exit.
	_stone_left = 6.0 if enclosed else maxf(0.0,_stone_left-delta)
	if playing: return
	_silence -= delta
	if _silence > 0.0: return
	var choices := OPEN.duplicate()
	if _recent.is_empty():
		choices = ["paper"]
	elif _stone_left > 0.0:
		choices = STONE.duplicate()
	elif _rng.randf() < 0.65:
		if water > 0.28: choices = COAST.duplicate()
		elif clearance > 90.0: choices = HIGH.duplicate()
	for title in _recent: choices.erase(title)
	if choices.is_empty():
		choices = OPEN.duplicate()
		for title in _recent: choices.erase(title)
	current = choices[_rng.randi_range(0,choices.size()-1)]
	_recent.append(current)
	if _recent.size() > 3: _recent.pop_front()
	stream = TRACKS[current]
	play()
	_silence = _rng.randf_range(17.0,41.0)
