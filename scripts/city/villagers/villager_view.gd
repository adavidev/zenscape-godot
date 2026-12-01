extends Node3D
## Draws the villagers (villagers.gd): everyone outdoors as one MultiMesh of
## little figures, the whole buffer written in one call a frame, so a town of
## thousands is one draw call. Children are smaller; colour says what they
## are about (work, lamps, family, rest, hurt). Indoors villagers aren't drawn.
##
## When the street lane has no lamps of its own (villagers.own_lamps), the
## fallback lamp posts the villagers light are drawn here too: posts, and
## glowing heads on the lit ones.

const Defs = preload("res://scripts/city/villagers/villager_defs.gd")

const HEIGHT := 1.7
## Figures are drawn larger than life so they read from the city camera.
const SCALE := 1.5
const COLORS := {
	"hurt": Color(0.85, 0.1, 0.08),
	"work": Color(0.12, 0.25, 0.62),
	"lamp": Color(0.98, 0.7, 0.05),
	"family": Color(0.85, 0.2, 0.5),
	"rest": Color(0.2, 0.42, 0.2),
	"other": Color(0.55, 0.36, 0.2),
}

var v: RefCounted
var map: RefCounted
var _people: MultiMeshInstance3D
var _posts: MultiMeshInstance3D
var _heads: MultiMeshInstance3D
var _buf := PackedFloat32Array()
var _lamps_ver := -1
var _lamps_lit := -1

func setup(villagers: RefCounted) -> void:
	v = villagers
	map = villagers.map
	var body := CapsuleMesh.new()
	body.radius = 0.32
	body.height = HEIGHT
	body.radial_segments = 6
	body.rings = 2
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	body.material = mat
	_people = _multi("Villagers", body, true)
	var post := CylinderMesh.new()
	post.top_radius = 0.08
	post.bottom_radius = 0.1
	post.height = 3.2
	post.radial_segments = 5
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.18, 0.17, 0.16)
	post.material = pm
	_posts = _multi("LampPosts", post, false)
	var head := SphereMesh.new()
	head.radius = 0.45
	head.height = 0.9
	head.radial_segments = 8
	head.rings = 4
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(1.0, 0.82, 0.45)
	hm.emission_enabled = true
	hm.emission = Color(1.0, 0.7, 0.3)
	hm.emission_energy_multiplier = 4.0
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	head.material = hm
	_heads = _multi("LampsLit", head, false)

func _multi(n: String, mesh: Mesh, colors: bool) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = n
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi

func _process(_delta: float) -> void:
	if v == null: return
	_draw_people()
	_draw_lamps()

func _draw_people() -> void:
	var mm := _people.multimesh
	var cap: int = v.alive.size()
	if mm.instance_count < cap:
		mm.instance_count = maxi(cap, mm.instance_count * 2)
		_buf.resize(mm.instance_count * 16)
	var n := 0
	var cs: float = map.cell_size
	for i in cap:
		if v.alive[i] == 0 or v.inside[i] != 0 or v.node[i] < 0: continue
		var p: Vector3 = v.position_of(i)
		# Side-step off the lane's centre so a crowd isn't one file.
		var side := float((i * 7919) % 13) / 13.0 - 0.5
		p.x += side * cs * 0.5
		p.z += float((i * 104729) % 11) / 11.0 * cs * 0.5 - cs * 0.25
		p.y = map.ground_y(p.x, p.z)
		var s := SCALE * (0.62 if v.age[i] < Defs.ADULT_AGE else 1.0)
		var c := _color(i)
		var o := n * 16
		_buf[o] = s; _buf[o + 1] = 0.0; _buf[o + 2] = 0.0; _buf[o + 3] = p.x
		_buf[o + 4] = 0.0; _buf[o + 5] = s; _buf[o + 6] = 0.0; _buf[o + 7] = p.y + HEIGHT * 0.5 * s
		_buf[o + 8] = 0.0; _buf[o + 9] = 0.0; _buf[o + 10] = s; _buf[o + 11] = p.z
		_buf[o + 12] = c.r; _buf[o + 13] = c.g; _buf[o + 14] = c.b; _buf[o + 15] = 1.0
		n += 1
	mm.buffer = _buf
	mm.visible_instance_count = n

func _color(i: int) -> Color:
	if v.health[i] < 0.5: return COLORS.hurt
	match v.goal[i]:
		Defs.G_WORK: return COLORS.work
		Defs.G_LAMP: return COLORS.lamp
		Defs.G_PARTNER, Defs.G_CHILD: return COLORS.family
		Defs.G_SLEEP, Defs.G_HEALTH: return COLORS.rest
	return COLORS.other

func _draw_lamps() -> void:
	if not v.own_lamps:
		_posts.multimesh.instance_count = 0
		_heads.multimesh.instance_count = 0
		return
	var pos: Array[Vector3] = v.own_lamp_pos
	if _lamps_ver != pos.size():
		_lamps_ver = pos.size()
		_posts.multimesh.instance_count = pos.size()
		for k in pos.size():
			_posts.multimesh.set_instance_transform(k, Transform3D(Basis(), pos[k] + Vector3(map.cell_size * 0.45, 1.6, 0)))
		_heads.multimesh.instance_count = pos.size()
		_lamps_lit = -1
	if _lamps_lit == v.lamps_lit: return
	_lamps_lit = v.lamps_lit
	var n := 0
	for k in pos.size():
		if v.lamp_lit[k] == 0: continue
		_heads.multimesh.set_instance_transform(n, Transform3D(Basis(), pos[k] + Vector3(map.cell_size * 0.45, 3.3, 0)))
		n += 1
	_heads.multimesh.visible_instance_count = n
