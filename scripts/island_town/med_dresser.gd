extends RefCounted
## The island town's hook for the city (scripts/city/city_view.gd `dresser`
## and `modules_lib`): `dress(plot)` lays out the plot's building
## (scripts/island_town/med_architecture.gd) with each piece named by its
## style (`greek_cycladic/wall_window`), so one library serves both styles;
## `library(cell)` gives those pieces' meshes (scripts/island_town/med_kit.gd).
##
## The plot's `buildingType` picks the building; one this town has no
## building for (a farm's field, an olive grove) gives {} and the city keeps
## its own stand-in. Other types the city may name are read as the nearest
## one here (TYPE_FOR).

const Arch = preload("res://scripts/island_town/med_architecture.gd")
const Kit = preload("res://scripts/island_town/med_kit.gd")

const TYPE_FOR := {"house":"house","farmhouse":"farmhouse","workshop":"workshop","harbor_shed":"harbor_shed",
	"chapel":"chapel","market":"market","shop":"market","tavern":"house","villa":"house","warehouse":"harbor_shed"}

static func dress(plot: Dictionary) -> Dictionary:
	var kind := str(plot.get("buildingType",""))
	if not TYPE_FOR.has(kind): return {}
	var b := Arch.build(plot,TYPE_FOR[kind])
	for m in b.modules: m.moduleId = b.style+"/"+m.moduleId
	b.tint = Kit.tint(b.style,int(plot.get("seed",0)))
	return b

static func library(cell: float = Arch.CELL) -> Dictionary:
	return Kit.library(cell)

## Batched drawing, one MultiMesh a piece for every style: group modules by
## `batch_key(moduleId)`, take meshes from `batch_library(cell)`, and give
## each instance `custom(tint, moduleId)` as its custom data (the tint,
## linear, and the style in alpha, (index + 1) / 8).
static func batch_key(module_id: String, cell: float = Arch.CELL) -> String:
	return Kit.batch_key(module_id,cell)

static func batch_library(cell: float = Arch.CELL) -> Dictionary:
	return Kit.batch_library(cell)

static func custom(tint: Color, module_id: String) -> Color:
	var c := Color(tint.r,tint.g,tint.b).srgb_to_linear()
	c.a = (Arch.STYLES.find(module_id.get_slice("/",0))+1)/8.0
	if c.a <= 0.0: c.a = 1.0
	return c

## A module's pose in the world: `corner` is the plot's first cell's middle
## (its rect's x, y) on y 0. The plot turns about that point by its `yaw`
## (radians about up; 0 keeps x east and y south), so plots laid along a
## hillside's contours keep their own square grid. A plinth is stretched
## down to its height.
static func pose(building: Dictionary, m: Dictionary, corner: Vector3) -> Transform3D:
	var cell: float = building.cellSize
	var turn := Basis(Vector3.UP,float(building.get("yaw",0.0)))
	var p := corner+turn*Vector3(m.x*cell,0.0,m.y*cell)
	p.y += building.originHeight+m.level*building.storey
	var basis := turn*Basis(Vector3.UP,m.rotation*PI*0.5)
	if m.has("scaleY"): basis = basis*Basis.from_scale(Vector3(1.0,m.scaleY,1.0))
	return Transform3D(basis,p)

## Where plot cell (x, y) lies in the world (y 0), for a plot whose first
## cell sits at `corner`, turned by `yaw`: to sample its ground into `heights`.
static func cell_at(corner: Vector3, yaw: float, cell: float, x: int, y: int) -> Vector3:
	return corner+Basis(Vector3.UP,yaw)*Vector3(x*cell,0.0,y*cell)
