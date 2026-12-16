# Split Coast terraces and stone

Use `./run-coast-shelves.command` for the combined flight. Pass `base` for the refined Split Coast at 2e3f0657, `A` for three grassy terraces, `B` for the Blender rock kit or `C` for both and the extra buttresses beneath the terraces. The existing launcher keeps its previous behavior.

- The beds in `scripts/endless/coast_isles.gd` use the island height and grass paths. Approach the middle shelf from the east at heading 270°, z 3939. The landing surface runs roughly from x 1570 to 1510. Turn on the grass and depart east over the water.
- Rebuild with `python3 tools/blender.py run art/blender/coast/rock_kit.py`. This writes four indexed meshes with split normals and 17 horizontal collision sections to `assets/models/coast_rocks.json` and an editable `scratch/coast_rocks.blend`. The rock worker fits these shapes to the bank profiles using one detail level and the existing stone shader. B adds 22 shoreline rocks, C adds 18 more around the terraces.
- The local gallery and raw samples are under `scratch/terraces/`. Timing covers simulation and rendering at 1440 × 810, Full, 4× MSAA, VSync off on M5 Pro. Startup, warmup and captures are excluded. Draw counts and rendered primitive counts cover the scene. Source triangle totals from the rock system are separate. The comparison is specific to this flight.

## Verification

Headless import and 400-frame smoke passed. The 839-frame flight test held the controls to stop at x 1545.30, turn around and lift off at x 1555.33 before clearing the cliff. No known test breakage. The full suite was not run.

One clean 720-frame flight per version, with identical logged positions, averaged 21.38 ms baseline, 22.47 ms A, 24.71 ms B and 23.12 ms C. Extra runs had intermittent startup binding errors or failed visibility checks. The timing differences need more samples. The loaded rock system reported 229,437 triangles in C versus 258,631 in the baseline. Some turf edges still show triangle points at close range.
