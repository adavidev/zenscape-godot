# Five places in Three Regions

Each launcher opens the same seed 1 world with bush-plane controls.
Use .command on Mac or .cmd on Windows. U marks a start and I retries it.

| Launcher | Location | Try |
| --- | --- | --- |
| run-hidden-lake | West of High Meadows | Take off north from the shore. Skim left of the island or land on it. The waterfall feeds the lake from the west. |
| run-grass-bowls | Eastern Wilderness | Hold throttle across the saddle and carve right through the second bowl. |
| run-split-mountain | Nahanni | Start airborne. Hold boost level between the two fins. |
| run-knife-ridge | Western Amberlands | Follow the narrow winding crown or pull up after three seconds. |
| run-staircase | Eastern Amberlands | Roll north off the first of four shelves and pull back to recover. |

Locations are fixed. Layout seed varies shape and island placement.
The waterfall is scenery. There is no tunnel behind it. Use --pieces=0
from the regular Three Regions start for the original terrain.

Seed 1 smoke passed. Integrated scratch drivers passed 42 checks including
the High Meadows regression, shoreline heights, low flight, staged island
landing and stop, bowl traverse, split crossing, ridge takeoff and stair drop.
Captures showed shader cleanup errors at shutdown. No known broken tests.
Other seeds, Windows launchers and the full suite remain unverified.
