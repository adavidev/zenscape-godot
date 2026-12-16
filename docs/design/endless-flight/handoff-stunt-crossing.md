# Stunt Park crossing

Use `run-stunt-park.command` or `run-stunt-park.cmd`. Starts airborne on
Three Regions seed 1 facing north. Press U to mark the line, boost through
the arch, press Z just before reaching the cracked panel, ease down onto the
grass and hold Shift to stop. I restores the mark and the wall.

The crossing uses Nahanni's Isle Kit gorge arcade in Three Regions with
bush-plane controls and terrain pieces enabled. The central deck runs east
along Z 7500 at Y 69, with a missing bay near X -393. Hidden Lake's shorter
deck runs along Z 7605 at Y 61. Both score a deck landing. The wall uses
the cracked wall kit and resets on launch. The bent grassy bank runs north
from the wall. To start on wheels use the bush-plane launcher with
`--at=-495,7170 --heading=17`.

The placements are fixed. The wall uses a rectangular impact area and
cosmetic fragments. Window and menu titles change
while the internal Godot project name stays put for save compatibility.

Headless smoke passed 400 frames. Play-loop checks covered deck stops, gap
recovery, wall impact and retry, unmarked banking, the S turn and liftoff.
The uninterrupted marked flight banked 2,956 SP. Reviewed rendered views of
the approach, breach and both decks. No known broken tests. Full suite,
Windows launcher and physical controller unverified.

## Bridge runner

Use `run-bridge-flyby.command` or launch the route with `--alt=101`.
One decorative runner at (-534, 69, 7506.4) replaces the six visitors.
Fly straight and look just right of the nose. The runner tracks the plane
and waves with a jointed arm. No collision. Headless smoke and all five
flyby checks passed. Reviewed rendered approach and reverse views.
No known broken tests. Full suite unrun.

## Hidden Lake camp

Use `run-camp-sunset.command` or `run-camp-night.command` and fly straight.
The camp sits to the left at X -1455, Z 7760. Both use Three Regions seed 1
with `--bush-plane --at=-1443,7880 --heading=0 --alt=18 --night=1` and
`--hour=17.8` or `--hour=0`. The site is fixed and decorative without
collision. Both tents use the balloon canvas shader. The fire uses the
campfire ring and bonfire effect. Two trail runners wave on approach.

Headless smoke passed 400 frames. Verified the approach, clearance, both
waves, night lighting and daytime fade, and reviewed both rendered passes.
No known broken tests. Full suite unrun.

## The Needle

Fly through a main aqueduct arch at speed, then land and stop anywhere
to earn one fan. Breach the cracked wall after the arch before stopping
to reach three. U is optional. The original runner stays on the bridge.
The pilot book tracks earned spectators in needle_fans and total fans in
fans. The first challenge is specific to this bridge. HUD hints show it.

Headless smoke passed. Checked free flight, crashes, marked landing,
retry, pilot reload and upgrading from one fan to three. Reviewed the
approach, breach, stop and returning crowd. No known broken tests.
Full suite unrun.
