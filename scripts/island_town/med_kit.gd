extends RefCounted
## The island town's building pieces (scripts/island_town/med_architecture.gd
## lays them out): whitewashed Cycladic cubes with blue doors, shutters and
## domes, or Amalfi's pastel houses with green shutters, barrel-vaulted roofs
## and majolica domes, Liguria's tall painted houses or Hydra's grey stone
## mansions under pitched tile roofs. Built here in code as flat-faceted, vertex-coloured
## meshes (no textures), as the ruin kit's are, and drawn through
## shaders/island_town.gdshader, which takes the world's light the way the
## folk and the ruins do (shaders/folk_surface.gdshaderinc).
##
## Each piece is one mesh for one cell (CELL m across, one STOREY high), its
## foot on y 0 at the cell's middle, its front toward +Z. A wall piece's face
## is the cell's +Z side; a roof piece stands on the walls' top. Whatever
## takes the building's own colour (the whitewash, Amalfi's pastel) has
## vertex alpha 1, and the shader multiplies it by the instance's custom
## colour (`tint`); trim, glass, wood, tile and stone have alpha 0 and keep
## their own. So every house of a style shares the same meshes, and a whole
## town draws in one MultiMesh a piece (scripts/island_town/med_town.gd).
##
## `mesh(id, style)` builds a piece once and keeps it; `PIECES` lists them.
## `tint(style, seed)` gives a building's wall colour.

const Arch = preload("res://scripts/island_town/med_architecture.gd")

const CELL := Arch.CELL
const STOREY := Arch.STOREY
const H := CELL*0.5

const PIECES := ["wall_blank","wall_window","wall_window_pair","wall_door","wall_arch_window","wall_loggia",
	"wall_balcony","wall_niche","wall_boat_arch","roof_terrace","roof_flat","roof_vault","roof_dome","roof_pergola",
	"roof_chimney","roof_pitched","parapet","court","court_wall","court_gate","stair","bell_gable","plinth",
	"garden","court_steps","link_arch",
	"yard_well","yard_cistern","yard_oven","yard_laundry","yard_coop","yard_veg","yard_olive","yard_vine",
	"yard_bench","yard_shed","yard_pots","yard_nets","yard_citrus",
	"edge_drystone","edge_fence","edge_hedge","edge_rail","edge_brick","wall_vine","line_across","bell_tower"]

## Colours (sRGB; turned linear as they are written).
const PALETTE := {
	"greek_cycladic": {"trim":Color("2a64b0"),"dome":Color("2457a5"),"dome2":Color("2457a5"),"glass":Color("27303b"),
		"wood":Color("8a6a48"),"pave":Color("8f949a"),"plinth":Color("ffffff"),"plinth_tint":true,"rail":Color("f2f0ea"),"leaf":Color("5e7b3a"),"stone":Color("b3aa98"),"bell":Color("5a4a33")},
	"italian_ligurian": {"citrus":true,"trim":Color("3f6b4a"),"dome":Color("c8643b"),"dome2":Color("c8643b"),"glass":Color("27303b"),
		"wood":Color("7a5a3a"),"pave":Color("8c8a86"),"plinth":Color("8e8a80"),"plinth_tint":false,"rail":Color("2b2b2b"),"leaf":Color("587a36"),"stone":Color("9a9283"),"bell":Color("5a4a33"),"tile":Color("c8643b")},
	"hydra_stone": {"trim":Color("2f4a3a"),"dome":Color("c8643b"),"dome2":Color("c8643b"),"glass":Color("27303b"),
		"wood":Color("6e5236"),"pave":Color("a39c90"),"plinth":Color("8c857a"),"plinth_tint":false,"rail":Color("2b2b2b"),"leaf":Color("587a36"),"stone":Color("8f877b"),"bell":Color("5a4a33"),"tile":Color("b9603a")},
	"dalmatian_stone": {"trim":Color("35603f"),"dome":Color("b85a35"),"dome2":Color("b85a35"),"glass":Color("27303b"),
		"wood":Color("6e5236"),"pave":Color("bdb4a2"),"plinth":Color("b9b0a0"),"plinth_tint":false,"rail":Color("2b2b2b"),"leaf":Color("587a36"),"stone":Color("c2b8a4"),"bell":Color("5a4a33"),"tile":Color("b85a35")},
	"italian_amalfi": {"citrus":true,"trim":Color("3e6e4c"),"dome":Color("d9b13b"),"dome2":Color("3f8f6b"),"glass":Color("27303b"),
		"wood":Color("7a5a3a"),"pave":Color("c98a5e"),"plinth":Color("9b8f7d"),"plinth_tint":false,"rail":Color("2b2b2b"),"leaf":Color("587a36"),"stone":Color("a8987f"),"bell":Color("5a4a33"),"tile":Color("c8643b")},
}
## Building wall colours: Cycladic whites (now and then an accent), Amalfi's
## pastels.
const WHITES := [Color("f6f3ec"),Color("f3efe6"),Color("f8f6f1"),Color("efebe2")]
const ACCENTS := [Color("efdcb4"),Color("e3ecf0"),Color("f0d9d2")]
## Liguria's painted fronts (the world brief's palette) and Hydra's grey
## stone mansions.
const LIGURIAN := [Color("e3b04b"),Color("e7a3a0"),Color("f1d36b"),Color("a9cdb8"),Color("e9c07a"),Color("d98f72"),Color("f0d8a8")]
## Dalmatia's dressed limestone, cream to grey.
const DALMATIAN := [Color("e4ddcc"),Color("dcd4c1"),Color("d6cdb8"),Color("ebe5d6"),Color("cfc6b1"),Color("e0d6c0")]
const HYDRA := [Color("d6d0c3"),Color("dcd6c9"),Color("cfc8ba"),Color("e2dccf"),Color("f0ebe1")]
const PASTELS := [Color("e8c27a"),Color("e6a99a"),Color("f0e2c0"),Color("f2d27c"),Color("e9b48a"),Color("f3ead8"),Color("dcc7a0")]

static var _meshes := {}

static func tint(style: String, seed: int) -> Color:
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed,"tint"])
	if style == "italian_amalfi": return PASTELS[r.randi()%PASTELS.size()]
	if style == "italian_ligurian": return LIGURIAN[r.randi()%LIGURIAN.size()]
	if style == "hydra_stone": return HYDRA[r.randi()%HYDRA.size()]
	if style == "dalmatian_stone": return DALMATIAN[r.randi()%DALMATIAN.size()]
	if r.randf() < 0.1: return ACCENTS[r.randi()%ACCENTS.size()]
	return WHITES[r.randi()%WHITES.size()]

## The piece `id` in `style`, for cells `cell` m across (built at CELL and
## stretched on x and z; its height stays the storey's). Kept once built.
static func mesh(id: String, style: String, cell: float = CELL) -> ArrayMesh:
	var key := "%s/%s/%.3f" % [style,id,cell]
	if _meshes.has(key): return _meshes[key]
	var p: Dictionary = PALETTE.get(style,PALETTE["greek_cycladic"])
	var g := _Geo.new()
	match id:
		"wall_blank": _wall(g,p,[])
		"wall_window": _wall(g,p,[_window(0.0)])
		"wall_window_pair": _wall(g,p,[_window(-0.95),_window(0.95)])
		"wall_door": _wall(g,p,[{"x":0.0,"w":1.0,"y0":0.0,"ys":2.1,"rise":0.0,"depth":0.22,"back":p.trim,"step":true}])
		"wall_arch_window": _wall(g,p,[{"x":0.0,"w":0.9,"y0":0.95,"ys":1.85,"rise":0.45,"depth":0.3,"back":p.glass,"sill":true}])
		"wall_loggia": _wall(g,p,[{"x":0.0,"w":2.6,"y0":0.0,"ys":1.95,"rise":0.75,"depth":1.4,"back":null}])
		"wall_balcony": _wall(g,p,[{"x":0.0,"w":1.0,"y0":0.05,"ys":2.2,"rise":0.0,"depth":0.25,"back":p.glass,"shutters":true,"balcony":true}])
		"wall_niche": _wall(g,p,[{"x":0.0,"w":0.6,"y0":1.15,"ys":1.75,"rise":0.3,"depth":0.18,"back":null,"glow":false}])
		"wall_boat_arch": _wall(g,p,[{"x":0.0,"w":2.8,"y0":0.0,"ys":1.5,"rise":1.0,"depth":0.3,"back":p.trim}])
		"roof_terrace": _slab(g,p,true)
		"roof_flat": _slab(g,p,false)
		"roof_vault": _vault(g,p)
		"roof_dome": _dome(g,p)
		"roof_pergola": _pergola(g,p)
		"roof_pitched": _pitched(g,p)
		"roof_chimney": _chimney(g,p)
		"parapet": g.box(Vector3(-H,0.1,H-0.24),Vector3(H,0.95,H),Color.WHITE,true)
		"court": _court(g,p)
		"court_wall": g.box(Vector3(-H,-0.1,H-0.25),Vector3(H,1.3,H),Color.WHITE,true)
		"court_gate": _gate(g,p)
		"stair": _stair(g,p)
		"bell_gable": _bell(g,p)
		"garden": _garden(g,p)
		"court_steps": _court_steps(g,p)
		"link_arch": _link_arch(g,p)
		"yard_well": _well(g,p)
		"yard_cistern": _cistern(g,p)
		"yard_oven": _oven(g,p)
		"yard_laundry": _laundry(g,p)
		"yard_coop": _coop(g,p)
		"yard_veg": _veg(g,p)
		"yard_olive": _olive(g,p)
		"yard_vine": _vine(g,p)
		"yard_bench": _bench(g,p)
		"yard_shed": _shed(g,p)
		"yard_pots": _pots(g,p)
		"yard_nets": _nets(g,p)
		"yard_citrus": _citrus(g,p)
		"edge_drystone": _drystone(g,p)
		"edge_fence": _fence(g,p)
		"edge_hedge": _hedge(g,p)
		"edge_rail": _rail(g,p)
		"edge_brick": _brick(g,p)
		"wall_vine": _wall_vine(g,p)
		"line_across": _line_across(g,p)
		"bell_tower": _tower(g,p)
		"plinth": g.box(Vector3(-H,-1.0,-H),Vector3(H,0.0,H),p.plinth,p.plinth_tint)
		_: g.box(Vector3(-H,0,-H),Vector3(H,STOREY,H),Color.MAGENTA,false)
	if not is_equal_approx(cell,CELL): g.stretch(cell/CELL)
	var m := g.commit()
	m.surface_set_material(0,material())
	_meshes[key] = m
	return m

