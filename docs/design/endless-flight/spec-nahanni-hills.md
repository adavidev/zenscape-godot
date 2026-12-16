# Nahanni hills (loop `nahanni-hills`)

The user, 2026-12-10: the game is better skimming the ground past beautiful
sights; there is too much flat grass and too much mountain inside the ring.
"More rolling hills, adding more flyable space." Keep the enclosed valley
feel, like the intro where you spawn in.

## Asks

All behind `--hills` on `--world=nahanni`, default off; with it off the land
is byte-for-byte what main has.

1. Keep: the mountain ring and its edge, the spawn pass and the first km of
   flight down from it, the valley layout (main valley, fork, two lakes, west
   side valley), the rivers' routes and levels, the lakes, the placed sites'
   positions (on sensible ground; say what moved).
2. The west upland (about x -3900..-1000, z -1200..1600) and the south-east
   block (about x 1100..4200, z -800..3600) come down under the grass line
   (about 500 m over the sea) into rolling high meadow, still clearly above
   the valley floors: broad rounded hills, saddles, a few outcrops or short
   crags to thread, no long bare stretches, blended into the ring's foot and
   the valley sides. The ring's own height stays.
3. The valley floors stop being level: long swells (15-30 m over 300-600 m)
   and every so often a hill (30-60 m), stronger toward the valley sides,
   none on the rivers, lakes and their banks, nothing damming a river. Fluid
   slopes only: no terraces, steps, benches or boxy shapes.
4. The shape in both the GDScript land (scripts/endless/land_field.gd) and
   the native kernels (native/terrain_kernels/land_field.h), matching.

## Punted

A raised lake and new rivers: discussed, not to be built.

## Proof

- The terrain survey (scratch/terrain_survey: tools/harness/survey_dump.gd,
  classify.py, bands.py) with and without `--hills`: flyable share of the
  core from 60% to about 80% or more; ground under 15 degrees on the
  flyable area clearly down.
- Every river still runs downhill unbroken to its lake; lakes hold.
- Smokes on studies/endless_flight.tscn with `--world=nahanni`, with and
  without `--hills`, 0 errors.
- Rendered stills at skim and plane height in each upland, on two valley
  floors and from the spawn, at hours 7.3 and 16.5, flag on, and two flag off.

## Trunk (in order, one iteration each)

1. The shape behind the flag, GDScript and native (this round).
2. Tune the floors' roll until the flyable ground under 15 degrees is clearly
   down; river walk; smokes; stills and an honest look list.
3. Fix what the stills show (trees, grass, rocks on the new ground, seams at
   the ring's foot), then hand to the user to fly.
