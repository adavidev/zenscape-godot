# Spec: loops (the vertical)

Loop slug: `loops`. Trail prefix: `ITER(loops):`. Cap: the skill's default.
Model: Opus (flight model, input, feel). One lane; no trunk.

The plane's pitch is clamped (`PITCH_LIMIT` in `scripts/sky_plane.gd`,
about 74° down and 69° up), so nothing vertical can be flown. This round
opens the vertical behind a launch flag and scores it into the chain. It is
a prototype the user judges by flying it.

## What the user plays

Launched with `--loops` (off by default; without the flag flight is
unchanged, byte for byte in behaviour):

1. **Loop.** Hold the stick back (W/S or stick Y, the pitch input that
   exists) with enough speed and the nose keeps coming through vertical,
   over the top inverted, down the back and out level on the original
   heading. No new button.
2. **Immelmann.** Let go of the pull near the top of the loop (inverted,
   roughly level) and the plane rolls itself upright, now flying the
   opposite heading, higher than it started.
3. **Speed gate.** Without enough speed (below a threshold that boosting or
   a dive exit clears and a plain cruise climb does not), holding back
   behaves as it does today: the nose stops at the present limit. A hard
   climb must not turn into a loop the player didn't ask for.
4. **Energy.** Going up costs speed and coming down gives it back, so the
   top is slow and floaty and the exit is fast. If the plane runs out of
   speed before the top it must fall out cleanly (nose drops, upright
   again), never hang or snap.
5. **Camera.** The chase camera keeps the horizon upright through the
   loop: it does not follow the plane's roll over the top. It may pull back
   or lag so the plane arcs through the frame, and settles behind the plane
   on the exit (behind the new heading after an Immelmann) without a cut.
6. **Scoring.** Loop and Immelmann are held moves in
   `scripts/endless/line_moves.gd`: the chain can't bank while one is under
   way, and each pays on completion (loop about 400, Immelmann about 250;
   tune in the same place the other held moves are tuned). Each shows in
   the chain HUD the way the other held moves do, with a label; reuse an
   existing glyph if a new one is more than a few lines.
7. **The ceiling.** A loop that would cross the height ceiling is refused
   at the start (the nose stops at the present limit) rather than bent
   mid-way.

Everything else (bank, barrel roll, knife edge lean, boost, brake, landing,
surge) works as before, before and after a loop. The barrel roll may be
ignored while a loop is under way.

## Out of scope

Split-S, hammerhead, bonus for a loop around something, touch-and-go,
changes to other moves' points, new buttons, committed tests, the Mac.
Note in the handoff anything these will need.

## Constraints

- The user flies medium weight only: prove on medium, with and without
  Boost.
- Other scripts read the plane's pitch, bank and heading (camera,
  `line_moves.gd`, `near_miss.gd`, HUD, ghost lines recording and replay).
  Whatever representation carries the plane past vertical, those readers
  must keep getting sane values: grep every reader before changing a
  member's meaning. Ghost lines are on by default: a recorded flight with
  a loop in it must replay without the ghost snapping.
- Inverted scoring (`INVERTED`, any moment rolled past 120°) should count
  the top of a loop as inverted if that falls out naturally; don't force it.
- Per-frame cost: no new per-frame allocations or scans; this is a few
  floats of state.

## Proof

- Smoke: `python tools/smoke.py` on `studies/endless_flight.tscn`, with
  and without `--loops`.
- Through the real play loop and the real input path (a throwaway driver
  in `scratch/` on `tools/harness/drive.gd`, pressing the pitch input, not
  setting plane state): a boosted loop completes, exits within a few
  degrees of the entry heading, and scores once; a released pull at the top
  gives an Immelmann on the opposite heading and scores once; a slow pull
  does not loop; a loop without enough speed falls out upright; a loop
  under the ceiling is refused. Print height lost or gained and entry and
  exit speed for each. Without `--loops` a held pull ends where it does on
  main.
- Hand-flyable, not one exact line: the loop must complete with the pull
  held anywhere from about 80% to full, and with the bank input wobbled a
  little during it.
- Rendered: a short strip of stills through one loop and one Immelmann
  (`tools/shot.py` or a driven rendered run, one window, `-- --no-title`),
  looked at for the camera: horizon upright, plane in frame the whole way.

## Done

The user launches `.\run-endless-flight.cmd --loops`, dives or boosts,
holds back and flies a loop and an Immelmann that score into the chain.
The handoff (`handoff-loops.md` beside this file) says how to fly them,
the speed gate's number, what the camera does, what is stood in, and which
existing tests the change breaks, if any.
