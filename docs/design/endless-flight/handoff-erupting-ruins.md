# Handoff: erupting ruins, round 1

Spec: `spec-erupting-ruins.md`. Trail: `git log --grep='^ITER(erupt)'`.
Branch `claude/procedural-ruins-flying-a220db`. Prototype round: no
committed tests.

## Play it

```
python tools/play.py -- --world=nahanni --eruptions
```

Fly low (under about 70 m over the ground) across open ground. One kind
only: add `--erupt-recipe=gate|colonnade|aqueduct|ring|nave`. Without
`--eruptions` nothing changes.

## What's built

- `scripts/endless/eruptions.gd`: sites, building, the wake, the rise, the
  sink. Hooked into `studies/endless_flight.gd` with a few lines.
- `scripts/endless/eruptions/recipes.gd`: the recipe interface (in its
  header) and the `RECIPES` table (name, script, weight).
- One file per recipe beside it: `gate.gd`, `colonnade.gd`, `aqueduct.gd`,
  `ring.gd`, `nave.gd`. All from the temple kit.

How it runs:

- **Sites** are seeded by location: 260 m cells hashed with the world
  seed, 95% hold a site, 12 spots tried; a cell whose recipe fits no spot
  draws one more recipe. Refused: wet, too steep for the recipe's
  footprint, near a placed site. A site stays inside its own cell, so
  ruins never overlap.
- **Building** happens asleep (hidden, no collision) in a corridor ahead
  of the plane, a few pieces a frame.
- **The wake**: the plane is flying, low, and its line crosses the ruin's
  footprint grown by 90 m; each piece must settle 2 to 3.5 s before the
  plane reaches it; at least 8 s between wakes. Short ruins, the ring and
  the nave turn onto the flown line; colonnades and aqueducts lie along
  the contour and flip end for end.
- **The rise**: camera tremble, dust over the footprint, pieces rising in
  the recipe's order (a wave from the near end), overshoot and settle,
  dust and clods as each breaks ground; collision follows each piece.
  Trees in the footprint are knocked at the wake.
- **Grounding**: each piece stands on its own ground; pieces resting on
  others (lintels, arches) share a base with their supports.
- **Leaving**: out of view and 250 m behind, the ruin sinks (rise in
  reverse, quicker) and is freed; its cell can wake again later.

## Knobs (constants at the top of `eruptions.gd`)

Cell size, site share and tries; the corridor (900 m ahead, 220 m either
side); trigger lane (90 m); the wake gap (8 s); rise time per piece
(1.4 s), overshoot; sink distance (250 m behind); recipe weights in
`recipes.gd` (gate 0.6, colonnade 2, aqueduct 3.5, ring 2, nave 3).

## Checked

- Smoke on Nahanni: with `--eruptions`, with `--erupt-recipe=ring`, and
  without the flag, all PASS on the final merge.
- Proof flight, 260 s, stick input, boost held, default mix: 14 wakes
  (3.2 a minute; most gaps 8 to 13 s, three of 26 to 46 s); 11 of 13
  openings flown through, closest stone 3.8 to 11.5 m; one crash on a
  ring column of the old ring.
- Sinking: 24 of 24 ruins sank and were freed out of view.
- Per-recipe through-flights at 0 and ±3 m: nave, colonnade (heading set,
  not stick), aqueduct, and the rebuilt ring (stick input, 0 and ±3 m,
  no crash, closest stone 8.9 m).
- Headless frame times on the proof flight: median 5.6 ms, p99 13.2 ms,
  worst ruin work in a frame 8.4 ms.

## Open

- **Rate**: 3.2 wakes a minute against the spec's 4 to 6. The long gaps
  are where the path leaves open ground or a ruin misses its window.
- **Scoring**: a thread scores only with stone overhead (arches, lintel
  bays, nave ribs). The colonnade aisle never scores: the side-pass rule
  in `scripts/endless/near_miss.gd` needs stone within about 3.4 m of
  each wingtip. No scoring code was added.
- **Looks not judged by the user yet**: the nave reads as a block of dark
  wall slabs; the aqueduct was only shot at wake distance.
- **Aqueduct slant** is off (`slant_share` 0): the shared code's collision
  boxes fatten the piers on a slanted line.
- **Cathedral pieces**: Nahanni's cathedral uses the isle kit; the
  eruptions load only the temple kit, so the nave copies its layout.