static var _material: ShaderMaterial

## The one material every piece shares.
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/island_town.gdshader")
	return _material

## Triangles in the piece, for the budget (tests).
static func triangles(id: String, style: String) -> int:
	return mesh(id,style).surface_get_array_len(0)/3

## Every piece of a style, by `<style>/<id>` (the ids `dress` gives), built
## for cells `cell` m across.
static func library(cell: float = CELL) -> Dictionary:
	var out := {}
	for style in Arch.STYLES:
		for id in PIECES: out[style+"/"+id] = mesh(id,style,cell)
	return out

# --- shared across the styles ------------------------------------------------
# Most pieces are the same shape in every style and differ only in colour.
# `shared(id, cell)` gives such a piece once, its vertex colours turned to
# rows of one palette (a column a style: the colours the four styles give
# that vertex), so a whole island draws in one MultiMesh a piece with the
# style in the instance's custom alpha (shaders/island_town_shared.gdshader).
# A piece whose shape or tinted parts differ by style gives null and keeps
# its per-style meshes.

static var _rows := {}               # four colours (linear) -> palette row
static var _palette_rows: Array = [] # row -> [Color x 4]
static var _shared := {}             # "id/cell" -> ArrayMesh or null
static var _shared_material: ShaderMaterial
static var _palette_size := -1

## The piece `id` shared by every style, or null where the styles differ.
static func shared(id: String, cell: float = CELL) -> ArrayMesh:
	var key := "%s/%.3f" % [id,cell]
	if _shared.has(key): return _shared[key]
	var arrays := []
	for style in Arch.STYLES: arrays.append(mesh(id,style,cell).surface_get_arrays(0))
	var v: PackedVector3Array = arrays[0][Mesh.ARRAY_VERTEX]
	var out: ArrayMesh = null
	var same := true
	for k in range(1,arrays.size()):
		if arrays[k][Mesh.ARRAY_VERTEX] != v: same = false
		var a: PackedColorArray = arrays[k][Mesh.ARRAY_COLOR]
		var a0: PackedColorArray = arrays[0][Mesh.ARRAY_COLOR]
		if same:
			for i in range(a.size()):
				if a[i].a != a0[i].a:
					same = false
					break
	if same:
		var cols := PackedColorArray()
		cols.resize(v.size())
		for i in range(v.size()):
			var four := []
			for k in range(arrays.size()):
				var c: Color = arrays[k][Mesh.ARRAY_COLOR][i]
				four.append(Color(c.r,c.g,c.b))
			var row: int = _rows.get(four,-1)
			if row < 0:
				row = _palette_rows.size()
				_rows[four] = row
				_palette_rows.append(four)
			cols[i] = Color((row%256)/255.0,(row/256)/255.0,0.0,arrays[0][Mesh.ARRAY_COLOR][i].a)
		var surf: Array = (arrays[0] as Array).duplicate()
		surf[Mesh.ARRAY_COLOR] = cols
		out = ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,surf)
		out.surface_set_material(0,shared_material())
	_shared[key] = out
	return out

## The palette's colour for `row` in `style` (tests decode with it).
static func palette_colour(row: int, style: String) -> Color:
	return _palette_rows[row][Arch.STYLES.find(style)]

## The material the shared pieces draw with: its palette brought up to date
## with every row made so far.
static func shared_material() -> ShaderMaterial:
	if _shared_material == null:
		_shared_material = ShaderMaterial.new()
		_shared_material.shader = load("res://shaders/island_town_shared.gdshader")
	if _palette_size != _palette_rows.size():
		_palette_size = _palette_rows.size()
		var img := Image.create(Arch.STYLES.size(),maxi(_palette_size,1),false,Image.FORMAT_RGBA8)
		for r in range(_palette_size):
			for k in range(Arch.STYLES.size()):
				var c: Color = _palette_rows[r][k]
				img.set_pixel(k,r,Color(c.r,c.g,c.b,1.0))
		_shared_material.set_shader_parameter("zs_palette",ImageTexture.create_from_image(img))
	return _shared_material

## The mesh a module draws with in a batched town: the shared piece where
## there is one ("shared/<id>"), else the style's own ("<style>/<id>").
static func batch_key(module_id: String, cell: float = CELL) -> String:
	var id := module_id.get_slice("/",1)
	return "shared/"+id if shared(id,cell) != null else module_id

## Every batch key's mesh, for cells `cell` m across: one shared mesh a
## piece where the styles agree, per-style meshes for the rest.
static func batch_library(cell: float = CELL) -> Dictionary:
	var out := {}
	for id in PIECES:
		var m := shared(id,cell)
		if m != null: out["shared/"+id] = m
		else:
			for style in Arch.STYLES: out[style+"/"+id] = mesh(id,style,cell)
	shared_material()
	return out

# --- walls -------------------------------------------------------------------

static func _window(x: float) -> Dictionary:
	return {"x":x,"w":0.8,"y0":1.0,"ys":2.1,"rise":0.0,"depth":0.3,"shutters":true,"sill":true}

## The wall face at z = +H with its openings (holes, left to right).
static func _wall(g: _Geo, p: Dictionary, holes: Array) -> void:
	var z := H
	var x := -H
	var wall := Color.WHITE
	for hole in holes:
		var hx0: float = hole.x-hole.w*0.5
		var hx1: float = hole.x+hole.w*0.5
		g.rect_z(x,0.0,hx0,STOREY,z,wall,true)
		var outline := _outline(hole)
		if hole.y0 > 0.0: g.rect_z(hx0,0.0,hx1,hole.y0,z,wall,true)
		# Above the opening: from its head to the wall's top.
		var above := PackedVector2Array()
		for i in range(outline.size()):
			var q := outline[i]
			if q.y >= hole.ys-0.001: above.append(q)
		# The head runs right to left in the outline; close along the top.
		above.append(Vector2(hx0,STOREY))
		above.append(Vector2(hx1,STOREY))
		g.poly_z(above,z,wall,true)
		var back = hole.get("back",null)
		var depth: float = hole.depth
		var inner: Color = wall.darkened(0.12) if back == null else back
		g.reveal(outline,z,z-depth,wall.darkened(0.06),true)
		# The pane (or the dark room behind): it glows when the room is lit
		# (UV.x 1, shaders/folk_surface.gdshaderinc ZS_WINDOW_GLOW). Not doors.
		g.glow = hole.get("glow",not hole.get("step",false) and back != p.trim)
		g.poly_z(outline,z-depth,inner if back != null else wall.darkened(0.2),back == null)
		g.glow = false
		if hole.get("sill",false): g.box(Vector3(hx0-0.08,hole.y0-0.07,z-0.05),Vector3(hx1+0.08,hole.y0,z+0.07),wall,true)
		if hole.get("shutters",false):
			g.box(Vector3(hx0-hole.w*0.5-0.02,hole.y0,z),Vector3(hx0-0.02,hole.ys,z+0.05),p.trim,false)
			g.box(Vector3(hx1+0.02,hole.y0,z),Vector3(hx1+hole.w*0.5+0.02,hole.ys,z+0.05),p.trim,false)
		if hole.get("step",false): g.box(Vector3(hx0-0.15,-0.05,z),Vector3(hx1+0.15,0.14,z+0.35),wall,true)
		if hole.get("balcony",false):
			g.box(Vector3(hx0-0.35,-0.04,z),Vector3(hx1+0.35,0.1,z+0.65),wall,true)
			g.box(Vector3(hx0-0.35,0.95,z+0.6),Vector3(hx1+0.35,1.0,z+0.65),p.rail,false)
			var n := 7
			for i in range(n):
				var px: float = lerpf(hx0-0.32,hx1+0.32,float(i)/(n-1))
				g.box(Vector3(px-0.02,0.1,z+0.6),Vector3(px+0.02,0.95,z+0.64),p.rail,false)
		x = hx1
	g.rect_z(x,0.0,H,STOREY,z,wall,true)

