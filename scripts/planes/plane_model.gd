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

func build(plane_kind: String, livery := 0) -> void:
	kind = plane_kind
	var parts: Dictionary = Kit.floatplane(livery) if kind == "floatplane" else Kit.flying_boat(livery)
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
	set_fold(fold)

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
