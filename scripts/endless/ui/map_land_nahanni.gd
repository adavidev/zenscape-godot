extends RefCounted
## Written by tools/map_survey.py with the pictures beside it: what the map
## page's Nahanni survey covers. Bake again rather than edit.

const PICTURE := "res://assets/ui/map/land_nahanni.png"
## Flat, dry, treeless ground far from any placed site (the page's toggle).
const OPEN := "res://assets/ui/map/open_nahanni.png"
const SEED := 1
const WORLD := "nahanni"
## The pictures' box, world x and z (m): x right, z down.
const BOX := Rect2(-5120.0,-4560.0,10240.0,10240.0)
const START := Vector2(-80.0,4000.0)
## The places: [name, kind, glyph, x, z].
const PLACES := [
	["Great ring","henge","rock",270.0,120.0],
	["Avenue","henge","rock",400.0,378.0],
	["Narrows gate","henge","rock",-540.0,3400.0],
	["Drowned ring","henge","rock",-2470.0,-2975.0],
	["Lake arc","henge","rock",2840.0,-2405.0],
	["Viaduct","aqueduct","arch",12.0,2519.0],
	["Cathedral","cathedral","temple",91.8,817.8],
	["Lake aqueduct","aqueduct","arch",2508.3,-2848.0],
	["Gorge gate","ruin","ruin",-640.1,-619.7],
	["Gorge bridge","ruin","ruin",-665.1,-849.0],
	["Gorge slalom","ruin","ruin",-1010.6,-1073.7],
	["Fin falls","falls","falls",-311.7,211.1],
	["Gorge falls","falls","falls",-445.9,-606.0],
]
