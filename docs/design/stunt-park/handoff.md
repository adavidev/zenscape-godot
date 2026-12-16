# Stunt Park · Western Isles

Run `./run-stunt-park.command` on macOS or `run-stunt-park.cmd` on Windows. The default is a northbound approach 35 m above the water. Press M for the chart. Use a first argument to change the start.

| Start | Location |
| --- | --- |
| split | Low line through the Split Headland |
| meadow | Parked above the bay at the Last Meadow |
| strand | Northbound over the landing beach past the windsock |
| fold | Northbound between the fins and the high grassy shelf |
| drums | Through the breaking reef off the northwest shore |
| keep | Eastbound through both arches of the Keep at Low Tide |
| crown | Westbound across the Broken Crown court |
| skylight | Northbound through the sea cave |
| dive | Above the Skylight roof opening |
| crossing | The earlier Three Regions flight |

The park uses seed 1 and `--world=stunt_park`. The regular flight launcher is unchanged. The island runs roughly 6 km north to south. The headland and meadow retain their coordinates. The Drums moved to (950, 1300) in the park alone. The western ridge and Strand meet in the same field used for ground, horizon and flight. Coastal rocks use the boulder switch independently of the old Peak.

The two terrain lanes live in `scripts/endless/world/stunt_park/`. The profile controls lighting overrides, terrain bounds and dressing. The coast sites place the cottages, dry stone enclosure and windsock. When the coastline changes, rebake the north-up chart via `python3 tools/map_bake.py --park --step 8 --px 2040` with NumPy and Pillow available, then import headlessly. Keep the bake bounds and map_page.gd in sync.

Headless import and 400-frame smoke passed. Real flight input cleared the Split, the Fold and the Drums. The Strand check sampled a 520 m by 48 m dry strip and landed with brake and pitch input. The sampled north–south line at x = 2110 stayed above water from z = 1550 through 6100. The terrain chart opened with M. Local drivers, captures and logs are under `scratch/park/`. No known broken tests identified. The full suite and Windows launcher were not run.

The eastern mainland across the sound remains placeholder mountain terrain. The starts are launch shortcuts, with no changes to the title menu.

## Western Isles morning pass

The two park launchers use a 9.28 hour morning and sun bearing of 96 degrees. The Stunt Park profile sets the grass height, density, silver and colour. Three local tints share world coordinates across the ground, near blades and distant tufts. These tints follow the terrain material switch. The flower list uses all 16 spans supported by the native grower and ground shader, including the seven inherited from the Split and Last Meadow. Extending a polyline uses another span.

For the local comparison, open `scratch/park/paint/index.html`. Baseline is 2caed895. Both sets use the same cameras, seed and native 1440 × 810 resolution with 4× MSAA. Morning lighting, vegetation and atmosphere vary together. Wildlife and waves move independently. The biplane is posed in the first view. The headless 400-frame smoke and boosted pass through the Split passed. The flight check also matched seven baseline heights and verified all 16 spans were active. No known test breakage. Windows and the full suite were not run.

## The Broken Crown

Run `./run-stunt-park.command crown` or `run-stunt-park.cmd crown` for the westbound approach. The fort sits at (1650, 1230) above the Drums. The fallen east wall, 176 × 24 m landing lawn and west arch line up along z = 1230. The arch has a 23 m span. The sea cut south of the fort is open to the sky. The Skylight remains separate.

The hill fort uses the ruin kit, convex stone hulls and a flight collision grid. The two worn tracks share a bend in western_isles.gd and endless_ground.gdshader. Local lupine patches use the meadow meshes without consuming more flower spans. The terrain chart was rebaked with the same bounds.

Headless import, 400-frame smoke, gate clearance and landing checks passed. A boosted flight cleared the lawn by 8.89 m and continued offshore. A separate approach from (1830, 1230) at altitude 23 stopped at x = 1705. Local captures and flight logs are under `scratch/crown/` with comparisons against 521acec8 in `index.html`. Rendered captures logged shader cleanup warnings on exit. No known broken tests. Windows and the full suite were not run.

## The Skylight

The Stunt Park launchers take `skylight` for a level approach from the south or `dive` to start above the lip. For the dive, pitch down immediately, hold roughly 63° down and begin to pull out about 50 m above the water. Keep heading north. From the pool the third exit runs west at z = 1426. The fort remains accessible with `crown`.

At (1500, 1400) the Western Isles field carves the seabed for the three mouths. The placed shell supplies the roof, rock ribs, planted ledges, triangle collision and approximate flight volumes. The sea shader and light volume share the sun projection. The sea shading is a local approximation of the opening. Rebuild the chart with `python3 tools/map_bake.py --park --step 8 --px 2040`. The dump includes the roof surface.

The local gallery at `scratch/sky/index.html` compares matched cameras against 801ccdcb. The flight clips use the normal plane controller. Temporary drivers are in `scratch/park/` and logs in `scratch/sky/`. On an occluded Mac window the capture scripts request a draw from the renderer. The captured timings are unsuitable for frame rate measurements.

Headless import, 400-frame smoke, northbound crossing, west exit, roof dive and the previous Broken Crown route passed. Some Godot resource and shader cleanup warnings remain at shutdown. No known test breakage. Windows and the full suite were not run.

## The Keep at Low Tide and the Western Isles

Run `./run-stunt-park.command keep`. Fly level along z = 6960 through the breached curtain and both tower arches at (2600, 6960). The fixed low tide exposes an S-shaped causeway. Its lowest sampled centreline is 1.23 m above mean sea level. The revised sandbank leaves an open pool below the chapel. For a parked departure from `meadow`, hold boost and pull back until airborne.

