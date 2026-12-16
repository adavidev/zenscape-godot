extends RefCounted
## Secondary motion in the figure's local frame. The wheels and the
## chase camera follow the driven path, independent of this spring.
var pitch := 0.0
var roll := 0.0
var heave := 0.0
var tips := 0.0
var nose := Vector2.ZERO
var _rate := Vector4.ZERO
var _clock := 0.0
var _travel := 0.0
var _last_height := NAN
var _last_rise := 0.0
var _last_speed := 0.0
var _loaded := false

func step(dt: float, plane: RefCounted, wheels: RefCounted, input: Dictionary, events: Dictionary) -> void:
	if dt <= 0.0: return
	var grounded: bool = wheels.on_ground()
	var speed := float(plane.speed)
	var turn := float(input.get("turn",0.0))
	var motor := float(plane.engine)
	var strain := float(wheels.strain)
	var moving := smoothstep(0.0,16.0,speed) if grounded else 0.0
	var running := motor*(0.35+0.65*maxf(strain,float(input.get("boost",0.0))))
	_clock = fmod(_clock+dt*(35.0+running*31.0),TAU*10.0)
	_travel = fmod(_travel+speed*dt,TAU*10.0)
	var shake := running*sin(_clock)
	nose = Vector2(cos(_clock*0.7)*running,shake)*0.006
	var drive := 0.0
	if grounded and _loaded:
		drive = clampf((speed-_last_speed)/dt/10.0,-1.0,1.0)
		# The sprung mass lags changes of vertical velocity over the turf.
		var rise := clampf((float(plane.position.y)-_last_height)/dt,-4.0,4.0)
		if wheels.time > 0.5: _rate.z -= (rise-_last_rise)*0.24
		_last_rise = rise
	else: _last_rise = 0.0
	_last_height = plane.position.y
	_last_speed = speed
	_loaded = grounded
	var lean := (turn*0.5+float(wheels.carve)*0.5)*moving
	var ripple := moving*(sin(_travel*1.4)+0.5*sin(_travel*2.3))
	var aim := Vector4(0.0,0.0,0.0,0.0)
	if grounded:
		aim.x = 0.086*drive-0.105*strain+0.014*ripple+0.009*shake
		aim.y = (0.20 if wheels.sliding else 0.31)*lean+0.014*moving*sin(_travel*1.9)+0.007*shake
		aim.z = -0.032*strain-0.012*absf(lean)+0.012*ripple+0.004*shake
		aim.w = -0.22*strain+0.09*ripple
	else:
		aim.w = clampf((float(plane.g_load)-1.0)*0.10,-0.22,0.48)
	if events.has("settled"):
		var impact := lerpf(0.35,1.0,float(events.settled.k))
		_rate += Vector4(-2.2,0.0,-2.1,-14.0)*impact
	if events.has("hit"): _rate.x -= 2.7
	if events.has("let_go"): _rate += Vector4(2.6,0.0,0.74,9.0)*float(events.let_go.strain)
	if events.has("drift_release"): _rate += Vector4(1.7,0.0,0.7,6.0)*float(events.drift_release)
	if events.has("lifted") or events.has("off_edge"): _rate += Vector4(1.1,0.0,0.55,12.0)
	# Pitch, roll, axle travel and wing bend settle at different rates.
	var pose := Vector4(pitch,roll,heave,tips)
	const OMEGA := Vector4(17.0,19.0,23.0,26.0)
	const DAMP := Vector4(0.70,0.60,0.70,0.40)
	var left := minf(dt,0.1)
	while left > 0.0:
		var h := minf(left,1.0/120.0)
		_rate += (OMEGA*OMEGA*(aim-pose)-2.0*DAMP*OMEGA*_rate)*h
		pose += _rate*h
		left -= h
	pitch = clampf(pose.x,-0.16,0.16)
	roll = clampf(pose.y,-0.34,0.34)
	heave = clampf(pose.z,-0.065,0.055)
	tips = clampf(pose.w,-0.6,0.65)
