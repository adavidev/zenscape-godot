# Erupting ruins, round 1: the gate

Loop slug: `erupt`. Trail prefix `ITER(erupt):`. Model: Opus. Cap: the
skill's default. This round is one lane, no trunk.

## What the user plays

With `--eruptions` on the launch line, flying low over open ground on
`--world=nahanni`, a ruin gate now and then erupts from the ground ahead:
the ground shakes, dirt puffs up, and the stones rise in a staggered order
until an arch stands on the plane's line, ready to fly through. Once the
plane is well past and the gate is out of view, it sinks back and is gone.
Without the flag nothing changes.

This round is for judging the eruption moment by flying it. Only one recipe
exists: the gate. More recipes (colonnade, henge ring, nave) come in later
rounds if this one feels good.

## Done looks like

1. **The flag.** `--eruptions`, read through `scripts/launch_args.gd`
   `user_args()` the way `--loops` is (`scripts/sky_plane.gd:282`). Off by
   default. The feature lives in its own new file(s) under
   `scripts/endless/`, hooked into `studies/endless_flight.gd` with a few
   additive lines.
2. **Where a gate grows.** Sites are seeded by location: the land is cut
   into cells (start near 1.2 km, a named constant), each cell hashes with
   the world seed to at most one site and one gate variant, so the same
   spot always grows the same gate. A site is refused where the ground is
   steep, under water, inside trees too dense to clear, or near a placed
   site (`scripts/endless/placed_sites.gd`,
   `scripts/endless/world/nahanni/placed.gd`). Height comes from
   `game.field.height(x, z)` (`scripts/endless/land_field.gd:1337`).
3. **The gate recipe.** Built from the baked kits that already exist
   (`scripts/temple_kit.gd` `piece(id)`, `scripts/isle_kit.gd`
   `piece(id)`), not the code kit: an arch or a lintel on columns, with
   seeded variation (one or two arches, a broken column, a fallen block
   beside it, small scale and yaw changes). The opening is wide and tall
   enough to hand-fly at full speed with margin, not one exact line: at
   least the 12.8 m arch scale the colosseum uses, bigger if stills say so.
   The gate's axis is the site's seeded yaw nudged toward the plane's
   heading when it wakes, so the opening faces the approach.