- **Not measured**: the bigger dust's frame cost in a rendered window.
  Fly with `--frame-log` if it hitches.
- **Not checked**: turning back onto a sinking ruin.
- **Ghost lines and rivals**: sites are seeded, so the same ruin grows at
  the same place, but which sites wake depends on the flight (the 8 s
  gap, the trigger lane). A replayed line can pass through a spot where
  its ruin did not wake, or meet one that was asleep when recorded.
- **Driver exit**: drivers that reopen the scene with `--eruptions` exit
  3221225477 at quit, after their checks print. Cause not found.
- One unattributed 534 ms frame in a 40 s headless trial with no ruins
  built; none in three logged 260 s runs.

## Tests this breaks

None known; the feature is behind its flag. The suite was not run.

## Tools the harness lacked

A way for a driver to read what a crash hit (`what` is kept nowhere a
driver can reach). Throwaway drivers are in `scratch/` (git-ignored):
`erupt_proof.gd`, `erupt_fly.gd`, `erupt_look.gd`, `ring_look.gd`.

## Round 2 (spec change 2): Nahanni's stone, composed ruins

Play: `python tools/play.py -- --world=nahanni --eruptions`. Force one ruin
with `--erupt-recipe=cathedral|viaduct|court|gatehouse` (the round 1 temple
recipes `gate|colonnade|aqueduct|ring|nave` are out of the default table and
still forcible).

Built:
- Isle-kit pieces in the eruptions (`kit: &"isle"`), drawn by `IsleKit.piece`
  as the placed Nahanni ruins are; collision from each piece's hulls as boxes
  (`scripts/endless/eruptions/isle_boxes.gd`).
- Four recipes, each with several seeded plans: `cathedral` (3-6 bays, tower
  at any corner or fallen, transept stub or aisle wall), `viaduct` (two-tier
  and single spans across the approach, a fallen gap, tower or gatehouse at
  one end, an arm along z), `court` (55-71 m, corner tower, stepped wall,
  arch or breach each end, arcade bay, toppled wall), `gatehouse` (45 m
  portal, stepped curtain turning off one side, lancet or tower stub or
  toppled walls on the other, sometimes an inner gate).
- Shared code: groups stand on their slope with uphill burial capped; sites
  refuse water over the whole circle a ruin can turn through and slopes per
  group at two yaws; a ruin wakes only to a heading it can stand at, and may
  wake up to 25 degrees off or flipped; a heading whose opening hides under a
  bank is refused; 32 tries per cell; the 8 s gap between wakes holds only
  for ruins under 200 m apart (3 s otherwise); trees are knocked along each
  flown line; one dust plume and clod are made at load.

Checks seen: smoke with and without `--eruptions` PASS. Headless stick
flights with no crash: cathedral nave 0/+-3 m, court wide line 0/+-3 m,
viaduct wide arch 0/+-3 m and the fallen gap (from the side away from the
Great Ring), viaduct upper tier, gatehouse gate 0/+-3 m, window, lancet
0/+-1.5 m. 240 s headless proof flight: 3.3-4.3 wakes/min over three runs,
frame median 5.1 ms, p99 12.8 ms, worst ruin work 4.7 ms. Rendered first
wake 0.75 ms of ruin work, worst rise frame 0.96 ms.

Open:
- One proof-flight crash into a court's gothic arch head after a late 16
  degree turn, cause not proved (`scratch/erupt_proof.gd --secs=240
  --ruin_floor=1` logs it; `BANK_CLEAR`/`BANK_DIVE` are the knobs).
- A viaduct site's natural approach runs through the placed Great Ring.
- Burial is about 3.4-4 m at the median (target 2.5 m): single wall pieces
  14-20 m long have no plinth. Tower bases and the court's low arcade were
  seen at 4.4-5.1 m.
- Not seen rendered: the stepped cathedral and court walls, the narrower
  cathedral front tier, the court's 0.8 m slot by the tower, gatehouse plans
  with toppled walls or an angled curtain. From above the gatehouse still
  reads as a long thin wall.
- The viaduct's upper tier (7 m slot, 30 m up) was flown by autopilot only.
- Headless drivers that reopen the scene with `--eruptions` exit with code
  3221225477 at quit, after their checks print.
