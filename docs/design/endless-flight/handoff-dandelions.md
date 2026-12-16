# Handoff: dandelions and seed clocks (2026-12-04)

Branch `worktree-agent-aa4810709053ac924`, on top of 1d0b6d29 (the flower
fields merge). Prototype round: smoke checks and throwaway drivers only.

## What changed

- **The weed rule** (`Patch.weed` / `weed_kind`): a 38 m noise patchiness
  times `weed_share` (0.3) gives the chance that a kept stray flower of the
  near carpet becomes a dandelion; `weed_clock` (0.4) of those are seed
  clocks. Copies: `scripts/endless/endless_patch.gd` and
  `native/terrain_kernels/grass_cell.h` (`Patch::weed`, `weed_kind`). No
  shader copy: the strays are not painted on the ground, so the paint needs
  none. Only strays that no drift claimed are swapped, and only outside the
  placed fields; the swap happens after the keep roll, so flower counts do
  not change and the two east valley rows are untouched.
- **Kinds**: yellow dandelions use the existing `dandelion` mesh (306 verts),
  lifted 0.7 of a flower's lift so they sit low. Clocks use a new
  `MeadowFlowers.airy_clock_mesh()` (348 verts, under lupine's 422 and the
  other flowers'; 42 seeds as thin spokes flaring into fans, a small core,
  bracts, a rosette), lifted 1.05. Each seed under the equator is lit as
  its mirror above (normal's y made positive), so the underside is as
  white as the top; the shape is unchanged. (A camera-facing painted ball
  card was tried in its place and dropped: it read as a worse version of
  the daisy.) A per-kind `lift` was added to the native
  `Kind`.
- **Where clocks are**: the native grower's records (CPU, no readback) give
  each near cell's clock heads, kept on the cell node as `clocks` meta;
  `EndlessGrass.clocks_near(at, reach)` reads them.
- **The burst**: `scripts/endless/clock_seeds.gd` (+ `shaders/clock_seed.gdshader`).
  When the plane's wash (`GrassReact.wash_spot`) is at least k 0.12 (about
  5.5 m over the grass and lower), clocks under it let go 5-8 seeds each,
  thrown back from the plane, then lifted and carried downwind with the
  plant drift, fading over 4-7.5 s. A ring of 480 seed slots; flights are
  worked out in the vertex shader from birth data. Each seed is a small
  upright parasol: fine hairs over a stalk and seed.
- **Bare clocks**: the clock material (`EndlessGrass.clock_material()`, the
  catalog material with `flower_cycle` folded on) reads a ring of 96 blown
  roots (`clock_blown`, matched on the instance's root xz within 5 cm). A
  blown clock loses its seeds over 0.4 s and stays a bare stem for 40 s,
  regrowing over 6 s. No MultiMesh instance is written.

## Flags

- `--dandelions=0` (or `--no-dandelions`): no dandelions or clocks, the
  strays as before.
- `--dandelion-share=S` (weed share, default 0.3), `--dandelion-clocks=C`
  (clocks' share, default 0.4).
- `--clock-seeds=0` / `--no-clock-seeds`: clocks stand but do not burst.

## Native

`ZenScapeGrass.version()` is 8 (was 7); `endless_grass.gd` `NATIVE_VERSION`
8. Below 8 the land warns and grows no dandelions. Rebuilt on Windows:
`native/terrain_kernels/bin/` debug and release DLLs (git-ignored; copy them
to main's bin when merging). Mac kernels are not built.

## Proof

- Smoke, 0 errors: `--world=nahanni` and the default world.
- Parity (scratch/weed_parity.gd): 100,000 points, GDScript vs C++ weed
  within 1.5e-8, 0 kind mismatches.
- Seed burst through the play loop (scratch/burst_run.gd, medium weight,
  16:30, height held by stick): a low pass (median 2.3-3.2 m over the
  ground) blew 40-114 clocks; a pass at about 30 m blew none. Stills from a
  camera beside the line show the seeds rising as small white parasols and
  drifting off; a close still sequence (scratch/clock_close.gd, the blow
  called at one clock) shows the head thinning, then a bare stem 5 s on.
- On/off views (scratch/dl_views.gd, 16:30) at a weedy meadow
  (268.97, 2561.17) and a tree-edge meadow (22.8, 2522.1), skimmed at 3.5 m
  and 5 m, from 12 m and from 70 m. Skimmed, some daisies and buttercups
  become clocks and flat yellow discs; from 12 m and 70 m the change is
  slight.

## Cost

Held views at the weedy meadow, harness preset (1440x898, 3D scale 0.75),
two on/off pairs, GPU ms:

| view | on | off | on | off |
|---|---|---|---|---|
| skim 3.5 m | 10.05 | 10.10 | 9.92 | 9.87 |
| skim 5 m | 10.58 | 10.48 | 10.36 | 10.36 |
| 12 m | 10.45 | 10.38 | 10.26 | 10.24 |

After the underside fix, one more pair (on / off): skim 3.5 m 9.88 / 9.88,
skim 5 m 10.33 / 10.43.

Differences are 0.1 ms or less, inside the run-to-run noise. Flower counts
are unchanged by construction; the clock mesh is 348 verts (the dandelion
306) against the buttercup's 264 and lupine's 422. Seeds while blowing
were not timed (one MultiMesh of 480 quads).

## Tests

No committed tests added; full suite not run. By grep no test reads the
grass kinds, the native grass version or the flower meshes.
`test_ground_look.gd` already failed before this round.

## Unverified

- The GDScript fallback grower (no native kernels) grows no dandelions and
  has no per-kind lift.
- In the regions band, dithered cell groups may list clocks that were
  dropped from drawing; a blow there would spend seeds on an unseen clock.
- No hand-flown frame log; cost is from held views only.
- The look at 12 m and 70 m differs little from before (dandelions take
  strays' places, they do not add flowers).