4. **The eruption.** It starts when the plane is low, heading roughly at
   the site, and far enough out that at the current speed the rise finishes
   at least two seconds before arrival (work the distance out from speed;
   never start one that can't finish in time). Sequence: a short ground
   tremble and first dust, then pieces rising one after another from below
   the ground with dust at each base (`scripts/breaks/body_dust.gd`
   `BodyDust.puff`), a little overshoot and settle, clods or grit thrown
   (the burrower's `scripts/burrower/grit_mesh.gd` may serve). About 3 to
   4 s in all. A small camera shake that fades with distance is welcome if
   there is a clean place to add it; skip it if not.
5. **Collision.** The stones collide from the moment they are above
   ground, moving with the mesh, and the standing gate collides like any
   placed kit piece. Flying through the opening scores the existing
   "thread" move with no new scoring code (it comes from clearance rays,
   `scripts/endless/near_miss.gd:497`); check that it does.
6. **Leaving.** When the plane is far past and the gate is off screen it
   sinks or is freed. A handful of gates alive at most. No hitch when one
   builds: load kit pieces ahead of need, and measure the build frame.
7. **Ghost lines and rivals.** A ghost line may have been flown through a
   gate. This round only has to not break them: say in the handoff what a
   replayed line sees, and leave making it exact for later.

## Spec change 1 (user flew the standing gates: "too rare", "too simple")

This overrides the lines above where they differ.

**More of them.** Flying low and fast across open ground, a ruin should
wake ahead about every 10 to 15 seconds, not once in a few minutes. Shrink
the cell (start near 400 m; work it out from the plane's cruise speed),
raise the share of cells that hold a site, and try more spots per cell.
Sites keep a minimum spacing so two ruins never overlap, and the alive cap
rises to match (measure the build frame; pool or stagger the builds so
waking one never hitches). Report sites per square km on Nahanni's open
ground before and after.

**Bigger, composed ruins.** A lone arch is the smallest ruin, not the
typical one. A ruin is a composed set piece of many kit pieces, longer than
it is wide, readable from above, with more than one thing to do in it.
Recipes, each in its own file under `scripts/endless/eruptions/` behind one
small shared interface (a recipe returns its pieces: kit id, local
transform, rise order, and its fly-through openings with their sizes):

- `gate`: what exists, kept as the rare small one.
- `colonnade`: a run of 60 to 120 m, two rows of columns with lintels on
  some bays, some columns broken or fallen; fly down the aisle or slalom
  the columns.
- `aqueduct`: a line of 4 to 8 arches, 80 to 160 m, some bays collapsed;
  thread any arch or run alongside.
- `ring`: a henge-like ring of uprights with lintels, 40 to 60 m across,
  open enough to cross through the middle on more than one line.
- `nave`: a roofless hall fragment in the manner of Nahanni's cathedral
  (find how that one is composed and reuse its pieces): two walls or
  arcades and an end arch, flown down its length.

Seeded variation in every recipe: length, which bays are broken, scale,
fallen blocks beside it. The site hash picks the recipe, weighted toward
the larger ones. A site's slope test uses its recipe's footprint; long
recipes lay their axis along the contour, and pieces step their bases with
the ground so nothing floats or buries.

**Rise order.** A long ruin erupts as a wave along its length, starting at
the end nearest the plane, so it unrolls ahead of the flight.

**How it is built.** Recipes are lanes: once the rise and the shared
interface are committed on the loop branch, each new recipe (colonnade,
aqueduct, ring, nave) is one agent in its own worktree branched from the
loop branch, `lane/erupt-<recipe>`, one new file each plus one added line
in the recipe table, ending its commit with Notes for merge. The trunk
after the merge: density, leaving, the proof flight, the handoff.

## Proof

- `python tools/smoke.py studies/endless_flight.tscn -- --no-title --world=nahanni --eruptions` passes, and the same without `--eruptions`.
- A throwaway drive through the real play loop (`tools/drive.py`,
  `scratch/`): fly low toward a site, see it wake, rise in time, collide,
  score a thread through the opening, and sink behind. Medium weight.
- Rendered stills or a short capture of one eruption from the chase
  camera: before, mid-rise, standing, flying through. Look at them and fix
  what reads wrong (pieces popping in, dust too thin or blobby, gate too
  small, floating or buried bases on a slope).
- Hand-flyable: the drive passes through with the line wobbled a few
  metres either side, not on one exact line.
- No committed tests (prototype round). List any existing test this
  breaks.

## Handoff

`docs/design/endless-flight/handoff-erupting-ruins.md`: what's built, the
launch command, the knobs (cell size, trigger distance, rise time), what
is stood in, what a ghost line sees, any tool the harness lacked.

## Notes for the builder

- Fresh worktree: the kernels are already copied in. If the import looks
  incomplete, run `python tools/godot.py` import per tools/README.md.
- Archive: an older build raised a hall out of the cloud sea in chunks,
  easing to a stop and settling, with a burst puff as each chunk broke
  through (`git show archive/before-the-cut:scripts/hall_rise.gd`, timing
  in `scripts/hall_rise_plan.gd:60`). The files are gone from the working
  tree. Borrow its staggering and easing only if it saves time.
- Don't write pitch or taste language into code or docs.

## Spec change 2 (user flew round 1: "good start", two asks)

This overrides the sections above where they differ.

**1. The Nahanni valley's stone.** Every erupting ruin is built from the
same baked kit as the ruins placed in the Nahanni valley (the isle kit:
`scripts/isle_kit.gd`, pieces such as `cath_bay_*`, `gwall_*`,
`cath_tower_*`, as used by `scripts/endless/kinds/gorge_ruin.gd` and
`isle_ruin.gd` for `scripts/endless/world/nahanni/placed.gd`), with its
darker colour and its overgrowth, drawn through the same materials and
any overgrowth pass those placed ruins get, so an erupted ruin beside a
placed one reads as the same stone. The pale temple-kit recipes leave the
default table (keep the files; `--erupt-recipe=NAME` may still force
them). The shared code gains isle-kit pieces: a `kit` key on a piece,
collision from the isle kit's hulls, moving with the piece like the rest.

**2. More interesting layouts.** Rows and rings of like pieces are out as
the typical ruin. A ruin is a composed place in the manner of Nahanni's
cathedral and gorge ruins: several different parts set against each other
(a tower beside a broken nave, a wall with window arches running off to a
gatehouse, a court with one corner standing, a bridge span between two
stubs), uneven heights, an asymmetric plan, and more than one line
through it at different heights and difficulties (an easy wide pass, a
tighter window or arch, something to bank round). Start from how the
placed Nahanni ruins are composed and vary them; do not start from a
grid. Each recipe has several seeded plans that differ in shape, not only
in length and which bays are broken.

**How it is built.** Trunk first: isle-kit support in
`scripts/endless/eruptions.gd`, plus one recipe on it (`cathedral`, a
seeded variation of the Nahanni cathedral) as the example, seen rendered
beside a placed Nahanni ruin. Then lanes, one new isle-kit recipe each in
its own file, in parallel. Then a look pass on the mix and a proof
flight. The wake rate target stays 4 to 6 a minute.
