extends Node3D
## Valley mist at dawn (--valley-mist): a volume of mist pooled on the
## valley floors, along the river and over the lakes, marched per pixel at
## half size (valley_mist_effect.gd, shaders/valley_mist_march.glsl) and
## laid over the scene against the depth (shaders/valley_mist_composite.gdshader).
## The plane's trail carves a tube through it that widens and closes; as the
## morning goes on the lid drops and the layer breaks into patches, first
## where the ground lies in sun.
##
## Where it lies comes from the pool map (`bake`, after the shelved ground
## mist): per texel the pool's floor (the ground's low round it), how much
## mist the ground holds (how far it lies under the ground's mean round it,
## more over the river and the water), ground or river proximity, and whether the ground is
## in sun (a march over the heights toward the sun). Baked on a worker round
## the eye, the heights kept as the eye moves and only the strips it
## uncovers sampled.
##
## The default (--valley-mist=ribbons) keeps a thin valley layer and drifting river strands.
## --valley-mist uses the original pools, =always holds them at full, =0 disables mist.
## --valley-mist-depth=M sets the layer's depth over its floor (DEPTH); --valley-mist-density=X (1);
## --valley-mist-hours=A,B,C,D: in from A, full at B, burning from C, gone at D
## (HOURS); --valley-mist-res=full marches every pixel (half by default);
## --valley-mist-steps=N the most steps in the mist a ray takes (STEPS_IN);
## --valley-mist-clear=R[,K]: the plane thins the mist within R m of it and
## for a few seconds behind, by K (0..1) at most (CLEAR; off by default,
## 150 tried);
## --valley-mist-patch=A,B the pockets' cut (PATCH_CUT; -0.5,-0.1 was the
## first build's near-continuous cover).

const Field = preload("res://scripts/endless/land_field.gd")
const LaunchArgs = preload("res://scripts/launch_args.gd")
const CumulusNoise = preload("res://scripts/cumulus_noise.gd")
const Effect = preload("res://scripts/endless/valley_mist_effect.gd")

## The map: TEXELS a side over SIDE m, baked again once the eye is MOVE m
## from its middle. The bake's wide means change near the map's edge when it
## moves, so the map reaches well past REACH + MOVE: what the eye can see of
## it stays the same from one bake to the next (192 texels flipped distant
## pockets on and off each time).
const TEXELS := 256
const SIDE := 10240.0
const MOVE := 600.0
const DEPTH := 16.0
const DENSITY := 0.0193
const REACH := 3200.0
const HOURS := Vector4(4.2,5.2,7.4,10.6)
const STEPS := 64
const STEPS_IN := 22
## The pool (shelved ground mist): the ground's low within POOL texels against
## its mean within AROUND; mist from HOLLOW.x m under it, full at HOLLOW.y.
const POOL := 1
const AROUND := 20
const HOLLOW := Vector2(5.0,26.0)
## Only in the deep low ground: the pool's floor this far (m) under the
## ground's mean over WIDE texels round it, from DEEP.x, full at DEEP.y
## (the valleys under the mountains, not a hollow high on a shoulder).
const WIDE := 18
const DEEP := Vector2(25.0,90.0)
## The pockets: a noise PATCH m across; mist only where it passes PATCH_CUT
## (from .x, full at .y; lower both for more of the low ground under mist).
const PATCH := 900.0
const PATCH_CUT := Vector2(-0.2,0.0)
const STEEP := Vector2(0.18,0.32)
const WATER := 0.85
const RIVER := 0.8
## The sun's shade on the ground: looked for this many texels toward the sun.
const SHADE_REACH := 40
## The trail: a point every TRAIL_EVERY s, kept TRAIL_LIFE s; the tube's
## radius at first (m) and how it widens.
const TRAIL_EVERY := 0.45
const TRAIL_LIFE := 14.0
const TUBE := 11.0
const TUBE_GROW := 3.2
## The clearing round the plane: its radius (m) and how much it thins.
const CLEAR := Vector2(0.0,0.6)
const TRAIL := Effect.TRAIL
## Draw order: over the sea and the forest floor; under the clouds' sheet
## while the eye is above the mist, over it from inside.
const PRIORITY_ABOVE := -7
const PRIORITY_INSIDE := -6

