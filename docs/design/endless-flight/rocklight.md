# Western Isles rock comparison

Stunt Park uses revised C by default. Run `./run-stunt-park.command split` for the slate material and fractured Blender kit together. To compare, add `--rock-light-original` for the previous rocks, `--rock-light-a` for the material alone or `--rock-light-b` for the kit alone. Other starts include `meadow`, `fold`, `skylight` and `drums`.

A uses the existing fracture masks to shade recesses and cool exposed faces, with warmer highlights on lips. B replaces the templates at the same placements. It changes collision contours. See [geometry notes](rocklight-geometry.md) for the bake. The inner vault still uses the procedural mesh.

The first round’s local viewer is `scratch/rocklight/index.html`. Its original, A, B and C sets are in `original2`, `A`, `B` and `C`. The temporary driver waits for the rock cells within 1,330 m of each camera before settling the view. All 16 angles matched the nearby group lists across the four runs. Stunt Park seed 1, hour 9.28, bearing 96, fixed cloud clock argument 49, weather off, Full preset at 1440 × 810, 4× MSAA. Water, wildlife and vegetation can vary.

Headless import and 400-frame smoke passed. C cleared the Split channel, the Skylight transit and the Fold using flight controls. The rendered runs reported the existing Godot cleanup messages on exit. No known test breakage. Performance, Windows, and landings on individual ledges remain unverified.

## Tapered fractures

The current B kit and combined C use joints with unequal lengths, widths and depths. Each tall template keeps a dominant fracture, while small fallen stones have at most one short cut. Material, camera settings and placements are unchanged. Run `./run-stunt-park.command meadow` for revised C. The previous C is at `4e32d6c7`.

Local review in `scratch/rocklight/fractures.html` compares 22 matched angles, including ten at Last Meadow. All ten templates passed Blender manifold and intersection checks and exported triangle and collision slice checks. Headless import, 400-frame smoke and flight checks along Last Meadow beach, Split Headland, the Skylight and the Fold passed. No known test breakage. Performance remains unmeasured.
