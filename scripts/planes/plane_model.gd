extends Node3D
## A seaplane drawn (plane_kit.gd): her body, her propeller (with a faint
## disc when it turns fast) and, on the floatplane, the outer wings on hinge
## pivots so they fold back alongside her for stowing. The node's origin is
## her body frame's (the design waterline amidships), so a buoyant body's or
## a flight's transform places her as is.

const Kit = preload("res://scripts/planes/plane_kit.gd")

var kind := "floatplane"
var fold := 1.0              ## 0 folded back .. 1 spread
var _wing_l: Node3D
var _wing_r: Node3D
var _prop: MeshInstance3D
var _disc: MeshInstance3D
var _spin := 0.0

## Beyond this she isn't drawn (a 17 m span is a few pixels there), and her
## propeller and its disc stop at a fraction of it; none of her small parts
## throw shadows.
const FAR := 2600.0
const PROP_FAR := 400.0

func build(plane_kind: String, livery := 0) -> void:
	var lv := posmod(livery, Kit.LIVERIES.size())     # the kit caches a mesh set per livery
	_build_parts(plane_kind, Kit.floatplane(lv) if plane_kind == "floatplane" else Kit.flying_boat(lv))

## A service floatplane in `nation`'s colours (Kit.military) with her
## observer's gun on its pillar and four bombs on the rack.
var gun: Node3D
var bombs: Array[MeshInstance3D] = []
func build_military(nation: Color) -> void:
	_build_parts("floatplane", Kit.military(nation))
	var a: Dictionary = Kit.arms()
	gun = Node3D.new()
	gun.name = "Gun"
	gun.position = a.gun_at
	add_child(gun)
	var gm := MeshInstance3D.new()
	gm.mesh = a.gun
	_range(gm, PROP_FAR * 2.0, false)
	gun.add_child(gm)
	for p: Vector3 in a.bombs_at:
		var b := MeshInstance3D.new()
		b.mesh = a.bomb
		b.position = p
		_range(b, PROP_FAR * 2.0, false)
		add_child(b)
		bombs.append(b)

## Her shadow on or off (aloft it lies on the sea far below and she only
## shades herself, darkly, in the compatibility renderer).
func set_shadows(on: bool) -> void:
	for mi: Node in find_children("*", "GeometryInstance3D", true, false):
		if mi == _prop or mi == _disc or (gun != null and gun.is_ancestor_of(mi)) or bombs.has(mi): continue
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## How many bombs still hang on the rack.
func set_bombs(n: int) -> void:
	for i in bombs.size(): bombs[i].visible = i < n

## The observer's gun trained on `at` (world), or fore and aft with null.
func aim_gun(at: Variant) -> void:
	if gun == null: return
	if at == null:
		gun.rotation = Vector3.ZERO
		return
	var l: Vector3 = (global_transform * Transform3D(Basis(), gun.position)).affine_inverse() * (at as Vector3)
	gun.rotation = Vector3(clampf(atan2(l.y, Vector2(l.x, l.z).length()), -0.6, 0.9), atan2(-l.x, -l.z), 0.0)

func _build_parts(plane_kind: String, parts: Dictionary) -> void:
	kind = plane_kind
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = parts.body
	add_child(body)
	if parts.has("wing_l"):
		_wing_l = _pivot("WingL", parts.wing_l, parts.hinge_l)
		_wing_r = _pivot("WingR", parts.wing_r, parts.hinge_r)
	_prop = MeshInstance3D.new()
	_prop.name = "Prop"
	_prop.mesh = parts.prop
	_prop.position = parts.prop_at
	add_child(_prop)
	_disc = MeshInstance3D.new()
	_disc.name = "PropDisc"
	_disc.mesh = Kit.prop_disc(Kit.FP_PROP_R if kind == "floatplane" else Kit.FB_PROP_R)
	_disc.position = parts.prop_at
	_disc.rotation.x = PI * 0.5
	_disc.visible = false
	add_child(_disc)
	_range(body, FAR, true)
	_range(_prop, PROP_FAR, false)
	_range(_disc, PROP_FAR, false)
	set_fold(fold)

static func _range(mi: GeometryInstance3D, far: float, shadow: bool) -> void:
	mi.visibility_range_end = far
	mi.visibility_range_end_margin = far * 0.05
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	if not shadow: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## A wing on a pivot at its hinge: the mesh is built in place, so it sits
## back by the hinge under the pivot.
func _pivot(n: String, mesh: Mesh, hinge: Vector3) -> Node3D:
	var p := Node3D.new()
	p.name = n
	p.position = hinge
	add_child(p)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = -hinge
	_range(mi, FAR, true)
	p.add_child(mi)
	return p

## 0 folded (the outer wings swung back about their rear-spar hinges to lie
## along the fuselage, leading edges outboard) .. 1 spread for flight.
func set_fold(v: float) -> void:
	fold = clampf(v, 0.0, 1.0)
	if _wing_l == null: return
	var a := (1.0 - smoothstep(0.0, 1.0, fold)) * deg_to_rad(88.0)
	_wing_l.rotation.y = a
	_wing_r.rotation.y = -a

## The propeller turning at `rate` (0 still .. 1 full).
func turn_prop(rate: float, delta: float) -> void:
	_spin = wrapf(_spin + rate * 70.0 * delta, 0.0, TAU)
	_prop.rotation.z = _spin
	var fast := rate > 0.35
	_disc.visible = fast
	_prop.visible = not fast or rate < 0.6