var always := false
var ribbons := true
var hours := HOURS
var depth := DEPTH
var density_k := 1.0
var clear := CLEAR
var patch_cut := PATCH_CUT
var march_scale := 2
var steps_in := STEPS_IN
## The hour's state now: amount (0..1, coming in) and burn (0..1, going).
var amount := 0.0
var burn := 0.0
## False: the driver feeds the trail (feed) instead of the plane.
var auto_trail := true

var _seed := 0
var _world: RefCounted
var _game: Node
var _effect: Effect
var _quad: MeshInstance3D
var _mat: ShaderMaterial
var _camera: Camera3D
var _tex: ImageTexture
var _map_at := Vector4(0.0,0.0,SIDE,0.0)
var _next_at := Vector4.ZERO
var _top := -1e9
var _next_top := -1e9
var _task := -1
var _image: Image
var _shown: Image
var _field: RefCounted
var _h := PackedFloat32Array()
var _h_at := Vector2i.ZERO
var _river := PackedFloat32Array()
var _next_h := PackedFloat32Array()
var _next_river := PackedFloat32Array()
var _next_h_at := Vector2i.ZERO
var _sun_baked := Vector3.ZERO
var _next_sun := Vector3.ZERO
var _t := 0.0
var _frame := 0
var _trail: Array[Vector4] = []
var _since := 0.0
var _drift := Vector2.ZERO
## The first map fades the mist in over REVEAL s (it comes from a worker a
## while after the flight starts).
const REVEAL := 4.0
var _reveal := 0.0

static func wanted() -> bool:
	for a: String in LaunchArgs.user_args():
		if a == "--valley-mist" or a.begins_with("--valley-mist="): return a != "--valley-mist=0"
	return true

func setup(land_seed: int, world: RefCounted, game: Node) -> void:
	name = "ValleyMist"
	_seed = land_seed
	_world = world
	_game = game
	for a: String in LaunchArgs.user_args():
		if a == "--valley-mist" or a.begins_with("--valley-mist="):
			always = a == "--valley-mist=always"
			ribbons = a == "--valley-mist=ribbons"
		elif a.begins_with("--valley-mist-depth="): depth = clampf(float(a.get_slice("=",1)),2.0,120.0)
		elif a.begins_with("--valley-mist-density="): density_k = clampf(float(a.get_slice("=",1)),0.0,10.0)
		elif a.begins_with("--valley-mist-clear="):
			var c := a.get_slice("=",1).split(",")
			clear.x = clampf(float(c[0]),0.0,1000.0)
			if c.size() > 1: clear.y = clampf(float(c[1]),0.0,1.0)
		elif a.begins_with("--valley-mist-patch="):
			var c := a.get_slice("=",1).split(",")
			if c.size() == 2: patch_cut = Vector2(float(c[0]),float(c[1]))
		elif a.begins_with("--valley-mist-res="): march_scale = 1 if a.get_slice("=",1) == "full" else 2
		elif a.begins_with("--valley-mist-steps="): steps_in = clampi(int(a.get_slice("=",1)),4,96)
		elif a.begins_with("--valley-mist-hours="):
			var p := a.get_slice("=",1).split(",")
			if p.size() == 4: hours = Vector4(float(p[0]),float(p[1]),float(p[2]),float(p[3]))
	_tex = ImageTexture.new()
	if RenderingServer.get_rendering_device() == null: return # Headless: the map only.
	_effect = Effect.new()
	_effect.scale = march_scale
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/valley_mist_composite.gdshader")
	_mat.render_priority = PRIORITY_ABOVE
	_mat.set_shader_parameter(&"mist_light",_effect.light)
	_mat.set_shader_parameter(&"mist_dist",_effect.dist)
	_mat.set_shader_parameter(&"march_scale",float(march_scale))
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0,2.0)
	_quad = MeshInstance3D.new()
	_quad.name = "Composite"
	_quad.mesh = quad
	_quad.material_override = _mat
	_quad.extra_cull_margin = 16384.0
	_quad.sorting_offset = 100000.0
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.visible = false
	add_child(_quad)
	RenderingServer.frame_pre_draw.connect(_before_draw)

