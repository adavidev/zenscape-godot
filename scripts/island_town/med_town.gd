extends Node3D
## Draws a town of island buildings (scripts/island_town/med_dresser.gd
## `dress`): one MultiMesh a piece for the whole town and every style
## (`Dresser.batch_key`), every instance carrying its building's wall colour
## and its style as custom data, so a town of a few hundred houses is a few
## dozen draw calls. `add` a building at its plot's
## corner, then `commit`; `clear` empties it.

const Dresser = preload("res://scripts/island_town/med_dresser.gd")
const Arch = preload("res://scripts/island_town/med_architecture.gd")

var _pending := {}   # id -> [[Transform3D, Color], ...]
var _cell := Arch.CELL
var _multis := {}

func add(building: Dictionary, corner: Vector3) -> void:
	_cell = building.cellSize
	var tint: Color = building.get("tint",Color.WHITE)
	for m in building.modules:
		var key := Dresser.batch_key(m.moduleId,_cell)
		if not _pending.has(key): _pending[key] = []
		_pending[key].append([Dresser.pose(building,m,corner),Dresser.custom(tint,m.moduleId)])

func clear() -> void:
	_pending.clear()
	for id in _multis: (_multis[id] as MultiMeshInstance3D).multimesh.instance_count = 0

func commit() -> void:
	var lib := Dresser.batch_library(_cell)
	for id in _multis:
		if not _pending.has(id): (_multis[id] as MultiMeshInstance3D).multimesh.instance_count = 0
	for id: String in _pending:
		if not lib.has(id): continue
		var mmi: MultiMeshInstance3D = _multis.get(id)
		if mmi == null:
			mmi = MultiMeshInstance3D.new()
			mmi.name = id.replace("/","_")
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			# Colours on too (white, so they change nothing): the Compatibility
			# renderer reads custom data wrong without them.
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = lib[id]
			mmi.multimesh = mm
			add_child(mmi)
			_multis[id] = mmi
		var list: Array = _pending[id]
		mmi.multimesh.instance_count = list.size()
		for i in range(list.size()):
			mmi.multimesh.set_instance_transform(i,list[i][0])
			mmi.multimesh.set_instance_color(i,Color.WHITE)
			mmi.multimesh.set_instance_custom_data(i,list[i][1])
	_pending.clear()

## Draw calls (MultiMeshes with instances) and triangles, for the budget.
func counts() -> Dictionary:
	var calls := 0
	var tris := 0
	for id in _multis:
		var mm := (_multis[id] as MultiMeshInstance3D).multimesh
		if mm.instance_count == 0: continue
		calls += 1
		tris += mm.instance_count*mm.mesh.surface_get_array_len(0)/3
	return {"calls":calls,"triangles":tris}
