# Nahanni ruins

## 2026-12-05: the viaduct and the lake aqueduct lengthened (isle-bake task 5)

**The flag.** `--isle-long=0` builds each aqueduct row's first run only, the lengths before this step. It is for the A/B. Without it you get the long ones:

```
python tools/play.py -- --world=nahanni --weight=medium                                  # long (default)
python tools/play.py -- --world=nahanni --weight=medium --isle-long=0                    # old lengths
python tools/play.py -- --world=nahanni --weight=medium --at=2815,-2700 --alt=20 --heading=34  # the lake
```

**What was added.** Each row now has more runs (`params.runs` in `scripts/endless/world/nahanni/placed.gd`). A run's base can be `"=N"`, meaning run N's ground level. `clear_line` can be a list of lines, each with its own radius. Only baked pieces that already existed are used: `_r` pieces, variants, broken ends, stump piers and pier extensions.

- **Viaduct**: 13 to 29 span positions (231 m to 515 m along the line).
  - West, past a one-span gap: single-tier spans with their deck level with the two-tier's top deck (base 238.7), over the dip beyond the knoll, one fallen span among them (`<SS>.<SSS>.`).
  - East, past a fallen span: a short single tier stepped up 4 m onto the rising slope, broken off (`.<SS>`, base 243).
  - It goes no further either way. The real Nahanni land (surveyed with the study's own field, `scratch/isle_ruin/survey3.gd`) climbs from 233 m to 338 m in the 400 m east of the old end, and to 316 m within 550 m to the west. Going on would bury spans in the slope or need a step at every span.
  - The piers sink up to about 2 to 4 m where the land rises under a run's ends. Nothing is buried deeper than that.
  - The new spans stand beside the side channel west of the river. They don't cross the river.
- **Lake**: 16 to 42 span positions (284 m to 746 m), out across the lake toward its far shallows.
  - Two spans past a gap (`.<SS>..`).
  - A two-tier stretch over the deep water at base -33, so its upper deck is level with the single tier's (`<TTTTT>.`). Its lower arches stand about 7 m of pier above the water.
  - A gap, four single-tier spans, a fallen pair, then a last broken span in the shallows (`<SSSS>..<S>`).

**Triangles and build time** (the in-game stats, real Nahanni land):

| Site | Near, old | Near, long | Far, old | Far, long | Build on the worker, old | Build on the worker, long | Commit |
|---|---|---|---|---|---|---|---|
| Viaduct | 66,955 | 140,813 | 15,858 | 33,166 | 355 ms | 566 ms | 0.82 ms/frame |
| Lake | 79,848 | 214,141 | 19,108 | 52,142 | 403 ms | 656 ms | 0.52 ms/frame |

**Frame time, settled.** Every run waited 4000 frames before flying (`--settle=4000`). Rendered at 1440x900, vsync off, 16:30, medium weight, no Boost, twice each. The viaduct was flown on lower_s9 and the lake on water_s11 (`scratch/isle_ruin/timing5.py`, log `scratch/bg/timing5.log`). Times are GPU median in ms.

| Site | Long | Old (`--isle-long=0`) | `--ruins=0` | Long minus none | Old minus none |
|---|---|---|---|---|---|
| Viaduct | 5.57, 5.09 | 5.01, 5.25 | 4.73, 4.56 | **+0.69** (+0.36 to +1.01) | +0.49 |
| Lake | 5.44, 5.78 | 5.26, 5.51 | 5.22, 5.26 | **+0.37** (+0.18 to +0.56) | +0.15 |

- **The long viaduct is over the spec's 0.5 ms.** Its mean is +0.69 ms, under the 0.8 ms aim, but one pairing reaches +1.0 ms. The runs are noisy: two long runs 0.5 ms apart.
- The lake is inside 0.5 ms on its mean.
- Shadow tris: the viaduct goes from 0.48 M to 0.54 M. One long lake run read 1.69 M against 0.52 M in the other. That looks like land streaming, not the ruins, but it isn't proved.
- The viaduct's one frame over 20 ms (22-23 ms near (-70, 261, 2715), the far-to-near swap) is still there, as it is at the old length.

**Flown** (`scratch/isle_ruin/fly.gd`, headless, medium weight, lateral ±3 m, vertical ±2 m, wobble 2 m, with and without Boost; logs `fly_viaduct_long.log` and `fly_lake_long.log`):
- Viaduct: 8 lines, 96 runs. Every gate passed, with 0 crashes and 0 scrapes. The new lines are west_s1 (least clearance 3.39 m), west_s6 (2.96 m) and east_s2 (3.05 m). Least overall: 2.47 m, on lower_s2.
- Lake: 10 lines, 120 runs. Every gate passed, with 0 crashes and 0 scrapes. The new lines are more_s2 (3.07 m), tier_low_s2 (3.08 m, under the lower tier), tier_up_s4 (3.02 m), far_s2 (2.79 m) and far_lone (2.65 m).
- No line along the run (a long skim) was added.

**Stills** (`captures/isle_kit/`, git-ignored). The sheets are `long_vlong_long1630.png`, `long_vlong_long0700.png` and `long_vlong_old1630.png` (the viaduct), and `long_llong_*.png` (the lake). Each sheet has the same five cameras: from the air, along the line from each end, a mid view and a skim. The old-length sheet uses the same cameras, so the two can be compared frame by frame.

## 2026-12-05: the shadow cost was a measuring error (isle-bake task 4b)

**What went wrong in task 4's numbers.** The timing driver waits until the ruins are built before it flies. With `--ruins=0` there is nothing to build, so it waited out its 4000-frame timeout, about a minute, and then flew a world whose land had finished streaming. The baked run flew after 146 frames and the code kit's after 809, while the land was still streaming. A headless count of the shadow casters within 900 m at the gate showed 25 or more land chunks casting in the early baked run. The `--ruins=0` run showed none after its long wait. So the extra shadow triangles were land, not ruin.

**Proof, rendered, by switching shadow casters off one group at a time** (`scratch/isle_ruin/fly_t.gd --caster=MODE`, through `scratch/isle_ruin/cast_ab.py`). In the unequal-wait runs, turning off every isle caster removed only 0.08 M of the 1.16 M shadow tris, and GPU time didn't drop (6.61 ms against 6.44 ms with all casters on). The baked ivy already casts nothing (`IsleKit.piece`). The far meshes don't cast inside the 220 m range either, because the visibility range holds in the shadow pass: turning off only the near stone removed the same 0.08 M as turning off everything.

**Fair timing.** Every config now waits 4000 frames after launch before it flies (`--settle=4000`). Same line, same settings as task 4: lower_s9 river, medium, no Boost, 16:30, 1440x900, vsync off.

| Run | GPU median | GPU p95 | Shadow draw calls / tris | Visible draw calls / tris | Frames over 20 ms |
|---|---|---|---|---|---|
| baked 1 | 5.22 | 6.30 | 237 / 0.82 M | 387 / 1.96 M | 0 |
| baked 2 | 5.24 | 7.55 | 246 / 0.87 M | 379 / 1.93 M | 1: 22.8 ms at (-65, 261, 2711) |
| baked, no isle shadows | 5.20 | 7.48 | 189 / 0.77 M | 375 / 1.90 M | 1: 22.9 ms at (-60, 261, 2705) |
| code kit | 5.18 | 7.60 | 156 / 0.73 M | 399 / 2.09 M | 0 |
| `--ruins=0` 1 | 4.78 | 5.63 | 168 / 0.71 M | 291 / 1.48 M | 1: 23.7 ms at (20, 244, 2598) |
| `--ruins=0` 2 | 4.77 | 5.60 | 166 / 0.71 M | 271 / 1.25 M | 1: 23.4 ms at (24, 243, 2593) |

- **The baked kit costs +0.44 to +0.47 ms GPU median against `--ruins=0`, inside the 0.5 ms budget.** All of the isle's shadows together cost about 0.03 ms (5.20 against 5.22 and 5.24 ms), which is below the noise.
- The code kit costs the same once the land is settled (5.18 ms). Task 4's figures of +2.5 ms for the code kit and +1.0 to +1.3 ms for the baked kit both came from the land streaming.
- The p95 is higher with the ruins: 7.5 ms, against 5.6 ms without.
- **No code changed.** The ivy already casts nothing, and the stone's shadow costs nothing measurable, so there is nothing to cut that would be worth any risk to the look. The look is unchanged, so there are no before and after stills.
- **The one frame over 20 ms near (-60, 261, 2705)** shows up in 3 of 4 settled baked runs, at the same place, and also with all isle shadows off. It doesn't show up in the code kit's settled run. So it isn't the shadows, and it isn't the build: with the 4000-frame wait the site was built long before. It sits about 200 m before the gate, about where the pieces swap from far to near at 220 m. My guess is the first draw of the near pieces (each piece has its own stone material). Not proved. `--ruins=0` has its own 23 ms frame further on, at (22, 243, 2595).
- In earlier runs another agent's window held the shared window lock (`.git/harness-window.lock`) for about 15 minutes, which made `drive.py --rendered` look hung. The runs above each ran with no other window open.

## 2026-12-05: the baked isle kit, flown and timed (isle-bake task 4)

*Superseded by the section above: the frame-time and draw-call figures here compare a young world (baked, code) with a settled one (`--ruins=0`).*

The isle ruins now build from the baked kit by default (`--isle-kit=code` brings back the code kit).

**Flights.** Baked kit, medium weight, with and without Boost, offsets lateral ±3 m, vertical ±2 m, wobble 2 m. Collision comes from the baked hulls.

| Site | Lines | Runs | Crashes | Scrapes | Gates | Closest pass |
|---|---|---|---|---|---|---|
| Viaduct | lower_s2, s9 river, upper_s8, gap_s5, lower_s11 | 60 | 0 | 0 | all | 2.17 m (lower_s2; code kit 2.4) |
| Wedge (street) | 1 | 12 | 0 | 0 | all | 3.38 m |
| Lake | water_s9, water_s11, gap_s13, shore_s2, gap_s6 | 60 | 0 | 0 | 60/60 | 2.94 m (water_s11) |

The lake ran after the fix for the freeze when a site leaves mid-build: 0 failed checks, Godot exit 0, 0 errors.

**Build time per site** (from `--ruin-log`, code kit to baked):

| Site | Code kit | Baked |
|---|---|---|
| Viaduct | 6318 ms | 362-688 ms |
| Lake | 5337 ms | 162 ms |
| Wedge | 1175 ms | 235 ms |

Under the viaduct, the code kit's site took 809 frames to come in and the baked one took 146.

**Frame time under the viaduct.** The test flies the lower_s9 river line on medium without Boost at 16:30. It runs rendered on the Windows PC at 1440x900 with vsync off, twice each. GPU times are in ms, wall times are the time between frames. The first 20 frames are dropped.

| Run | GPU median | GPU p95 | GPU max | Wall median | Wall p99 | Frames over 20 ms |
|---|---|---|---|---|---|---|
| baked 1 | 6.38 | 7.75 | 8.40 | 6.82 | 12.58 | 1: 23.5 ms, frame 210, at (-59, 261, 2704) |
| baked 2 | 6.66 | 7.76 | 8.40 | 6.99 | 11.92 | 1: 23.2 ms, frame 212, at (-59, 261, 2703) |
| code 1 | 7.90 | 8.55 | 8.98 | 7.74 | 12.33 | 1: 22.1 ms, frame 93, at (-102, 262, 2761) |
| code 2 | 7.90 | 8.64 | 9.45 | 7.89 | 12.60 | 1: 23.5 ms, frame 96, at (-101, 262, 2760) |
| `--ruins=0` 1 | 5.36 | 7.35 | 8.13 | 6.03 | 12.38 | 0 |
| `--ruins=0` 2 | 5.35 | 7.52 | 8.46 | 6.00 | 11.88 | 0 |

- **The baked kit misses the 0.5 ms budget.** Against `--ruins=0` it costs +1.02 ms and +1.31 ms GPU at the median. The code kit costs +2.54 ms and +2.55 ms. The bake saves about 1.4 ms but doesn't reach the budget.
- **The spikes.** Each kit has one spike of 22-25 ms on the same frame in every run, at the same place, and `--ruins=0` has none.
  - The baked kit's spike comes about 60 frames after its site has finished building. The code kit's comes while its site is still building.
  - The cause is not measured. It may be the first time the near meshes are drawn, or the commit of a piece of the build.

**What the extra GPU time is.** I ran one more rendered pass of each and counted draw calls and triangles per frame (medians):

| | Visible draw calls | Visible tris | Shadow draw calls | Shadow tris |
|---|---|---|---|---|
| `--ruins=0` | 380 | 1.99 M | 155 | 0.39 M |
| Baked | 394 | 2.12 M | 296 | 1.18 M |
| Code | 532 | 3.10 M | 425 | 2.91 M |

Most of the baked kit's cost is in the **shadow passes**. The visible pass gains only 14 draw calls and 0.13 M tris. The shadow passes nearly double their draw calls (+141) and gain 0.79 M tris, about 12 times the viaduct's 67k near tris. That suggests every piece and its ivy cast shadows into several cascades, and the far meshes may cast too.

Likely ways to fix it, none tried yet:
- Turn off shadow casting for the ivy and the far meshes.
- Cast shadows only from the stone, or from a cheap shadow proxy.

Ivy overdraw was not measured on its own.

## Round 2: the aqueduct isle's own kit (the default now)

The user compared the archived aqueduct isle (tag `archive/before-the-cut`, `studies/aqueduct_isle.tscn`) with round 1's temple-kit viaduct and said it "looks totally different". They asked for the archived aqueducts as they were, "scaled up a bit". The ruins on `--world=nahanni` are now built from the isle's own kit, the code ruin kit. Round 1's temple-kit ruins stay behind `--ruins=temple` (described below, unchanged).

A tint on the temple kit was tried first: the limestone recoloured to the isle's charcoal and RuinGrowth ivy hung on it. It is commit `e2ac71c9`, taken out again in `9c7ae7ad`, because a tint can't give the isle's shapes.

### What the isle's look is made of (read from the tag)

- **Stone.** The code ruin kit, `scripts/ruin_kit.gd` and `scripts/ruin_kit_aqueduct.gd` (both still on HEAD), in the "eroded" look of `scripts/ruin_stone_style.gd`. The isle never chose another look, and the endless game doesn't either.
  - The look gives rough coursed blocks with chipped arrises and chunks out, a charcoal grey-blue stone (`5a5d63`/`52575f`), and pointed arches with a hood mould.
  - It is drawn by `shaders/ruin_stone.gdshader`, with folk lighting, the Olmec weathering (`kit_weather`) and the baked stone tile.
- **Overgrowth.** The kit grows its own growth (`scripts/ruin_growth.gd`): ivy curtains hanging off the decks and arches (`_hang`), ivy up the piers, moss on the tops, tufts and rubble.
  - The isle's aqueduct art (`scripts/shared/aqueduct_isle_art.gd`, also still on HEAD) adds more hanging ivy (`b.hang`) under the deck and from broken pier feet.
- **Shape.** The isle's own aqueduct is a bespoke 7-span run: a blind wall, a fallen span, and piers hanging over the sky.
  - It is built from the same kit parts as `Aqueduct.span`/`broken` (`_pier`, `_arch_ring`, `_courses`, `_deck`), with arches `WorldScale.opening(4.0)`, about 7.2 m.
  - The kit's own spans are `opening(4.7)`: 9.4 m clear at today's defaults, an 11.1 m bay.
- Reference stills of the isle are in `scratch/isle_shots/`, rendered from the tag exported to `scratch/isle_ref/` (git-ignored): `1-establishing`, `2-southwest`, `5-floating-south`, `9-close`.

### What was built

A new kind, `isle_ruin` (`scripts/endless/kinds/isle_ruin.gd`). Its header lists the skins and their parameters.

- **`aqueduct` skin.** Runs of the kit's spans along a line, one character per span:
  - `S` span, `T` two-tier span.
  - `>` broken span (its left pier, the arch and channel snapped off over a stump); `<` the same turned round.
  - `.` fallen.
  - Each pier is grown down to the land; the deck is level over the run's base.
- **`arcade` skin.** The kit's gothic pieces (`arch`, `lancet_wall`, `pier`, `fallen_pier`, `buttress`, ...) seated on the land along a line.
- **Scale.** Everything is grown uniformly by `grow`: 1.6 for the aqueducts, 1.85 for the wedge arcade. The stones are the isle's, only bigger.
- **Build.** Each run is cut into chunks of 4 spans, built on a worker one site at a time.
  - Each chunk is the kit's pieces merged into one mesh with its LOD levels (`RuinKit.merge`, `scripts/ruin_lod.gd`).
  - The full build is drawn within 220 m past the chunk's own reach; past that, the same chunk is built `coarse` (the kit's bridge build: bigger stones, leaner growth).
  - Gothic pieces have no coarse build; they use the LOD levels only.