## The march's size follows the render's, after everything that may set the
## 3D scale this frame (dynamic_resolution.gd, the settings, the window).
func _before_draw() -> void:
	if not _effect.active or _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree(): return
	var viewport := _camera.get_viewport()
	var whole: Vector2i = viewport.get("size")
	# Cut, not rounded, as the renderer takes it.
	_effect.resize(Vector2i(Vector2(whole)*viewport.scaling_3d_scale))

func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_before_draw): RenderingServer.frame_pre_draw.disconnect(_before_draw)
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_detach()

## The hour's state: [amount, burn].
func state_at(h: float) -> Vector2:
	if always: return Vector2(1.0,0.0)
	if h < hours.x or h > hours.w: return Vector2(0.0,1.0)
	return Vector2(smoothstep(hours.x,hours.y,h),smoothstep(hours.z,hours.w,h))

func _process(delta: float) -> void:
	_t += delta
	_frame += 1
	var look: Node = _game.get("look") if _game != null else null
	var h: float = look.hour() if look != null else 12.0
	var st := state_at(h)
	amount = st.x
	burn = st.y
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var eye := cam.global_position
	var due := amount > 0.0 or state_at(fposmod(h+0.25,24.0)).x > 0.0
	if due: _keep_map(eye,_sun_dir(look))
	var show := amount > 0.001 and burn < 0.999 and _map_at.w > 0.5 and _effect != null
	if auto_trail and _game != null and _game.get("plane") != null: _trail_step(delta,_game.plane.position)
	if _effect == null: return
	if cam != _camera:
		_detach()
		_camera = cam
	if show: _attach()
	_effect.active = show and _effect.ready()
	# Shown once the march has drawn (its textures exist).
	_quad.visible = _effect.active and _effect.runs > 0
	if not _effect.active:
		_reveal = 0.0
		return
	_reveal = minf(_reveal+delta/REVEAL,1.0)
	_fill(cam,look,eye)
	# From inside (under the highest lid round here) over the clouds' sheet.
	var p := pool_at(eye.x,eye.z)
	var inside := eye.y < p.x+depth*1.4
	_mat.render_priority = PRIORITY_INSIDE if inside else PRIORITY_ABOVE
	_quad.global_position = eye

func _sun_dir(look: Node) -> Vector3:
	if look == null: return Vector3(0.3,0.5,0.0).normalized()
	var st: Dictionary = look.celestial.state
	return st.zs_sun_direction

static func _put4(p: PackedFloat32Array, at: int, v: Vector4) -> void:
	p[at] = v.x
	p[at+1] = v.y
	p[at+2] = v.z
	p[at+3] = v.w

