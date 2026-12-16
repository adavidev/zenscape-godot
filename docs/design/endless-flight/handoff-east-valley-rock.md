# East valley rock (Nahanni)

The east valley of `--world=nahanni` has its own rock, all of it in the land's height field. There are no new meshes or nodes. Each piece is one row in `scripts/endless/world/nahanni/east_rock.gd`. That file is generated; do not edit it by hand. Going down the valley from the central field:

- **Mouth**, about (650..1100, -900..-350): four giant boulders on flat meadow, 45-230 m off the river. Each is five blocks run together, 11-16 m in radius and 16-25 m tall.
- **Narrows**, x 1330-1720, z -900..-560: seven boulders standing in the river.
- **Bend**, about (1860..2150, -1100..-1600): the slide comes off the west wall, the right-hand side flying down. That wall has wall value 0.5. The slide has three parts:
  - a dug scar at the wall crest, (1858,-1378);
  - 26 low heaps that raise the deposit;
  - 175 blocks, 8-26 m across, on both banks.

  The river keeps its bed through the slide. A lane stays open along the river, with no block within 22 m of the river line (`LANE_CLEAR`).
  - The comfortable line is down the middle of the lane, about 14 m up.
  - The tight line skims the block faces at the lane's edges: 16-18 m off the river, 5-7 m up.
  - The tool's `SLOT` constant leaves a gap open through the blocks on the east bank. The flights showed that gap climbs natural high ground at about (2100,-1245), so it is not a flown line.
- **Outrun**, toward (2000,-2200): 75 boulders in seven clumps that shrink and thin down the valley. There is open meadow between the clumps for the flower fields.
- **Lake**, x 2350-2800, z -3000..-2600: eight boulders in water 0.6-3.5 m deep. All stay outside the 230 m circle around the megalith arc.

The wall-foot blocks were not built.

## How it works

`land_field.gd` (GDScript) and `native/terrain_kernels/land_field.h` (C++) each take a new recipe key, `vale_blocks`. It is 24 floats per row: position, radius, height, heading, stretch, roundness, tilt, power, sink, and six facet normals. A row with height below 0 digs a scar. A row with sink below 0 is a heap.

The rows are bucketed on a 48 m grid. They are added to the height after the river cut, so a block standing in the river comes out of the water. They also lower the meadow value under them.

Block faces are kept steep (power 1.05-4.5, height about equal to radius or more), so the ground shader's slope rule paints them as rock and keeps grass and trees off them. Collision needs nothing extra: the land's own HeightMapShape3D colliders and the plane's ground check both read the field.

`nahanni.gd` expands the 13-value rows into the 24-float rows, adding the facets from a seed hash.

To regenerate the rows, dump the land without the rock, then run the tool. The commands are in the docstring of `tools/nahanni_rock.py`:
`land_dump.gd ... --east-rock=0`, then `python tools/nahanni_rock.py scratch/east.bin scratch/bend.bin [--preview png]`.
Every placement number is a constant at the top of the tool.

**Off flag:** `--east-rock=0`.

## Counts

- 312 rows: mouth 20, narrows 7, scar 1, heaps 26, slide 175, outrun 75, lake 8.
- 0 new instances, 0 new draw calls. The rock is land chunk geometry.
- The per-vertex cost is one 48 m cell lookup plus that cell's rows, only on chunks that reach the rock. Its frame cost has not been measured rendered.

## Native

The C++ changed: `land_field.h` and `land_field_bind.h`. `NATIVE_VERSION` is now 9.

The DLLs in this worktree's `native/terrain_kernels/bin/` were rebuilt, debug and release. **Main's kernels need a rebuild after merge, and the Mac's too.** With an older v8 library, Nahanni falls back to the GDScript field and logs a warning. It is slow but correct.

## Tests

No committed test refers to Nahanni, `vale_blocks` or `NATIVE_VERSION`. As far as a grep shows, no test is broken. The full suite was not run.

## Proof (uncommitted)

- **Smoke:** `tools/smoke.py studies/endless_flight.tscn -- --world=nahanni --at=2000,-1350` passes with 0 errors. It also passes with `--east-rock=0`.
- **Stills** at 16:30 with no clouds, under `captures/east/*_10.png`. Made with `scratch/east_views.gd` (git-ignored).
- **Flight:** `scratch/slide_fly.gd` (git-ignored), a pure-pursuit stick autopilot at medium weight, with and without Boost. All 22 runs were clean:
  - **Lane, 14 runs:** lateral offsets of ±12 m, height +6/-5 m, and wobble 1.5 m with ±8/±3 offsets. Least clearance over ground 5.2 m; the nearest rock beside the plane was 14-38 m away.
  - **Tight line, 8 runs:** ±16 m, and ±18 m 2 m lower with 0.8 m wobble. Least clearance over ground 0.9-5.4 m; rock beside at 6-22 m.
- **Parity:** the native field minus the no-rock native field, compared with the tool's Python port of the block shape on a 4 m grid around (2000,-1350), r 80 m. 1681 points; max error 0.0002 m, with blocks up to 40 m tall.

## Unverified

- **The pale scar.** The scar is a real dig in the wall crest. But rock colour comes only from the shader's slope rule, and trees grow on the slope around it, so no still shows a pale scar. A pale tint would need a mask channel into the ground shader. That was not done.
- **Approach round the bend.** From the approach, the bend's own wall hides most of the slide until you are round it. It fills the view from inside and from above, not from the first sight line.
- **Lake boulders.** They read small from the shore.
- **Trees** still grow among the slide blocks; the flora rules were left alone.
- **Frame cost** in a rendered window, and on the user's flight.
- **Flower fields.** How the outrun sits with the other lane's flower fields has not been seen.
- **The GDScript field itself.** It was not compared directly: a `--land-native=0` dump on Nahanni ran past 15 minutes and was stopped. It is a line-for-line copy of the C++ and of the Python port.

## Missing harness tools

There is no stock autopilot for flying a line by hand. `slide_fly.gd` is adapted from another lane's scratch `gaps.gd`. There is also no tool for placing things on the land from a dump; `tools/nahanni_rock.py` reads `land_dump.gd` output itself.