## An opening's outline in the face's plane, counter-clockwise: the foot,
## up the right jamb, over the head (flat, or an arch of `rise`) and down.
static func _outline(hole: Dictionary) -> PackedVector2Array:
	var x0: float = hole.x-hole.w*0.5
	var x1: float = hole.x+hole.w*0.5
	var out := PackedVector2Array([Vector2(x0,hole.y0),Vector2(x1,hole.y0),Vector2(x1,hole.ys)])
	var rise: float = hole.rise
	if rise > 0.0:
		var n := 8
		for i in range(1,n):
			var t := PI*float(i)/n
			out.append(Vector2(hole.x+cos(t)*hole.w*0.5,hole.ys+sin(t)*rise))
	out.append(Vector2(x0,hole.ys))
	return out

# --- roofs -------------------------------------------------------------------

static func _slab(g: _Geo, p: Dictionary, terrace: bool) -> void:
	g.box(Vector3(-H-0.04,-0.05,-H-0.04),Vector3(H+0.04,0.12 if terrace else 0.18,H+0.04),Color.WHITE,true)
	if terrace and p == PALETTE["italian_amalfi"]:
		g.box(Vector3(-H+0.25,0.12,-H+0.25),Vector3(H-0.25,0.14,H-0.25),p.pave,false)

static func _vault(g: _Geo, _p: Dictionary) -> void:
	g.box(Vector3(-H-0.04,-0.05,-H-0.04),Vector3(H+0.04,0.12,H+0.04),Color.WHITE,true)
	var n := 8
	var rise := 0.85
	var prof := PackedVector2Array()  # (z, y)
	for i in range(n+1):
		var t := PI*float(i)/n
		prof.append(Vector2(-cos(t)*H,0.12+sin(t)*rise))
	for i in range(n):
		var a := prof[i]
		var b := prof[i+1]
		var out := Vector3(0,(a.y+b.y)*0.5-0.12,(a.x+b.x)*0.5).normalized()
		g.quad(Vector3(-H,a.y,a.x),Vector3(H,a.y,a.x),Vector3(H,b.y,b.x),Vector3(-H,b.y,b.x),Color.WHITE,true,out)
	for sx in [-H,H]:
		for i in range(n):
			g.tri(Vector3(sx,0.12,0),Vector3(sx,prof[i].y,prof[i].x),Vector3(sx,prof[i+1].y,prof[i+1].x),Color.WHITE.darkened(0.04),true,Vector3(sign(sx),0,0))

## A tiled roof, its ridge along x: two slopes overhanging the eaves, the
## gable ends walled in the building's colour (a run of them reads as one).
static func _pitched(g: _Geo, p: Dictionary) -> void:
	var eave := 0.3
	var ridge := 1.25
	var drop := eave*ridge/H
	var tile: Color = p.get("tile",Color("c8643b"))
	g.box(Vector3(-H,-0.05,-H),Vector3(H,0.08,H),Color.WHITE,true)
	for side: float in [-1.0,1.0]:
		var bands := 3
		for i in range(bands):
			var t0 := float(i)/bands
			var t1 := float(i+1)/bands
			var z0: float = side*lerpf(H+eave,0.0,t0)
			var z1: float = side*lerpf(H+eave,0.0,t1)
			var y0 := lerpf(0.08-drop,ridge,t0)
			var y1 := lerpf(0.08-drop,ridge,t1)
			var col := tile.darkened(0.05) if i%2 == 0 else tile.lightened(0.04)
			g.quad(Vector3(-H-0.02,y0,z0),Vector3(H+0.02,y0,z0),Vector3(H+0.02,y1,z1),Vector3(-H-0.02,y1,z1),col,false,Vector3(0,1,side))
		g.quad(Vector3(-H,0.08-drop,side*(H+eave)),Vector3(H,0.08-drop,side*(H+eave)),Vector3(H,0.08,side*H),Vector3(-H,0.08,side*H),tile.darkened(0.35),false,Vector3(0,-1,0))
	for sx: float in [-H,H]:
		g.tri(Vector3(sx,0.08,-H),Vector3(sx,0.08,H),Vector3(sx,ridge,0),Color.WHITE,true,Vector3(sign(sx),0,0))

static func _dome(g: _Geo, p: Dictionary) -> void:
	g.box(Vector3(-H-0.04,-0.05,-H-0.04),Vector3(H+0.04,0.12,H+0.04),Color.WHITE,true)
	var sides := 12
	var r := 1.35
	var drum := 0.75
	g.box(Vector3(-1.55,0.12,-1.55),Vector3(1.55,0.3,1.55),Color.WHITE,true)
	for i in range(sides):
		var a0 := TAU*i/sides
		var a1 := TAU*(i+1)/sides
		var p0 := Vector3(cos(a0)*r,0,sin(a0)*r)
		var p1 := Vector3(cos(a1)*r,0,sin(a1)*r)
		var out := (p0+p1).normalized()
		g.quad(p0+Vector3(0,0.3,0),p1+Vector3(0,0.3,0),p1+Vector3(0,0.3+drum,0),p0+Vector3(0,0.3+drum,0),Color.WHITE,true,out)
	var base_y := 0.3+drum
	var rings := 4
	for j in range(rings):
		var t0 := PI*0.5*j/rings
		var t1 := PI*0.5*(j+1)/rings
		for i in range(sides):
			var a0 := TAU*i/sides
			var a1 := TAU*(i+1)/sides
			var col: Color = p.dome if (i%2 == 0) else p.dome2
			var q := [Vector3(cos(a0)*cos(t0)*r,base_y+sin(t0)*r,sin(a0)*cos(t0)*r),Vector3(cos(a1)*cos(t0)*r,base_y+sin(t0)*r,sin(a1)*cos(t0)*r),
				Vector3(cos(a1)*cos(t1)*r,base_y+sin(t1)*r,sin(a1)*cos(t1)*r),Vector3(cos(a0)*cos(t1)*r,base_y+sin(t1)*r,sin(a0)*cos(t1)*r)]
			var out: Vector3 = ((q[0]+q[2])*0.5-Vector3(0,base_y,0)).normalized()
			if j == rings-1: g.tri(q[0],q[1],q[2],col,false,out)
			else: g.quad(q[0],q[1],q[2],q[3],col,false,out)
	# The lantern and its cross.
	var top := base_y+r
	g.box(Vector3(-0.12,top-0.05,-0.12),Vector3(0.12,top+0.3,0.12),Color.WHITE,true)
	g.box(Vector3(-0.025,top+0.3,-0.025),Vector3(0.025,top+0.75,0.025),p.rail,false)
	g.box(Vector3(-0.15,top+0.55,-0.025),Vector3(0.15,top+0.6,0.025),p.rail,false)

