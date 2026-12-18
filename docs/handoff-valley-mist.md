# Handoff: valley mist (prototype round)

Endless Flight uses river ribbons by default during the morning mist window.

## Launch (Windows)

```
.\run-endless-flight.cmd --world=nahanni --hour=7
.\run-endless-flight.cmd --world=nahanni --hour=9          # breaking up
.\run-endless-flight.cmd --world=nahanni --valley-mist=always            # full, whatever the hour
```

Flags (all in `scripts/endless/valley_mist.gd`):

- `--valley-mist=ribbons` is the default. Plain `--valley-mist` selects the original pools, `=always` holds those pools at full strength and `=0` disables dawn mist.
- `--valley-mist-depth=M` the layer's depth over its floor (16).
- `--valley-mist-density=X` density factor (1).
- `--valley-mist-hours=A,B,C,D` in from A, full at B, burning from C, gone at D (4.2,5.2,7.4,10.6).
- `--valley-mist-res=full` march every pixel instead of half size.
- `--valley-mist-steps=N` most steps a ray takes inside the mist (22).
- `--valley-mist-patch=A,B` the pockets' cut on the patch noise (-0.2,0.0); lower for more mist. `-0.5,-0.1` is the first build's near-continuous cover.
- `--valley-mist-clear=R[,K]` the plane thins the mist within R m of it and for a few seconds behind, by K at most. Off by default (150,0.6 was flown and dropped).

## What was built

- `scripts/endless/valley_mist.gd`: the node made by `studies/endless_flight.gd` when the flag is on.
  - The pool map. It is the shelved ground mist's bake (valley depth term, patch noise, steep-floor gate), with three additions: a deep-valley term (the floor must lie 25-90 m under the ground's mean over about 1.4 km, which keeps mist off shoulders), the river's nearness from `field.grid`, and a sunlit channel (a march over the heights toward the sun).
  - The map is baked on a worker. It is 256 texels over 10.24 km, baked again when the eye moves 600 m or the sun turns 1.5 degrees. The bake's wide means change near the map's edge when it moves, so the map reaches well past what the eye can see (3.2 km plus the 600 m): at 192 texels a re-centre flipped distant pockets on and off.
  - The node also handles the hour (amount, burn), the plane's trail and the draw order.
  - The mist fades in over 4 s once the first map lands. The first map takes about 10-30 s.
- `scripts/endless/valley_mist_effect.gd` plus `shaders/valley_mist_march.glsl`: a CompositorEffect before the see-through pass, a compute march at half the render's size each axis.
  - Each ray runs from where it first comes under the highest lid to the scene depth, clamped at the sea plane and 3.2 km. The density fades out over the last 30% of that reach.
  - Above the lid it skips by the lid's slope bound. Inside it takes up to 22 steps sized to cross the layer in about 12.
  - The start is jittered per pixel and per frame.
  - Density = pool amount x a lid that heaves on two noises with a soft top x drifting 3D noise (the shared CumulusNoise volume), thinned near the top.
  - Light: Henyey-Greenstein sun (forward plus a little back), sun transmittance through the layer above plus two taps toward the sun, gated by the sunlit channel. Sky fill from the scene's fog light colour, darker low in the layer.
- `shaders/valley_mist_composite.gdshader`: a full-screen quad in the see-through pass. It gathers the 3x3 march pixels round each pixel, weighted by screen distance and by how close each one's marched depth is to this pixel's depth: a depth-aware upsample plus a small spatial blur. There is no history and no TAA.
- Burn-off: as the hour runs from C to D the lid drops by up to 72% and the noise threshold rises, so the layer breaks into patches. The top frays first. Ground in sun burns about twice as fast as ground in terrain shade.
- Trail: a plane point every 0.45 s, kept 14 s, at most 32. The carve is a tube round the nearest trail point. Its radius starts at 11 m and grows with the square root of age. It sinks a little, bunches the mist at its rim, and closes from 5 s to 14 s.
- Draw order: the quad draws after the sea (-8) and the forest floor (-7 with a large sorting offset) and before the clouds' sheet. With the eye under the local lid it draws at -6, over the clouds' sheet.

## Measured cost

These numbers come from rendered drives (`scratch/mist_views.gd`, look_views-style held cameras, 300 frames a view, `viewport_get_measured_render_time_gpu` median). The window was 2560x1440 at 07:00. The 3D scale was 0.75, the run's kept setting, so the 3D drew at 1920x1080 and the march at 960x540. Mist on minus off, GPU ms:

| view | on | off | diff |
|---|---|---|---|
| high over the valley | 14.10 | 13.44 | +0.66 |
| inside | 13.35 | 12.60 | +0.75 |
| toward the sun | 13.31 | 12.79 | +0.52 |

"high" has the same camera in both runs. "inside" and "sun" sit a few metres apart between the runs, because the driver places them on the mist's floor, which the off run lacks.

Repeat the A/B before trusting it. The same A/B at full 3D scale (`--render-scale=1`, 2560x1440 3D) came out with no difference:

| view | on | off |
|---|---|---|
| high | 20.06 | 20.07 |
| inside | 16.38 | 16.98 |

So run-to-run noise is about ±0.6 ms. The frame A/B cannot settle a cost this small.

The march pass's own GPU time is more reliable. It comes from the pass's `capture_timestamp` pair, read in the driver with `get_captured_timestamp_gpu_time`: a median over 300 frames, at a 960x540 march.

| view | march (ms) |
|---|---|
| high | 0.16 |
| inside | 0.39 |
| sun | 0.23 |
| skim | 0.29 |

The composite quad (18 fetches a pixel at the 3D's size) is not timed on its own. My estimate is 0.2-0.4 ms, which puts the whole cost at roughly 0.4-0.8 ms at 0.75 scale. At full 3D scale the march costs about 1.8x as much.

I did not confirm that the run was on the Full preset. The driver does not set a preset, and the harness never writes look.cfg.

## Unverified

- Motion. All proof is stills from held cameras. Shimmer from the per-frame jitter, mist moving as the map rebakes, and the trail from a real flight were not seen moving.
- The trail was fed by the driver along a line through the mist, not by the plane.
- I saw no stutter from the worker bake, but did not measure it.
- Mac/Metal was not tried.

## Known flaws

- The pool map also puts mist in some high hollows in the mountain ring (seen in the map dump, not in stills).
- No temporal accumulation: some edge grain at thin geometry (grass blades) is possible in motion.
- From a camera skimming the top, the far top reads fairly level: a soft white horizon with trees standing out of it. Its lid heaves only by about ±7 m.
- The 3x3 blur softens the mist's edges a little, so it reads slightly soft from high up.
- At the start of a flight the mist is missing until the first map bakes (about 10-30 s), then fades in.
- The headless smoke check only exercises the bake. The march needs a rendering device.

## Tests and tools

- No committed tests. Smoke (`tools/smoke.py`) passes with `--world=nahanni --hour=7`, with `--world=nahanni`, and with no flags.
- The initial prototype was opt-in. The full suite was not run.
- The harness lacked one thing: `shot.py` and `shot_at` draw with their own camera, which carries no CompositorEffect. I used a look_views-style driver on the play camera instead.
- Gotcha: `tools/godot.py` re-imports only for class_name scripts. After editing a `.glsl`, run `python tools/godot.py --import`, or the old SPIR-V runs.

## After the first flights (2026-12-02)

Tuned from five flights at 07:00, medium weight: depth 26 to 16 m, density 0.028 to 0.0193, the patch cut raised so the mist lies in separate pockets (about 14% of the ground round the launch point, from 19%), the map enlarged so a re-centre no longer changes what is in view, and the reach's far fade. The clearing round the plane was built, flown and turned off. Not settled: whether the appearing mist still jitters in motion (the per-frame step jitter in thin far mist and the launch fade-in were not looked at), and the mist's own cost (no mist-off flight on this map; the flights ran 50.6-56.0 fps with the GPU at 17.6-19.6 ms). Every flight showed a 17-20 ms spike in the tick's `look` part about once a minute; not traced, and not shown to be the mist.

## River ribbons

Use `--valley-mist=ribbons --hour=6.92` on Nahanni or Wilderness. Plain `--valley-mist` retains the original pools. Use `--valley-mist=0` to compare with the former default. The ribbon bake keeps unfiltered river proximity in blue, raises the floor by up to 4 m on descending streams and thins the broad pools. The shader varies strand height and width with drifting noise. Shaded remnants fade before the time cutoff.

Local comparisons are in `scratch/mist/index.html`. Headless import, 400-frame smoke and a Wilderness river mask and dawn timing check passed. Rendered stills checked on both maps. Flight performance, motion and wake appearance remain unverified. No known broken tests. The full suite was not run.
