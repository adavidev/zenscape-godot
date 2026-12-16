# Spec: set pieces from the baked isle kit (loop `isle-sets`)

## Why

The user flew the baked isle kit on Nahanni (`--world=nahanni`) and the new
west gorge and loved both. Their ask, in their words: extend the kit to
build "abandoned structures", "real set pieces", pieces composed together
"to create cool things to see as you're flying around them". The ridge
arches you fly through (`nahanni/isle_wedge`) "wasn't bad, but I feel like
they're just kind of thrown on there". In the gorge: ruins, "columns that
kind of like cross the sides of the canyon walls or like stretch from one
side to the other and diagonal, something that keeps you on your toes as
you're flying". "Maybe adding some of the flags from the peak on the
wilderness could be pretty cool."

Background: `spec-isle-kit-bake.md`, `handoff-isle-kit-bake.md` (the bake
pipeline, budgets, timing method), `docs/design/endless-flight/
handoff-nahanni-ruins.md`, `handoff-nahanni-gorge.md`.

## What done looks like

More baked pieces in `assets/models/isle_kit/`, and two composed sites on
Nahanni the user can fly: ruins threaded through the gorge, and the ridge
site rebuilt as one designed ruin. Each site reads as one abandoned
structure with a reason for its shape, has at least one flight line
through it that a hand can fly, and keeps the gorge's and ridge's existing
lines flyable. The user judges by stills and by flying.

## Rules for every task

- The look is the baked isle kit's: rough dark cracked blockwork, ragged
  broken tops, pointed arches, thick ivy. New pieces come from the code kit
  (`scripts/ruin_kit.gd`, `scripts/ruin_kit_aqueduct.gd`), existing or
  newly written there in the same style, and go through the same bake
  (`python tools/isle_kit.py <piece> ...`, `tools/isle_kit/export.gd`,
  `art/blender/isle_kit/isle_kit_bake.py`, loader `scripts/isle_kit.gd`),
  with near and far models, ivy cards and collision hulls. No temple kit.
- Budgets per piece follow the bake spec's scale: about 5,000 triangles
  near for a span-sized piece, 1,200 far; say the count for each piece.
- A site is composed, not scattered: decide what the structure was (a
  bridge line, a gatehouse, a cloister, a stair to a chapel), lay it out
  whole, then break it. Variety along a flight: a gap to thread, something
  to duck, something to bank round.
- Anything in a flight path is hand-flyable: gaps at least 14 m wide and
  10 m high where the line threads them at medium weight, with and without
  Boost, proved with offsets (±3 m) and wobble through the real play loop
  (drivers in `scratch/isle_ruin/`), not one exact autopilot line. A way
  round or over every obstacle; nothing forces a crash.
- Do not change the land maths, `native/terrain_kernels/`, `gorge.gd`'s
  shape or the ghost lines. Sites are rows in
  `scripts/endless/world/nahanni/placed.gd` built by
  `scripts/endless/kinds/isle_ruin.gd` (extend it, or add a kind beside it
  if a site needs free placement in 3D, such as a column wedged between
  walls at an angle).
- Each new site sits behind a flag so the user can A/B it (name it in the
  commit), on by default.
- Frame time: rendered, settled (`--settle=4000` in
  `scratch/isle_ruin/fly_t.gd`), twice each against the site off. Report
  triangles and build time per site.
- Smoke check: `python tools/smoke.py studies/endless_flight.tscn -- --world=nahanni`.
- Stills at 07:00 and 16:30: from the air, mid, and along the flight line.
  Look at them and iterate before committing.

## Lanes (in parallel, one agent each, own worktree)

- **Lane `pieces-bake`**: bake the code kit's pieces that are not baked
  yet and would serve a composed ruin: `wall`, `rose_gable`, `stairs`,
  `grand_stair`, `turret`, `vault`, `floor` (skip `tomb_chest`,
  `stone_circle`). Variants where the piece repeats in a site (wall: three;
  the rest: one or two). One sheet per piece, code beside baked.
