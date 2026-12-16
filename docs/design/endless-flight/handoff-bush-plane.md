# Default flight handling

Start hands over on the wheels after the camera swings behind the plane.
The normal launcher uses this handling in every world. For the old handling
and automatic takeoff use `--no-bush-plane`. Explicit `--bush-plane` also
keeps the Three Regions stunt crossing for its existing launchers.

Headless checks covered Start, full throttle on the ground, manual lift,
throttle release, hill launch, glide loop and inverted steering without
the bush flag. The 400-frame smoke passed.

## Hill launch playtest

Start `run-grass-bowls.command` or `run-grass-bowls.cmd`. Hold Space / RT straight ahead.
At about 5.5 seconds the ridge launches you. Leave the stick centered to bounce
and roll, or pull back (S / down) to catch the jump. Throttle alone holds
the wheels on flat land. Release to coast or glide. Shift / LT with steering
swings the tail. V / L3 toggles cruise when the throttle is released.

Headless import, 400-frame smoke and input checks passed. The ridge cleared
11 m and bounced twice, a dive bounced three times, and a meadow coast from
26 m/s stopped in 9.5 s. No known broken tests. Obstacle normals on the
ground are estimated. Gamepad, Windows and full suite unchecked.

Run `run-bush-plane.command` or `run-bush-plane.cmd` for a meadow in Three Regions.
`run-cliff-drop.command` starts on the Amberlands shelf. On Windows pass
`--at=-57,9398 --heading=270` to the bush plane launcher. U marks the start and I retries.

- Hold Space / RT to roll, steer to carve, add Shift / LT to swing the tail.
  Straighten and pull back under power to lift. Flaps slow the approach.
- Throttle restarts the engine in the air.
  Diving builds speed, climbing spends it. Rising air still lifts the plane.
- On the shelf try full throttle, then retry and hold brake for six seconds
  to back up before accelerating. Release brake before accelerating.
- A full stop after touchdown shows distance rolled and the forward gap to
  water or a steep drop within 80 m. This samples along the last travel direction.
  It does not measure obstacle clearance or usable runway width.

Hard contacts bounce and obstacles deflect. Wheels run on existing landing surfaces. Ruin decks, water
skis, independent suspension and stunt rewards are future experiments.

Headless smoke on default and prototype, input-driven meadow, glide and cliff
checks with staged approaches, and rendered HUD and chase stills. The renderer
logged shader cleanup errors at shutdown. No known broken tests. Full suite,
physical gamepad and Windows launcher unverified.

## Ground handling pass

Hold throttle and brake together for a second at rest, then release the brake.
At speed steer alone to load the outer wheel and carve. Add brake to slide,
switch directions, then release brake and
center steering with throttle held. A sustained slide gives up to 4 m/s on
exit. Pull back to lift. The body and gear spring around the driven path.
The camera follows the underlying plane. Tall grass can hide the wheels.

## Free pitch

After the Grass Bowls launch, release throttle and pull back. Ease off
while inverted, steer with A/D or stick, then push forward to retrace the
pitch or pull through. The chase follows heading changes throughout.
Throttle can come back at any angle. Neutral still levels shallow climbs
and dives. Full rotations count toward scoring.

Headless checks covered the inverted turn, camera movement, powered reversal,
curved loop and full glide loops from cruise and the ridge. Import and 400
frames passed. No known broken tests.

## Shock absorbers, dives and loops

The gear soaks up a touch sinking up to 12 m/s into the land and rolls on
(`ABSORB`, scripts/manual_landing.gd). Harder, it hops once, small, off the
slope's own rise, so an uphill landing no longer slams again and again.
A crest launches only under power, after a second on the wheels. Moving the
stick either way in a hop hands the plane back to the pilot.

Pulling back loops all the way round. Pushing forward stops at the 74 degree
dive (`PITCH_LIMIT.x`); from upside down it still backs out over the top.

`--touch-log=FILE` writes the wheels' state frame by frame near the ground
(scripts/endless/touch_log.gd). The frame log rounds height to a metre.

Checked by flying the touchdowns of two logged flights again headless, the
Grass Bowls launch (now 17 m at 5.8 s), dives and loops, and by hand flights
on Windows over the Western Isles. The gamepad and full suite are unchecked.
