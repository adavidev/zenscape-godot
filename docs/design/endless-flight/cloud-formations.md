# Wilderness cloud formations

The default includes long banks, occasional towers and sunbeams. `--cloud-rays` selects the same result explicitly. Use `--cloud-lighting` for the same formations without shafts or `--cloud-classic` for the original clouds.

Run `python3 tools/play.py --no-pull -- --no-title --world=wilderness --seed=1 --at=696,449 --hour=15.65 --day=0 --cloud-formations`. Use `--cloud-study` alone for the previous pass or omit both for the full version.

The CPU and march shader reshape broad cells into banks and clustered towers. Low recipes stay unchanged. Cirrus is a drifting sky layer that fades out at altitude. The extra sky noise and larger volumes have no measured frame cost yet.

Headless import, smoke and seed 1 recipe checks passed. Local comparisons live at `scratch/clouds/formations.html` with 1.45× cover for midday. Motion and weather transitions remain unverified. No known test breakage. The full suite was not run.

## Tower study

Use `--cloud-towers` in place of `--cloud-formations` at hour 6.92. This includes the previous study. High towers have an offset crown, staggered shoulders and a shallower belly. A seeded subset grows wider. Broad patches of smaller clouds leave openings that diminish with weather push.

Local dawn comparisons are in `scratch/clouds/towers.html`. Headless import, 400-frame smoke and seed 1 bounds and size checks passed. No known test breakage. Frame cost and weather transitions remain unverified.

## Lighting study

Use `--cloud-lighting` for the tower study with cooler sheltered bases and stronger daylight through thin edges. Compare with `--cloud-towers`. The composite uses accumulated height, direct light and opacity from the existing march. It leaves opacity and cloud placement unchanged.

Local slider at `scratch/clouds/lighting.html`. Headless import and 400-frame smoke passed. No known test breakage. Flight performance, temporal stability and weather transitions remain unverified.

## Sunbeam study

Use `--cloud-rays` in place of `--cloud-lighting`. A second transparent pass samples the current cloud shadow map along the view ray. Terrain depth, a flat sea plane and estimated cloud distance limit the path. Terrain does not cast volumetric shadows in this pass.

Local comparisons in `scratch/clouds/rays.html` use seed 1 at 6.92 (default cover), 7.16 (1.85×) and 7.65 (1.65×). The green horizon at 7.16 also appears in the baseline. Import and 400-frame smoke passed. No known test breakage. Motion, weather transitions and the cost of 24 pairs of shadow samples per affected pixel remain unverified.

## Sweeping banks study

Run `./run-stunt-park.command drums --cloud-sweeps` and use `--cloud-columns` for the control. With the tower or later lighting stages, the CPU and march shader arrange nine lobes in a shallow arc with a tapered end and an offset crest. Only high cells get the wider coverage.

Local gallery at `scratch/skyline/index.html` with 21 pairs and a forward flight over Last Meadow. Seed 1 uses the launcher morning and a second setting at 7.46 h, bearing 124, cover 1.15, cloud clock 93 and rays. Headless import, 400-frame smoke, Fold flight and three-seed recipe check passed. All 1,826 sampled low cells matched and 2,346 banks stayed within 527 m. Godot reported shader cleanup warnings on exit in both versions. No known test breakage. GPU cost, Windows and weather transitions remain unverified.

## Long banks and towers

Run `./run-stunt-park.command drums`. Both `--cloud-lighting` and `--cloud-rays` use the long banks by default. Use `--cloud-streams` to select them explicitly, `--cloud-sweeps` for the first pass or `--cloud-columns` for the previous sky. High banks follow a shared curve across the field. About a third of tower candidates keep their updraft, with broader shoulders and a base aligned to the banks.

Local comparison at `scratch/skyline/streams.html` uses the same 21 views and lighting settings as the first pass. Import and 400-frame smoke passed. Three seeds produced 2,235 banks, 267 towers and 1,826 unchanged low cells. Rendered captures still log the existing shader cleanup warning on exit. No known test breakage. Performance, weather transitions and Windows remain unverified.