The Fold now opens to the sound between two broken spires and a flat eastern shelf. Four banks of streamed jointed rocks run south from the Split. The Strand gained two curved sandbars and whitewashed cottages with stone bases, slate and chimneys. The two sandy bays use the sky gradient and the cloud shadow field for wet sand. The park chart was rebaked at 8 m spacing.

The local gallery `scratch/isles/index.html` pairs eight paintings with rendered views and includes matched morning comparisons. The low flight in `scratch/keep/flight.mp4` uses the plane controller. The ocean around the Keep is calmer than the painting and the Fold spires remain smoother near their tips. Stationary cameras should start near a site so its grass and ruins stream in.

Headless import and 400-frame smoke passed. The eight route checks covered the Strand landing, Meadow departure, Fold trough, Drums, Split, Skylight, Crown and Keep. M opened the new chart in a rendered capture. Godot still reports cleanup warnings at exit. No known broken tests. Windows and the full suite were not run.

## Last Meadow crags and Western Isles grass

Run `./run-stunt-park.command meadow` or use `fold` for the grass. Append `--old-meadow-rocks` and/or `--old-isles-grass` for the controls. The three Blender shapes add 50 placements at Last Meadow. The bank goes from 10,460 triangles to 37,112 near and 15,180 far. Distance selection depends on the view. The Western Isles use a baked three-scale grass pattern with wind-lit tips. Blade geometry and range are unchanged.

Local gallery `scratch/cliffgrass/index.html` has 16 matched views and a 275-frame flight. Check Waterline for repeated shore blocks and The Fold for any excess mottling. The distant camera cuts can lack streamed foreground assets. Two boosted 480-frame passes per version matched all sampled positions and cleared the cliff. On M5 Pro at 1440×810 Full 4× MSAA with VSync off, original took 21.53 ms per frame, rocks 21.25, grass 21.34 and both 21.35. The combined timing uses both2 after occlusion forced draws in the initial take. No clear change on this route. No isolated GPU timings.

Headless import and 400-frame smoke passed. Godot still reports shader cleanup at exit. No known broken tests. Windows and the full suite were not run.

### Shore and grass, second pass

At `meadow`, two tapered Blender shapes and 18 additional pieces form the fallen beds. The bare rock material retains sand on flatter ledges and darkens wet stone within the Meadow bay. The kit is now 35,136 near and 14,184 far triangles. The Western Isles grass loses the extra broad accent over 220–720 m. Original switches still apply.

Compare 11 angles in `scratch/cliffgrass/second.html`. First pass is 9b1a879b. Two clean flights matched all 960 positions in the original timing run. FPS went from 46.83 to 46.81. Import, smoke, mesh data checks, chapel and launch clearance passed. One of 621 waterfall probes still touches rock as before. The low terrain shelf beneath the waterfall retains its pale band. Same platform and test limits as above.

## The Fold and Broken Crown

Run `./run-stunt-park.command fold` or `./run-stunt-park.command crown`. Append `--old-north-rocks` for the original banks. The Fold has 84 pieces in three banks on the spires, western steps and east shelf. Another 40 break up the north-west face beneath Broken Crown. All four reuse the Meadow meshes and their collision slices. They add 41,750 near or 16,886 distant triangles together. No changes to terrain heights, grass or launch settings.

See `scratch/cliffgrass/north.html` for matched views. All 124 pieces intersect the terrain. Headless import, 400-frame smoke, the Fold trough, the breach and gate, a landing inside the fort and the Skylight transit passed. Two 480-frame passes per version matched every recorded position. Full 1440×810, 4× MSAA on M5 Pro gave 33.36 to 33.63 FPS at the Fold and 14.44 to 14.42 at the Crown. Both changes fall within run variation. A previous draft had occluded frames and was excluded. Crown still needs profiling at low altitude. Godot reported cleanup warnings at shutdown. No known test breaks. Windows and the full suite were not run.

### Skylight entrance and Crown frame time

Run `./run-stunt-park.command crown` for the timed line, or `./run-stunt-park.command skylight` to fly north. The reverse flight starts at `--at=1440,1030 --alt=16 --heading=180`. The new arch and jambs use 27 more Meadow pieces. Their combined increase is 10,754 near and 4,380 distant triangles. The original cave stays in place. The north rock switch covers this stone too.

From the Crown approach, hiding the Skylight plants alone took the frame from about 55 ms to 34 ms. They now cull in 56 m patches and grass and flowers hand over to simpler meshes around 108 m. Fern, tuft and lupine patch ranges are 210, 245 and 375 m with a 60 m fade. Roots and up-close meshes remain the same. Watch the distant rim for thinning. Ground grass and the fort remain untouched.

On the M5 Pro at Full 1440×810, 4× MSAA, two 480-frame passes matched the recorded positions from 22782f1c. 14.42 to 24.94 FPS, 69.36 to 40.10 ms. More draw calls (814 to 879), fewer primitives (10.20M to 9.23M). No isolated GPU times. The approach is still below 30 FPS.

Local gallery `scratch/cliffgrass/mouth.html` and clip `scratch/cliffgrass/crossing.mp4`. Contact checks, import, smoke, gate, fort landing, centre clearance and both cave directions passed. Godot still reports cleanup warnings on shutdown. No known broken tests. No Windows or full-suite run.
