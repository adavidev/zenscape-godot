extends MeshInstance3D
## A stand-in ground for the test island while the world profile that stamps
## it into LandField is not in (scripts/endless/world/profiles/mediterranean.gd,
## the world lane): one mesh over the island.json heights, vertex-coloured by
## terrain, so the city has something to stand on. With the profile in, the
## study draws the engine's own land instead and this is not made.

const COLORS := {
	"sea": Color(0.55, 0.52, 0.42), "beach": Color(0.91, 0.85, 0.71), "cliff": Color(0.55, 0.38, 0.29),
	"terrace": Color(0.63, 0.55, 0.38), "buildable": Color(0.56, 0.58, 0.38), "rock": Color(0.64, 0.62, 0.58),
	"harbor": Color(0.75, 0.71, 0.64),
}
const ROAD := Color(0.85, 0.80, 0.72)
const VEG := {
	"olive": Color(0.44, 0.49, 0.29), "cypress": Color(0.24, 0.32, 0.20), "maquis": Color(0.37, 0.42, 0.23),
	"vineyard": Color(0.48, 0.54, 0.23), "stone_pine": Color(0.27, 0.36, 0.20), "prickly_pear": Color(0.50, 0.64, 0.42),
}

func build(map: RefCounted) -> void:
	var w: int = map.width
	var h: int = map.height
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize(w * h)
	normals.resize(w * h)
	colors.resize(w * h)
	for j in h:
		for i in w:
			var c := Vector2i(i, j)
			var k: int = map.index(c)
			verts[k] = map.world_at(c)
			var hx: float = map.height_at(Vector2i(mini(i + 1, w - 1), j)) - map.height_at(Vector2i(maxi(i - 1, 0), j))
			var hz: float = map.height_at(Vector2i(i, mini(j + 1, h - 1))) - map.height_at(Vector2i(i, maxi(j - 1, 0)))
			normals[k] = Vector3(-hx, 2.0 * map.cell_size, -hz).normalized()
			var col: Color = COLORS.get(map.terrain_at(c), Color.GRAY)
			var veg: String = map.vegetation_at(c)
			if VEG.has(veg): col = col.lerp(VEG[veg], 0.55)
			if map.is_road(c): col = ROAD
			colors[k] = col
	var idx := PackedInt32Array()
	idx.resize((w - 1) * (h - 1) * 6)
	var n := 0
	for j in h - 1:
		for i in w - 1:
			var a := j * w + i
			idx[n] = a; idx[n + 1] = a + 1; idx[n + 2] = a + w
			idx[n + 3] = a + 1; idx[n + 4] = a + w + 1; idx[n + 5] = a + w
			n += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	m.surface_set_material(0, mat)
	mesh = m
	name = "IslandGround"