func _fill(cam: Camera3D, look: Node, eye: Vector3) -> void:
	var p := _effect.params
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x/maxf(size.y,1.0)
	var tan_y := tan(deg_to_rad(cam.fov)*0.5)
	var tan_x := tan_y*aspect
	if cam.keep_aspect == Camera3D.KEEP_WIDTH:
		tan_x = tan_y
		tan_y = tan_x/aspect
	var xf := cam.global_transform
	_put4(p,0,Vector4(tan_x,tan_y,cam.near,cam.far))
	_put4(p,4,Vector4(xf.basis.x.x,xf.basis.x.y,xf.basis.x.z,1.0 if ribbons else 0.0))
	_put4(p,8,Vector4(xf.basis.y.x,xf.basis.y.y,xf.basis.y.z,0.0))
	_put4(p,12,Vector4(xf.basis.z.x,xf.basis.z.y,xf.basis.z.z,0.0))
	_put4(p,16,Vector4(eye.x,eye.y,eye.z,fmod(_t,1000.0)))
	var sun_dir := _sun_dir(look)
	var sun_col := Vector3(1.0,0.9,0.75)
	var sun_on := smoothstep(-0.03,0.06,sun_dir.y)
	var fill := Vector3(0.6,0.65,0.72)
	if look != null:
		var sun: DirectionalLight3D = look.get("sun")
		if sun != null:
			var c := sun.light_color.srgb_to_linear()*sun.light_energy
			sun_col = Vector3(c.r,c.g,c.b)
			if not sun.visible: sun_on = 0.0
		var env: Environment = look.get("environment")
		if env != null:
			var f := env.fog_light_color.srgb_to_linear()*env.fog_light_energy
			fill = Vector3(f.r,f.g,f.b)
	_put4(p,20,Vector4(sun_dir.x,sun_dir.y,sun_dir.z,sun_on))
	_put4(p,24,Vector4(sun_col.x,sun_col.y,sun_col.z,0.6))
	_put4(p,28,Vector4(fill.x,fill.y,fill.z,0.55))
	_put4(p,32,Vector4(_map_at.x,_map_at.y,_map_at.z,_top))
	_put4(p,36,Vector4(depth,DENSITY*density_k*amount*smoothstep(0.0,1.0,_reveal),burn,REACH))
	var wind: Vector2 = look.get("wind_direction") if look != null else Vector2.RIGHT
	_drift += wind*1.6*get_process_delta_time()
	_put4(p,40,Vector4(_drift.x,_drift.y,Field.SEA_Y,float(_frame%64)))
	_put4(p,56,Vector4(float(STEPS),float(steps_in),clear.x,clear.y))
	_put_trail(p)
	_effect.pool = RenderingServer.texture_get_rd_texture(_tex.get_rid())
	var noise := CumulusNoise.request()
	_effect.noise = RenderingServer.texture_get_rd_texture(noise.get_rid()) if noise != null else RID()

func _attach() -> void:
	if _camera == null: return
	var compositor := _camera.compositor
	if compositor == null:
		compositor = Compositor.new()
		_camera.compositor = compositor
	var effects := compositor.compositor_effects
	if not effects.has(_effect):
		effects.append(_effect)
		compositor.compositor_effects = effects

func _detach() -> void:
	if _camera == null or not is_instance_valid(_camera) or _camera.compositor == null: return
	var effects := _camera.compositor.compositor_effects
	if effects.has(_effect):
		effects.erase(_effect)
		_camera.compositor.compositor_effects = effects

# --- The trail ------------------------------------------------------------------

## A point of the plane's trail (for a driver that moves its own point:
## set auto_trail false and call this each frame).
func feed(delta: float, at: Vector3) -> void:
	_trail_step(delta,at)

func _trail_step(delta: float, at: Vector3) -> void:
	_since += delta
	for i in _trail.size():
		var q := _trail[i]
		q.w += delta
		_trail[i] = q
	var top := top_at(at.x,at.z)
	var near := at.y < top+TUBE*2.0
	if _since >= TRAIL_EVERY:
		_since = 0.0
		if near or (not _trail.is_empty() and _trail[-1].w < TRAIL_EVERY*1.5):
			_trail.append(Vector4(at.x,at.y,at.z,0.0))
	while not _trail.is_empty() and (_trail[0].w > TRAIL_LIFE or _trail.size() > TRAIL-1):
		_trail.pop_front()
	_head = Vector4(at.x,at.y,at.z,0.0) if near else Vector4(INF,0,0,0)

var _head := Vector4(INF,0.0,0.0,0.0)

