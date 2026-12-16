# Handoff: loops (the vertical)

Spec: `spec-loops.md`. Trail: `git log --grep='^ITER(loops)'`.
Launch: `.\run-endless-flight.cmd --loops`. Without the flag nothing changes.

## How to fly them

- **Loop.** Hold Boost until you are fast, then hold S (stick back) and keep
  holding. Once the nose reaches its usual top it carries on over, inverted at
  the top, down the back and out level on the heading you went in on. 80% to
  full stick works, and so does a little bank wobble. Turning and the barrel
  roll are held off until the loop ends.
- **Immelmann.** Fly a loop and let go of S near the top while you are
  upside down. The plane rolls itself upright over 0.7 s and flies the
  opposite heading, about 75 m higher and slow (about 35 m/s). If you let go
  between vertical and the top, it carries on to the top and then rolls. If
  you let go past the top, it pulls through and finishes the loop.
- **Falling out.** If you run out of speed before the top (brake), the nose
  drops and the plane ends upright in a shallow dive.

## Numbers

- **Speed gate.** The loop starts at 0.8 of Boost's speed: 46.2 m/s on
  medium. Cruise is 36.8 and Boost is 57.8. The stick must be past 0.6 with
  the nose at its full limit, not on a landing approach and not in the
  ground cushion.
- **Shape.** From a boosted 57 m/s the top is at about 35 m/s and the exit
  at about 57 m/s. The loop rises 70 to 88 m and ends 6 to 8 m higher.
- **Ceiling.** A loop is refused at its start if its top could pass the
  ceiling: height + 1.75 s × speed must stay under min(`ceiling_y`, the
  preset's `top_y()`). A refused pull stops at the usual limit. Higher up,
  the thin air (from y 1660 on medium) lowers the nose, and that refuses
  loops too. A loop started just inside the thin air still flies and tops
  out under the ceiling.
- **Points.** Loop and Immelmann are held moves in `line_moves.gd`, so the
  chain can't bank during one. Their weights live in `line_tune.json`: loop
  1.8, Immelmann 1.2. A boosted loop pays about 250 at ×1.0, an Immelmann
  about 168. A fall-out pays nothing. The plate reads "LOOP" or "IMMELMANN"
  with the ground clearance at the finish.

## Camera

While a loop runs, the chase stays on the entry heading, held level. It
stands 0.6 further back (11 m → 18.5 m), lags the climb, and keeps its look
within 0.3 rad of level, so the horizon and the land stay in frame and the
plane arcs through. It never rolls over the top. After an Immelmann it
swings round behind the new heading over about 2 s. The ease-out takes 0.6
s. `loop_frame = false` on the chase gives the old chase for an A/B.

## Stood in

- **Glyphs.** The loop reuses the orbit glyph and the Immelmann reuses the
  climb glyph.
- **Inverted.** The top of a loop is not scored as INVERTED, because the
  roll reading stays near 0 there. The spec allows this.

## Proofs this round (scratch drivers, uncommitted)

- **Ceiling** (`scratch/loops5.gd`). With the ceiling set 60 m over a
  boosted pull, the loop is refused and the nose stops at 1.20. With it
  140 m over, the loop flies and rises 70 m. 80 m under the real top it is
  refused (the thin air holds the nose to 0.21). 120 m under the thin air and
  40 m into it, loops fly, rise 67 to 70 m and stay under the top.
- **Ghost replay.** A loop and an Immelmann were taped at 20 rows/s with
  the recorder's own `_row()` and replayed at 60 Hz through
  `ghost_lines._pose_at`. The drawn basis turns at most 1.34°/frame on the
  loop and 6.41°/frame on the Immelmann. The plane itself turns at most
  1.34 and 6.42 (the 6.4 is the roll-out's half roll). The ghost stays
  within 0.2° and 0.5° of the plane. No snap. This was not run through a
  real kept line picked on the Lines page. The control surfaces used to
  kick to full throw for a frame at a loop's pitch wrap and at the
  Immelmann swap; `plane_figure.gd` now ignores those rewrites.
- **Fall-out camera.** Boost, pull, then brake once over: the plane falls
  out at pitch 2.32. The plane is off screen for 0 frames and the horizon
  for 0. The look stays between -13° and 32°, the camera never rolls, and
  the turn peaks at 1.14°/frame (55°/s), at the loop's entry.
- **Rivals and ghosts.** Only the player's plane is a SkyPlane in the
  endless flight. Traffic and the race rival fly `sky_traffic.gd`'s Flight,
  and the ghost is a PlaneFigure posed from its tape. `loops_on` is read
  only in `sky_plane.gd`, so neither can start a loop. This is shown by the
  code, not by a driven race.
- **FAIL: a loop from a dive without Boost.** No dive gets there. A full
  unboosted dive tops out at 44 m/s, under the 46.2 gate. Pulling up to the
  nose limit then bleeds it to 35-36 m/s, where a cruise pull arrives at 34.
  Even with a lower gate, a loop entered at 36 m/s would stall before the
  top: the boosted one loses about 22 m/s on the way up. So in this build a
  loop needs Boost. Fixing it is a tuning choice for you:
  - a faster unboosted dive, or
  - run the loop's energy (`LOOP_SWING`, the low bleed) from the bottom of
    the pull, and gate on the speed when the pull starts (a dive gives 44,
    a cruise 36.8).

## Out of scope, what it will need

- **Split-S.** Roll inverted, then pull. It needs a `LOOP_OVER` that starts
  at pitch ~PI from a roll: the Immelmann's attitude rewrite run backwards,
  then the second half of the loop. Also a ground-clearance refusal, the
  mirror of the ceiling check.
- **Hammerhead.** At the vertical, at low speed, yaw over. It needs a yaw
  input in the loop, which is held off today. The heading would pivot
  +PI at pitch PI/2, using the same rewrite trick, and the camera would need
  a third framing case.
- **Loop around something.** The loop's centre and radius (from
  `loop_heading`, the entry point and the rise) checked against near_miss's
  piece queries when the loop ends. There is no per-frame scan today.

## Existing tests

Run headless: `test_sky_plane`, `test_glide_camera`, `test_knife_drift`,
`test_world_scale_guard` and `test_ruin_kit` (these touch sky_plane,
glide_camera and plane_figure; no test touches line_moves).
- `test_sky_plane` fails "With a little hop the way it rolled". It fails the
  same way on the pre-loops commit (fbad7c3d), so this change did not break
  it.
- `test_glide_camera`, `test_knife_drift` and `test_world_scale_guard` pass.
- `test_ruin_kit` fails 49 checks, all of them gothic_nave and
  belfry_tower "has a mesh" or "nothing glowing". It fails the same 49 on
  fbad7c3d, so this change did not break it. It takes about 200 s, past the
  runner's default timeout.

None of them is broken by this change.
