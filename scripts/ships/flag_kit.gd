extends RefCounted
## Flags for the ships: cloth that streams and flutters downwind (a shader
## on a strip of quads), and the flags themselves. Each ship flies its
## nation's ensign, her owner's colours (a house flag, a yacht's burgee, a
## man-of-war's long commissioning pennant), and what she shows by her
## stance:
##
##   moored   at anchor or alongside: ensign at the stern staff, jack at the
##            bow (men-of-war), house flag or burgee at the main, and the
##            black anchor ball in the fore rigging.
##   neutral  under way: ensign at the gaff peak (or the stern staff), no
##            jack, house flag or burgee at the main.
##   battle   a man-of-war cleared for action: battle ensigns at every
##            masthead and the stern, the red flag at the fore yardarm.
##
## The model keeps a list of {node, stances}; set_flags shows those for the
## stance and turns every flag downwind.

const FLAG_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float stream = 1.0;     // 0 limp .. 1 standing out in a breeze
uniform float span = 3.0;       // the flag's fly (m)
uniform float seed = 0.0;
void vertex() {
	float u = UV.x;               // 0 at the hoist, 1 at the fly
	float t = TIME * (5.0 + 3.0 * stream) + seed;
	float wave = sin(u * 7.0 - t) * 0.6 + sin(u * 13.0 - t * 1.7 + 1.3) * 0.25;
	VERTEX.z += wave * u * span * (0.05 + 0.07 * stream);
	VERTEX.y -= u * u * span * (0.55 * (1.0 - stream)) ;
	VERTEX.x *= mix(0.8, 1.0, stream);
}
void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.5) discard;
	ALBEDO = c.rgb;
	ROUGHNESS = 0.9;
	if (!FRONT_FACING) NORMAL = -NORMAL;
	BACKLIGHT = c.rgb * 0.6;     // bunting is thin: the sun shows through
	float shade = 0.85 + 0.15 * sin(UV.x * 7.0 - TIME * 6.0 + seed);
	ALBEDO *= shade;
}
"""

static var _shader: Shader

static func shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = FLAG_SHADER
	return _shader

## A flag on `parent` at `at` (model frame), its hoist there and its fly
## streaming away along the node's +x.
static func flag(parent: Node3D, tex: Texture2D, size: Vector2, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	q.subdivide_width = 10
	q.subdivide_depth = 1
	q.center_offset = Vector3(size.x * 0.5, -size.y * 0.5, 0.0)
	var m := ShaderMaterial.new()
	m.shader = shader()
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("span", size.x)
	m.set_shader_parameter("seed", randf() * TAU)
	q.material = m
	node.mesh = q
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

## The black ball of a ship at anchor, hoisted in the fore rigging.
static func ball(parent: Node3D, at: Vector3, r: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 10
	s.rings = 6
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.04, 0.04, 0.045)
	m.roughness = 0.9
	s.material = m
	node.mesh = s
	node.position = at
	parent.add_child(node)
	return node

# --- the flags ---------------------------------------------------------------------

static var _cache := {}

static func _tex(key: String, w: int, h: int, paint: Callable) -> ImageTexture:
	if _cache.has(key): return _cache[key]
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			img.set_pixel(x, y, paint.call(float(x) / w, float(y) / h))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t

const WHITE := Color(0.95, 0.95, 0.92)
const RED := Color(0.78, 0.08, 0.1)
const BLUE := Color(0.05, 0.12, 0.38)

static func _union(u: float, v: float) -> Color:
	var c := BLUE
	var diag := minf(absf(u - v), absf(u - (1.0 - v)))
	if diag < 0.09: c = WHITE
	if diag < 0.035: c = RED
	if absf(u - 0.5) < 0.1 or absf(v - 0.5) < 0.17: c = WHITE
	if absf(u - 0.5) < 0.055 or absf(v - 0.5) < 0.1: c = RED
	return c

## The men-of-war's white ensign: a red cross on white, the union in the canton.
static func white_ensign() -> ImageTexture:
	return _tex("white_ensign", 96, 48, func(u: float, v: float) -> Color:
		if u < 0.5 and v < 0.5: return _union(u * 2.0, v * 2.0)
		if absf(v - 0.5) < 0.07 or absf(u - 0.625) < 0.035: return RED
		return WHITE)

static func jack() -> ImageTexture:
	return _tex("jack", 64, 32, func(u: float, v: float) -> Color: return _union(u, v))

## The merchant ensign of the roads' traders: red, white, red.
static func merchant_ensign() -> ImageTexture:
	return _tex("merchant_ensign", 48, 32, func(_u: float, v: float) -> Color:
		return RED if (v < 0.31 or v >= 0.69) else WHITE)

## The yachts' blue ensign with a white cross.
static func yacht_ensign() -> ImageTexture:
	return _tex("yacht_ensign", 48, 32, func(u: float, v: float) -> Color:
		return WHITE if (absf(v - 0.5) < 0.14 or absf(u - 0.38) < 0.09) else BLUE)

## The long narrow commissioning pennant: a red cross at the hoist, then
## white tapering to a point.
static func pennant() -> ImageTexture:
	return _tex("pennant", 128, 8, func(u: float, v: float) -> Color:
		if absf(v - 0.5) > 0.5 * (1.0 - u * 0.85): return Color(0, 0, 0, 0)
		if u < 0.06: return RED if (absf(v - 0.5) < 0.18 or absf(u - 0.03) < 0.012) else WHITE
		return WHITE)

## The red flag: in action.
static func battle_flag() -> ImageTexture:
	return _tex("battle_flag", 32, 24, func(_u: float, _v: float) -> Color: return RED)

## A house flag in the owner's colours: a field with a band and a disc.
static func house_flag(field: Color, band: Color, mark: Color) -> ImageTexture:
	var key := "house_%s_%s_%s" % [field.to_html(), band.to_html(), mark.to_html()]
	return _tex(key, 48, 32, func(u: float, v: float) -> Color:
		if Vector2((u - 0.45) * 1.5, v - 0.5).length() < 0.2: return mark
		if absf(v - 0.5) < 0.12: return band
		return field)

## A yacht's swallow-tailed burgee: two colours split by a diagonal, cut to
## a swallowtail at the fly.
static func burgee(a: Color, b: Color) -> ImageTexture:
	var key := "burgee_%s_%s" % [a.to_html(), b.to_html()]
	return _tex(key, 64, 32, func(u: float, v: float) -> Color:
		if absf(v - 0.5) > 0.5 * (1.0 - u * 0.55): return Color(0, 0, 0, 0)
		if u > 0.7 and absf(v - 0.5) < (u - 0.7) * 0.9: return Color(0, 0, 0, 0)
		return a if v < 0.5 + (u - 0.5) * 0.3 else b)

## A fishing boat's little vane: a strip in her colours.
static func vane(c: Color) -> ImageTexture:
	return _tex("vane_%s" % c.to_html(), 32, 8, func(u: float, v: float) -> Color:
		if absf(v - 0.5) > 0.5 * (1.0 - u * 0.7): return Color(0, 0, 0, 0)
		return c if u < 0.5 else WHITE)

# --- flying them -----------------------------------------------------------------

## Shows the flags of `stance` and turns each downwind. `wind_local` is the
## air's motion past her in the model's frame.
static func fly(set: Array, stance: String, wind_local: Vector3) -> void:
	var w := Vector3(wind_local.x, 0.0, wind_local.z)
	var spd := w.length()
	var yaw := atan2(-w.z, w.x) if spd > 0.05 else 0.0
	var s := clampf(spd / 6.0, 0.15, 1.0)
	for e: Dictionary in set:
		var n: Node3D = e.node
		var on: bool = (e.stances as Array).has(stance)
		n.visible = on
		if not on or not (n is MeshInstance3D) or (n as MeshInstance3D).mesh is SphereMesh: continue
		n.rotation.y = lerp_angle(n.rotation.y, yaw, 0.08)
		var m := ((n as MeshInstance3D).mesh as QuadMesh).material as ShaderMaterial
		m.set_shader_parameter("stream", s)
