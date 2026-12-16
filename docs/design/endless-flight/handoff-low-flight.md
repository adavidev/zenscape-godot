# Low flight

Launch `./run-low-flight.command` or run `python3 tools/play.py --no-pull -- --no-title --seed=1 --at=-3275,1960 --heading=90 --alt=8 --hour=15 --low-flight`. Hold boost for the center pass. The route follows the stream for about 745 m.

`scripts/endless/low_flight.gd` places the ten groups relative to the launch point. `flight_flags.gd` builds posts, pennants, striped windsocks and flag lines using the starting wind direction. `flight_ruins.gd` assembles the existing isle kit with upright, leaning and fallen piers. The stone piers share the same attachment points as the timber flag line.

This is a visual prototype. New pieces have no collision or scoring. Existing terrain and obstacles retain their collision.

## Western Isles

Stunt Park streams 19 ground groups and two offshore formations from `scripts/endless/world/stunt_park/placed.gd`. Fly `./run-stunt-park.command gates` for the Fold pass through the left span, bunting and pennants. Turn back for the second span. Use `./run-stunt-park.command festival` for three fish east of the Strand, or follow the west cliffs north from X 990, Z 4400 for the lone koi.

The Fold pass cleared on boost in the chase view. A headless steering run cleared the three fish. The other ground groups were terrain-sampled, without individual flight checks.