static func _pergola(g: _Geo, p: Dictionary) -> void:
	_slab(g,p,true)
	var post := 0.1
	var hgt := 2.3
	for sx in [-1.6,1.6]:
		for sz in [-1.6,1.6]:
			g.box(Vector3(sx-post,0.12,sz-post),Vector3(sx+post,hgt,sz+post),Color.WHITE,true)
	for sz in [-1.6,0.0,1.6]:
		g.box(Vector3(-1.8,hgt,sz-0.06),Vector3(1.8,hgt+0.14,sz+0.06),p.wood,false)
	for i in range(6):
		var sx := lerpf(-1.7,1.7,i/5.0)
		g.box(Vector3(sx-0.04,hgt+0.14,-1.8),Vector3(sx+0.04,hgt+0.22,1.8),p.wood,false)
	var r := RandomNumberGenerator.new()
	r.seed = 77
	for i in range(9):
		var c := Vector3(r.randf_range(-1.6,1.6),hgt+0.25,r.randf_range(-1.6,1.6))
		var s := Vector3(r.randf_range(0.3,0.6),r.randf_range(0.15,0.3),r.randf_range(0.3,0.6))
		g.box(c-s,c+s,p.leaf.lightened(r.randf_range(-0.1,0.15)),false)
		if i%3 == 0:
			var f := Vector3(c.x,hgt+0.06,c.z)
			g.box(f-Vector3(0.1,0.18,0.1),f+Vector3(0.1,0.0,0.1),GRAPES,false)

static func _chimney(g: _Geo, p: Dictionary) -> void:
	_slab(g,p,true)
	var c := Vector3(1.25,0.12,-1.25)
	g.box(c+Vector3(-0.3,0,-0.3),c+Vector3(0.3,1.25,0.3),Color.WHITE,true)
	g.box(c+Vector3(-0.42,1.25,-0.42),c+Vector3(0.42,1.35,0.42),Color.WHITE,true)
	g.box(c+Vector3(-0.12,1.35,-0.12),c+Vector3(0.12,1.6,0.12),Color.WHITE,true)
	g.box(c+Vector3(-0.31,0.85,-0.08),c+Vector3(-0.29,1.05,0.08),p.glass,false)

# --- the ground and the rest ---------------------------------------------------

static func _court(g: _Geo, p: Dictionary) -> void:
	g.box(Vector3(-H,-0.15,-H),Vector3(H,0.04,H),Color.WHITE,true)
	var n := 3
	var tile := CELL/n
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in range(n):
		for j in range(n):
			var x0 := -H+i*tile+0.06
			var z0 := -H+j*tile+0.06
			g.box(Vector3(x0,0.04,z0),Vector3(x0+tile-0.12,0.06,z0+tile-0.12),p.pave.lightened(r.randf_range(-0.06,0.08)),false)

## A planted court: a raised bed in a whitewashed kerb, a citrus tree
## (Amalfi, Liguria) or an olive (Greece, Hydra), pots along a paved strip.
static func _garden(g: _Geo, p: Dictionary) -> void:
	g.box(Vector3(-H,-0.15,-H),Vector3(H,0.04,H),Color.WHITE,true)
	g.box(Vector3(-H+0.1,0.04,H-0.9),Vector3(H-0.1,0.06,H-0.1),p.pave,false)
	var bed := [Vector3(-1.5,0.04,-1.6),Vector3(1.5,0.45,0.9)]
	g.box(bed[0],Vector3(bed[1].x,0.45,bed[0].z+0.15),Color.WHITE,true)
	g.box(Vector3(bed[0].x,0.04,bed[1].z-0.15),bed[1],Color.WHITE,true)
	g.box(bed[0],Vector3(bed[0].x+0.15,0.45,bed[1].z),Color.WHITE,true)
	g.box(Vector3(bed[1].x-0.15,0.04,bed[0].z),bed[1],Color.WHITE,true)
	g.box(bed[0]+Vector3(0.15,0,0.15),Vector3(bed[1].x-0.15,0.38,bed[1].z-0.15),Color("6b4f36"),false)
	var citrus: bool = p.get("citrus",false)
	var trunk := Vector3(-0.2,0.38,-0.35)
	g.box(trunk+Vector3(-0.09,0,-0.09),trunk+Vector3(0.09,1.4,0.09),p.wood,false)
	var r := RandomNumberGenerator.new()
	r.seed = 31
	var leaf: Color = p.leaf.darkened(0.15) if citrus else Color("8a9a6b")
	for i in range(6):
		var c := trunk+Vector3(r.randf_range(-0.7,0.7),r.randf_range(1.5,2.3),r.randf_range(-0.7,0.7))
		var e := Vector3(r.randf_range(0.35,0.6),r.randf_range(0.3,0.45),r.randf_range(0.35,0.6))
		g.box(c-e,c+e,leaf.lightened(r.randf_range(-0.08,0.1)),false)
		if citrus:
			for k in range(2):
				var f := c+Vector3(r.randf_range(-e.x,e.x),-e.y+0.05,e.z*r.randf_range(-1,1))
				g.box(f-Vector3.ONE*0.07,f+Vector3.ONE*0.07,Color("f2b630") if i%2 == 0 else Color("f0d23a"),false)
	# Pots with low shrubs (geraniums, basil).
	for i in range(3):
		var x := -1.4+i*1.4
		var base := Vector3(x,0.06,H-0.5)
		g.box(base+Vector3(-0.2,0,-0.2),base+Vector3(0.2,0.42,0.2),Color("b5653f"),false)
		g.box(base+Vector3(-0.24,0.42,-0.24),base+Vector3(0.24,0.7,0.24),p.leaf if i != 1 else Color("c2453e"),false)

## Steps up a storey across the cell, from its front (+Z, low) to its back,
## low whitewashed walls each side: the walkway climbing the hill.
static func _court_steps(g: _Geo, _p: Dictionary) -> void:
	var n := 12
	var rise := STOREY/n
	var run := CELL/n
	for i in range(n):
		var z1 := H-run*i
		g.box(Vector3(-H+0.25,-0.15,z1-run-0.01),Vector3(H-0.25,rise*(i+1),z1),Color.WHITE,true)
	# The side walls: three stepped lengths each side.
	for sx: float in [-H,H-0.25]:
		for i in range(3):
			var z1 := H-CELL*i/3.0
			g.box(Vector3(sx,-0.15,z1-CELL/3.0),Vector3(sx+0.25,STOREY*(i+1)/3.0+0.6,z1),Color.WHITE,true)

## An arch over the lane beyond the +Z face, carrying a room's worth of wall
## across to the next house (a Cycladic covered alley): its faces on x =
## +-0.9, the vault's soffit between, the deck on top.
static func _link_arch(g: _Geo, _p: Dictionary) -> void:
	var t := 0.9
	var z0 := H
	var z1 := H+CELL
	var ys := 2.0
	var rise := 0.9
	var top := STOREY+0.3
	var n := 10
	var curve := PackedVector2Array()   # (z, y), z1 to z0 over the top
	for i in range(n+1):
		var a := PI*float(i)/n
		curve.append(Vector2((z0+z1)*0.5+cos(a)*CELL*0.5,ys+sin(a)*rise))
	for sx: float in [-t,t]:
		var face := PackedVector2Array(curve)
		face.append(Vector2(z0,top))
		face.append(Vector2(z1,top))
		var idx := Geometry2D.triangulate_polygon(face)
		for i in range(0,idx.size(),3):
			var a := face[idx[i]]
			var b := face[idx[i+1]]
			var c := face[idx[i+2]]
			g.tri(Vector3(sx,a.y,a.x),Vector3(sx,b.y,b.x),Vector3(sx,c.y,c.x),Color.WHITE,true,Vector3(sign(sx),0,0))
	for i in range(n):
		var a := curve[i]
		var b := curve[i+1]
		var mid := (a+b)*0.5
		var into := Vector3(0,ys-mid.y,(z0+z1)*0.5-mid.x)
		g.quad(Vector3(-t,a.y,a.x),Vector3(t,a.y,a.x),Vector3(t,b.y,b.x),Vector3(-t,b.y,b.x),Color.WHITE.darkened(0.06),true,into)
	g.box(Vector3(-t-0.05,top,z0),Vector3(t+0.05,top+0.12,z1),Color.WHITE,true)
	# The jambs down the two walls to the lane.
	g.box(Vector3(-t,0.0,z0),Vector3(t,ys,z0+0.2),Color.WHITE,true)
	g.box(Vector3(-t,0.0,z1-0.2),Vector3(t,ys,z1),Color.WHITE,true)

static func _gate(g: _Geo, p: Dictionary) -> void:
	var z0 := H-0.25
	g.box(Vector3(-H,-0.1,z0),Vector3(-0.75,1.3,H),Color.WHITE,true)
	g.box(Vector3(0.75,-0.1,z0),Vector3(H,1.3,H),Color.WHITE,true)
	g.box(Vector3(-0.95,-0.1,z0-0.05),Vector3(-0.75,2.1,H+0.05),Color.WHITE,true)
	g.box(Vector3(0.75,-0.1,z0-0.05),Vector3(0.95,2.1,H+0.05),Color.WHITE,true)
	g.box(Vector3(-0.95,2.1,z0-0.05),Vector3(0.95,2.35,H+0.05),Color.WHITE,true)
	g.box(Vector3(-0.72,0.05,z0+0.08),Vector3(0.72,1.55,z0+0.14),p.trim,false)