- **Lane `pieces-span`**: new pieces for crossing a gap, written in the
  code kit's style and then baked: a long column or pier that can lie
  wedged between two walls level or on a diagonal (two or three lengths,
  about 25, 35 and 50 m, whole and snapped), a narrow bridge deck on one
  pointed arch (whole, and broken with a gap), a wall-foot or corbel block
  that seats a column's end against a cliff, and a hanging broken arch
  stub that juts from a wall. Each must look right at any roll and pitch
  (ivy hangs down in world space; say how you handle that for tilted
  placement, e.g. bake level and tilted variants or rotate only about the
  long axis).

Both lanes: keep code in new files where possible; edits to the shared
lists (`tools/isle_kit.py` piece choices, `tools/isle_kit/export.gd`
`build()` and lists, `scripts/isle_kit.gd`) small and additive; commit as
`ITER(isle-sets): lane <name>: <task>` with **Notes for merge**.

## The trunk (in order, after the lanes merge)

1. **The gorge.** Ruins threaded through the west gorge
   (HEAD (-440,-570) to MOUTH (-1240,-1520), pinches of 30 to 35 m, walls
   100 to 135 m): columns and bridge remains crossing between the walls at
   different heights and angles, a broken bridge at one of the open
   reaches, stubs and stairs clinging to the walls, denser toward one
   climax and never a wall of stone. Measure the real wall positions in
   game before placing (the land warps; do not trust table arithmetic).
   **The user's word on this, 2026-12-05: "Make the gorge tighter and
   meaner."** So in the gorge the general gap rule does not hold: threaded
   gaps go down to about 9 m wide and 7 m high (measure the plane's span
   and say the margin left), obstacles come in quick succession through
   the pinches (over one, under the next, bank through a diagonal), some
   sit at river height and some force a choice late, and there need not be
   an easy way round each one. What still holds: a line exists through the
   whole gorge that a hand can fly at medium weight with and without
   Boost, proved with offsets (±1.5 m) and wobble; climbing out over the
   rim is always possible; nothing is a blind wall straight after a bend
   with no time to react at full speed (say the sight time before each
   obstacle, at least about 1.2 s with Boost).
   The handoff's old gorge lines need not survive; replace them.
   **The user's verdict on the first gorge build (37 pieces, flown
   2026-12-05): "It was a good start. But not enough. Still felt empty,
   and too many of the set pieces were too close to the ground."** So,
   round 2 of the gorge: fill the height. The walls are 100 to 135 m; the
   first build sat almost everything 3 to 22 m over the floor. Put the
   bulk of the structure between about 20 and 80 m over the floor, in
   tiers: struts and bridges at two or three levels above one another,
   aqueduct and two-tier spans crossing wall to wall high up, galleries of
   wall, vault and arch pieces on the cliffs with stairs and turrets
   joining the levels, stubs and hanging remains on the walls between
   crossings, so there is always stone ahead, above and beside the plane
   and the open reach is no longer bare. Aim for about three times the
   pieces (100 to 130), with a few low pieces kept as the bottom tier.
   Several lines at different heights should each meet something to
   thread every few seconds; prove a low, a middle and a high line. **The loop pauses here for the
   user's verdict.**
   **The user's verdict on round 2 (176 pieces, flown 2026-12-05): "Not
   bad. Feels a bit messy. Some stuff clipping in the walls. Too cluttered
   overall. Just lacks story telling idk."** Agreed plan, round 3 ("Yes,
   five beats"): one road down the gorge from a gate to a chapel, told in
   five beats with 150 to 250 m of bare gorge between them, about 50 to 60
   pieces in all.
   1. The gate, at the head by the fall: one tall gate arch with a turret
      on each wall; the plane enters the gorge through it.
   2. The aqueduct, in the first open stretch: one two-storey viaduct,
      mostly whole (the round 2 crossing V4 read well), threaded high or
      low.
   3. The collapse, in the tight pinch: the mean stretch. Five or six
      struts where the road's gallery fell, stepping down in one clear
      diagonal sequence so the line can be read before it is flown; tight
      gaps stay here.
   4. The broken bridge, in the open reach: one great bridge with its
      middle gone and its fallen deck lying in the river below.
   5. The chapel, at the mouth: a rose-window gable and vault on a
      terrace, the place the road led; flown past or through.
   Gone: the cliff galleries, corbels, stubs and stacked extras. A piece
   meets the wall only at an abutment or a seat block; measure every piece
   against the land and move or drop any that cuts into rock elsewhere or
   floats. Flags (task 3) belong at the gate and the chapel.
   **The user's verdict on round 3 (five beats, 40 pieces, flown
   2026-12-05): "Closer."** Then, from two photos they took: "the floating
   arch is bad. This is why I'm wondering if we need to extend the kit. I
   like how it looks...until you see that it's floating." The collapse's
   pillars: "fine. Too symmetrical. Just feels like idk. Lack of space
   usage." Overall: "I'm really going for something with idk. A slightly
   gamey, adventurey feel. This just feels like a ruin slop junkyard."
   Agreed plan, round 4 ("Yes, that feel"): fewer, full-height structures
   with clear ways through. Every kit piece so far was made to stand on
   flat ground; the gorge needs pieces that reach from the river to the rim
   and root into the cliffs. So first three piece lanes (below, **Round 4
   lanes**), then three landmarks with bare gorge between them, and nothing
   small:
   1. **The gate**, at the head: a curtain wall across the whole gorge,
      river to near the rim, with three ways through: a low river arch, a
      main portal, a high broken window.
   2. **The bridge**, in the open reach: a three-tier arcade from floor to
      rim; the flyer picks a tier and an arch.
   3. **The slalom**, in the lower pinch: tall half-walls (fins) jutting
      from alternate sides at different heights and lengths, so the line
      weaves left, right, over and under. Not parallel, not evenly spaced.
   Each landmark fills the gorge's cross-section, stands on piers that
   reach the floor, and meets each cliff through an abutment. Nothing
   floats, nothing ends in mid-air or mid-wall, nothing lies in the grass.
   Gone: the round 3 gate arches, viaduct, struts, bridge wreck and chapel
   (keep their rows behind `--gorge-ruins=old` only if that is cheap;
   otherwise delete). Each way through is hand-flyable at medium weight
   with and without Boost (the tighter gorge gaps above still apply to the
   slalom; the gate's and bridge's openings are at least 12 m wide and
   9 m high). **The loop pauses for the user's verdict after the
   landmarks are placed.**

   **Round 4 lanes** (in parallel, one agent each, own worktree; same
   rules as the lanes above; budgets: a module up to about 6,000 triangles
   near, 1,500 far):
   - **Lane `gorge-piers`**: a tall pier as stackable sections (footing in
     the river bank, shaft section about 20 m, a cap that springs an arch,
     a ragged broken top), sized to carry the existing aqueduct and span
     pieces 40 to 100 m up; and a cliff abutment: masonry that grows out
     of a rock face (stepped, ragged, ivy) and gives an arch or wall end a
     root, deep enough at the back to bury in uneven rock.
   - **Lane `gorge-wall`**: curtain-wall modules that tile into a face
     35 to 60 m wide and up to 90 m tall: a plain panel, a portal panel
     (one great pointed opening, at least 14 m by 12 m clear), a window
     panel (a broken rose or tall lancet opening a plane can pass, at
     least 12 m by 9 m clear), a river-arch base panel, and a ragged
     broken top and broken edge. The same modules must also stand as a
     fin: a half-wall jutting 12 to 25 m from one cliff with a broken
     free end.
   - **Lane `gorge-arcade`**: an arcade bay that stacks in tiers and
     repeats sideways: a tall bottom bay (opening at least 14 m by 20 m,
     feet that can stand in the river), a middle bay and a top bay with a
     deck, each with a whole and a broken variant, so three tiers reach
     about 70 to 90 m and a run spans 40 to 60 m.
   **The user's verdict on round 4 (gate, bridge, slalom; flown
   2026-12-05): "Better overall. Solid. I say we leave it as is for now.
   Only thing is I'd like some of the architecture to be visible above the
   canyon. Or like a bridge. But we can get to that later."** The gorge is
   done for now. Later, when the user asks: structure that rises above the
   rim so the gorge announces itself from the valley (the gate's top, a
   tower, a bridge across at rim height). Still owed on round 4 whenever
   the gorge is next touched: flights through each way, 07:00 stills,
   frame time, the stone's colour match between wall and arcade pieces.
