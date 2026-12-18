extends Camera3D
## The city builder's camera: a pivot on the ground looked at from a boom.
## WASD or arrows (or the screen edge) pan, Q/E turn, the wheel (towards the
## cursor) or Z/C zoom, the middle mouse drags the ground, the right mouse
## dragged turns and tilts the view. `glide_to` flies the pivot somewhere. The pivot is held inside `bounds` (world XZ) and
## rides the ground through `ground` (Callable(x, z) -> world Y).

const PAN_SPEED := 0.9   # boom lengths a second
const TURN_SPEED := 1.6  # radians a second
const ZOOM_MIN := 30.0
const ZOOM_MAX := 1600.0
const PITCH_NEAR := deg_to_rad(38.0)
const PITCH_FAR := deg_to_rad(72.0)
const TILT_MIN := deg_to_rad(18.0)
const TILT_MAX := deg_to_rad(86.0)
## How long a glide_to takes (s), and how quickly a pan eases in and out.
const GLIDE_TIME := 1.1
const PAN_EASE := 9.0
const EDGE := 6

var pivot := Vector3.ZERO
var yaw := deg_to_rad(30.0)
var boom := 160.0
var bounds := Rect2(-400, -400, 800, 800)
var ground: Callable
var edge_pan := false
var _boom_to := 160.0
var _dragging := false
## Right mouse: held, and whether it has dragged (so a plain right click can still cancel).
var _orbiting := false
var orbited := false
## The tilt the right drag adds over the zoom's own pitch.
var _tilt := 0.0
var _pan_vel := Vector3.ZERO
var _glide_from := Vector3.ZERO
var _glide_to := Vector3.ZERO
var _glide_t := -1.0

func _ready() -> void:
	fov = 45.0
	near = 0.5
	far = 12000.0
	_boom_to = boom

func look_at_point(p: Vector3, distance := -1.0) -> void:
	pivot = p
	if distance > 0.0:
		boom = distance
		_boom_to = distance
	_place()

## Flies the pivot to `p` over GLIDE_TIME, zooming to `distance` if given.
func glide_to(p: Vector3, distance := -1.0) -> void:
	_glide_from = pivot
	_glide_to = p
	_glide_t = 0.0
	if distance > 0.0: _boom_to = clampf(distance, ZOOM_MIN, ZOOM_MAX)

func _unhandled_input(e: InputEvent) -> void:
	if not current: return
	if e is InputEventMouseButton and e.pressed:
		var zoom := 0.0
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: zoom = 0.85
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom = 1.0 / 0.85
		if zoom != 0.0:
			var was := _boom_to
			_boom_to = clampf(_boom_to * zoom, ZOOM_MIN, ZOOM_MAX)
			# Zoom towards (or away from) the point under the cursor.
			var hit: Variant = ground_hit(e.position)
			if hit != null and _glide_t < 0.0:
				var k := 1.0 - _boom_to / was
				pivot += Vector3((hit as Vector3).x - pivot.x, 0.0, (hit as Vector3).z - pivot.z) * k
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_MIDDLE:
		_dragging = e.pressed
		_glide_t = -1.0
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT:
		_orbiting = e.pressed
		if e.pressed: orbited = false
	if e is InputEventMouseMotion and _orbiting:
		if e.relative.length() > 0.5: orbited = true
		yaw -= e.relative.x * 0.006
		_tilt = clampf(_tilt + e.relative.y * 0.004, -0.8, 0.8)
	if e is InputEventMouseMotion and _dragging:
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var k := boom * 0.0022
		pivot -= (right * e.relative.x - fwd * e.relative.y) * k

func _process(delta: float) -> void:
	if not current: return
	var move := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): move.y += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): move.y -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): move.x += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): move.x -= 1.0
	if edge_pan and get_viewport() != null:
		var m := get_viewport().get_mouse_position()
		var size := get_viewport().get_visible_rect().size
		if m.x < EDGE: move.x -= 1.0
		elif m.x > size.x - EDGE: move.x += 1.0
		if m.y < EDGE: move.y += 1.0
		elif m.y > size.y - EDGE: move.y -= 1.0
	if Input.is_physical_key_pressed(KEY_Q): yaw += TURN_SPEED * delta
	if Input.is_physical_key_pressed(KEY_E): yaw -= TURN_SPEED * delta
	if Input.is_physical_key_pressed(KEY_Z): _boom_to = clampf(_boom_to * (1.0 - delta), ZOOM_MIN, ZOOM_MAX)
	if Input.is_physical_key_pressed(KEY_C): _boom_to = clampf(_boom_to * (1.0 + delta), ZOOM_MIN, ZOOM_MAX)
	var want := Vector3.ZERO
	if move != Vector2.ZERO:
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		want = (right * move.x + fwd * move.y).normalized() * boom * PAN_SPEED
		if Input.is_physical_key_pressed(KEY_SHIFT): want *= 2.5
		_glide_t = -1.0
	_pan_vel = _pan_vel.lerp(want, clampf(delta * PAN_EASE, 0.0, 1.0))
	pivot += _pan_vel * delta
	if _glide_t >= 0.0:
		_glide_t = minf(_glide_t + delta / GLIDE_TIME, 1.0)
		var t := _glide_t * _glide_t * (3.0 - 2.0 * _glide_t)
		pivot = _glide_from.lerp(_glide_to, t)
		if _glide_t >= 1.0: _glide_t = -1.0
	boom = lerpf(boom, _boom_to, clampf(delta * 8.0, 0.0, 1.0))
	_place()

func _place() -> void:
	pivot.x = clampf(pivot.x, bounds.position.x, bounds.end.x)
	pivot.z = clampf(pivot.z, bounds.position.y, bounds.end.y)
	if ground.is_valid(): pivot.y = maxf(float(ground.call(pivot.x, pivot.z)), -40.0)
	var t := inverse_lerp(ZOOM_MIN, ZOOM_MAX, boom)
	var pitch := clampf(lerpf(PITCH_NEAR, PITCH_FAR, t) + _tilt, TILT_MIN, TILT_MAX)
	var back := Vector3(sin(yaw), 0.0, cos(yaw)) * cos(pitch) * boom
	global_position = pivot + back + Vector3.UP * sin(pitch) * boom
	look_at(pivot, Vector3.UP)

## The ground point under a screen position, marched along the view ray.
func ground_hit(screen: Vector2) -> Variant:
	if not ground.is_valid(): return null
	var from := project_ray_origin(screen)
	var dir := project_ray_normal(screen)
	var step := 4.0
	var p := from
	var prev := p
	for i in 1200:
		p = from + dir * step * i
		var gy := float(ground.call(p.x, p.z))
		if p.y <= gy:
			# Refine between the last two samples.
			var a := prev
			var b := p
			for k in 8:
				var m := (a + b) * 0.5
				if m.y <= float(ground.call(m.x, m.z)): b = m
				else: a = m
			return b
		prev = p
	return null
