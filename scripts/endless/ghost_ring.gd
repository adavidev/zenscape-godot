extends MeshInstance3D
## The soft ring round a ghost waiting on the ground (ghost_lines.gd): where to
## land and stop for its window (ghost_offer_window.gd). Its radius is the
## offer's (GhostLines OFFER_R), so inside the ring is the test.
##
## One mesh, built once per place it waits (the land's height read at each
## vertex, so it lies over slopes and lumps), drawn by shaders/ghost_ring.gdshader:
## a soft gold band on the land and a low glow standing at its middle, both
## fading where they meet the ground or the grass, breathing slowly. Nothing
## is rebuilt per frame; `lit` (the player stopped inside) is one parameter.

const SHADER := preload("res://shaders/ghost_ring.gdshader")
## Around the ring, segments.
const SEGMENTS := 128
## The band's half width (m) either side of the radius, and its rows across.
const HALF := 3.2
const ROWS := 5
## Over the ground (m): clear of short grass, the depth fade does the rest.
const LIFT := 0.6
## The low glow's height (m).
const WALL := 4.0

var radius := 55.0
var _at := Vector3(INF,INF,INF)
var _mat: ShaderMaterial
var _lit := -1.0

func _init() -> void:
	name = "GhostRing"
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	material_override = _mat

## One frame: shown round `at` (the ghost's start) when `want`; `inside`
## brightens it. Rebuilt only when the place moves.
func step(want: bool, at: Vector3, field: Object, inside: bool) -> void:
	visible = want
	if not want: return
	if Vector2(at.x-_at.x,at.z-_at.z).length() > 0.5: _build(at,field)
	var l := 1.0 if inside else 0.0
	if l != _lit:
		_lit = l
		_mat.set_shader_parameter(&"lit",l)

func _build(at: Vector3, field: Object) -> void:
	_at = at
	global_position = Vector3(at.x,0.0,at.z)
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var ring := SEGMENTS+1
	# The band: ROWS rows from inside to outside, each vertex on the land.
	var mid_y := PackedFloat32Array()
	mid_y.resize(ring)
	for r in ROWS:
		var f := float(r)/float(ROWS-1)
		var rad := radius-HALF+2.0*HALF*f
		for i in ring:
			var ang := TAU*float(i)/float(SEGMENTS)
			var p := Vector2(cos(ang),sin(ang))*rad
			var y := _ground(field,at.x+p.x,at.z+p.y,at.y)+LIFT
			if r == ROWS/2: mid_y[i] = y
			verts.append(Vector3(p.x,y,p.y))
			uvs.append(Vector2(f,0.0))
			cols.append(Color(0,0,0))
	for r in ROWS-1:
		for i in SEGMENTS:
			var a := r*ring+i
			var b := a+ring
			idx.append_array([a,b,a+1,a+1,b,b+1])
	# The low glow: a wall at the radius, from the band's middle up.
	var base := verts.size()
	for i in ring:
		var ang := TAU*float(i)/float(SEGMENTS)
		var p := Vector2(cos(ang),sin(ang))*radius
		verts.append(Vector3(p.x,mid_y[i]-LIFT*0.5,p.y))
		uvs.append(Vector2(0.0,0.0))
		cols.append(Color(1,0,0))
		verts.append(Vector3(p.x,mid_y[i]+WALL,p.y))
		uvs.append(Vector2(1.0,0.0))
		cols.append(Color(1,0,0))
	for i in SEGMENTS:
		var a := base+i*2
		idx.append_array([a,a+1,a+2,a+2,a+1,a+3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh = m
	custom_aabb = AABB(Vector3(-radius-HALF,-200.0,-radius-HALF),Vector3(2.0*(radius+HALF),600.0,2.0*(radius+HALF)))

## The land (or a river's water over it) at x, z; `or_y` with no field.
static func _ground(field: Object, x: float, z: float, or_y: float) -> float:
	if field == null: return or_y
	var y := float(field.height(x,z))
	if field.has_method("river_y"):
		var w := float(field.river_y(x,z))
		if not is_nan(w): y = maxf(y,w)
	return y
