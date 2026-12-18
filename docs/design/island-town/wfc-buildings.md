# The island town's buildings (WFC)

Asked 2026-11-28: a small city builder on a Mediterranean test island, its
buildings laid out by wave function collapse in a Greek (Cycladic) or an
Italian (Amalfi) style, cheap enough to rebuild a house whenever the
player places one.

## Files

- `scripts/island_town/town_wfc.gd`: the solver. Slots with bitmask
  domains (at most 31 options), weights per slot, relation tables read both
  ways, AC-3 propagation, lowest-entropy pick, restart on contradiction (6
  tries). Plain data, safe on a worker, deterministic per seed.
- `scripts/island_town/med_architecture.gd`: the passes, in order: site
  (ground stepped into whole storeys), massing (footprint, courtyard,
  setback of the top storey off the downhill or sea side), facade (WFC
  over every wall face open to the air), roof (WFC over every column's top),
  dress (parapets, courtyard paving, walls and gate, one outside stair,
  the chapel's bell gable, plinths). `check(building)` re-reads a building
  against the tables.
- `scripts/island_town/med_kit.gd`: the 26 pieces, built in code as
  flat-faceted vertex-coloured meshes for one cell, in four styles:
  greek_cycladic, italian_amalfi, italian_ligurian (tall painted houses
  under pitched tile roofs, no setbacks) and hydra_stone (grey stone
  two-storey mansions under pitched tile roofs).
  Walls carry vertex alpha 1 and take the building's colour from the
  MultiMesh instance's custom data (`shaders/island_town.gdshader`, the
  `ZS_INSTANCE_TINT` hook in `shaders/folk_surface.gdshaderinc`).
- `scripts/island_town/med_dresser.gd`: the city's hook. `dress(plot)`
  and `library(cell)`, with ids namespaced by style
  (`greek_cycladic/wall_window`). `pose(building, module, corner)` gives
  the world transform.
- `scripts/island_town/med_town.gd`: draws a whole town as one MultiMesh a
  piece (40 buildings: 43 draw calls, about 77k triangles).
- `studies/island_town_gallery.tscn` (`run-island-town.command` / `.cmd`):
  a hillside of 40 plots, Cycladic to the west, Amalfi to the east.
  Flags: `--seed=N`, `--flat`, `--cam=x,y,z --look=x,y,z`,
  `--shot=PATH` (save a still and quit).
- `tests/test_med_architecture.gd`: 720 buildings over every type, style,
  size (2x2 to 4x4) and slope. It checks the tables, doors, bounds,
  determinism, known pieces, domes, hillside stepping, the time budget
  (3 ms a building on average; it runs at about 0.5 ms) and the
  per-piece triangle budget (400).

## The contract

The plot: `{id, rect {x,y,w,h}, entranceEdge N|E|S|W, roadCell {x,y},
baseHeight, style, seed, edgeHints {N,E,S,W: road|plot|sea|cliff|open},
heights (row-major w*h, optional), cellSize (optional, 4 m), buildingType,
yaw (optional, radians about up), links (optional, edges to bridge with an
arch over the lane, e.g. ["N"])}`.
Types: house, farmhouse, workshop, harbor_shed, chapel, market (the
dresser also reads shop, tavern, villa and warehouse as the nearest of
those). Anything else gives `{}`.

The building: `{plotId, type, style, tint, footprintCells, floors,
doorCell, doorEdge, doorLevel, capacity {residents, workers}, modules
[{moduleId, x, y, level, rotation, scaleY?}], foundation (per cell, the
floor height in m, NAN where untouched), cellSize, storey (3.2 m),
originHeight, fallback, stats}`.

Cells: x east, y south. Rotation r turns the piece's +Z front by
`Basis(UP, r*PI/2)`: 0 faces S, 1 E, 2 N, 3 W. A module at level L stands
at `originHeight + L*storey`. Plinths are stretched by `scaleY` on y.

## The contour lattice

Plots need not sit on one square grid. A plot can turn by its `yaw`, and
then its own cells follow its own square grid. Lay plots in bands along
the hill's contours, each turned so its S side faces out and down the hill:
`yaw = atan2(out.x, out.z)` for the outward downhill direction `out`.
Neighbours in a band share party walls (E and W hints `plot`), and the lanes
run between the bands. Sample `heights` at `Dresser.cell_at(corner, yaw,
cell, x, y)`, and draw with `Dresser.pose(building, m, corner)`, which
applies the yaw. The gallery's default round hill
(`studies/island_town_gallery.tscn`, `--grid` for the old one) lays rings
of plots this way.

## The rules (what the passes encode)

- Hillside: a cell's floor is its ground rounded to whole storeys, so
  the uphill rooms sit on the hill and the downhill ones get a storey
  under them that the hill hides on its uphill side. Neighbours differ
  by one storey at most.
- Setback: a two-storey house loses its top storey on the downhill (or
  sea) row, which becomes a roof terrace with a parapet. Amalfi houses
  may rise to three storeys, with the top one set back again.
- Courtyard: a house or farmhouse filling its plot gives up a corner on
  the entrance side, away from the road, for a court with a gate.
- Door: the entrance side's face nearest the road, at the ground (or on
  the hill's level when the house is uphill). The harbour shed's door is
  a boat arch when it faces the sea.
- Faces: party walls (a neighbour plot) stay blank. Sea, cliff and
  downhill sides lean to loggias, arched windows and balconies. A loggia
  never stands beside a window or door, and never on top of one. No two
  doors or window pairs side by side. Balconies only above the ground.
- Facing out: the downhill side gets wide windows, loggias and terraces.
  The uphill side, built into the hill, stays mostly blank.
- Gardens and walkways: a house three cells across may give a side strip
  to a stepped walkway from lane to lane (court_steps where it climbs a
  storey). A house three rooms each way may keep an inner garden open to
  the sky. Corner courts are often planted: citrus in Italy, olive in
  Greece, pots along the paving.
- Front yards: a house three rooms deep keeps its entrance row as a yard
  4 times in 10 (Liguria 1 in 4, a farmhouse 6 in 10), so most streets
  get a run of yards behind gates.
- Yards: every court cell gets a piece by the solver: paving, a well, a
  cistern, a bread oven, a washing line, a hen house, vegetable rows, an
  olive, a vine pergola over a table, a built-in bench, a lean-to shed,
  pots, fishing nets and a boat, lemon trees, or the planted bed. Weights
  go by building type (a farm's hens and vegetables, a harbour shed's
  nets, a chapel's olive and cistern) and style (Italian lemons and vines,
  Cycladic ovens and cisterns, Hydra's wells). A well, cistern, oven, hen
  house, shed, bench, nets or washing line never stands beside its like.
  The cell before the door, the gate's, the stair's and the walkway's
  stay clear (paving or pots). A piece turns its back to the house.
- Plot lines: each court edge on the plot line gets a whitewashed wall, a
  dry-stone wall, a painted picket fence, a hedge, a railed wall, a brick
  wall or nothing, by the solver. A run meets only its own kind, its kin
  (wall, railed wall and brick; hedge and fence or dry stone), an opening
  or the gate. Brick is mostly Italian.
- Vines and washing lines: ground-floor blank walls onto a court or lane
  take a climbing vine (grapes in Italy, bougainvillea in Greece) a quarter
  to two fifths of the time, and court, brick and dry-stone walls half as
  often (wall_vine, scaled down). Roof pergolas carry grapes. A washing
  line is strung a storey up across a court cell between two tall wings
  (line_across, 6 in 10), or from the house across a walkway or yard to
  the neighbour or lane (3 in 10). A plot builds
  the line it shares with a neighbour on its south and east sides only,
  so two neighbours never both build it. Sea and cliff sides get railed
  walls, farms dry stone and fences, roads (for homes) walls and hedges.
- Links: an edge named in `links` gets an arch over the lane from its
  middle two-storey room (link_arch), carrying a wall across to the
  neighbour.
- Stucco: the walls' plaster is a world-space mottle and low trowel
  bump in the shader (ZS_STUCCO, stucco_* uniforms), faded out with
  distance.
- Roofs: Cycladic terraces and flat roofs with pergolas and chimneys.
  Amalfi barrel vaults running either way, never crossing. A chapel gets a
  vault and one dome on the cell furthest from its door, plus a bell gable.
  Workshops and sheds vault along their length.

## Dalmatian style

`dalmatian_stone` (Hvar, Korcula, Trogir, about 1900): dressed limestone
fronts in creams and greys (Kit.DALMATIAN), green shutters, terracotta
pitched roofs, Venetian arched windows and balconies with now and then a
loggia; houses two or three storeys, straight up. Yards lean to cisterns,
wells, olives and vines; plot lines to dry stone. A chapel takes a
pitched roof, no dome, and a campanile (bell_tower: a three-storey shaft,
a belfry of arches, a tiled pyramid) on a court cell beside it, or the
bell gable where the court has no room.

## Drawing (batched)

Most pieces are the same shape in every style. `Kit.shared(id, cell)`
builds such a piece once, its vertex colours turned to rows of one palette
(a column a style), drawn by shaders/island_town_shared.gdshader with the
style in the instance's custom alpha ((style + 1) / 8). A piece whose shape
or tinted parts differ by style (the garden, vines, plinth and a few more)
keeps its per-style meshes. To draw: group modules by
`Dresser.batch_key(moduleId, cell)`, take meshes from
`Dresser.batch_library(cell)`, and set each instance's custom data to
`Dresser.custom(tint, moduleId)` (scripts/island_town/med_town.gd). An
island of ~240 buildings draws in ~63 calls instead of ~170. moduleIds
are unchanged; the per-style `library` stays for the preview's kit.glb.

## Next

- Read the village simulator's own rules once it is found, and fold them
  into the weights and tables.
- Far LOD: a merged box-and-roof mesh per building past ~300 m.
- Rounder Cycladic edges (bevelled parapets and corners) if the stills
  call for it at close range.