func _put_trail(p: PackedFloat32Array) -> void:
	var pts: Array[Vector4] = _trail.duplicate()
	if _head.x != INF and not pts.is_empty(): pts.append(_head)
	var n := pts.size()
	_put4(p,48,Vector4(float(n),TRAIL_LIFE,TUBE,TUBE_GROW))
	var box := Rect2()
	for i in n:
		var q := pts[i]
		_put4(p,60+i*4,q)
		if i == 0: box = Rect2(Vector2(q.x,q.z),Vector2.ZERO)
		else: box = box.expand(Vector2(q.x,q.z))
	box = box.grow(maxf(TUBE+TUBE_GROW*sqrt(TRAIL_LIFE*4.0)*1.8+4.0,clear.x))
	_put4(p,52,Vector4(box.position.x,box.position.y,box.end.x,box.end.y))

# --- The pool map ---------------------------------------------------------------

## The pool's floor and amount at `x, z` (from the heights' copy; nearest texel).
func pool_at(x: float, z: float) -> Vector2:
	if _shown == null: return Vector2(-1e9,0.0)
	var texel := _map_at.z/TEXELS
	var i := clampi(int((x-_map_at.x)/texel),0,TEXELS-1)
	var j := clampi(int((z-_map_at.y)/texel),0,TEXELS-1)
	var c := _shown.get_pixel(i,j)
	return Vector2(c.r,c.g)

## The mist's top at `x, z` (roughly: the shader's lid without its noise).
func top_at(x: float, z: float) -> float:
	var p := pool_at(x,z)
	if p.y < 0.004 or amount <= 0.0: return -1e9
	return p.x+depth*(0.3+0.7*smoothstep(0.0,0.8,p.y))*(1.0-0.72*burn)*0.68

func _keep_map(eye: Vector3, sun: Vector3) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_take()
	if _task >= 0: return
	var middle := Vector2(_map_at.x,_map_at.y)+Vector2.ONE*_map_at.z*0.5
	var moved := _map_at.w < 0.5 or Vector2(eye.x,eye.z).distance_to(middle) > MOVE
	var turned := _sun_baked.angle_to(sun) > deg_to_rad(1.5)
	if not moved and not turned: return
	var texel := SIDE/TEXELS
	var at := Vector2i(((Vector2(eye.x,eye.z)-Vector2.ONE*SIDE*0.5)/texel).floor()) if moved else _h_at
	_next_at = Vector4(at.x*texel,at.y*texel,SIDE,1.0)
	_next_sun = sun
	var old_h := _h
	var old_r := _river
	var old_at := _h_at
	_task = WorkerThreadPool.add_task(func() -> void: _bake_job(at,old_h,old_r,old_at,sun),false,"Valley mist map")

func _bake_job(at: Vector2i, old_h: PackedFloat32Array, old_r: PackedFloat32Array, old_at: Vector2i, sun: Vector3) -> void:
	if _field == null: _field = Field.new(_seed,_world)
	var got := heights(_field,at,old_h,old_r,old_at)
	var h: PackedFloat32Array = got[0]
	var r: PackedFloat32Array = got[1]
	var res := bake(h,r,at,sun,depth,patch_cut,ribbons)
	_next_top = res[1]
	_image = res[0]
	_next_h = h
	_next_river = r
	_next_h_at = at

func _take() -> void:
	if _image == null: return
	# set_image, not update: an in-place update waits out a whole frame on
	# the GPU (see EndlessClouds._take_ground).
	_tex.set_image(_image)
	_shown = _image
	_image = null
	_h = _next_h
	_river = _next_river
	_h_at = _next_h_at
	_map_at = _next_at
	_top = _next_top
	_sun_baked = _next_sun

