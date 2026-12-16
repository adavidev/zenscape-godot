# The Braids · Stunt Park

Use `./run-stunt-park.command braids` to fly in from the sound, `braids-land` to land northeast on the central bar, or `braids-bar` to take off. Windows uses the same switches on `run-stunt-park.cmd`. Default map start unchanged.

The lower Nahanni branches around long islands, with five short channels following the main water level. The landing bar has a clear line extending roughly 314 m from (5790,6705) to (6050,6528). The terrain carries the landing. Extra island groves, shingle and mist are visual dressing. Ducks and elk use the existing population system within the floodplain, with no scripted crossings. Use `--no-wildlife` to disable them.

Mac debug and release kernels rebuilt locally. Other machines should rebuild with `tools/build_native_kernels.py` for land field 17, trees 3 and updated grass bank exclusion. The gallery is local in `scratch/braids/index.html`. Eight paired views share camera, field of view and 08:03 light. Both upstream biplane views use a plane posed in Godot. The river tour uses 08:51 light.

Checked headless import and 400 frames on both Stunt Park and standalone Nahanni. Checked entry, boosted crossing, 1,501 native and script samples, a 1,703 point clearance grid, stop and takeoff, parked departure, and both wildlife types. No known broken existing tests. The renderer still reports resource cleanup warnings on exit. Windows, frame rates and the full suite remain unverified. Some gravel edges and channel junctions still read sharply from high overhead.
