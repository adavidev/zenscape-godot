# Western Isles cliff comparison

Run `./run-stunt-park.command meadow` for the [reduced basalt default](isles-rock-kit.md). Add `--crag-a` for the [Blender library](crag-a.md), `--crag-b` for [weathering](crag-b.md) or `--crag-c` for both. Other starts are `split`, `drums` and `skylight`.

The local gallery at `scratch/crag/index.html` shows 28 camera stops in all four modes. Use Detail for synchronized zoom, select an image for the comparison wipe or press 1–4 to switch between full frames. 0 returns to the grid. The temporary driver checks terrain, seabed, grass and rock loading. Camera pose, field of view, nearby rock groups and settle ticks match across the four sets. Seed 1, hour 9.28, bearing 96, Full preset, 1440 × 810, 4× MSAA. Spray, vegetation and wildlife can move between takes.

The geometry changes collision contours on the same placements. The inner vault and the highest stack caps are separate meshes. Inspect the lower wall at Split, beach stones at Last Meadow, foot of the Drums and brow over the Skylight. The near kit still has straight shaded ledges on some small stones.

Headless imports and smoke passed for A, B and C. The combined flight held boost through Split, along Last Meadow beach, between the Drums and through both Skylight openings. These runs do not verify individual landings. No known test breakage. No full suite, GPU timings or Windows checks. Godot reported the existing resource cleanup warnings on exit.

## D · Dark basalt

Run `./run-stunt-park.command meadow --crag-d` for the dark palette. D uses C’s kit, collision and shale texture. It remaps exposed Western Isles rock to blue charcoal with warm iron on sun-facing edges and retains the separate sky bounce. It adds no texture reads or extra geometry over C.
The local viewer at `scratch/crag/basalt.html` compares C, D and the original game at 28 matched angles, with the concept art in a separate panel. Inspect the shadowed joints at Split and the Skylight. Only the morning setup was reviewed for D.
Headless import, 400-frame smoke, Last Meadow beach flight, render settings and camera checks passed. No known test breakage or frame-time measurements.