## The ground's heights and the river's nearness (the field's distance to
## it, 1 on it .. 0 from 80 m; TEXELS a side) from texel `at`, kept
## from `old` where they overlap, the rest sampled from `field`: [h, river].
static func heights(field: RefCounted, at: Vector2i, old: PackedFloat32Array, old_r: PackedFloat32Array, old_at: Vector2i) -> Array:
	var n := TEXELS
	var h := PackedFloat32Array()
	h.resize(n*n)
	var r := PackedFloat32Array()
	r.resize(n*n)
	var d := at-old_at
	if old.size() != n*n or old_r.size() != n*n or absi(d.x) >= n or absi(d.y) >= n:
		_sample(h,r,field,at,0,0,n,n)
		return [h,r]
	for j in n:
		var oj := j+d.y
		if oj < 0 or oj >= n: continue
		for i in n:
			var oi := i+d.x
			if oi >= 0 and oi < n:
				h[j*n+i] = old[oj*n+oi]
				r[j*n+i] = old_r[oj*n+oi]
	var c0 := 0 if d.x < 0 else n-d.x
	if d.x != 0: _sample(h,r,field,at,c0,0,absi(d.x),n)
	var r0 := 0 if d.y < 0 else n-d.y
	var cx := absi(d.x) if d.x < 0 else 0
	if d.y != 0: _sample(h,r,field,at,cx,r0,n-absi(d.x),absi(d.y))
	return [h,r]

static func _sample(h: PackedFloat32Array, r: PackedFloat32Array, field: RefCounted, at: Vector2i, i0: int, j0: int, nx: int, nz: int) -> void:
	if nx <= 0 or nz <= 0: return
	var n := TEXELS
	var texel := SIDE/n
	var got: Dictionary = field.grid((at.x+i0+0.5)*texel,(at.y+j0+0.5)*texel,texel,nx,nz)
	var g: PackedFloat32Array = got.heights
	var rv: PackedFloat32Array = got.get("river",PackedFloat32Array())
	for j in nz:
		for i in nx:
			h[(j0+j)*n+i0+i] = maxf(g[j*nx+i],Field.SEA_Y)
			r[(j0+j)*n+i0+i] = 1.0-smoothstep(15.0,80.0,rv[j*nx+i]) if rv.size() == nx*nz else 0.0

## The pool map from the heights `h` and river `r`: RGBA float, per texel the
## pool's floor, amount, ground (river proximity in ribbon mode), and whether the ground
## is in sun along `sun`; and the highest lid over it: [Image, top].
static func bake(h: PackedFloat32Array, r: PackedFloat32Array, at: Vector2i, sun: Vector3, lid_depth: float, cut := PATCH_CUT, river_mode := false) -> Array:
	var n := TEXELS
	var texel := SIDE/n
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
	noise.seed = 7121
	noise.frequency = 1.0/PATCH
	noise.fractal_octaves = 2
	var low := _box(_box(_min(h,n,POOL),n,2),n,1)
	var mean := _box(_box(_box(h,n,AROUND/2),n,AROUND/2),n,AROUND/2)
	var ground := _box(_box(h,n,1),n,1)
	var wide := _box(_box(_box(h,n,WIDE),n,WIDE),n,WIDE)
	var river := _box(r,n,1)
	var amount := PackedFloat32Array()
	amount.resize(n*n)
	for k in n*n:
		var a := smoothstep(HOLLOW.x,HOLLOW.y,mean[k]-low[k])
		var i := k%n
		var j := k/n
		var gx := (low[j*n+mini(i+2,n-1)]-low[j*n+maxi(i-2,0)])/(texel*float(mini(i+2,n-1)-maxi(i-2,0)))
		var gz := (low[mini(j+2,n-1)*n+i]-low[maxi(j-2,0)*n+i])/(texel*float(mini(j+2,n-1)-maxi(j-2,0)))
		a *= 1.0-smoothstep(STEEP.x,STEEP.y,Vector2(gx,gz).length())
		a = maxf(a,RIVER*smoothstep(0.05,0.5,river[k]))
		a *= smoothstep(DEEP.x,DEEP.y,wide[k]-low[k])
		if low[k] <= Field.SEA_Y+0.5: a = maxf(a,WATER)
		var x := (at.x+i+0.5)*texel
		var z := (at.y+j+0.5)*texel
		amount[k] = a*smoothstep(cut.x,cut.y,noise.get_noise_2d(x,z))
	amount = _box(_box(amount,n,1),n,1)
	var lit := _lit(ground,n,texel,sun)
	var data := PackedFloat32Array()
	data.resize(n*n*4)
	var top := -1e9
	for k in n*n:
		if river_mode:
			# Keep the winding river even in gaps in the broad valley mask.
			# Don't box-filter the narrow strand into the surrounding meadow.
			amount[k] = maxf(amount[k]*0.58, r[k]*0.86)
			# On descending streams the pool minimum can sit below the bed.
			# Follow the slope gently without climbing the canyon walls.
			var rise := clampf(h[k]-low[k]-2.5,0.0,4.0)
			low[k] += rise*smoothstep(0.3,0.85,r[k])
		data[k*4] = low[k]
		data[k*4+1] = amount[k]
		data[k*4+2] = r[k] if river_mode else ground[k]
		data[k*4+3] = lit[k]
		if amount[k] > 0.004: top = maxf(top,low[k]+lid_depth*1.45)
	return [Image.create_from_data(n,n,false,Image.FORMAT_RGBAF,data.to_byte_array()),top]

