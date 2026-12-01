extends Node3D
## Fly mode for the island city: the engine's own little plane (scripts/
## sky_plane.gd, drawn by plane_figure.gd, chased by glide_camera.gd), flown
## over the island with the flight game's controls, so the islands can be
## explored from the air. `begin` takes off from a point, `end` puts it away
## and hands back where it was, for the city camera to pick up from.
##
## Keys (as the flight game): W/S or the stick pitch (W noses down), A/D
## bank and turn, Space or RT boost, Shift or LT brake, Q/E lean on a knife
## edge (double-tap rolls), the right mouse looks round.

const SkyPlane = preload("res://scripts/sky_plane.gd")
const PlaneFigure = preload("res://scripts/plane_figure.gd")
const PlaneGroundScale = preload("res://scripts/plane_ground_scale.gd")
const GlideCamera = preload("res://scripts/glide_camera.gd")
const Pad = preload("res://scripts/pad.gd")

const DOUBLE_TAP := 0.3
## How high over the city camera's pivot the plane takes off (m).
const TAKEOFF_LIFT := 45.0
## How far past the island's edge (m) the plane is turned home.
const FENCE_PAD := 250.0

var map: RefCounted
var plane: RefCounted
var figure: Node3D
var chase: RefCounted
var camera: Camera3D
var scale_k := PlaneGroundScale.new()
var active := false
var _roll_asked := 0.0
var _tap_dir := 0.0
var _tap_at := 0

func setup(island_map: RefCounted) -> void:
	map = island_map
	Pad.ensure()
	camera = Camera3D.new()
	camera.name = "FlyCamera"
	camera.fov = GlideCamera.FOV
	camera.near = 0.2
	camera.far = 12000.0
	add_child(camera)
	figure = PlaneFigure.new()
	figure.name = "Plane"
	figure.visible = false
	add_child(figure)

## Takes off from over `at`, nose on `heading` (rad, the plane's own: 0 flies -z).
func begin(at: Vector3, heading: float) -> void:
	plane = SkyPlane.new()
	plane.use_flight_speed()
	plane.floor_y = map.sea_y - 15.0
	plane.water = map.sea_y
	plane.ceiling_y = map.sea_y + 450.0
	plane.stone = func(_p: Vector3) -> bool: return true
	plane.fence = _fence
	var from := Vector3(at.x, maxf(float(ground(at)), map.sea_y) + TAKEOFF_LIFT, at.z)
	plane.launch(from, heading, plane.cruise(), false)
	figure.reset(plane)
	figure.visible = true
	scale_k.reset(false)
	chase = GlideCamera.new()
	chase.framed = true
	chase.size = scale_k.size()
	chase.lift = scale_k.lift()
	chase.reset(plane, from + (-plane.forward() * GlideCamera.BACK.x + Vector3.UP * GlideCamera.UP.x) * scale_k.size(), camera.fov)
	camera.current = true
	active = true
	_frame(0.0)

## Puts the plane away; returns where it was (on the ground under it) and its heading.
func end() -> Array:
	active = false
	figure.visible = false
	var p: Vector3 = plane.position
	p.y = maxf(float(ground(p)), map.sea_y)
	return [p, float(plane.heading)]

## The ground under `p` for the plane: the island's heights, the sea round it.
func ground(p: Vector3) -> Variant:
	return maxf(map.ground_y(p.x, p.z), map.sea_y - 30.0)

## Past the island (and FENCE_PAD round it) the plane is eased back towards its middle.
func _fence(p: Vector3, _heading: float) -> Vector2:
	var r: Rect2 = map.world_rect()
	var out := maxf(maxf(r.position.x - p.x, p.x - r.end.x), maxf(r.position.y - p.z, p.z - r.end.y))
	if out <= 0.0: return Vector2.ZERO
	var c := r.get_center()
	# The plane's heading 0 flies -z, so atan2 of the way home is taken as (-x, -z).
	var home := atan2(-(c.x - p.x), -(c.y - p.z))
	return Vector2(clampf(out / FENCE_PAD, 0.0, 1.0), home)

func _physics_process(delta: float) -> void:
	if not active: return
	var g := Callable(self, "ground")
	plane.step(delta, _plane_input(), g)
	figure.update(delta, plane, 0.0, g, false)
	scale_k.apply(figure)
	_frame(delta)

func _frame(delta: float) -> void:
	var right := Pad.stick(&"look_left", &"look_right", &"look_up", &"look_down")
	if right != Vector2.ZERO: chase.turn(Vector2(-right.x, -right.y) * 2.5 * maxf(delta, 0.0))
	chase.free_held = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or right != Vector2.ZERO
	chase.step(delta, plane, 0.0, _solid)
	var way: Vector3 = chase.look - chase.eye
	if way.length() < 0.01: way = plane.forward()
	camera.global_transform = Transform3D(Basis.looking_at(way, Vector3.UP), chase.eye)
	if chase.roll != 0.0: camera.rotate_object_local(Vector3.BACK, chase.roll)
	camera.fov = chase.fov

func _solid(p: Vector3) -> bool:
	return p.y < float(ground(p)) + 0.5

func _unhandled_input(e: InputEvent) -> void:
	if not active: return
	if e is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		chase.turn(-e.relative * 0.004)
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_Q: _lean_tapped(-1.0)
		elif e.physical_keycode == KEY_E: _lean_tapped(1.0)

## The plane's input from the keys and pad, as the flight game's.
func _plane_input() -> Dictionary:
	var stick := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var keys := (1.0 if Input.is_key_pressed(KEY_E) else 0.0) - (1.0 if Input.is_key_pressed(KEY_Q) else 0.0)
	var input := {
		"turn": stick.x, "pitch": stick.y, "look": Vector2.ZERO,
		"boost": Input.get_action_strength(&"fly_boost"), "brake": Input.get_action_strength(&"fly_brake"),
		"lean": clampf(keys + Input.get_action_strength(&"fly_lean_right") - Input.get_action_strength(&"fly_lean_left"), -1.0, 1.0),
		"roll": _roll_asked,
	}
	_roll_asked = 0.0
	return input

func _lean_tapped(dir: float) -> void:
	var now := Time.get_ticks_msec()
	if dir == _tap_dir and now - _tap_at <= int(DOUBLE_TAP * 1000.0):
		_roll_asked = dir
		_tap_dir = 0.0
	else:
		_tap_dir = dir
		_tap_at = now
