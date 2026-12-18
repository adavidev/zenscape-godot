# islandgen: the Mediterranean test island

Bakes the island that `--world=mediterranean` stands on
(`scripts/endless/world/profiles/mediterranean.gd`, stamped by
`scripts/endless/med_island.gd`), and the `island.json` contract the city
builder and the WFC buildings read. Plain Node (22+), no packages.

```sh
node tools/islandgen/run.mjs 1337 assets/islands/test_island [round|long|twin|caldera]   # island.json + island-preview.png
node tools/islandgen/build-viewer.mjs scratch/island-viewer.html  # three.js preview, seed box to try others
```

A world map of rival island nations (`worldgen.js`): `node tools/islandgen/run.mjs 7 assets/islands/world world[:NATIONS]`
bakes a 1280 x 1280 grid (3.8 km) with 2 to 6 nations (4 by default), each an
archipelago (a big island with islets round it, now and then two across a
strait) on its own tile, the tiles spread apart over open sea. island.json
gains `nations` (id, name, bloc, colour, centre, radius, tile, harbor,
villages); villages and plots carry their `nation`. About 35 MB; the launcher's
`--world-map[=SEED]` bakes it (git-ignored).

Then `--world=mediterranean` (and `--island=<dir>` for another bake under
`assets/islands/`). The game reads the file at start; re-import is not needed
for a JSON change but the editor may want one for the preview PNG.

## The island

Four shapes (the fourth argument, else picked by the seed): `round` (one
massif, a sheer cliff on one side), `long` (a narrow ridge, peaks along its
spine), `twin` (two peaks and a saddle), `caldera` (a ring round a flooded
crater, a breach to the sea, an islet in the middle). Baked: `test_island`
(round, 1337), `long_island` (long, 7), `twin_peaks` (twin, 7), `caldera`
(caldera, 1337); `--island=<dir>` picks one.

512 x 512 cells at 3 m (1536 m square), centred on world (0, 0), +z south.
Generation is about 0.7 s. From a seed:

| Reference | Feature | Pass |
|---|---|---|
| Santorini (Oia, Fira) | caldera rim: a sheer cliff of red, black and rust volcanic beds into the sea, white cube houses on top | the high side of the island is cut into a wall; style `greek_cycladic`, painted in beds |
| Cinque Terre, Portovenere | dry-stone terraces of vines and olives up steep slopes | mid slopes quantised into 1.8 m treads with stone risers (`terrace`, `terraceLevel`) |
| Procida (Corricella), Hydra | one sheltered harbour with a quay, the town stacked round it | a cove carved below sea level with a flat shelf (`harbor`), the root of the path network |
| Amalfi, Positano | towns in concave bowls opening to the sea | two amphitheatre hollows beside the cove |
| Hydra | mule paths and stairs, no roads; bare grey hills | A* paths that take slope as cost (`road`), bare `rock` uplands |
| Aegean / Ligurian coasts | rocky shore (scogli), rare pebble coves | beaches only in two short arcs, the rest rock |

Vegetation tags (olive, cypress, maquis, vineyard, stone pine, prickly pear)
are baked per cell for the dressing pass; the engine's spruce woods are off in
this world.

Sources: Cinque Terre National Park on dry-stone walls
(parconazionale5terre.it), UNESCO Portovenere and Cinque Terre, the Santorini
caldera (Wikipedia, NOAA Ocean Explorer), Procida (italia.it), Hydra (Lonely
Planet), Mediterranean vegetation (Britannica, EUNIS maquis habitat).

## island.json

- `grid`: width, height, cellSize; `grid.engine`: worldOriginX/Z (cell (0,0)'s
  centre in world), seaY (-40). World y = height + seaY.
- `legend`: the enum names for the tag layers.
- `layers`: row-major per cell: height (m over the sea), slope (deg), terrain,
  vegetation, style, road (0/1), terraceLevel (-1 none).
- `plots[]`: id, rect (cells), entranceEdge, roadCell, baseHeight,
  heightRange, maxSlope, style, seed, edgeHints {N,E,S,W: road|plot|cliff|sea|open},
  heights (per cell, m over the sea, row-major rect.w*rect.h), yaw (radians about up, local S faces downhill: atan2(out.x, out.z)), downhill {x, z},
  and `world` {x, z, w, d, baseY, roadX, roadZ} in metres.
- `layers.contourBand`: floor(height / grid.engine.contourStep), one storey (3.2 m) bands, -1 sea.
- `shape`, `harbor`, `villages`, `stats`.
