extends Node3D
## Compact gates and slaloms for the low flight launcher. Distances are
## measured along the starting heading, with local -Z down the meadow.
const Flags := preload("res://scripts/endless/flight_flags.gd")
const Ruins := preload("res://scripts/endless/flight_ruins.gd")

func setup(game: Node) -> void:
	name = "LowFlight"
	position = game.plane.position
	rotation.y = game.plane.heading
	var wind: Vector2 = game.look.wind_direction if game.look != null else Vector2.RIGHT
	var local_wind := basis.inverse()*Vector3(wind.x,0,wind.y)
	var breeze := Vector2(local_wind.x,local_wind.z)
	_gate(game,"posts",54,-4,breeze)
	_gate(game,"sock",120,-22,breeze)
	_gate(game,"piers",187,-3,breeze)
	_gate(game,"hairpin",295,0,breeze)
	_gate(game,"lean",350,0,breeze)
	_gate(game,"weave",432,0,breeze)
	_gate(game,"sock",492,-15,breeze)
	_gate(game,"sock",503,12,breeze)
	_gate(game,"line",559,3,breeze)
	_gate(game,"elbow",683,0,breeze)

func _gate(game: Node, kind: String, distance: float, offset: float, wind: Vector2) -> void:
	var gate := Node3D.new()
	gate.name = kind.capitalize()
	add_child(gate)
	var at := to_global(Vector3(offset,0,-distance))
	at.y = game.field.height(at.x,at.z)
	gate.global_position = at
	_fill(gate,kind,wind)

static func build(site: Dictionary) -> Node3D:
	if site.field.isles() == null: return null
	var gate := Node3D.new()
	var wind: Vector2 = site.get("wind",Vector2.RIGHT)
	var local: Vector3 = site.xform.basis.inverse()*Vector3(wind.x,0,wind.y)
	_fill(gate,site.skin,Vector2(local.x,local.z))
	return gate

static func _fill(gate: Node3D, kind: String, wind: Vector2) -> void:
	if kind not in ["posts","line","sock"]:
		var ruins := Ruins.new()
		gate.add_child(ruins)
		ruins.setup(kind)
	if kind in ["posts","line","sock","piers"]:
		var flags := Flags.new()
		gate.add_child(flags)
		flags.setup("bunting" if kind == "piers" else kind,wind)
