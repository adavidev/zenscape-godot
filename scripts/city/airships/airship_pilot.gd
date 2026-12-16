extends Node3D
## The player at the helm of an airship (airships.gd ship): a slow, steady
## flyer that holds its height, with a chase camera behind it. `begin` takes
## the helm of a ship the fleet gave over (fleet.take_helm); `end` lets go and
## hands back where it is, for the city camera to pick up from.
##
## Keys: W/S ahead and astern, A/D turn, Space rise, Shift or C sink, hold
## Ctrl for full speed, right mouse drags the camera round, the wheel zooms.
## She is carried on the wind: crab into it to hold a course.

const CRUISE := 38.0        ## m/s ahead
const FULL := 75.0          ## m/s with Ctrl held
const ASTERN := 12.0
const ACCEL := 22.0
const TURN_RATE := 0.9      ## rad/s at speed
const LIFT_RATE := 14.0     ## m/s up or down
const GROUND_CLEAR := 9.0
const FENCE_PAD := 450.0

var map: RefCounted
var ship: Dictionary = {}
## The wind (world x, z; m/s, the way the air goes; the launcher sets it):
## she is carried on it, and weathercocks nose into it when slow.
var wind := Vector2.ZERO
var camera: Camera3D
var active := false
var speed := 0.0
var climb := 0.0
var _turn := 0.0
var _orbit := Vector2(0.0, 0.32)   # yaw offset, pitch (rad)
var _dist := 62.0
var _eye := Vector3.ZERO

func setup(island_map: RefCounted) -> void:
	map = island_map
	camera = Camera3D.new()
	camera.name = "HelmCamera"
	camera.fov = 62.0
	camera.near = 0.3
	camera.far = 12000.0
	add_child(camera)

func begin(s: Dictionary) -> void:
	ship = s
	speed = 0.0
	climb = 0.0
	_orbit = Vector2(0.0, 0.32)
	_eye = _want_eye()
	camera.current = true
	active = true
	_frame(1.0)

## Lets go of the helm; returns [where it is over the ground, heading].
func end() -> Array:
	active = false
	var p: Vector3 = ship.pos
	p.y = maxf(map.ground_y(p.x, p.z), map.sea_y)
	return [p, float(ship.heading)]

func _physics_process(delta: float) -> void:
	if not active or ship.is_empty(): return
	var ahead := Input.get_action_strength(&"move_forward") - Input.get_action_strength(&"move_back")
	var turn := Input.get_action_strength(&"move_right") - Input.get_action_strength(&"move_left")
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): ahead = maxf(ahead, 1.0)
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): ahead = minf(ahead, -1.0)
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): turn = maxf(turn, 1.0)
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): turn = minf(turn, -1.0)
	var up := (1.0 if Input.is_physical_key_pressed(KEY_SPACE) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_physical_key_pressed(KEY_C) else 0.0)
	var top := FULL if Input.is_physical_key_pressed(KEY_CTRL) else CRUISE
	var want := top * ahead if ahead >= 0.0 else ASTERN * ahead
	speed = move_toward(speed, want, ACCEL * delta)
	climb = move_toward(climb, up * LIFT_RATE, LIFT_RATE * 2.0 * delta)
	# It turns on the spot slowly, faster under way.
	_turn = lerpf(_turn, -turn * TURN_RATE * (0.45 + 0.55 * minf(absf(speed) / CRUISE, 1.0)), clampf(delta * 3.0, 0.0, 1.0))
	# Her fins weathercock her: slow, the nose comes round into the wind.
	if wind.length() > 0.5:
		var into := atan2(wind.x, wind.y)
		var off := wrapf(into - float(ship.heading), -PI, PI)
		_turn += sin(off) * 0.08 * (1.0 - 0.7 * minf(absf(speed) / CRUISE, 1.0)) * delta * 3.0
	ship.heading = wrapf(float(ship.heading) + _turn * delta, -PI, PI)
	var fwd := Vector3(-sin(float(ship.heading)), 0.0, -cos(float(ship.heading)))
	var p: Vector3 = ship.pos
	p += fwd * speed * delta + Vector3(wind.x, 0.0, wind.y) * delta
	p.y += climb * delta
	var floor_y := maxf(map.ground_y(p.x, p.z), map.sea_y) + GROUND_CLEAR
	p.y = clampf(p.y, floor_y, map.sea_y + 520.0)
	# Past the islands (and FENCE_PAD round them) it is held back.
	var r: Rect2 = map.world_rect().grow(FENCE_PAD)
	p.x = clampf(p.x, r.position.x, r.end.x)
	p.z = clampf(p.z, r.position.y, r.end.y)
	ship.pos = p
	_frame(delta)

func _want_eye() -> Vector3:
	var h := float(ship.heading) + _orbit.x
	var back := Vector3(sin(h), 0.0, cos(h))
	var p: Vector3 = ship.pos
	var eye := p + back * cos(_orbit.y) * _dist + Vector3.UP * (sin(_orbit.y) * _dist + 4.0)
	eye.y = maxf(eye.y, maxf(map.ground_y(eye.x, eye.z), map.sea_y) + 3.0)
	return eye

func _frame(delta: float) -> void:
	_eye = _eye.lerp(_want_eye(), clampf(delta * 4.0, 0.0, 1.0))
	var at: Vector3 = ship.pos + Vector3.UP * 2.0
	if (at - _eye).length() < 0.1: return
	camera.global_transform = Transform3D(Basis.looking_at(at - _eye, Vector3.UP), _eye)

func _unhandled_input(e: InputEvent) -> void:
	if not active: return
	if e is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_orbit.x -= e.relative.x * 0.005
		_orbit.y = clampf(_orbit.y + e.relative.y * 0.004, -0.2, 1.3)
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: _dist = maxf(_dist * 0.9, 28.0)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _dist = minf(_dist * 1.1, 220.0)
