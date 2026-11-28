extends Camera3D
## The city builder's camera: a pivot on the ground looked at from a boom.
## WASD or arrows (or the screen edge) pan, Q/E turn, the wheel or Z/C zoom,
## the middle mouse drags. The pivot is held inside `bounds` (world XZ) and
## rides the ground through `ground` (Callable(x, z) -> world Y).

const PAN_SPEED := 0.9   # boom lengths a second
const TURN_SPEED := 1.6  # radians a second
const ZOOM_MIN := 30.0
const ZOOM_MAX := 420.0
const PITCH_NEAR := deg_to_rad(38.0)
const PITCH_FAR := deg_to_rad(62.0)
const EDGE := 6

var pivot := Vector3.ZERO
var yaw := deg_to_rad(30.0)
var boom := 160.0
var bounds := Rect2(-400, -400, 800, 800)
var ground: Callable
var edge_pan := false
var _boom_to := 160.0
var _dragging := false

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

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: _boom_to = clampf(_boom_to * 0.88, ZOOM_MIN, ZOOM_MAX)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _boom_to = clampf(_boom_to / 0.88, ZOOM_MIN, ZOOM_MAX)
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_MIDDLE:
		_dragging = e.pressed
	if e is InputEventMouseMotion and _dragging:
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var k := boom * 0.0022
		pivot -= (right * e.relative.x - fwd * e.relative.y) * k

func _process(delta: float) -> void:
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
	if move != Vector2.ZERO:
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		pivot += (right * move.x + fwd * move.y).normalized() * boom * PAN_SPEED * delta
	boom = lerpf(boom, _boom_to, clampf(delta * 8.0, 0.0, 1.0))
	_place()

func _place() -> void:
	pivot.x = clampf(pivot.x, bounds.position.x, bounds.end.x)
	pivot.z = clampf(pivot.z, bounds.position.y, bounds.end.y)
	if ground.is_valid(): pivot.y = maxf(float(ground.call(pivot.x, pivot.z)), -40.0)
	var t := inverse_lerp(ZOOM_MIN, ZOOM_MAX, boom)
	var pitch := lerpf(PITCH_NEAR, PITCH_FAR, t)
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