2. **The ridge.** Rebuild `nahanni/isle_wedge` (91.6, 797.8) as one
   composed ruin using the wider kit, with the fly-through kept and made
   the point of the design. Old layout behind a flag. **Pause for the
   user's verdict.**
   **The user, 2026-12-05:** "I also want to extend, or use the kit to
   build like buildings or set pieces to fly through. A cathedral. A
   sundered hall, a statue etc." The cathedral takes the ridge ("Yes, the
   ridge"): a ruined cathedral whose nave is flown down its length,
   between two rows of tall piers under the surviving vault ribs, in
   through a broken west front and out through the east window; the roof
   mostly gone, so the plane can also drop in from above; one tower
   standing. It uses the round 4 lanes' wall panels and piers plus lane
   **`cathedral-pieces`** (in parallel with them): a nave bay (a pair of
   tall clustered piers at least 16 m apart clear, about 30 m tall, with
   the transverse rib arch over the nave and a stub of clerestory wall;
   whole, rib broken, and one pier fallen; bays repeat down the nave
   every 12 to 16 m), and a tower in stackable stages (base, stage,
   belfry with open lancets, broken crown), about 10 m square, 50 to 60 m
   stacked. The nave line follows the gap rule in "Rules for every task"
   (at least 14 m by 10 m). **The user's verdict on the cathedral
   (36a893c3, flown 2026-12-05): "Love it".** After the cathedral, in order and each its
   own task with a pause: the sundered hall (a long hall split in two
   over a break in the land; the user, 2026-12-05: "Yes, gorge rim": on
   the rim of the west gorge, one half still standing on the plateau, the
   other slumped down into the canyon, so it also gives the gorge
   architecture visible from the valley; flown along the hall, across the
   break and down into the gorge, or up out of it; clear of the gate,
   bridge and slalom and their lines; row `nahanni/gorge_hall`, flag
   `--gorge-hall=0`; **built, flown 2026-12-05, cut: "just ok. Let's
   cut it tbh"; on branch `shelved/sundered-hall`, row removed in
   bc4193d9; do not rebuild without asking what was off**), then the statue (a
   colossal figure to fly round and under; it must be sculpted in Blender
   as its own model with the kit's stone and ivy, not built from kit
   blocks or code primitives, which the user rejected for the Amberlands
   colossus; the user, 2026-12-05, chose the "Broken colossus": legs
   still standing, torso and head fallen beside them, flown between the
   legs and through the gaps where it broke. Step 1, lane
   `colossus-model`: the model only, as separate pieces (legs to the
   break, fallen torso, fallen head, an arm or hand), judged on a sheet;
   then ask the user where it stands before placing it).
3. **Flags.** Strings and poles of the Peak's flags
   (`scripts/endless/peak_flags.gd`, `peak_flag_sites.gd`,
   `shaders/peak_flags.gdshader`) on the two new sites where they mark a
   line or a gap, sparingly. Behind a flag.

## The cap

The skill's default.
