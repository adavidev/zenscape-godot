# Split Coast cliff study

Double-click `run-split-rock.command` for C. From the project root use `./run-split-rock.command base`, `A`, `B` or `C` to compare the same Wilderness seed 1 start. The original Split Coast launcher still defaults to the original walls.

- A places 37 jointed blocks with the existing rock kit's collision, LOD and shadows. The GDScript bank builder in `scripts/endless/rocks/jointed_cliff.gd` can take another shoreline and cap heights. These placements are specific to Split Coast.
- B applies `shaders/split_cliff.gdshaderinc` to steep stone on the shared ground and boulder material. The world-space layers and fractures are procedural. The switch affects other exposed stone in this launch too.
- C combines the two. Neither change requires a native rebuild. Both switches require Split Coast.

Headless import and 400-frame Endless Flight smoke passed. All four launches cleared the channel twice. The local comparison in `scratch/geology/index.html` contains five fixed angles and timing data. The gallery and drivers are uncommitted. No known test breakage. The full suite was not run.

## Measurements

At fixed cameras the jointed banks added five draws and 221,300 rendered primitives including extra passes. The source meshes add 44,260 triangles. The controlled flight changes visibility and material in one session while keeping collision loaded. It measures wall time and excludes the cost of building the bank. Metal did not return GPU timings.

## Open

Some seams show at close range, and shadows mask ledges on the east face. Separate launches varied in speed. A and C logged intermittent Metal uniform binding errors at startup, also seen in an earlier rehearsal. The first C launch had a 381 ms frame. The cause is unresolved.

One 720-frame flight per mode with identical positions on M5 Pro, Full at 1440 × 810 and 4× MSAA, averaged 23.39 ms original, 22.09 A, 22.46 B and 22.39 C. C's 95th percentile rose from 28.93 to 31.39 ms. Excluded reverse passes due to visibility failures and missing frames on A. No reliable speed ranking.

## Refined C

The same launcher now gives the eastern shelves a lower, uneven outline. The stone has warmer lit planes, softer stripes and a cool fill driven by the sky. These changes also affect the corresponding A and B switches. The earlier comparison still shows the original studies.

Headless import and 400-frame smoke passed. The flight reached the same endpoint. The window lost visibility, so the five fixed cameras were recaptured separately and inspected in `scratch/geology/refine.html`. The previous C baseline again logged the intermittent startup binding error. No new performance claim. Some near-wall seams remain conspicuous.