- **Collision.** From the kit's own hulls, grown:
  - The aqueducts' hulls are turned into column boxes, as the wilderness aqueducts do (`arch_build.gd` `columns`/`collider_boxes`).
  - The gothic pieces' hull boxes are merged.
  - One StaticBody3D per chunk on LandArches' layer, and the flight's solid (`meta solid`).
- **Look on Nahanni.** The kit's stone material is duplicated with `fill` 16 (the kit's own is 1.45) and `albedo` tinted warm (1.12, 1.0, 0.86); its growth material gets `fill` 5.
  - Without that, Nahanni's hard sun and dim sky draw this dark stone black, even on faces in the sun.
  - Knobs: `--isle-fill=`, `--ivy-fill=`.
- `scripts/endless/placed_list.gd`: a row's `params.off` may now be a list of flags, and `params.on` names a flag the row needs. This is how `--ruins=temple` swaps the two sets.

### The compositions (`scripts/endless/world/nahanni/placed.gd`)

They are isle-sized: about 11-13 spans each, not round 1's kilometre lines. A kit span with its growth is about 35-47k triangles, against the temple bay's 5.6k.

1. **`nahanni/isle_viaduct`.** Two tiers across the main river, where the upper valley opens out of the narrows.
   - Pattern `<TTT>.<TTTTT>`, from 350 m along round 1's line: 13 bays of 17.8 m, 231 m in all, centre about (12, 2519).
   - The lower arches are 15 m clear, crowned about 18 m over the run's base and taller over the river. The upper arches are 15.7 m clear, 20-30 m up. The upper deck is about 36 m over the base (y ≈ 270).
   - A fallen span (slot 5) has a stump either side. The river runs under slot 9.
