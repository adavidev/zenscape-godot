# Handoff: the west gorge on Nahanni, round 1 (land only) (2026-12-04)

Branch `worktree-agent-a04c3a825c8a47ecc`, on top of 8831b8d9 (the east
valley landscaping merge). Prototype round: smoke checks and throwaway
drivers only, nothing committed as tests.

## What was built

- **The gorge** (`scripts/endless/world/nahanni/gorge.gd`): on the west
  branch, the WEST line's two upper rows (`[-700,-700]` and the
  `[-1300,-1300]` narrows) give way to eight gorge rows from HEAD
  (-440,-570), at the fork field's edge, to MOUTH (-1240,-1520), where the
  valley opens toward the west lake again. About 1.25 km straight, 1.5 km
  along the river; four bends (swings of 75-95 m), so the mouth is out of
  sight from the head. The rows go on into WEST's `[-1100,-2100]` as before;
  the fork, the east branch and the west lake are untouched.
- **Shape** (measured on the land, `scratch/gorge_probe.gd`): about 30-35 m
  between the walls at the two pinches, 85-100 m at the open reaches, the
  walls 100-135 m over the river, near sheer (the land shader's own rock;
  nothing added to it). The floor falls steadily (no uphill water) from the
  fall's foot to the mouth.
- **The fall at the head**: the river comes off the field and drops about
  22 m sheer into the slot, then about 8 m more in rapids. The wilderness's
  curtain (`Waterfall.dress`, as the fin falls use) hangs on it with its
  plunge foam; `PieceDress` places it.
- **LandField** (GDScript `scripts/endless/land_field.gd` and C++
  `native/terrain_kernels/land_field.h`, bit-for-bit, native version 10):
  - A vale row's wall share over 1 (to 2) is a gorge's wall: GORGE_TALL
    taller, GORGE_RUN steeper, relief GORGE_CALM calmer, its rim's height
    swung GORGE_SWING along it by noise (so the rim is not one level).
  - Near a gorge's line (GORGE_NEAR) its segments blend narrowly
    (GORGE_BLEND, GORGE_END): with the valleys' usual 50 m blend the walls
    of the stretches up and down the line stood in a 30 m slot and the
    floor rode up 10 m at bends.
  - The river's channel by a gorge is cut no wider than the slot
    (GORGE_CUT; the ordinary channel's V cut the walls back).
  - `vale_falls` (rows of 5: line, way, drop, back, front): a line's fall
    over a run gathered into one face, the land beside it lifted behind and
    let down in front, fading out 90-220 m off the line.
  - The vale grid's bounds in C++ allow for the taller walls and the falls.
- **Profile** (`nahanni.gd`): `_curve` samples a span to or from a gorge row
  every 25 m (not 80) and lets a gorge line's half-width go to 8 m (not 30)
  and its wall share over 1. Other lines are unchanged.

## The switch

`--gorge=0` gives the west valley as it was. Checked bit for bit: the land
on 1,090 points over the west branch (and a few far ones), new GDScript with
`--gorge=0` against the old `land_field.gd`, and native against GDScript
with the gorge on and off: max difference 0 (`scratch/probe.gd`). Stills at
the same spots with `--gorge=0` show the old valley
(`captures/gorge/*_off_1630.png`).

## Fly it

```
.\run-endless-flight.cmd --world=nahanni --at=-205,-412 --heading=-42 --alt=40
```

That starts over the fork field 300 m short of the head, facing the gorge.
From the usual spawn (the pass, `--world=nahanni` alone) fly down the main
valley to the wide field where it forks and bear left (south-west), along
the river: it goes over the fall into the slot.

## Proof

- Smoke: `python tools/smoke.py studies/endless_flight.tscn -- --world=nahanni`
  (and with `--gorge=0`): PASS, 0 errors.
- Flights through the real play loop (`scratch/gorge_fly.gd`, a pursuit
  pilot on the stick actions, medium weight, headless; 
  `python tools/sweep.py scratch/gorge_fly.gd --arg case=...`): every case
  came out the mouth with no crash. Clearance is the horizontal distance
  from the plane's middle to the wall at its height, inside the gorge:

  | case | speed m/s | min to wall m | min over ground m | scrapes |
  |---|---|---|---|---|
  | middle, no Boost | 36 | 17 | 17 | 0 |
  | middle, Boost | 56 | 12.5 | 16 | 0 |
  | weave ±8 m, no Boost | 36 | 8 | 17 | 0 |
  | weave ±8 m, Boost | 56 | 9 | 15 | 0 |
  | 7 m right of middle, Boost | 56 | 7 | 14 | 0 |
  | 7 m left of middle, Boost | 56 | 9.5 | 15 | 0 |
  | pilot reading itself 0.2 s late, Boost | 52 | 3 | 8 | 0 |
  | 8 m over the river, Boost | 56 | 7.5 | 6 | 1 (ground) |
  | 45 m up, Boost | 56 | 19 | 43 | 0 |

  The tightest place is the second pinch (about -1035,-1070). The first
  pinch was opened from 12 to 14 m half-width after the late pilot came
  within 1.5 m there. About 27 s through with Boost, 43 s without.
- Stills (`scratch/gorge_shots.gd`, rendered, plane hidden):
  `captures/gorge/{over,top,entry,fall,slot,bend,turn,mouth}_1630.png`,
  `captures/gorge/{over,fall,slot,entry}_0700.png`, and
  `captures/gorge/{over,entry}_off_1630.png` (`--gorge=0`). `captures/` is
  git-ignored: they are in this worktree only.

## Tests likely broken

None found: no test names Nahanni, the vale rows, PieceDress or the native
version. The land of every other world is unchanged (a gorge needs a row
with a wall over 1, which only Nahanni's WEST has). The full suite was not
run.

## Native kernels

Version 10 (`land_field_bind.h` `version()`, `land_field.gd`
`NATIVE_VERSION`). Rebuilt on this PC (both targets); after the merge copy
to the main checkout:

- `native/terrain_kernels/bin/zenscape_kernels.windows.template_debug.x86_64.dll` (+ `.dll.sources`)
- `native/terrain_kernels/bin/zenscape_kernels.windows.template_release.x86_64.dll` (+ `.dll.sources`)

Without them the main checkout runs the GDScript field (it refuses a v9
library for Nahanni). The Mac needs its own build.

## For round 2 (pieces inside the gorge)

- The gorge's line in the world: `Gorge.path(land, seed, step, before,
  after)` (the line's points moved through the valleys' warp:
  `Gorge.to_world`). Use it to place chockstones, stacks or arches on the
  real line; the rows in `gorge.gd` are in the land's own (unwarped) frame
  and can be 100 m off.
- The river is 9 m half-width; at the pinches it runs nearly wall to wall.
  A piece in the slot leaves a hand pilot little room: keep 7 m or more of
  the slot clear beside one, and re-run `scratch/gorge_fly.gd`'s cases
  (they are in this worktree's `scratch/`; copy them).
- Balloons (`endless_balloons.gd`) seek valley floors from the vale rows
  with a reach of at least 60 m; nothing keeps them out of the slot, and
  this round did not check whether one hangs in it (no crash in the
  flights, which ran with them on).
- The fall is `vale_falls` row 0 (way about 598 m along the west line); the
  curtain is 8 m half-width (`PieceDress.VALE_FALL_HALF`). It is the only
  water piece; the river elsewhere is the ground shader's.
- Still worth a look by eye: faint creases on the slopes just outside the
  bends (where the narrow blend hands over to the usual one, 70-170 m off
  the line), and the box-shaped wall behind the fall.
