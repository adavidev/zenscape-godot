# Handoff: tree polish (loop `tree-polish`, 2026-12-08)

Spec: `spec-tree-polish.md`. Branch `claude/visual-quality-changes-ee1b69`,
not merged to main, not yet flown by the user.

## What's built

| Ask | Change | Old behaviour |
|---|---|---|
| Close trees noisy | The per-tree colour hash got a different foot position at every pixel, so each pixel rolled its own tone, each frame. The foot is now snapped to a 1/64 m grid in `reference_surface.gdshader` (no new varying: the shader is at Metal's limit). Per-tree colours are re-rolled. `endless_tree_far.gdshader`'s foot is flat. | `--tree-calm=0` |
| Pop-in | The pop was a look change at 200 m, not a distance: far crowns (80-200 m) are thin boughs that go sub-pixel and read pale beside the dark sprites past 200 m. Each far crown now has a shaded core inside it and darkens from 80 to 200 m (`spruce_value_ramp`). Trunk batches were culled from their 256 m block's centre, so near-edge trunks appeared at about 110 m; the range now adds the block's half diagonal. Distances unchanged (80 / 200 / 1440 m). | `--tree-reach=old` |
| Woods flyable | Dense woods 1.5x further apart on both maps (`WOODS_GAP` in `tree_plan.gd`, mirrored in `native/terrain_kernels/tree_cell.h`; a world can set `woods_gap` in its flora). Edges, groves, copses, lone trees unchanged. Far tier count follows. | `--woods-gap=old`, or a factor |

Native trees are version 2: the kernels must be rebuilt
(`docs/desktop-builds.md`) on each machine, else trees fall back to the
GDScript plan (correct, slower). Built on the Windows PC in this worktree;
not yet copied to the main checkout; the Mac needs its own build.

## Checks run

- Smoke, `studies/endless_flight.tscn`, no flags and `--world=nahanni`, on
  the merged branch with the native kernels: both pass.
- Noise: rendered A/B crops and sliding frames, both maps. GPU 8.2-8.5 ms
  new against 8.5-8.6 old at the test spot.
- Reach: low pass 720,1500 to 720,0 at 75 m/s in a 1440x898 window, GPU
  median 7.48 new / 7.53 old (default), 5.2-5.3 / 5.2-5.4 (Nahanni, a line
  with few trees).
- Thin: trees knocked per km, steered low passes, medium weight: default
  16.8 to 11.3 (Boost 17.0 to 10.5), Nahanni 22.2 to 5.6. Native places the
  same trees as GDScript on three blocks. CPU frame time unchanged.

## Open

- The 1440 m edge where trees begin, and block arrival at top speed, are
  untouched. Not checked against Nahanni's valley walls.
- At 200 m the far crowns are still a little lighter than the sprites.
- Temporary tuning knobs to remove once the look is settled:
  `--reach-value`, `--reach-far`, `--reach-core`.
- GPU cost of the far crown core was not measured on a wooded Nahanni line
  or at 2560x1440.
- From-far view of the thinned woods checked at one spot on the default
  world only.
- Measuring drivers that freeze the study exit with 3221225477 after
  printing; flights and smokes exit 0. Not chased.
- No committed tests (prototype round). None known broken; the suite was
  not run.
