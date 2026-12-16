# Nahanni southwest tributary

For the regular pass, fly to the viaduct and follow the smaller river west. Start with `python3 tools/play.py -- --no-title --world=nahanni --side-meadow --seed=1`. The flag changes the branch upstream of the narrow mouth, applies hill country around it, opens a tree gap and adds five flower fields. The pond layer checks the three sites against each seed before carving. The map picture still shows the old valley.

For the low approach to the largest pond, append `--at=-1900,2480 --heading=109 --alt=7 --hour=8.3 --ghost-lines=0`. The seed 1 flight in `scratch/side_meadow/flight.mp4` dips toward the turf twice and banks left above the water. Replays and comparisons are local.

Headless import and 400-frame smoke passed. Checked the three pond shorelines and agreement between surface, grid and collision samples, and inspected rendered stills and flight frames. No known broken tests. Other seeds and frame pacing are unverified.
