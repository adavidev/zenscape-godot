# Western Isles · reduced basalt kit

Run `./run-stunt-park.command split` or select `meadow`, `drums`, `skylight`, `crown` or `keep`. Stunt Park defaults to the geometry-only reduction from [Drums A](drums-lite.md), with D’s basalt and slate. For full-detail D append `--crag-d`. For the prior fractured kit and slate use `--rock-light-a --rock-light-b`. The older `--crag-a` flag still selects the original Blender-only comparison. Other worlds keep their existing selections.

Rebuild both reduced libraries with `python3 tools/blender.py run art/blender/coast/cut_crag.py`. For changed source sculpts regenerate `crag_kit.py` outputs first. Both detail levels are reduced from the near sculpts. D’s flight profiles are retained. Wheel collisions follow reduced near triangles.

| Area | Placements | Previous near | D near | A near | Previous far | D far | A far |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Split Headland | 99 | 46,318 | 160,294 | 40,560 | 24,460 | 34,214 | 15,316 |
| West coast | 154 | 77,040 | 268,316 | 67,904 | 40,788 | 56,900 | 25,500 |
| Last Meadow | 114 | 60,682 | 200,198 | 50,726 | 32,892 | 44,208 | 19,740 |
| Keep at Low Tide | 494 | 231,906 | 796,712 | 201,588 | 123,390 | 172,156 | 77,082 |
| The Fold | 84 | 49,176 | 161,174 | 40,844 | 26,552 | 35,520 | 15,870 |
| Broken Crown | 48 | 28,360 | 93,116 | 23,592 | 15,324 | 20,448 | 9,140 |
| The Skylight | 19 | 12,988 | 42,322 | 10,726 | 7,020 | 9,308 | 4,164 |
| The Drums | 42 | 20,876 | 72,842 | 18,434 | 10,994 | 15,358 | 6,882 |
| All kit rocks | 1,054 | 527,346 | 1,794,974 | 454,374 | 281,420 | 388,112 | 173,694 |

Seed 1 totals use each of 16 streamed kit groups once. They exclude separate meshes such as the Drums stack caps and reef, inner Skylight vault and terrain. They are independent of per-frame visibility.

The local viewer in `scratch/kit-wide/index.html` has 28 matched sets. The closest Last Meadow views show some chip and bevel loss. Flight geometry hashes for all groups match D. Headless import, 400-frame smoke and boosted runs at Split, Last Meadow, the Drums, Broken Crown, the Skylight and the Keep passed. No known test regressions. No full suite, individual landings, Windows run or GPU timings.
