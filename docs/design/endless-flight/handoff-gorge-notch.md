# Handoff: the boxy notch on Nahanni (round 1: diagnosis only)

The user's photo (2026-12-07_03-48-25) is not the west gorge. It shows the
saddle notched into the **fin ridge** (`nahanni.gd` FINS[0]: middle (-330, 330),
heading 8, length 1300, tall 150, `notch_at` 0.36, `notch_half` 24,
`notch_floor` 0.22). The notch's shelf sits at about **x -333..-293,
z 542..592** (world m). It is about 115 m over the sea, roughly 20 m above
the meadow at 93 m, and the crest either side stands at about 240.

Reproduced from the photo's viewpoint: the eye at (-405, 505), 38 m up,
looking at (-300, 585), hour 10. The stills are
`captures/gorge_notch/{photo,top,through,east}_before.png`, made by
`scratch/notch_shots.gd`, which is uncommitted and git-ignored:
`python tools/drive.py scratch/notch_shots.gd --rendered -- --out=captures/gorge_notch --tag=_after --scene-args --world=nahanni --no-title --hour=10 --at=-400,500 --alt=60`.
That still matches the photo. The far bluff's ruin did not show in the
driven still, probably because placed sites stream with the plane and not
the camera.

## Cause (shown in the code and in a height grid)

`LandField._fin` (`scripts/endless/land_field.gd` about line 2449) and its
C++ copy `fin_at` (`native/terrain_kernels/land_field.h` about line 913)
cut the notch as a function of `lz` alone, the distance along the fin:
`cut = 1 - smoothstep(nw, nw + top*0.4, |lz - na*half_l|)`, then
`top *= 1 - (1-floor)*cut`. As a result:
- **Straight edges.** The notch's ends are lines straight across the fin.
  Its ramps are one smooth slope in `lz`, which shows as the ruler-straight
  diagonal on the left wall. The face's lip wanders only through
  `sin(lz…)` scaled by `sqrt(full)`, so it is about 2 m of near-straight
  line across the 50 m of the notch.
- **Level tops.** The shelf is the fin's flat crest top, lowered by one
  constant share (0.22). The height grid (`scratch/notch_grid.gd`) reads
  113-116 m over the whole shelf. The fin's sheer face section under it
  makes a wall of constant height, roughly 17 m sheer over 1.5 m, with
  little scree.
- **Bare rock.** Fins never feed `_rock`, so the land's carve (facets,
  benches, gullies), which gives the vale walls (the user's reference
  ridge) their ledges and bands, never runs on them. Boulders scale with
  `top`, so they are about 1 m in the notch.
- **The dark tone is shade, not paint.** At hour 10 the sunlit east face is
  tan-grey with faint bands, the same paint as the reference. Leave the
  paint alone.

Ruled out:
- The gorge (`gorge.gd`): it is elsewhere, at (-440,-570)..(-1240,-1520).
- Mesh resolution: the grid shows the flatness in the field itself.
- A place footprint: nothing in `placed.gd` near the notch.
- Feeding the fins into the carve: its facets extrapolate a 32 m cell's
  plane, which would wreck a narrow sheer fin, with slope about 12.

## Round 2: the fix, built (`_fin` / `fin_at`, native version 11)

Built as planned below, the same in GDScript and C++ (grid over the notch,
3721 points at 3 m: native vs GDScript max 0.0001 m). Values
(`FIN_NOTCH_*` in land_field.gd and land_field.h): SHIFT 0.6, WIDE 0.35,
STEPS 3, TREAD 0.45, STAIR 0.7, ROLL 0.45, WANDER 12 m, LIP 0.3, TREADS 2,
RUBBLE 3 m, JITTER 0.08 (ledge and tread edges wander, 1.5x on the wall,
pinned to 0 at each end of a run so nothing past the notch moves). All noise
is `_hills` at the world point (x*4..x*16). Only points within the notch's
reach pay for it. `_need` asks for version 11 when a fin has a notch, so a
v10 DLL grows Nahanni in GDScript (right shape, slow), not the old shape.

- Clearance (scratch/notch_clear.gd, lines across the fin at the notch's
  middle and +-8 m): highest ground under the lines 115.9 m before, 119.5 m
  after (round-1 tuning, before JITTER); narrowest gap at +8/+14/+20 m:
  63/69/73 m before, 62/66/71 m after. Still a wide gap.
- Stills (hour 10): `captures/gorge_notch/{photo,top,through,east}_a1.png`
  (round-1 tuning, without JITTER) against `*_before.png`. The ramp reads
  as ledges carrying grass, the lip wanders in plan and height, rubble and
  treads under the wall.

Open:
- After stills with JITTER, at 16:30, and the fly-through spots (`fly`,
  `flyback` in scratch/notch_shots.gd) were not made in this round
  (the round ran out of budget). The before stills for them exist:
  `{fly,flyback}_before.png`, `{photo,fly}_1630_before.png` (made by
  swapping in the old land_field.gd and main's v10 DLLs, then restoring).
  With the native DLL a rendered run takes about 85 s; the GDScript field
  is far slower (40 min runs timed out).
- The smoke check was not run on the final code.
- No before/after sheet yet (`shot.py --sheet-of`).
- Landing on the shelf not tried in play; it rolls about +-6 m now.
- Mac kernels need their own rebuild for version 11.

## Planned fix (round 1's plan), in `_fin` and `fin_at` together

Use `_hills` / `nz(n_hills…)` noise, which is the same in both languages:
- Wander the notch's middle by about 0.6·nw·noise(x*5,z*5) and its
  half-width by ±35%. Evaluate both at the world point, so the ends curve
  in plan.
- Make the ramp a 3-step stair (tread 0.45, mixed in at 0.7), so the
  diagonal breaks into ledges.
- Roll the floor share by ±45%·noise(x*7,z*7), so the shelf and lip rise
  and dip by about ±6 m.
- Inside the notch (weight = cut):
  - add about 7 m of plan noise to `d`, so the lip wanders;
  - widen the lip to about 0.3·top with 2 treads, and lower `fin_rock` on
    the treads so grass takes them;
  - add rubble at the foot: about 3 m of boulders on a finer noise
    (x*16).
- Bump `NATIVE_VERSION` (land_field.gd) and the C++ `version`, so an old
  DLL falls back to GDScript and not to the old shape.
- Rebuild the DLLs: godot-cpp is copied to `scratch/godot-cpp`, and the
  memory note "windows-native-build-recipe" has the steps (a scons.cmd
  wrapper).
- Then make the after stills and a sheet with `shot.py --sheet-of`.
- Write a clearance driver: lines through the notch at floor+8..20 m,
  ±8 m to the side, measured before and after.
- Smoke check.

Only fin 0 has a notch on Nahanni, so the notch fix is general. Other spots
look similar but were not changed: the fins' long faces (a sheer face of one
plane, uncarved) and the scarp (`vale_scarps`, which also stays out of
`_rock`).

Land changes here invalidate the baked map picture (`tools/map_bake.py`, if
Nahanni has one) and any recorded ghost line through the notch.
