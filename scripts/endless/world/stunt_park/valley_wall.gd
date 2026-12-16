extends RefCounted
## The tall ribs lean back into the grassy terrain above the outside
## bend. Start their toes within the bench, clear of the valley floor.
const Cliff = preload("res://scripts/endless/rocks/jointed_cliff.gd")
const CENTRE := Vector2(8290,5740)

# Along the wall, across the crest, half-span, toe rake, strike, top inset.
const SECTIONS := [
	[-352,-75,38,32,-17,18],[-297,-75,28,48,6,7],
	[-251,-68,33,39,-12,19],[-210,-67,28,52,15,4],
	[-163,-56,36,57,-5,9],[-109,-45,40,45,-17,12],
	[-54,-32,32,66,9,26],[-16,-22,27,53,-14,6],
	[27,-14,34,58,13,12],[69,1,29,64,-8,20],
	[111,12,33,51,-18,16],[156,20,27,39,12,4],
	[270,44,39,46,8,9],[330,54,33,44,-12,14],
]

static func banks(field: RefCounted) -> Array:
	var rows := []
	for r: Array in SECTIONS:
		var z: float = CENTRE.y + r[0]
		var lip: float = CENTRE.x + r[1]
		var y: float = field.height(lip + 21.0,z) - r[5]
		rows.append([r[1],r[0],y,27,r[2],-r[3],-12,r[4]])
	var face := Cliff.bank(CENTRE,Vector2.RIGHT,Vector2.DOWN,rows,40,517,"valley/limestone")
	for pillar: Dictionary in face.pillars:
		pillar.ring_every = 6.0
		pillar.flutes = 0.048
		pillar.lumps = 0.036
		pillar.grain = 0.012
	return [face]
