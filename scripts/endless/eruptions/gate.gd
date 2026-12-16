extends RefCounted
## The gate recipe (scripts/endless/eruptions/recipes.gd has the interface):
## one street arch, two side by side, or two columns under a lintel; maybe a
## broken column standing beside it and a fallen one lying the other side.

static func plan(rng: RandomNumberGenerator) -> Dictionary:
	var pieces: Array = []
	var openings: Array = []
	var variant := rng.randi_range(0,2)
	var s := 1.0
	match variant:
		0:
			s = rng.randf_range(1.0,1.2)
			pieces.append({"id":&"street_arch","xf":Transform3D(Basis.from_scale(Vector3.ONE*s),Vector3.ZERO),"order":1.0})
			openings.append({"at":Vector3(0.0,8.0*s,0.0),"size":Vector2(16.0,15.0)*s})
		1:
			s = rng.randf_range(1.0,1.15)
			for side: float in [-1.0,1.0]:
				pieces.append({"id":&"street_arch","xf":Transform3D(Basis.from_scale(Vector3.ONE*s),Vector3(side*11.8*s,0.0,0.0)),"order":1.0 if side < 0.0 else 1.5})
				openings.append({"at":Vector3(side*11.8*s,8.0*s,0.0),"size":Vector2(16.0,15.0)*s})
		2:
			s = rng.randf_range(0.9,1.0)
			var b := Basis.from_scale(Vector3.ONE*s)
			for side: float in [-1.0,1.0]:
				pieces.append({"id":&"column","xf":Transform3D(b,Vector3(side*9.25*s,0.0,0.0)),"order":1.0 if side < 0.0 else 1.5})
			# The lintel last: it rises up through the opening onto its columns.
			pieces.append({"id":&"lintel","xf":Transform3D(b,Vector3.ZERO),"order":2.5})
			openings.append({"at":Vector3(0.0,15.0*s,0.0),"size":Vector2(13.3,30.0)*s})
	var half := 0.0
	for o: Dictionary in openings: half = maxf(half,absf((o.at as Vector3).x)+(o.size as Vector2).x*0.5+3.0*s)
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	if rng.randf() < 0.5:
		# A broken column standing beside it.
		var b := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*s)
		pieces.append({"id":&"column_broken","xf":Transform3D(b,Vector3(side*(half+rng.randf_range(5.0,9.0)),0.0,rng.randf_range(-6.0,6.0))),"ground":true,"order":0.0})
	if rng.randf() < 0.5:
		# A fallen one lying beside it, the other way: on its side along z, a little turned.
		var b := Basis(Vector3.UP,rng.randf_range(-0.5,0.5))*Basis(Vector3.RIGHT,PI*0.5)
		b = b.scaled(Vector3.ONE*s)
		pieces.append({"id":&"column_broken","xf":Transform3D(b,Vector3(-side*(half+rng.randf_range(5.0,8.0)),1.9*s,rng.randf_range(-14.0,0.0))),"ground":true,"order":0.5})
	return {"pieces":pieces,"openings":openings,"variant":variant}
