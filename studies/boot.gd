extends Node
## The game's first scene (project.godot's main scene, tools/play.py's
## default): the loading screen up at once (scripts/endless/ui/loading_screen.gd),
## the flight's scene and everything it needs loaded on a thread under it,
## then the change into it, the screen staying over its build and its first
## frames. Headless, or with --loading=0, the flight's scene opens straight
## away as before.

const SCENE := "res://studies/endless_flight.tscn"
const LoadingScreen = preload("res://scripts/endless/ui/loading_screen.gd")

var _screen: Node
var _asked := false

func _ready() -> void:
	if DisplayServer.get_name() == "headless" or "--loading=0" in OS.get_cmdline_user_args():
		get_tree().change_scene_to_file.call_deferred(SCENE)
		return
	_screen = LoadingScreen.ensure(get_tree())

func _process(_delta: float) -> void:
	if _screen == null: return
	# One frame drawn with the screen up before the thread starts.
	if not _asked:
		if Engine.get_frames_drawn() < 1: return
		_asked = true
		var err := ResourceLoader.load_threaded_request(SCENE,"",true)
		if err != OK:
			push_warning("boot: threaded load refused (%d), loading in place" % err)
			get_tree().change_scene_to_file(SCENE)
		return
	var got := []
	var status := ResourceLoader.load_threaded_get_status(SCENE,got)
	if not got.is_empty(): _screen.loaded(float(got[0]))
	match status:
		ResourceLoader.THREAD_LOAD_LOADED:
			_screen.loaded(1.0)
			set_process(false)
			get_tree().change_scene_to_packed(ResourceLoader.load_threaded_get(SCENE))
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_error("boot: %s failed to load" % SCENE)
			set_process(false)
			get_tree().change_scene_to_file(SCENE)