static func _stair(g: _Geo, _p: Dictionary) -> void:
	var n := 11
	var run := CELL-0.4
	var rise := STOREY/n
	for i in range(n):
		var x0 := -H+0.2+run*i/n
		g.box(Vector3(x0,-0.05,-H),Vector3(x0+run/n+0.01,rise*(i+1),-H+1.0),Color.WHITE,true)
	# A low wall up its open side.
	for i in range(n):
		var x0 := -H+0.2+run*i/n
		g.box(Vector3(x0,rise*(i+1),-H+0.88),Vector3(x0+run/n+0.01,rise*(i+1)+0.5,-H+1.0),Color.WHITE,true)

static func _bell(g: _Geo, p: Dictionary) -> void:
	var z1 := H
	var z0 := H-0.3
	var hole := {"x":0.0,"w":0.6,"y0":0.6,"ys":1.25,"rise":0.3}
	var outline := _outline(hole)
	var wall := Color.WHITE
	for side in [z1,z0]:
		var flip: bool = side == z0
		g.rect_z(-0.9,0.0,-0.3,2.0,side,wall,true,flip)
		g.rect_z(0.3,0.0,0.9,2.0,side,wall,true,flip)
		g.rect_z(-0.3,0.0,0.3,0.6,side,wall,true,flip)
		var above := PackedVector2Array()
		for q in outline:
			if q.y >= 1.249: above.append(q)
		above.append(Vector2(-0.3,2.0))
		above.append(Vector2(0.3,2.0))
		g.poly_z(above,side,wall,true,flip)
	g.reveal(outline,z1,z0,wall.darkened(0.08),true)
	g.box(Vector3(-0.9,2.0,z0),Vector3(0.9,2.12,z1),wall,true)
	g.box(Vector3(-0.9,0.0,z0),Vector3(-0.89,2.0,z1),wall,true)
	g.box(Vector3(0.89,0.0,z0),Vector3(0.9,2.0,z1),wall,true)
	g.box(Vector3(-0.12,0.95,z0+0.05),Vector3(0.12,1.3,z1-0.05),p.bell,false)
	g.box(Vector3(-0.025,2.12,(z0+z1)*0.5-0.025),Vector3(0.025,2.6,(z0+z1)*0.5+0.025),p.rail,false)
	g.box(Vector3(-0.14,2.38,(z0+z1)*0.5-0.025),Vector3(0.14,2.43,(z0+z1)*0.5+0.025),p.rail,false)


# --- the yard and the plot line ------------------------------------------------
# A yard piece fills its cell on the court's ground and keeps within 1.6 m of
# its middle, clear of the plot-line strip; its back (-Z) leans on the house.
# A plot-line piece runs along the cell's +Z side, as court_wall does.

const EARTH := Color("7a5a3e")
const CLOTHES := [Color("f4f2ec"),Color("3b6fb6"),Color("d9584a"),Color("f0c24a"),Color("e8e2d4")]

## Earth in a whitewashed kerb, for what is planted on the ground.
static func _earth(g: _Geo, _p: Dictionary) -> void:
	g.box(Vector3(-H,-0.15,-H),Vector3(H,0.03,H),Color.WHITE,true)
	g.box(Vector3(-H+0.25,0.03,-H+0.25),Vector3(H-0.25,0.08,H-0.25),EARTH,false)

static func _pot(g: _Geo, at: Vector3, r: float, hgt: float, bloom: Color) -> void:
	g.box(at+Vector3(-r,0,-r),at+Vector3(r,hgt,r),Color("b5653f"),false)
	g.box(at+Vector3(-r*1.2,hgt,-r*1.2),at+Vector3(r*1.2,hgt+r*1.4,r*1.2),bloom,false)

## A round crown of leaf blocks over `trunk`'s top, with fruit when `fruit`.
static func _crown(g: _Geo, top: Vector3, spread: float, leaf: Color, seed: int, n: int, fruit: Color = Color(0,0,0,0)) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	for i in range(n):
		var c := top+Vector3(r.randf_range(-spread,spread),r.randf_range(-0.2,0.5),r.randf_range(-spread,spread))
		var e := Vector3(r.randf_range(0.3,0.5),r.randf_range(0.25,0.4),r.randf_range(0.3,0.5))*(spread/0.7)
		g.box(c-e,c+e,leaf.lightened(r.randf_range(-0.08,0.1)),false)
		if fruit.a > 0.0 and i%2 == 0:
			var f := c+Vector3(e.x*0.6,-e.y+0.04,e.z)
			g.box(f-Vector3.ONE*0.07,f+Vector3.ONE*0.07,fruit,false)

## A well: a whitewashed kerb round dark water, a wooden frame and bucket.
static func _well(g: _Geo, p: Dictionary) -> void:
	_court(g,p)
	var c := Vector3(0.4,0.06,-0.4)
	var r := 0.6
	g.box(c+Vector3(-r,0,-r),c+Vector3(r,0.8,-r+0.18),Color.WHITE,true)
	g.box(c+Vector3(-r,0,r-0.18),c+Vector3(r,0.8,r),Color.WHITE,true)
	g.box(c+Vector3(-r,0,-r+0.18),c+Vector3(-r+0.18,0.8,r-0.18),Color.WHITE,true)
	g.box(c+Vector3(r-0.18,0,-r+0.18),c+Vector3(r,0.8,r-0.18),Color.WHITE,true)
	g.box(c+Vector3(-r+0.18,0.5,-r+0.18),c+Vector3(r-0.18,0.55,r-0.18),Color("1d3340"),false)
	for sx in [-r+0.05,r-0.15]:
		g.box(c+Vector3(sx,0.8,-0.05),c+Vector3(sx+0.1,1.9,0.05),p.wood,false)
	g.box(c+Vector3(-r,1.8,-0.06),c+Vector3(r,1.9,0.06),p.wood,false)
	g.box(c+Vector3(-0.12,1.2,-0.12),c+Vector3(0.12,1.45,0.12),Color("6c6f73"),false)
	g.box(c+Vector3(-0.01,1.45,-0.01),c+Vector3(0.01,1.8,0.01),Color("2b2b2b"),false)

## A rainwater cistern: a long whitewashed block, its lid and a pump spout.
static func _cistern(g: _Geo, p: Dictionary) -> void:
	_court(g,p)
	g.box(Vector3(-1.3,0.06,-1.6),Vector3(1.3,0.75,-0.3),Color.WHITE,true)
	g.box(Vector3(-1.38,0.75,-1.68),Vector3(1.38,0.83,-0.22),Color.WHITE,true)
	g.box(Vector3(-0.35,0.83,-1.3),Vector3(0.35,0.9,-0.6),p.trim,false)
	g.box(Vector3(0.8,0.75,-0.45),Vector3(0.95,1.25,-0.3),Color("4a4d50"),false)
	g.box(Vector3(0.82,1.1,-0.3),Vector3(0.93,1.18,-0.05),Color("4a4d50"),false)
	g.box(Vector3(0.7,0.06,-0.25),Vector3(1.05,0.3,0.05),Color.WHITE,true)
	_pot(g,Vector3(-1.1,0.06,0.2),0.18,0.35,p.leaf)

## A bread oven: a whitewashed dome on a plinth, its dark mouth, firewood.
static func _oven(g: _Geo, p: Dictionary) -> void:
	_court(g,p)
	var c := Vector3(0.0,0.06,-0.7)
	g.box(c+Vector3(-0.85,0,-0.8),c+Vector3(0.85,0.7,0.8),Color.WHITE,true)
	var tiers := [[0.72,0.7,1.0],[0.6,1.0,1.2],[0.42,1.2,1.35],[0.22,1.35,1.45]]
	for t in tiers:
		g.box(c+Vector3(-t[0],t[1],-t[0]),c+Vector3(t[0],t[2],t[0]),Color.WHITE,true)
	g.box(c+Vector3(-0.25,0.72,0.66),c+Vector3(0.25,1.05,0.74),Color("241c16"),false)
	g.box(c+Vector3(0.3,1.2,-0.4),c+Vector3(0.45,1.7,-0.25),Color.WHITE,true)
	for k in range(3):
		var y := 0.06+k*0.16
		g.box(Vector3(1.0,y,-1.5),Vector3(1.55,y+0.15,-0.4),p.wood.darkened(0.1*k),false)