2. **`nahanni/isle_wedge`.** A broken gothic arcade along the wedge's top, replacing the colonnade and the round temple, which have no match in the isle's kit.
   - Four pointed `arch`es in a line to fly through one after another, about 15.5 m clear at grow 1.85 and broken open at the crown (weathered 0.6).
   - Beside them: a lancet wall, a fallen pier, a buttress and a pier.
   - Chosen over dropping the composition: in the stills it reads as the isle's hilltop ruin, and it keeps the wedge's line.
3. **`nahanni/isle_lake`.** From the east valley's shore out into the east lake.
   - Pattern `<SSSS>..<SSS>.<>`, from 400 m along round 1's line, base y -27 (the lake is at -40).
   - Low arches over the shore, two spans fallen at the water's edge, then three arches standing in the water with the openings about 30 m over it.
   - Past a gap, one pier stands alone in the lake with broken stubs either side.

Off: `--ruins=0` (no ruins) and `--ruins=temple` (round 1's temple kit instead). `--isle-grow=F` tries another grow on every row.

### Fly it

```
python tools/play.py -- --world=nahanni --weight=medium                                  # spawn: the viaduct is ahead
python tools/play.py -- --world=nahanni --weight=medium --at=280,1350 --alt=40 --heading=20  # up the wedge's tail into the arcade
python tools/play.py -- --world=nahanni --weight=medium --at=2815,-2700 --alt=20 --heading=34  # low over the lake toward its arches
python tools/play.py -- --world=nahanni --weight=medium --ruins=temple                   # round 1, to compare
```

### Proof

**Smoke** (`tools/smoke.py`): PASS with 0 errors for `--world=nahanni`, `--world=nahanni --ruins=temple` and the default world.
- With `--ruin-log`, the viaduct and wedge build and commit inside the run.
- A quit while a ruin is still building returns at once. An early version hung there: the triangle count read meshes back from the renderer on the worker while the main thread waited on it. It now counts from the arrays the kit keeps.

**The grow factor.** The driver is `scratch/isle_ruin/fly.gd` (the real play loop on the stick, `--weight=medium`). The lake's two water arches were flown at grow 1.4 and 1.6, with lateral offsets ±3 m and vertical ±2 m:

| Grow | Clear opening | Crashes | Tightest clearance |
|---|---|---|---|
| 1.4 | 13.2 m | 0 | 2.2 m |
| 1.6 | 15.0 m | 0 | 3.1 m |

Clearance is measured from the plane's middle to the ruin's colliders; the wingtip is 1.4 m. 1.4 leaves under a metre past the wingtip, so 1.6 is the smallest grow with margin. The wedge's lone gothic arches are narrower than the aqueduct's, and gave 1.95 m at grow 1.6, so that row is grown 1.85 (2.65 m).

**Flights at the chosen grows.** Each line was flown at lateral offsets ±3 m, vertical ±2 m, and once with a ±2 m sinusoidal wobble, with and without Boost: 132 runs, 0 crashes, 0 scrapes, every gate passed.

| Line | Runs | Tightest clearance |
|---|---|---|
| Viaduct: lower arch slot 2 | 12 | 2.4 m |
| Viaduct: lower arch over the river, slot 9 | 12 | 3.16 m |
| Viaduct: lower arch slot 11 | 12 | 2.88 m |
| Viaduct: upper arch slot 8 | 12 | 2.98 m |
| Viaduct: through the fallen span, slot 5 | 12 | 8.1 m |
| Lake: water arches, slots 9 and 11 | 24 | 3.09 m |
| Lake: shore arch, slot 2 | 12 | 3.15 m |
| Lake: the two gaps, slots 6 and 13 | 24 | 12 m |
| Wedge: the four arches in a row, followed along the top | 12 | 2.65 m |

**Triangles.** Counted before Godot's mesh LOD (`scripts/ruin_lod.gd`), which thins both stone and growth further with distance. Growth (the ivy) is most of it.

| Composition | Full build, within 220 m | Coarse build, past it |
|---|---|---|
| Viaduct (11 spans built, 2 tiers) | 477k (100k stone, 377k growth) | 153k (46k, 107k) |
| Lake (13 spans) | 417k (73k, 344k) | 141k (32k, 109k) |
| Wedge (8 pieces) | 157k (34k, 123k) | the same (no coarse build for gothic pieces) |

**Build cost.** On a worker: the viaduct takes 6.2-6.4 s, the lake 5.0 s and the wedge 1.1 s. GDScript builds every chunk twice (full and coarse); one site builds at a time. The commit is at most 1.1 ms a frame, one chunk a frame.

**Frame time.** Rendered at 1440x900 with vsync off, flying the same line under the viaduct's lower arch over the river (the largest composition, its full build in view the whole pass), at 16:30:

| Run | Median wall | p95 wall | Max wall | Median GPU |
|---|---|---|---|---|
| Isle ruins, run 1 | 7.82 ms | 9.60 ms | 40.3 ms | 8.27 ms |
| `--ruins=0`, run 1 | 6.20 ms | 9.52 ms | 14.5 ms | 5.99 ms |
| Isle ruins, run 2 | 8.10 ms | 10.30 ms | 41.2 ms | 8.31 ms |
| `--ruins=0`, run 2 | 6.08 ms | 9.63 ms | 16.1 ms | 5.78 ms |
| Coarse build near too (`--isle-coarse`), run 1 | 7.28 ms | 9.80 ms | 23.9 ms | 7.09 ms |
| Coarse build near too, run 2 | 7.47 ms | 10.43 ms | 34.0 ms | 7.35 ms |

- The isle ruins cost about +2.4 ms median GPU and +1.8 ms median wall, against round 1's +0.15 ms GPU.
- The coarse build near too saves about 1.1 ms of that GPU time.
- Both isle runs had one frame of about 40 ms that `--ruins=0` didn't. Its cause wasn't traced; it is likely a pipeline compile the first time the kit's stone or growth is drawn. Fly with `--frame-log` to pin it.

**Stills.** They are in `scratch/isle_ruin/shots/` (git-ignored). Each composition has the same three cameras.
- Sheets: `ab_viaduct.png`, `ab_street.png` (the wedge) and `ab_lake.png`. Rows top to bottom:
  1. Round 1's temple kit (`--ruins=temple`) at 16:30.
  2. The isle kit at 16:30.
  3. The isle kit at 07:00.
  4. The isle reference stills (close, south-west, establishing).
- Singles: `<comp>_<view>_<tag>.png`.
- Driver: `scratch/isle_ruin/stills.gd` with `run.py`; `batch.py` makes the lot.
- Changes made after looking at the stills:
  - The first stills drew the kit's stone near-black under Nahanni's light, so it now gets the bigger fill and the warm tint.
  - The wedge's arches were grown to 1.85 after their flights.

### Look changes elsewhere

None outside Nahanni's ruins. The kit's shared stone and growth materials are duplicated for these ruins, not changed, so the wilderness's ruins and bridges look as they did. The street's grass clearing from the first commit only applies while `--ruins=temple` is on. Nahanni's land hash changes because the trees and rocks are cleared along the new lines, not the old ones.

### Not verified, not matched

- **Not hand-flown.** The lines were flown by the driver's stick autopilot only.
- **The stone isn't the isle's exact tone.** The isle's rig lit it warm and soft all round. Nahanni's sun is hard and its sky blue and dim, so the stone takes a bigger sky fill (16 vs 1.45) and a warm tint to read as the isle's warm dark grey, not black or blue.
  - Faces out of the sun still read darker and cooler than the isle's lit faces.
  - At 07:00 the low orange sun warms the lit faces.
- **The ivy is the kit's own.** It is grown at the kit's density for a span, with no extra `hang` strands like the isle's bespoke aqueduct art had.
- **The isle's bespoke run was not rebuilt.** The blind wall, the hanging piers over the sky and the channel water are not here. The compositions use the kit's span/two-tier/broken pieces, dry (no channel water or spill).
- **Frame cost.** +2.4 ms GPU under the viaduct is more than round 1's. If it matters, the levers are the coarse build near (`--isle-coarse`, -1.1 ms), fewer spans, or fewer ivy strands. The 40 ms frame is untraced.
- **Not checked rendered:** the 220 m swap from full to coarse in motion (a pop), and the far LOD levels.
- **The tholos and the colonnade are gone** from the default world (still under `--ruins=temple`).

### Tests likely broken

None found. No test reads Nahanni's placed list, the kinds table or `placed_list.gd`'s `off`.

---

# Round 1: temple-kit ruins (now behind --ruins=temple)

This round adds three ruin compositions to `--world=nahanni`, each a line to fly. They are built from the Blender temple kit's pieces. Every composition is a row in `scripts/endless/world/nahanni/placed.gd`, in the same list as the megaliths. The new kind is `temple_ruin`: `scripts/endless/kinds/temple_ruin.gd` builds it, and `temple_ruin_lay.gd` lays it out (its header lists the skins and their params).

**Off flag:** `--ruins=0`. It removes the rows and their tree and rock clears.

## The compositions

Spawn is at (-80, 4000), heading down the valley (north). The compositions in the order you meet them:

1. **Viaduct across the upper valley.** Row `nahanni/viaduct`. The line runs from (-360, 2240) toward (560, 2930); its middle is about (-16, 2498), 1.5 km straight ahead of spawn, where the valley opens out of the narrows.
   - Two tiers, 13 lower bays. The lower deck is at y 270 and the upper is 27 m above it.
   - Lower spans are 45 m clear and up to 38 m tall over the floor. Upper spans are 28 m clear and 22 m tall.
   - The main river passes under lower span 7.
   - Breaks:
     - Over the side valley's river, two lower bays are down, with a stump between them. This opens a gap of about 130 m.
     - Over the main river, the upper tier has lost two arches; a lone upper pier stands between the two open-topped slots.
     - The west end stops broken in the air.
   - Lines: thread any lower arch, thread an upper arch, climb through the open-topped upper slot, or dive through the low gap either side of the stump.
2. **Colonnade and round temple on the wedge.** Rows `nahanni/wedge_street` and `nahanni/wedge_tholos`. The street runs from (135, 915) to (48, 680) along the wedge's flat top, about 100 m above the field. The tholos stands at (31, 634), at the wedge's tip over the cliff.
   - Ride up the wedge's tail from the south and enter the street through its arch. The street has 19 stations with columns 16 m clear between the rows, beams across at about 22 m, and a second arch.
   - At the end, fly through the tholos between two columns (14.5 m gap) under the three-bay entablature, then off the cliff over the field.
   - One fallen column's drums lie across the street, about 3 m tall: an obstacle to hop.
3. **Aqueduct to the east lake.** Row `nahanni/lake_aqueduct`. The line runs from (2061, -2542) to (2824, -3064). It strides across the east valley's lower floor and over the river near its mouth, runs low over the shore's rise (where four spans have collapsed), then out into the lake.
   - It has 50 bays. Openings are 14.5 m wide. Over the water they are about 34 m tall; on the shore they are 12-20 m.
   - Three single-span gaps stand over the water. The last three piers stand alone in the lake past a gap.

The compositions stand 0.6 km or more from every megalith: the viaduct is about 1 km from the narrows gate, and the tholos is 0.57 km from the great ring. They also stay well clear of the gorge lane's west branch. The ruins use the temple kit's own stone; the sarsen tone is not applied to them.

## Fly it

```
python tools/play.py -- --world=nahanni --weight=medium                                  # spawn: the viaduct is ahead
python tools/play.py -- --world=nahanni --weight=medium --at=280,1350 --alt=40 --heading=20  # up the wedge's tail into the street
python tools/play.py -- --world=nahanni --weight=medium --at=2815,-2700 --alt=20 --heading=34  # low over the lake toward its arches
```

## Kit

Every piece comes from the Blender temple kit:

| Composition | Pieces |
|---|---|
| Viaduct | `viaduct_*` |
| Street | `column`, `column_broken`, `column_drums`, `lintel`, `street_*` |
| Tholos | `tholos_*`, `column`, `agora_drum` |
| Lake aqueduct | `aqueduct_*` |

The rubble is `aqueduct_rubble`. The code ruin kit is not used anywhere.

## Proof

**Smoke** (`tools/smoke.py`): PASS for `--world=nahanni`, for `--world=nahanni --ruins=0`, and for the default world. There were no script errors.

**Flights.** The driver is `scratch/ruins/fly.gd`. It flies the real play loop on the stick, `--weight=medium`, and each line with and without Boost. Every line was flown at lateral offsets (±6 m in the viaduct's openings, ±3 m everywhere else), at vertical offsets (±2 or ±3 m) and once with a sinusoidal wobble (±1.5 to ±3 m). There were 144 runs:

| Line | Runs | Crashes | Tightest clearance |
|---|---|---|---|
| Viaduct: 2 lower arches, 1 upper arch, the upper slot, the low gap either side of the stump | 72 | 0 | 4.0 m (the upper slot) |
| Lake aqueduct: 2 water arches, 1 water gap, the river arch | 60 | 0 | 3.8 m |
| Street and tholos, one continuous line | 12 | 0 | 3.9 m |

- There were 0 scrapes on the final driver.
- Clearance is measured from the plane's middle to the ruin's own box colliders, so subtract 1.4 m for a wingtip.
- On the street and tholos line, the tightest clearance is height over the kerbs, the tholos's base and the drums, not a column.
- The collision you hit is what you see: piers, arches, columns, beams, the drums and the tholos base are the kit's per-piece boxes.
- In an earlier run, the driver sagged low and hit the fallen drums at 1.7 m over the street. That was correct, since the drums are a visible obstacle.

**Stills** are at 16:30; the street is also at 07:00. Each composition has approach, above, on-line, and under or tholos views, in `scratch/ruins/shots/`:

- Sheets: `viaduct_sheet.png`, `street_sheet.png`, `lake_sheet.png`.
- Singles: `*_2.png`.

Changes made after looking at the stills:
- The viaduct was raised 6 m.
- The tree clears were widened, because trees were standing in the arches.

**Frame time.** The run was rendered at 1440x900 with vsync off, flying the same line under viaduct span 5, with ruins on and with `--ruins=0`.

| Run | Median wall | p95 wall | Median GPU |
|---|---|---|---|
| Ruins on, run 1 | 8.91 ms | 10.98 ms | 9.59 ms |
| Ruins off, run 1 | 8.64 ms | 10.96 ms | 9.45 ms |
| Ruins on, run 2 | 8.85 ms | 10.57 ms | 9.48 ms |
| Ruins off, run 2 | 8.48 ms | 10.63 ms | 9.32 ms |

That is about +0.3 ms median wall and +0.15 ms median GPU, with p95 unchanged. One frame of the second ruins-on run took 22 ms (the slowest off frame was 15.8 ms); its cause was not traced. Rerun it with `--frame-log` on a real flight if it shows.

Build cost:
- The viaduct builds in 39 ms on a worker. Its commit is at most 1.7 ms a frame, one chunk a frame.
- The street builds in 14 ms and the tholos in 9 ms.
- One site builds at a time.

## Tests likely broken

None found. No test reads Nahanni's placed list or the kinds table. Nahanni's land hash (`tools/land_hash.py`) changes, because trees and rock groups are cleared along the lines.

## Unverified and next

- Not hand-flown by a person. The lines were flown by the driver's stick autopilot only.
- No grass is kept off the street's paving, so grass grows through it. The wilderness street's `grass_off` hook is wilderness-only.
- The tholos's 46 m retaining drum is only partly seen at the cliff edge.
- The upper viaduct slot over the river has a lone pier in its middle. It is flyable on either side, but it could be removed if it reads as clutter.
- Idea for a fourth composition: a broken aqueduct striding across the open field east of the wedge's dip at z 1200-1300. It was not built, to keep the main valley uncrowded.
- Scratch tools: `scratch/ruins/fly.gd` (flights, `--time`), `stills.gd`, `build.gd` (seating check), `land.py` (height maps and profiles).
