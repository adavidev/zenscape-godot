# The Drums · Keeping D at lower triangle counts

Start with `./run-stunt-park.command drums` and append the flags below. The flags below reproduce the Drums-only experiments. With no study flags, [the reduced kit](isles-rock-kit.md) now covers the Western Isles. D, E and normal launch choices remain available.

| Version | Flags | Near | Distant |
| --- | --- | ---: | ---: |
| D · Baseline | `--crag-d` | 79,295 | 21,811 |
| A · Reduced | `--crag-d --drums-cut` | 24,887 | 13,335 |
| B · Baked shading | `--crag-d --drums-transfer` | 79,295 | 21,811 |
| C · Combined | `--drums-lite` | 24,887 | 13,335 |

The seed 1 stack, turf and reef mesh stays identical at 6,453 triangles. The 42 lower placements drop from 72,842 to 18,434 near triangles and from 15,358 to 6,882 far triangles. The wheel collision uses the new near faces. The 17 flight sections per template match D. These are assembled mesh budgets, independent of which detail level the renderer selects in a frame.

Rebuild with the [cut](drums-lite-cut.md) and [transfer](drums-lite-transfer.md) tools. For C run `python3 tools/blender.py run art/blender/coast/transfer_crag.py -- assets/models/crag_coast_cut.json assets/models/crag_coast_lite.json`. The material reads baked visibility from the existing vertex colour stream. The transfer samples each source template in isolation.

Local review in `scratch/drums-lite/index.html` has 22 sets with blind comparison, a wipe and synchronized zoom. Check the lower ledges at the waterline. A keeps crisper breaks than C in the higher sun. Both lose some thin bevels. Headless import, 400-frame C smoke, boosted transit and four-way rendered mesh and pose checks passed. No known test regressions. No full suite, landings or timing measurements.