## A washing line between two posts, the wash pegged out on it.
static func _laundry(g: _Geo, p: Dictionary) -> void:
	_court(g,p)
	for sx in [-1.55,1.55]:
		g.box(Vector3(sx-0.05,0.06,-0.05),Vector3(sx+0.05,1.95,0.05),p.wood,false)
	g.box(Vector3(-1.55,1.85,-0.01),Vector3(1.55,1.87,0.01),Color("dddddd"),false)
	var x := -1.3
	var r := RandomNumberGenerator.new()
	r.seed = 9
	for k in range(5):
		var wdt := r.randf_range(0.35,0.6)
		var drop := r.randf_range(0.5,0.9)
		g.box(Vector3(x,1.85-drop,-0.02),Vector3(x+wdt,1.85,0.02),CLOTHES[(k*2+1)%CLOTHES.size()],false)
		x += wdt+0.08
	_pot(g,Vector3(1.2,0.06,-1.2),0.2,0.4,Color("c2453e"))

## A hen house: a small whitewashed coop under a tiled lean-to roof, a run
## fenced in slats, the hens.
static func _coop(g: _Geo, p: Dictionary) -> void:
	_earth(g,p)
	var roof: Color = p.get("tile",p.wood)
	g.box(Vector3(-1.5,0.08,-1.6),Vector3(-0.2,1.0,-0.6),Color.WHITE,true)
	g.box(Vector3(-1.6,1.0,-1.7),Vector3(-0.1,1.1,-0.5),roof,false)
	g.box(Vector3(-1.0,0.08,-0.61),Vector3(-0.7,0.45,-0.58),Color("241c16"),false)
	g.box(Vector3(-0.9,0.08,-0.58),Vector3(-0.8,0.12,-0.2),p.wood,false)
	for k in range(5):
		var x := -1.6+k*0.8
		g.box(Vector3(x-0.04,0.08,1.0),Vector3(x+0.04,0.8,1.08),p.wood,false)
	g.box(Vector3(-1.6,0.62,1.0),Vector3(1.6,0.68,1.08),p.wood,false)
	g.box(Vector3(1.56,0.08,-0.6),Vector3(1.64,0.8,1.08),p.wood,false)
	g.box(Vector3(1.56,0.62,-0.6),Vector3(1.64,0.68,1.0),p.wood,false)
	for at in [Vector3(0.2,0.08,0.1),Vector3(0.8,0.08,0.5),Vector3(0.6,0.08,-0.3),Vector3(-0.4,0.08,0.5)]:
		g.box(at+Vector3(-0.13,0.0,-0.09),at+Vector3(0.13,0.2,0.09),Color("efe9dc"),false)
		g.box(at+Vector3(0.08,0.2,-0.04),at+Vector3(0.16,0.3,0.04),Color("c23b2e"),false)

## Vegetable rows on worked earth, tomatoes up their canes at the back.
static func _veg(g: _Geo, p: Dictionary) -> void:
	_earth(g,p)
	var r := RandomNumberGenerator.new()
	r.seed = 21
	for row in range(4):
		var z := -0.9+row*0.65
		g.box(Vector3(-1.5,0.08,z-0.18),Vector3(1.5,0.16,z+0.18),EARTH.darkened(0.12),false)
		for k in range(3):
			var x := -1.0+k*1.0+r.randf_range(-0.1,0.1)
			var s := r.randf_range(0.14,0.22)
			g.box(Vector3(x-s,0.16,z-s),Vector3(x+s,0.16+s*1.4,z+s),p.leaf.lightened(r.randf_range(0.0,0.2)),false)
	for k in range(4):
		var x := -1.3+k*0.85
		g.box(Vector3(x-0.025,0.08,-1.5),Vector3(x+0.025,1.4,-1.45),p.wood,false)
		g.box(Vector3(x-0.16,0.5,-1.62),Vector3(x+0.16,1.2,-1.33),p.leaf.darkened(0.15),false)
		g.box(Vector3(x+0.05,0.7,-1.36),Vector3(x+0.17,0.82,-1.28),Color("d43a2a"),false)

## An old olive in a ring of stones, silver-green.
static func _olive(g: _Geo, p: Dictionary) -> void:
	_earth(g,p)
	var st: Color = p.stone
	for k in range(8):
		var a := TAU*k/8.0
		var c := Vector3(cos(a)*0.9,0.08,sin(a)*0.9)
		g.box(c-Vector3(0.2,0,0.2),c+Vector3(0.2,0.25,0.2),st.lightened(0.05*(k%3)),false)
	var bark := Color("6a5a48")
	g.box(Vector3(-0.2,0.08,-0.15),Vector3(0.15,0.9,0.2),bark,false)
	g.box(Vector3(-0.05,0.8,-0.05),Vector3(0.35,1.5,0.3),bark,false)
	g.box(Vector3(-0.35,0.9,-0.25),Vector3(-0.05,1.5,0.05),bark,false)
	_crown(g,Vector3(0.0,1.9,0.0),1.1,Color("8a9a6b"),13,8)

## A vine on a pergola of posts and beams, grapes hanging, a table and
## benches beneath.
static func _vine(g: _Geo, p: Dictionary) -> void:
	_court(g,p)
	var hgt := 2.3
	for sx in [-1.55,1.55]:
		for sz in [-1.55,1.55]:
			g.box(Vector3(sx-0.07,0.06,sz-0.07),Vector3(sx+0.07,hgt,sz+0.07),Color.WHITE,true)
	for sz in [-1.55,1.55]:
		g.box(Vector3(-1.7,hgt,sz-0.06),Vector3(1.7,hgt+0.12,sz+0.06),p.wood,false)
	for k in range(3):
		var x := lerpf(-1.5,1.5,k/2.0)
		g.box(Vector3(x-0.04,hgt+0.12,-1.7),Vector3(x+0.04,hgt+0.2,1.7),p.wood,false)
	_crown(g,Vector3(0.0,hgt+0.25,0.0),1.3,p.leaf,57,6,Color("5a2d5c"))
	g.box(Vector3(-0.6,0.06,-0.4),Vector3(0.6,0.75,0.4),p.wood,false)
	for sz in [-0.85,0.85]:
		g.box(Vector3(-0.6,0.06,sz-0.15),Vector3(0.6,0.45,sz+0.15),p.wood.darkened(0.1),false)

## A built-in bench along the back, cushioned, a little table and pots.
static func _bench(g: _Geo, p: Dictionary) -> void:
	_court(g,p)
	g.box(Vector3(-1.6,0.06,-1.6),Vector3(1.0,0.5,-1.1),Color.WHITE,true)
	g.box(Vector3(-1.6,0.5,-1.6),Vector3(1.0,0.9,-1.48),Color.WHITE,true)
	g.box(Vector3(-1.5,0.5,-1.47),Vector3(0.9,0.58,-1.12),p.trim,false)
	g.box(Vector3(-0.5,0.06,-0.7),Vector3(0.2,0.65,-0.2),p.wood,false)
	g.box(Vector3(-0.15,0.65,-0.5),Vector3(-0.05,0.78,-0.4),Color("f4f2ec"),false)
	_pot(g,Vector3(1.35,0.06,-1.35),0.22,0.5,Color("c2453e"))
	_pot(g,Vector3(1.35,0.06,-0.8),0.16,0.35,p.leaf)

## A lean-to shed against the house: whitewashed walls, a tile or plank
## roof, a plank door, firewood under the eaves.
static func _shed(g: _Geo, p: Dictionary) -> void:
	_court(g,p)
	var roof: Color = p.get("tile",p.wood)
	g.box(Vector3(-1.5,0.06,-1.6),Vector3(-1.35,1.9,-0.3),Color.WHITE,true)
	g.box(Vector3(1.35,0.06,-1.6),Vector3(1.5,1.9,-0.3),Color.WHITE,true)
	g.box(Vector3(-1.35,0.06,-1.6),Vector3(1.35,1.9,-1.45),Color.WHITE,true)
	g.box(Vector3(-1.35,0.06,-0.45),Vector3(-0.3,1.9,-0.3),Color.WHITE,true)
	g.box(Vector3(0.6,0.06,-0.45),Vector3(1.35,1.9,-0.3),Color.WHITE,true)
	g.box(Vector3(-0.3,1.6,-0.45),Vector3(0.6,1.9,-0.3),Color.WHITE,true)
	g.box(Vector3(-0.3,0.06,-0.42),Vector3(0.6,1.6,-0.36),p.trim.darkened(0.1),false)
	g.box(Vector3(-1.65,1.9,-1.7),Vector3(1.65,2.0,-0.05),roof,false)
	for k in range(2):
		g.box(Vector3(0.75,0.06+k*0.16,-0.25),Vector3(1.45,0.2+k*0.16,0.05),p.wood.darkened(0.1*k),false)

