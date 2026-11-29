extends Node3D
## The player in command of a warship (navy.gd ship): you ring the engine
## telegraph and put the rudder over, and the physics does the rest, so she
## takes a minute to get under way, carries her way when stopped, heels out
## of a turn and pitches into the swell. A chase camera rides with her.
##
## Keys: W/S ring the telegraph up or down a step (Full astern .. Flank), or
## under sail make or shorten sail,
## A/D put the rudder over while held (it comes back amidships when let go,
## unless Shift is held to leave it where it is), X stops the engines, C
## clears a man-of-war for action (battle ensigns) or stands her down, right
## mouse drags the camera round, the wheel zooms.

const Warship = preload("res://scripts/ships/warship.gd")

var navy: Node3D
var ship: Dictionary = {}
var camera: Camera3D
var active := false
var _orbit := Vector2(0.4, 0.22)
var _dist := 190.0
var _eye := Vector3.ZERO

func setup(fleet: Node3D) -> void:
	navy = fleet
	camera = Camera3D.new()
	camera.name = "ShipCamera"
	camera.fov = 55.0
	camera.near = 0.5
	camera.far = 14000.0
	add_child(camera)

func begin(s: Dictionary) -> void:
	ship = s
	s["was"] = s.order
	s.erase("anchor")       # she weighs
	s.order = {"kind": "helm"}
	_dist = clampf(float(s.body.hull.length) * 1.6, 28.0, 190.0)
	_eye = _want_eye()
	camera.current = true
	active = true
	_frame(1.0)

## Lets go: she goes back to her patrol. Returns [where she is, heading].
func end() -> Array:
	active = false
	if navy.has_method("release"): navy.release(ship)
	else: ship.order = ship.get("was", {"kind": "stop"})
	var b: RefCounted = ship.body
	return [b.origin(), b.yaw()]

func _physics_process(_dt: float) -> void:
	if not active or ship.is_empty(): return
	var b: RefCounted = ship.body
	var turn := 0.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): turn += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): turn -= 1.0
	if turn != 0.0: b.rudder_order = turn * Warship.RUDDER_MAX
	elif not Input.is_physical_key_pressed(KEY_SHIFT): b.rudder_order = 0.0

func _process(delta: float) -> void:
	if active: _frame(delta)

func _want_eye() -> Vector3:
	var b: RefCounted = ship.body
	var h: float = b.yaw() + _orbit.x
	var back := Vector3(sin(h), 0.0, cos(h))
	var p: Vector3 = (ship.model as Node3D).global_position
	var eye := p + back * cos(_orbit.y) * _dist + Vector3.UP * (sin(_orbit.y) * _dist + clampf(float(b.hull.length) * 0.08, 2.0, 10.0))
	# Over the sea's rest and the land (the patrol runs along cliffs): the eye
	# rises over any ground at it or halfway back to her.
	var mid := (eye + p) * 0.5
	var floor_y := maxf(navy.sea_y + 4.0, maxf(float(navy.ground.call(eye.x, eye.z)), float(navy.ground.call(mid.x, mid.z))) + 6.0)
	eye.y = maxf(eye.y, floor_y)
	return eye

func _frame(delta: float) -> void:
	_eye = _eye.lerp(_want_eye(), clampf(delta * 3.0, 0.0, 1.0))
	var at: Vector3 = (ship.model as Node3D).global_position + Vector3.UP * clampf(float(ship.body.hull.length) * 0.08, 2.0, 10.0)
	if (at - _eye).length() < 0.1: return
	camera.global_transform = Transform3D(Basis.looking_at(at - _eye, Vector3.UP), _eye)

## The helm's line for the HUD.
func status() -> String:
	var b: RefCounted = ship.body
	var r := rad_to_deg(b.rudder)
	return "%s  ·  %s  ·  %.1f kn  ·  rudder %s  ·  heel %.1f°  pitch %.1f°%s" % [b.name, b.order_name(), b.knots(),
		"amidships" if absf(r) < 1.0 else "%d° %s" % [roundi(absf(r)), "starboard" if r > 0.0 else "port"],
		rad_to_deg(b.heel()), rad_to_deg(b.trim()), "  ·  AGROUND" if b.grounded > 0.0 else ""]

func _unhandled_input(e: InputEvent) -> void:
	if not active: return
	var b: RefCounted = ship.body
	if e is InputEventKey and e.pressed and not e.echo:
		# Under sail W/S make and shorten sail a reef at a time; X furls.
		var sail_only: bool = not b.has_engine()
		if e.physical_keycode == KEY_W or e.physical_keycode == KEY_UP:
			if sail_only: b.sail_order = minf(b.sail_order + 0.25, 1.0)
			else: b.ring(b.telegraph + 1)
		elif e.physical_keycode == KEY_S or e.physical_keycode == KEY_DOWN:
			if sail_only: b.sail_order = maxf(b.sail_order - 0.25, 0.0)
			else: b.ring(b.telegraph - 1)
		elif e.physical_keycode == KEY_X:
			if sail_only: b.sail_order = 0.0
			else: b.ring(0)
		elif e.physical_keycode == KEY_C and String(ship.get("role", "")) == "navy":
			ship.battle = not bool(ship.get("battle", false))      # clear for action: battle ensigns
	if e is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_orbit.x -= e.relative.x * 0.005
		_orbit.y = clampf(_orbit.y + e.relative.y * 0.004, -0.05, 1.3)
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: _dist = maxf(_dist * 0.9, float(ship.body.hull.length) * 0.5 + 8.0)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _dist = minf(_dist * 1.1, 700.0)
