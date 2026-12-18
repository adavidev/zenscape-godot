extends RefCounted
## The erupting ruins' recipes (scripts/endless/eruptions.gd builds and raises
## them). A recipe is a script in this folder with one static function:
##
##   static func plan(rng: RandomNumberGenerator) -> Dictionary
##
## returning, in the ruin's own frame (metres; y up from the shared base on
## the ground; the plane comes in from -z flying +z, since the ruin turns its
## +z to the plane's heading when it wakes, so -z is the end nearest the plane):
##
##   pieces: Array of {
##     id: StringName       a baked kit piece (scripts/temple_kit.gd PIECES)
##     xf: Transform3D      the piece in the ruin's frame (scale in the basis)
##     order: float         its rise step: it starts TREMBLE + order*STAGGER s
##                          after the wake (0 first; fractions fine). A long
##                          ruin's wave: order grows with z.
##     ground: bool         (optional) loose debris: stands alone on the ground
##                          under it (never rests on or carries another
##                          piece), left out of box and the slope test
##   }
##   openings: Array of {at: Vector3 (the opening's middle), size: Vector2
##                          (width across x, height)}: where to fly through
##   variant: int           (optional) which of its shapes, for reading runs
##   turn: bool             (optional) whether it turns to face the plane when
##                          it wakes; default: only if it reaches 30 m or less.
##                          A ruin that doesn't keeps its z along the contour
##                          and only flips end for end to the approach.
##   skew: float            (optional) when it turns, the most (rad) its z is
##                          left off the plane's heading; default 10 deg; 0
##                          lands the flown line on its axis
## A piece may also carry group (optional, any value): the pieces with the
## same group share the lowest ground under them all.
##
## The isle kit (Nahanni's ruin stone; use it, spec change 2). A piece with
##   kit: &"isle"         (default &"temple")
## names a baked isle-kit piece (scripts/isle_kit.gd: assets/models/isle_kit/
## <id>.glb; `IsleKit.has(id)`). It is drawn by IsleKit.piece, exactly as
## Nahanni's placed ruins (gorge_ruin, isle_ruin's baked chunks) draw it: the
## same meshes (near, and far past 220 m), the baked stone shader with
## Nahanni's fill and tint (the darker colour: IsleKit.stone_material) and the
## piece's own baked ivy cards (the overgrowth: <id>_ivy.res in
## IsleKit.ivy_material). Nothing to add in a recipe: no tint, no dressing.
## Ids are in kit units: scale them in xf's basis. Nahanni grows them 1.6
## (G); its aisle walls 0.825 of that. Kit units (x by y by z, origin):
##   cath_bay_a|b, cath_bay_broken_a|b   16 x 21 x 8.7, centred, foot -1.9: a
##       nave bay across x (piers at x +-5.4..8.1, clear between at 1.6: 16 m
##       as boxes; ribs from y 15 up), its pitch along z 8.75
##   cath_bay_fallen_a   its -x pier fallen, lying out to x -10.5 under y 2
##   cath_tower_base_a 8.9 x 9.4 (foot -1.9), _stage_a 8.1 x 7.5, _belfry_a
##       7.7 x 8.8, _crown_a 7.5 x 6: centred, stacked every 7.5 (base,
##       stages), the crown on the belfry 8.75 up
##   gwall_plain_a|b|c, gwall_window_a (window x 2..10.5, y 1.3..9),
##       gwall_edge_t_a (lower, 8.6), gwall_plain_t_a (10.1): a wall from x 0
##       to 12.6 (edge 10.8), z +-2.3, 11.3 tall; a _t piece stacks on a full
##       one 11.25 up; gwall_portal_a 12.6 x 22.6, its door x 2..10.5, y 0..12
##   gwall_window_t_a, gwall_plain_r_*, _rf, _rt, _f: ragged-end, foot and
##       top variants of the same walls
##   gothic_arch_a|b|c 14.7 x 12.4-13.3 x 3, gothic_rose_gable_a 17.1 x 20.9,
##       gothic_lancet_wall_a 10.8 x 11, gothic_buttress_a, _turret_a, _pier_a,
##       _fallen_pier_a, _vault_a|b, _stairs_a|b, _floor_a|b (small dressing)
##   span_bridge_a (25 x 19.7, hangs from y 0 down to -19.2), span_stub_a,
##       span_lintel_a 16.2 x 1.8, span_col25|35|50_a (columns lying along x;
##       _tilt, _snap variants), aqueduct_span_*, aqueduct_two_tier_*,
##       arcade_low|mid|top_a, gorge_abutment*, gorge_pier_*
## Find more: assets/models/isle_kit/*.glb; sizes from <id>.hulls.json.
## The isle pieces' collision: their hulls (<id>.hulls.json, hundreds of
## small convex pieces) as boxes on a 0.5 kit-unit grid
## (scripts/endless/eruptions/isle_boxes.gd, made on workers at the first
## frames), within 0.25 kit units of the hulls' boxes: 0.4 m at 1.6x. Gotchas:
## - Boxes are axis-aligned in the ruin's frame: a piece yawed off a quarter
##   turn, or tilted, collides as its boxes' turned AABBs (fat). Keep the
##   pieces on the flown lines square; lean only what lies off them (ground).
## - A bay or tower piece is 100-150 boxes: a ruin is 1000-1700. Keep ruins
##   under about 30 pieces.
## - Arches and windows narrow toward their tops: an opening's size is what
##   the boxes leave clear, measured (scratch/cath_check.gd pattern), not the
##   kit's nominal one.
##
## The shared code adds: box (the non-ground pieces' footprint), all, foots,
## groups, reach (the farthest any piece gets from the origin across the
## ground), turn and recipe (its name). Every piece stands on the ground
## under it; a piece whose underside is over 1 m up rests on the lower pieces
## under it (a lintel on its columns), and those share the lowest ground
## under them. A piece's collision is its kit boxes (<id>.boxes.json), moved
## with it.
##
## The table: one line per recipe, [name, script, weight]. The site hash picks
## one by weight.

##
## The default table holds isle-kit recipes only (spec change 2). The temple
## kit's (gate, colonnade, aqueduct, ring, nave) stay in TEMPLE: forced with
## --erupt-recipe=NAME, never picked.
const RECIPES := [
	[&"cathedral",preload("res://scripts/endless/eruptions/cathedral.gd"),1.0],
	[&"viaduct",preload("res://scripts/endless/eruptions/viaduct.gd"),2.0],
	[&"court",preload("res://scripts/endless/eruptions/court.gd"),2.0],
	[&"gatehouse",preload("res://scripts/endless/eruptions/gatehouse.gd"),2.0],
]
const TEMPLE := [
	[&"gate",preload("res://scripts/endless/eruptions/gate.gd"),0.6],
	[&"colonnade",preload("res://scripts/endless/eruptions/colonnade.gd"),2.0],
	[&"aqueduct",preload("res://scripts/endless/eruptions/aqueduct.gd"),3.5],
	[&"ring",preload("res://scripts/endless/eruptions/ring.gd"),2.0],
	[&"nave",preload("res://scripts/endless/eruptions/nave.gd"),3.0],
]

## A recipe's name picked by weight.
static func pick(rng: RandomNumberGenerator) -> Array:
	var total := 0.0
	for r: Array in RECIPES: total += float(r[2])
	var x := rng.randf()*total
	for r: Array in RECIPES:
		x -= float(r[2])
		if x <= 0.0: return r
	return RECIPES.back()