## Pots in the corners and along the walls: geraniums, basil, a bay, the
## middle and the way through left clear.
static func _pots(g: _Geo, p: Dictionary) -> void:
	_court(g,p)
	var blooms := [Color("c2453e"),p.leaf,Color("d6488f"),p.leaf.lightened(0.15),Color("f2f0ea"),Color("c2453e")]
	var at := [Vector3(-1.45,0.06,-1.45),Vector3(-1.0,0.06,-1.5),Vector3(1.45,0.06,-1.45),Vector3(1.45,0.06,-0.95),
		Vector3(-1.45,0.06,1.2),Vector3(1.4,0.06,1.3)]
	for k in range(at.size()):
		_pot(g,at[k],0.14+0.05*(k%3),0.3+0.12*(k%2),blooms[k])
	g.box(Vector3(-1.62,0.06,-0.9),Vector3(-1.3,0.06+1.4,-0.6),Color("b5653f").darkened(0.1),false)
	g.box(Vector3(-1.7,1.4,-1.0),Vector3(-1.22,2.0,-0.5),p.leaf.darkened(0.2),false)

## Fishing nets on a drying frame, a small upturned boat, crates.
static func _nets(g: _Geo, p: Dictionary) -> void:
	_court(g,p)
	for sx in [-1.5,0.2]:
		g.box(Vector3(sx-0.05,0.06,-1.5),Vector3(sx+0.05,1.7,-1.4),p.wood,false)
	g.box(Vector3(-1.55,1.6,-1.5),Vector3(0.25,1.68,-1.4),p.wood,false)
	g.box(Vector3(-1.45,0.5,-1.47),Vector3(0.15,1.6,-1.43),Color("3f5a4a"),false)
	g.box(Vector3(-1.2,0.3,-1.48),Vector3(-0.4,0.5,-1.42),Color("b86b3c"),false)
	# The boat, keel up: a tapering hull in the trim colour.
	var hull: Color = p.trim
	g.box(Vector3(-1.0,0.06,-0.2),Vector3(1.0,0.35,0.6),hull,false)
	g.box(Vector3(-0.8,0.35,-0.1),Vector3(0.8,0.5,0.5),hull.lightened(0.1),false)
	g.box(Vector3(-1.3,0.06,0.05),Vector3(-1.0,0.3,0.35),hull,false)
	g.box(Vector3(1.0,0.06,0.05),Vector3(1.3,0.3,0.35),hull,false)
	g.box(Vector3(-1.0,0.35,0.15),Vector3(1.0,0.42,0.25),Color("f4f2ec"),false)
	for at in [Vector3(1.0,0.06,-1.4),Vector3(1.0,0.36,-1.3)]:
		g.box(at,at+Vector3(0.5,0.3,0.4),p.wood.lightened(0.1),false)

## Two lemon trees on the earth, a bench of pots between.
static func _citrus(g: _Geo, p: Dictionary) -> void:
	_earth(g,p)
	for k in range(2):
		var x := -0.85+k*1.7
		g.box(Vector3(x-0.08,0.08,-0.48),Vector3(x+0.08,1.1,-0.32),p.wood,false)
		_crown(g,Vector3(x,1.45,-0.4),0.6,p.leaf.darkened(0.15),40+k,5,Color("f0d23a"))
	_pot(g,Vector3(0.0,0.08,0.9),0.2,0.4,Color("c2453e"))

## A dry-stone wall: courses of rough stone, no mortar, an uneven top.
static func _drystone(g: _Geo, p: Dictionary) -> void:
	var st: Color = p.stone
	var r := RandomNumberGenerator.new()
	r.seed = 3
	var z0 := H-0.4
	for course in range(2):
		var x := -H
		var y0 := -0.1+course*0.5
		while x < H-0.01:
			var run_len := minf(r.randf_range(0.55,1.1),H-x)
			var top := y0+0.5+(r.randf_range(0.0,0.15) if course == 1 else 0.0)
			var inset := r.randf_range(0.0,0.05)
			g.box(Vector3(x,y0,z0+inset+course*0.04),Vector3(x+run_len-0.02,top,H-inset),st.lightened(r.randf_range(-0.12,0.1)),false)
			x += run_len

## A picket fence painted in the trim colour, between two stout posts.
static func _fence(g: _Geo, p: Dictionary) -> void:
	var z := H-0.12
	var paint: Color = p.trim.lightened(0.15)
	for x in [-H+0.08,H-0.08]:
		g.box(Vector3(x-0.08,-0.1,z-0.08),Vector3(x+0.08,1.25,z+0.08),Color.WHITE,true)
	for y in [0.3,0.85]:
		g.box(Vector3(-H,y,z-0.04),Vector3(H,y+0.08,z-0.01),paint.darkened(0.15),false)
	for k in range(12):
		var x := -H+0.3+k*(CELL-0.6)/11.0
		g.box(Vector3(x-0.06,-0.05,z),Vector3(x+0.06,1.05+0.05*(k%2),z+0.04),paint,false)

## A clipped hedge on a stone kerb, bougainvillea through it here and there.
static func _hedge(g: _Geo, p: Dictionary) -> void:
	var z0 := H-0.6
	g.box(Vector3(-H,-0.1,z0),Vector3(H,0.25,H),p.stone,false)
	var r := RandomNumberGenerator.new()
	r.seed = 17
	var x := -H
	while x < H-0.01:
		var run_len := minf(r.randf_range(0.7,1.2),H-x)
		g.box(Vector3(x,0.25,z0+0.05),Vector3(x+run_len,r.randf_range(1.1,1.4),H-0.05),p.leaf.darkened(r.randf_range(0.05,0.25)),false)
		x += run_len
	g.box(Vector3(-0.9,0.9,H-0.08),Vector3(-0.3,1.3,H+0.02),Color("c23f86"),false)
	g.box(Vector3(0.8,1.0,z0-0.02),Vector3(1.3,1.35,z0+0.1),Color("c23f86"),false)

## A low whitewashed wall under an iron (or painted) rail.
static func _rail(g: _Geo, p: Dictionary) -> void:
	var z0 := H-0.25
	g.box(Vector3(-H,-0.1,z0),Vector3(H,0.7,H),Color.WHITE,true)
	g.box(Vector3(-H,0.7,z0-0.03),Vector3(H,0.76,H+0.03),Color.WHITE,true)
	var z := (z0+H)*0.5
	for k in range(9):
		var x := -H+0.1+k*(CELL-0.2)/8.0
		g.box(Vector3(x-0.02,0.76,z-0.02),Vector3(x+0.02,1.25,z+0.02),p.rail,false)
	g.box(Vector3(-H,1.22,z-0.035),Vector3(H,1.28,z+0.035),p.rail,false)

## A campanile of dressed stone (Hvar, Korcula, Trogir): a square shaft
## three storeys high with string courses, a belfry of arched openings each
## side, a cornice and a low tiled pyramid. Its front (+Z) faces the
## church's way.
static func _tower(g: _Geo, p: Dictionary) -> void:
	var r := 1.1
	var shaft := STOREY*3.0
	g.box(Vector3(-r,-0.2,-r),Vector3(r,shaft,r),Color.WHITE,true)
	for y in [STOREY,STOREY*2.0]:
		g.box(Vector3(-r-0.06,y,-r-0.06),Vector3(r+0.06,y+0.14,r+0.06),Color.WHITE.darkened(0.06),true)
	g.box(Vector3(-r-0.1,shaft,-r-0.1),Vector3(r+0.1,shaft+0.2,r+0.1),Color.WHITE.darkened(0.05),true)
	var belfry := shaft+0.2
	var bh := 2.2
	for sx in [-r,r-0.3]:
		for sz in [-r,r-0.3]:
			g.box(Vector3(sx,belfry,sz),Vector3(sx+0.3,belfry+bh,sz+0.3),Color.WHITE,true)
	g.box(Vector3(-0.08,belfry,-r),Vector3(0.08,belfry+bh,r),Color.WHITE,true)
	g.box(Vector3(-r,belfry,-0.08),Vector3(r,belfry+bh,0.08),Color.WHITE,true)
	g.box(Vector3(-r,belfry+bh-0.45,-r),Vector3(r,belfry+bh,r),Color.WHITE,true)
	g.box(Vector3(-0.25,belfry+0.6,-0.25),Vector3(0.25,belfry+1.3,0.25),p.bell,false)
	var top := belfry+bh
	g.box(Vector3(-r-0.15,top,-r-0.15),Vector3(r+0.15,top+0.18,r+0.15),Color.WHITE.darkened(0.05),true)
	var tile: Color = p.get("tile",p.dome)
	var apex := Vector3(0,top+1.6,0)
	var e := r+0.2
	var y0 := top+0.18
	var corners := [Vector3(-e,y0,-e),Vector3(e,y0,-e),Vector3(e,y0,e),Vector3(-e,y0,e)]
	for k in range(4):
		var a: Vector3 = corners[k]
		var b2: Vector3 = corners[(k+1)%4]
		var mid := (a+b2)*0.5
		g.tri(a,b2,apex,tile,false,Vector3(mid.x,0.5,mid.z))
	g.box(Vector3(-0.03,apex.y,-0.03),Vector3(0.03,apex.y+0.6,0.03),p.rail,false)
	g.box(Vector3(-0.2,apex.y+0.38,-0.03),Vector3(0.2,apex.y+0.44,0.03),p.rail,false)