## Whether each texel's ground sees the sun (0 shade .. 1 sun): the heights
## toward the sun over SHADE_REACH texels against the sun's slope, softened.
static func _lit(h: PackedFloat32Array, n: int, texel: float, sun: Vector3) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n*n)
	var flat := Vector2(sun.x,sun.z)
	if sun.y <= 0.0 or flat.length() < 1e-4:
		out.fill(0.0 if sun.y <= 0.0 else 1.0)
		return out
	var slope := sun.y/flat.length()
	flat = flat.normalized()
	for j in n:
		for i in n:
			var h0 := h[j*n+i]
			var worst := -1e9
			for s in range(1,SHADE_REACH+1):
				var ii := int(round(i+flat.x*s))
				var jj := int(round(j+flat.y*s))
				if ii < 0 or jj < 0 or ii >= n or jj >= n: break
				worst = maxf(worst,h[jj*n+ii]-(h0+s*texel*slope))
			out[j*n+i] = 1.0-smoothstep(-4.0,14.0,worst)
	return _box(out,n,1)

static func _min(v: PackedFloat32Array, n: int, r: int) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(n*n)
	for j in n:
		for i in n:
			var m := INF
			for d in range(maxi(i-r,0),mini(i+r,n-1)+1): m = minf(m,v[j*n+d])
			a[j*n+i] = m
	var b := PackedFloat32Array()
	b.resize(n*n)
	for j in n:
		for i in n:
			var m := INF
			for d in range(maxi(j-r,0),mini(j+r,n-1)+1): m = minf(m,a[d*n+i])
			b[j*n+i] = m
	return b

static func _box(v: PackedFloat32Array, n: int, r: int) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(n*n)
	for j in n:
		var sum := 0.0
		var o := j*n
		for d in range(0,mini(r,n-1)+1): sum += v[o+d]
		for i in n:
			var lo := i-r
			var hi := i+r
			a[o+i] = sum/float(mini(hi,n-1)-maxi(lo,0)+1)
			if hi+1 < n: sum += v[o+hi+1]
			if lo >= 0: sum -= v[o+lo]
	var b := PackedFloat32Array()
	b.resize(n*n)
	for i in n:
		var sum := 0.0
		for d in range(0,mini(r,n-1)+1): sum += a[d*n+i]
		for j in n:
			var lo := j-r
			var hi := j+r
			b[j*n+i] = sum/float(mini(hi,n-1)-maxi(lo,0)+1)
			if hi+1 < n: sum += a[(hi+1)*n+i]
			if lo >= 0: sum -= a[lo*n+i]
	return b
