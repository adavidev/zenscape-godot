extends RefCounted
## A broken aqueduct across the stream where a waterfall's bay opens out.
## Reuse the curtain's clear ground, and the isle kit's streamed collision.
const Aqueduct = preload("res://scripts/ruin_kit_aqueduct.gd")
const IsleRuin = preload("res://scripts/endless/kinds/isle_ruin.gd")
const LayoutOverrides = preload("res://scripts/layout_overrides.gd")

static func crossings(sites: Array) -> Array:
	var out: Array = []
	for site: Dictionary in sites:
		if site.kind != "curtain" or site.skin != "waterfall": continue
		if LayoutOverrides.deleted(site.handle): continue
		var p: Dictionary = site.params
		if not p.has("tunnel") or not p.has("outflow"): continue
		var frame := Transform3D(Basis(Vector3.UP,deg_to_rad(site.heading)),Vector3(site.x,p.y,site.z))
		frame = LayoutOverrides.xform(site.handle,frame)
		# The middle bay looks into the tunnel. The next two open onto
		# the flanks of the pool, with one upper arcade above the turn.
		var across := frame.basis.x
		var stream: Array = p.outflow.back()
		var offset := minf(float(stream[1]),float(p.half_front)*0.9)
		var center := frame.origin-frame.basis.z*offset
		var params := {"grow":float(p.half_front)*0.46/Aqueduct.SPAN,"y":center.y}
		var span := IsleRuin.grow_of(params)*Aqueduct.SPAN
		var end := center+across*span*2.5
		var start := center-across*span*2.5
		params.line = [[start.x,start.z],[end.x,end.z]]
		params.runs = [[0.0,"<TSS>",center.y]]
		out.append({"handle":site.handle+"/crossing","kind":"isle_ruin","skin":"aqueduct",
			"x":center.x,"z":center.z,"heading":site.heading,"params":params,"region":site.region})
	return out
