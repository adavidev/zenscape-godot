# Drums E · 15 December 2026

Run `./run-stunt-park.command drums --drums-e`. The shortcut enables D, the [sculpt](drums-e-sculpt.md) and the [stone bake](drums-e-bake.md). The default map stays unchanged. For the early approach add `--hour=8.1 --sun-bearing=74 --cloud-cover=0.66`.

| Treatment | Flags after drums | Near triangles | Distant triangles |
| --- | --- | ---: | ---: |
| D | `--crag-d` | 79,295 | 21,811 |
| Sculpt | `--crag-d --drums-sculpt` | 7,164 | 2,580 |
| Bake | `--crag-d --drums-bake` | 79,295 | 21,811 |
| E | `--drums-e` | 7,164 | 2,580 |

Seed 1 counts cover the stack and foot meshes including reef and turf. The lower rocks account for 69,278 of the 72,131 near triangles saved. The integration pass tapered the reef and varied the pitch of the shelves. The right stack still has regular ledges in higher light.

Local gallery in `scratch/drums-e/index.html` with 22 matched sets at two sun angles. Headless import, 400-frame smoke and boosted crossing through the gap passed. No known test regressions. Individual landings, frame times and the full suite remain unchecked.
