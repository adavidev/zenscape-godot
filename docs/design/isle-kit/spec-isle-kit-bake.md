# Spec: the isle's ruin kit, baked (loop `isle-bake`)

## Why

Nahanni's ruins (kind `isle_ruin`, `scripts/endless/kinds/isle_ruin.gd`, rows
in `scripts/endless/world/nahanni/placed.gd`) are built from the code ruin
kit that the archived aqueduct isle used: `scripts/ruin_kit.gd` and
`scripts/ruin_kit_aqueduct.gd`, with the kit's own ivy. The user wants that
exact look. It costs too much as built:

- About 477,000 triangles for the 13-bay viaduct near, 417,000 for the lake
  aqueduct, about 150,000 each in the coarse build past 220 m. Ivy is 75 to
  80 percent of it; the stone is the smaller share.
- About +2.4 ms GPU under the viaduct against ruins off (the temple kit cost
  +0.15 ms).
- Builds of 6.4 s and 5.0 s on a worker thread per aqueduct.
- One `AQ.span(1, 0.5)` is 32,419 triangles (11,919 coarse); `AQ.run` of ten
  is 344,037.

Round notes: `docs/design/endless-flight/handoff-nahanni-ruins.md`.

## What done looks like

The same ruins, looking the same from a plane, loaded as model files: the
kit exported from Godot, taken through Blender for a low-triangle version
with the stone's detail baked into textures, ivy made cheap, saved under
`assets/models/isle_kit/` with collision beside each piece, and loaded the
way the temple kit is (`scripts/temple_kit.gd`, `assets/models/temple_kit/`,
`art/blender/temple_kit/`, `tools/blender.py`). The code kit stays in the
tree and stays what the megaliths and the wilderness map use.

The user judges by stills and by flying. They said of the first, clean
temple-kit version that it looked "totally different" from the isle, so the
bar is: rough dark cracked blockwork, ragged broken tops, pointed arches,
thick ivy. A bake that smooths the silhouette or thins the ivy fails.

## Rules for every task

- Silhouette stays real geometry: ragged tops, broken ends, pier and arch
  shapes, anything that shows against the sky. Cracks, chips and joints
  between blocks on a face become a normal map and a shading (occlusion) map.
- Ivy stays its own separate piece hung on the stone, never flattened into
  the stone texture. Make it cheap with cut-out leaf cards (alpha scissor,
  opaque pass, no blended transparency); look at `art/blender/ivy_cards/`
  before making anything new. It must keep the isle's density.
- Keep the kit's stone material and its tone as `isle_ruin` uses them now
  (its own copy with more sky fill and a warm tint); the bake supplies
  geometry and maps, not a new look.