const BRICK := Color("a5523a")
const MORTAR := Color("d8cfc0")
const GRAPES := Color("4e2a57")
const BOUGAINVILLEA := Color("c23f86")

## A brick garden wall in running bond, pale mortar in the joints, a stone
## coping on top.
static func _brick(g: _Geo, p: Dictionary) -> void:
	var z0 := H-0.28
	g.box(Vector3(-H,-0.1,z0+0.02),Vector3(H,1.3,H-0.02),MORTAR,false)
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var course := 0.22
	for k in range(6):
		var y0 := -0.1+k*course
		var x := -H+(0.0 if k%2 == 0 else -0.5)
		while x < H-0.01:
			var x0 := maxf(x,-H)
			var x1 := minf(x+1.0,H)
			g.box(Vector3(x0+0.015,y0+0.015,z0),Vector3(x1-0.015,y0+course-0.015,H),BRICK.lightened(r.randf_range(-0.1,0.08)),false)
			x += 1.0
	g.box(Vector3(-H,1.22,z0-0.04),Vector3(H,1.34,H+0.04),p.stone.lightened(0.1),false)

## A vine up the wall before the +Z face: a woody stem, leaf clumps, and
## grapes (Italy) or bougainvillea flowers (Greece, Hydra).
static func _wall_vine(g: _Geo, p: Dictionary) -> void:
	var z := H
	g.box(Vector3(-0.08,0.0,z),Vector3(0.08,2.0,z+0.1),p.wood.darkened(0.2),false)
	var r := RandomNumberGenerator.new()
	r.seed = 23
	var flower: Color = GRAPES if p.get("citrus",false) else BOUGAINVILLEA
	for k in range(8):
		var c := Vector3(r.randf_range(-1.3,1.3),r.randf_range(1.2,2.9),z+0.12)
		var e := Vector3(r.randf_range(0.3,0.55),r.randf_range(0.2,0.35),0.12)
		g.box(c-e,c+e,p.leaf.lightened(r.randf_range(-0.15,0.1)),false)
		if k%2 == 0:
			var f := c+Vector3(r.randf_range(-e.x,e.x)*0.6,-e.y,0.08)
			var fe := Vector3(0.12,0.16,0.08) if flower == GRAPES else Vector3(0.2,0.14,0.08)
			g.box(f-fe,f+fe,flower,false)

## A washing line across the cell along x, a storey up from the court:
## brackets on the walls each side, the wash pegged out between.
static func _line_across(g: _Geo, _p: Dictionary) -> void:
	var y := 1.0
	for x in [-H,H-0.12]:
		g.box(Vector3(x,y-0.05,-0.04),Vector3(x+0.12,y+0.05,0.04),Color("4a4d50"),false)
	g.box(Vector3(-H,y-0.01,-0.01),Vector3(H,y+0.01,0.01),Color("dddddd"),false)
	var r := RandomNumberGenerator.new()
	r.seed = 4
	var x := -H+0.35
	var k := 0
	while x < H-0.6:
		var wdt := r.randf_range(0.35,0.6)
		g.box(Vector3(x,y-r.randf_range(0.45,0.85),-0.02),Vector3(x+wdt,y,0.02),CLOTHES[k%CLOTHES.size()],false)
		x += wdt+r.randf_range(0.1,0.3)
		k += 1

# --- geometry ------------------------------------------------------------------

## Flat-faceted triangles with their colour (linear, alpha 1 where the
## building's tint applies), wound for Godot's front faces. UV.x is 1 on a
## window's pane (made while `glow` is set), which lights up at night.
class _Geo:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var glow := false

	func tri(a: Vector3, b: Vector3, d: Vector3, col: Color, tinted: bool, out: Vector3) -> void:
		var normal := (b-a).cross(d-a)
		if normal.length_squared() < 1e-12: return
		# Godot's front faces wind clockwise seen from the front.
		if normal.dot(out) > 0.0:
			var t := b
			b = d
			d = t
			normal = -normal
		var lin := col.srgb_to_linear()
		lin.a = 1.0 if tinted else 0.0
		var nn := -normal.normalized()
		var mark := Vector2(1.0 if glow else 0.0,0.0)
		for q in [a,b,d]:
			v.append(q)
			n.append(nn)
			c.append(lin)
			uv.append(mark)

	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color, tinted: bool, out: Vector3) -> void:
		tri(a,b,d,col,tinted,out)
		tri(a,d,e,col,tinted,out)

	func box(lo: Vector3, hi: Vector3, col: Color, tinted: bool) -> void:
		var p := [Vector3(lo.x,lo.y,lo.z),Vector3(hi.x,lo.y,lo.z),Vector3(hi.x,hi.y,lo.z),Vector3(lo.x,hi.y,lo.z),
			Vector3(lo.x,lo.y,hi.z),Vector3(hi.x,lo.y,hi.z),Vector3(hi.x,hi.y,hi.z),Vector3(lo.x,hi.y,hi.z)]
		quad(p[4],p[5],p[6],p[7],col,tinted,Vector3.BACK)
		quad(p[0],p[1],p[2],p[3],col,tinted,Vector3.FORWARD)
		quad(p[1],p[5],p[6],p[2],col,tinted,Vector3.RIGHT)
		quad(p[0],p[4],p[7],p[3],col,tinted,Vector3.LEFT)
		quad(p[3],p[2],p[6],p[7],col,tinted,Vector3.UP)
		quad(p[0],p[1],p[5],p[4],col,tinted,Vector3.DOWN)

	## A rectangle in the plane z, facing +Z (or -Z when flipped).
	func rect_z(x0: float, y0: float, x1: float, y1: float, z: float, col: Color, tinted: bool, flip: bool = false) -> void:
		if x1-x0 < 1e-4 or y1-y0 < 1e-4: return
		quad(Vector3(x0,y0,z),Vector3(x1,y0,z),Vector3(x1,y1,z),Vector3(x0,y1,z),col,tinted,Vector3.FORWARD if flip else Vector3.BACK)

	## A simple polygon (x, y) in the plane z, facing +Z (or -Z).
	func poly_z(points: PackedVector2Array, z: float, col: Color, tinted: bool, flip: bool = false) -> void:
		var idx := Geometry2D.triangulate_polygon(points)
		for i in range(0,idx.size(),3):
			var a := points[idx[i]]
			var b := points[idx[i+1]]
			var d := points[idx[i+2]]
			tri(Vector3(a.x,a.y,z),Vector3(b.x,b.y,z),Vector3(d.x,d.y,z),col,tinted,Vector3.FORWARD if flip else Vector3.BACK)

	## The sides of an opening (its outline, counter-clockwise), from the
	## face at z0 back to z1, facing into the opening.
	func reveal(outline: PackedVector2Array, z0: float, z1: float, col: Color, tinted: bool) -> void:
		var centre := Vector2.ZERO
		for q in outline: centre += q
		centre /= outline.size()
		for i in range(outline.size()):
			var a := outline[i]
			var b := outline[(i+1)%outline.size()]
			var mid := (a+b)*0.5
			var into := Vector3(centre.x-mid.x,centre.y-mid.y,0.0)
			var along := b-a
			var perp := Vector2(-along.y,along.x)
			if perp.dot(centre-mid) < 0.0: perp = -perp
			into = Vector3(perp.x,perp.y,0.0)
			quad(Vector3(a.x,a.y,z0),Vector3(b.x,b.y,z0),Vector3(b.x,b.y,z1),Vector3(a.x,a.y,z1),col,tinted,into)

	func stretch(k: float) -> void:
		for i in range(v.size()):
			v[i] = Vector3(v[i].x*k,v[i].y,v[i].z*k)
			n[i] = Vector3(n[i].x/k,n[i].y,n[i].z/k).normalized()

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_TEX_UV] = uv
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return m
