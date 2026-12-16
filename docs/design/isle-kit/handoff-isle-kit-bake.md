# Handoff: the isle's ruin kit, baked (loop `isle-bake`, done 2026-12-05)

Spec: `spec-isle-kit-bake.md`. Trail: `git log --grep='^ITER(isle-bake)'`.
Branch `claude/world-population-landscaping-f15886`, last task commit
82e421ea. Not merged into main, not pushed. Numbers in full:
`docs/design/endless-flight/handoff-nahanni-ruins.md` (top sections).

## What's built

- **The pipeline.** `python tools/isle_kit.py <piece> --variant a --seed 11`
  exports a code-kit piece from Godot, bakes it in Blender (low-triangle
  stone with colour and normal maps at 1024 px, ivy as cut-out strand
  cards) and saves near and far models with collision hulls under
  `assets/models/isle_kit/`. Loader: `scripts/isle_kit.gd`.
- **The pieces.** Aqueduct span, two-tier, broken, head (three variants
  each, plus right-pier-only `_r` versions for runs), stump, stump piers,
  pier extensions for sloping ground; gothic arch (three), lancet wall,
  buttress, pier, fallen pier.
- **Nahanni's ruins use the baked kit** (`scripts/endless/kinds/isle_ruin.gd`).
  The code kit is behind `--isle-kit=code`.
- **Longer aqueducts.** Viaduct 13 to 29 spans (231 m to 515 m), lake 16 to
  42 spans (284 m to 746 m, out across the water with a two-tier stretch).
  Old lengths: `--isle-long=0`.

## Numbers

| | Code kit | Baked, old length | Baked, long |
|---|---|---|---|
| Viaduct triangles near | 476,602 | 66,955 | 140,813 |
| Lake triangles near | 417,042 | 79,848 | 214,141 |
| Viaduct build | 6.3 s | 0.4 s | 0.6 s |
| Lake build | 5.3 s | 0.16 to 0.4 s | 0.7 s |

GPU against `--ruins=0`, rendered, settled, two runs each: viaduct old
length +0.44 to +0.47 ms; viaduct long +0.69 ms mean (pairings from +0.36
to +1.01, noisy); lake long +0.37 ms mean. The spec's budget is 0.5 ms.

Flights on the long layout (headless, medium, offsets and wobble, with and
without Boost): viaduct 96 runs, lake 120 runs, 0 crashes, closest passes
2.47 m and 2.65 m. Wedge, unchanged since task 4: clean, closest 2.17 m.

## Where to play it

From this worktree: `python tools/play.py -- --world=nahanni --weight=medium`.
Compare with `--isle-long=0`, `--isle-kit=code`, `--ruins=temple`,
`--ruins=0`. Stills: `captures/isle_kit/long_vlong_*.png` (viaduct),
`long_llong_*.png` (lake), `switch_isle_*_sheet_*.png`,
`variants_sheet_1630.png`, `gothic_sheet_*.png`.

## What's open

- **The long layouts pass the spec's triangle and frame numbers.** The
  budgets were written for the old lengths (viaduct under 80,000, +0.5 ms).
  The user decides whether the length is worth it, or trims.
- **Steady frame time: the bake is not proved cheaper than the code kit.**
  Task 4's "+2.5 ms for the code kit" was a timing error (land still
  streaming in one run and not the other). Settled, the code kit measured
  about the same as the baked kit in one run. The bake's proven wins are
  triangles and build time.
- **One frame of 22 to 23 ms** near (-60, 261, 2705) in most baked runs,
  about where pieces swap from far to near models at 220 m. Cause guessed
  (first draw of the near pieces), not proved.
- **The viaduct from the air** reads as dark groups of arches with gaps in a
  wide valley, and its stone is near black at 16:30; the lake run reads
  better, and both read better at 07:00. Not flown by the user yet.
- The stump's top ivy tufts are near black at 16:30. Near/far swap changes
  about 2% of ivy pixels; may flicker faintly in motion.
- No flight line runs along the length of a run.
- `scratch/isle_ruin/build_all.gd` and `survey2.gd` use `LandField.new(1)`,
  which is not Nahanni's land; use `survey3.gd`.
- The ghost-line samples were recorded before these ruins existed; the hard
  sample may cross stonework. Unchecked.
- The rest of `RuinKit.PIECES` is not baked (only if the user asks). The
  megaliths and the wilderness map still use the code kit.
- Main has the loop only up to the first pieces (merge c0477c6e, local).
  The Mac needs its own v10 kernel build.