- Each piece gets a near model and a far model (as the temple kit's `_mid`),
  and a collision file made from the code kit's existing hulls.
- The code kit varies every piece by seed and weathering. Bake a few fixed
  variants per piece (three unless a piece is rare) so runs do not repeat.
- Pipeline as tools, not hand work: a Godot export script, a Blender script
  run through `python tools/blender.py run ...`, one command to rebuild a
  piece. Read `tools/README.md` first; this PC's Blender is the Store build.
- Every task proves itself with a side-by-side: the code-built piece and the
  baked piece under the same light (about 07:00 and 16:30), close (a few
  metres off, as a skim), mid, and from the air, plus triangle counts for
  each. Look at the stills yourself and iterate before committing.
- Smoke check: `python tools/smoke.py studies/endless_flight.tscn -- --world=nahanni`
  and any comparison scene the task adds.
- Do not touch the land maths, `native/terrain_kernels/`, the gorge
  (`scripts/endless/world/nahanni/gorge.gd`) or the ghost lines.

## Budgets

- One aqueduct span with its ivy: at most about 5,000 triangles near and
  1,200 far. If the look cannot hold at that, say what it holds at.
- The viaduct as placed today: under 80,000 triangles near.
- Frame cost under the viaduct against `--ruins=0`: under 0.5 ms GPU,
  measured rendered, twice each.

## The trunk (in order)

1. **Pipeline and one span.** Export `AQ.span`, bake it, load it, and build a
   comparison scene or yard with the code span and the baked span side by
   side, stone and ivy. Report the triangle split (stone against ivy) for
   both. **The loop pauses here for the user's verdict**; iteration 1 stops
   after this task whatever else remains.
1b. **The ivy, before any other piece** (user's verdict on task 1: the stone
   is accepted as it is; "fix ivy first"). Close up, the baked ivy reads as
   large stamped clumps of the same leaf cluster, where the code ivy is fine
   hanging strands; at 300 m the far ivy turns into blobs. Fix it on
   `aqueduct_span_a`: add strand-shaped cards for the hanging vines (a new
   cell or cells from `art/blender/ivy_cards/ivy_cards_build.py`; the atlas
   has leaf clusters only), smaller and more varied cards on walls and tops,
   and move budget from stone to ivy if it helps (about half and half of the
   5,000 is fine; the stone must still read as it does now). Fix the far
   ivy's blobs. Ivy shadows: match the code ivy (no cast shadow) unless a
   still shows the stone looks wrong without it; say which. Also try the
   stone maps at 1024 px and keep them if the close stills hold. Reshoot both
   sheets at 07:00 and 16:30, with an extra close pair on the hanging ivy.
   **The loop pauses again here for the user's look**, since every later
   piece reuses this ivy.
   User's verdict on 1b: go on. One tweak rides with task 2, done first on
   `aqueduct_span_a` and shown in a close pair: the baked ivy is brighter
   and yellower than the code ivy and its leaves hide the stems; darken and
   cool the green to match the code ivy at 07:00 and 16:30, and thin the
   leaves so more of the vine stems show. No further ivy-only steps; the
   loop no longer pauses, and runs task by task to the end.
   Ivy lighting, to fix once for every piece in the next task that touches
   ivy: free-hanging baked curtains in full sun read brighter and yellower
   than the code ivy, with bigger leaf clumps (see the two-tier sheet at
   16:30, under the lower arch); tone down the cards' brightest highlights
   so sunlit curtains match the code ivy without pushing shaded leaves
   darker. The stump's top tufts are the opposite, near black at 16:30;
   bring them up to the code's green.
2. **The aqueduct family**: two-tier, broken (both ends), stump, head and
   pillar, with variants. Pier bases that reach sloping ground: the code kit
   grows each pier down to the land (`ground` callable); give the baked kit
   pier-extension pieces or another answer and say which.
3. **The gothic pieces the wedge uses**: arch, lancet wall, buttress, pier,
   fallen pier. Then the rest of `RuinKit.PIECES` only if the user asks.
4. **Switch `isle_ruin` over**: the baked kit by default, the code kit behind
   a flag for the A/B, collision from the baked kit's files, the three
   flight lines re-flown with offsets and wobble on medium weight with and
   without Boost, the frame-time A/B, the build time per site.
4b. **Shadow cost, before any lengthening** (added by the loop's runner
   while the user was away; task 4 measured the baked kit at +1.02 / +1.31
   ms GPU under the viaduct against `--ruins=0`, over the 0.5 ms budget;
   the code kit is +2.54). The visible pass adds only 14 draw calls and
   0.13 M triangles; the shadow passes go from 155 to 296 draw calls and
   0.39 M to 1.18 M triangles. First prove where the shadow triangles come
   from (ivy cards, near stone, far models, every cascade), by turning
   casters off one group at a time in a rendered run. Then cut it: ivy
   casts nothing (the rule in 1b), and the stone casts from its far model
   or a cheaper shadow-only mesh, in as few cascades as hold the look. The
   stone must still throw its shadow on the land and on itself; show a
   before and after pair at 07:00 and 16:30 under the viaduct and from the
   air. Measure again, twice each, against `--ruins=0`. If 0.5 ms cannot
   be met without the ruins losing their shadows, stop at the best state
   that keeps them, and report the number; the user decides the trade.
   Also say what the one frame over 20 ms near (-59, 261, 2704) is, if it
   can be found cheaply (it comes about 60 frames after the site builds).
5. **Spend the saving**: lengthen the viaduct and the lake aqueduct toward
   what the valley wants (the user found them short), inside the budgets.

Tasks run in order in this worktree, one per iteration (no lanes: a fresh
lane worktree would lack this branch's rebuilt native kernels).

## The cap

The skill's default.
