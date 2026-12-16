# The Braids · river gravel

Use `./run-stunt-park.command braids`, `braids-land` or `braids-bar`. Open `scratch/shingle/index.html` locally for 18 matched views. Start with Ground detail, Above the strip and Flying upstream. The plane is posed in the two upstream views.

Stunt Park uses a tiled slope and mineral map at two scales over the existing Braids gravel mask. Rebuild it with `python3 tools/bake_river_shingle.py` using NumPy and Pillow. The new stone clusters are visual only. No terrain, water, collision or native changes.

Headless import and both 400-frame smoke runs passed. Checked 1,501 terrain samples, 1,703 strip points, 2,379 new stones outside the protected strip, boosted flight, landing and both departures. No known broken tests. Godot still reports resource cleanup warnings when the capture exits. Windows, frame times and the full suite are unchecked.

The strongest change is near touchdown. The distant side channels still have some straight edges.
