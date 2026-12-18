# Handoff: ghost lines, a chase test (2026-12-04; percent match 2026-12-05)

Branch `worktree-agent-a36557c5ae9c413ca`, on top of 8831b8d9. Prototype
round: smoke checks and throwaway drivers only, nothing committed as tests.

## What it is

An offline test of whether chasing a recorded line is fun, behind
`--ghost-lines` (off by default). One recorded line at a time sits parked
at its start as a pale plane with its owner's name over it. Fly low over it
(or land beside it and take off again) and it takes off and flies its line;
chase it and the end scores a percent match (see "Percent match" below; it
replaced the first round's H-O-R-S-E letters), the best kept per line.

Files: `scripts/endless/ghost_lines.gd` (recorder, lines on disk, the parked
plane, starts, the stay-close rule, bests), `scripts/endless/ghost_score.gd`
(the percent match), `scripts/endless/ghost_lines_hud.gd`
(the result tag and the drain bar), `assets/ghost_lines/` (the two sample
lines), five lines in `studies/endless_flight.gd` (create when wanted, step
after the race).

## Play it

```
python tools/play.py -- --world=nahanni --ghost-lines
```

(or `.\run-endless-flight.cmd --world=nahanni --ghost-lines`). The samples
are Nahanni's, so `--world=nahanni` is needed to find one; on another world
only your own lines for that world park. `--ghost-line=hard` (or `gentle`,
or a kept line's id) pins which one parks; without it one is picked at
random, and after each chase the next is picked among the others.
`--ghost-dir=PATH` moves the save folder (default `user://ghost_lines/`).

## Controls (changed 2026-12-06)

- **Y** (pad: d-pad down) starts a line where the plane is, in the air or on
  the ground. A small plate by the plane shows a coral dot and the time
  taped. Land and stop to end it: it is kept, parks at its start (on the
  ground at a run-in strip wherever one is found, else hung in the air) and
  stays the one parked for the session, so it parks again after each chase.
  Y again while taping ends and keeps it there too (in the air is fine);
  held, it scraps it. Five minutes in the air ends and keeps it. A line
  under 3 s in the air is not kept. Y during a chase does nothing.
- **Land beside a waiting ghost**: stop within 40 m of it and a small offer
  shows (its title, length, your best); **Enter** (pad: **A**) puts you
  beside it, wingtip to wingtip; throttle up and you both take off (see
  "Land beside it" below).
- **Pause menu, Lines** (`scripts/endless/ui/lines_page.gd`): the world's
  lines, the player's newest first, then the samples, each with its length,
  the distance to its start and the best percent flown on it. Picking one
  starts the player parked on the ground beside its plane, wingtip to
  wingtip; throttle up and you both take off (`GhostLines.choose`; see
  "Start beside it" below). Delete or X deletes the player's own line.
- Kept lines are saved as `<world>-<date-time>.json` with the world id, a
  map version (`MAPS` in ghost_lines.gd, bump it when a world's land is
  reshaped) and the land's height every second along the line; a line whose
  land moved more than 1.5 m is left out with a warning. Owner is "You"
  (there is no player name in the save).

## Where the sample planes sit (Nahanni, spawn (-80, 4000) heading north)

Both start on dry meadow beside the river, nose down the valley, and both
are well clear of the west branch (they never go south of z 640).

- **Sample · Hard** at (-5, 2743): about 1.26 km straight ahead (north) of
  the spawn, 75 m right of the line ahead, on the valley floor where the
  valley bends east. Low (7-15 m over the ground), weaving across the floor
  (12 bank reversals), down the valley through the narrows at about
  (420, 2000), ends near (290, 760). 69 s, 1.7 s of roll.
- **Sample · Gentle** at (213, 2362): about 1.66 km ahead and 290 m right
  of the spawn, on the flat where the side valley joins. 40-50 m up, down
  the main valley past the narrows and the wedge, ends near (104, 323).
  63 s, 1.7 s of roll.

The name label draws over the land (no depth test) at a fixed small size,
and the plane is built within 2.6 km of the eye, so from the spawn the
label is already on screen ahead.

"Threaded gaps" for the hard one are the valley's narrows and the weave
between its trees flown low; Nahanni has no arches or slots in the main
valley outside the west branch, which was off limits.

## Starts

(Since 2026-12-06 a ghost waiting on the ground starts only from the offer,
"Land beside it" below; the landing-beside start and the low pass over a
grounded ghost are gone. The low pass stays for a ghost hung in the air.)

- **Low pass**: under 45 m above it, once you have been 160 m away since it
  was parked. Coming in straight at it (aimed within about 14 degrees) it
  goes from **150 m out**, so you pass over it as it lifts and come out
  behind it; from any other way it goes when you are within 45 m across.
  Its taped roll plays at once (hurried if it was over 3 s): wheels off
  **1.7 s** after the trigger on both samples (measured). The first try
  started it only when overhead, which left the ghost behind you and out of
  sight (the takeoff still showed only the player); the approach trigger
  fixes that.
- **Landing beside it**: on the ground within 90 m arms it; it lifts **the
  moment your own wheels leave** (it skips its roll, so you lift together).
  Measured: touchdown 76 m from it, stopped 2.3 s later, boost, it went
  **1.9 s** after the boost (our own takeoff roll).

## The stay-close rule

"With it" = within **45 m** of where the ghost is, was up to **3 s** ago, or
will be up to **2 s** on (so trailing on its line or leading a little both
count). Nothing counts for the first **3 s** after its wheels leave. Out of
that for **3 s** running: it peels away (banks off your side, climbs, gone
in 4 s): LOST IT. With it to the end of the line: the ghost then peels away
(or sits 5 s if the line ended stopped), and the next line parks. Either way
the tag shows the percent match.

Mid-chase the screen stays clean except a short slanted bar under the plane
draining while you are out of touch (gone when you are back with it). The
numbers are first guesses tuned only by the driver (see below); the
driver's pursuit held 1-16 m, so the bar was never tested by a hand.

## The tag

After a chase, a small tilted tag by the plane's left, under where the
near-miss plate hangs: the percent big in the numeral face on the dark
plate (gilt when flown to the end, coral when lost), and under it a cream
strip with a short word and the three parts (see "Percent match").
LINE KEPT / NO LINE use the same plate. (Until 2026-12-05 the tag carried
MATCHED / LOST IT and H-O-R-S-E letters.)

## Proof (throwaway, `scratch/ghost/`)

- Smoke: `tools/smoke.py studies/endless_flight.tscn` with no flag, with
  `--ghost-lines` on the default world, and with
  `--world=nahanni --ghost-lines`: PASS, 0 errors.
- `scratch/ghost/rec_sample.gd` recorded both samples through the real
  stick (an autopilot on the move actions, boost to roll, pull back), medium
  weight, parked on a spot the title menu's spot finder accepts.
- `scratch/ghost/chase.gd --mode=` (all on medium, real input actions):
  - `record`: parked, took off, flew 20 s, **Y** (a real key event) kept it;
    relaunched with `--ghost-line=<id>`: parked at its start, label "You";
    `pass` on it: matched.
  - `pass` on hard (approach trigger): started 150 m out, 21 m up, lift
    1.7 s later, matched; trailing it by 45 m the rule's gap stayed 1-11 m.
  - `pass` on gentle: matched, gap 1-16 m over 63 s.
  - `lose` on hard: turned away 2 s after the lift: lost 12.6 s into the
    chase, letter to you.
  - `land` on gentle: landed 76 m beside it, stopped, boost: started 1.9 s
    after the boost, matched.
  - Letters carried across the four relaunches on one ghost dir
    (hard you 1 them 1, gentle them 2).

## Stills

`captures/ghost_lines/` (git-ignored, on this PC):

- `match_1_parked.png`: Sample · Hard parked ahead with its label, from
  about 300 m (the plane itself is a small mark under the label there).
- `match_1b_ghost_three.png`: the parked ghost up close. Taken before the
  livery went pale: its body was slate then; it is now pale silver-blue
  with a sky-blue trim (`LIVERY`), not re-shot up close.
- `match_2_takeoff.png`, `lose_2_takeoff.png`: just after the approach
  start; the ghost is the small pale plane ahead, lifting.
- `match_3_chase.png`: mid-chase, trailing it by about 45 m.
- `match_4_result.png`: MATCHED with the letters (owner H).
- `lose_6_losing.png`: out of touch; the drain bar is at the screen's
  left edge there (the plane was banked hard at the edge of the view).
- `lose_4_result.png`: LOST IT (you H), under a near-miss plate.

The first round of stills showed the samples parked in the river (the
recorder had parked on the valley's lowest line); they were recorded again
from spots the title menu's spot finder accepts (dry, level turf, a clear
run), and the ghost was invisible after a pass start (behind you), which
gave the approach trigger.

## Tests likely broken

None known: the change is new files plus five lines in the study behind the
flag. Not run (prototype round).

## Not verified

- A human flying it: whether 45 m / 3 s feels fair, too loose or too tight,
  and whether the low-pass start reads (it lifts 1.7 s after you pass, so you
  are ahead of it at first and have to ease off).
- The pad's d-pad down for keep (only the key was driven).
- How the ghost reads in motion at distance in a window (stills only).
- An exported build reading `assets/ghost_lines/*.json` (the export filter
  already takes `assets/**/*.json`).

## Trail (2026-12-05)

A thin warm ribbon out of the flying ghost's tail along where it has been,
5 s long, fading to nothing at the old end, so you see the turn it is taking
and can get back on its line (`scripts/endless/ghost_trail.gd`; three hooks
in `ghost_lines.gd`: made in `setup`, stepped before each `_hud.step`).
Built from the line's rows (Catmull-Rom through the 20 Hz positions, the
ghost's own pose between rows), not per-frame samples; while peeling off the
line it lays points as it flies, and when the run ends it ages out where it
lies. Two strips in one ArrayMesh: a faint one across the wings (banks and
rolls read as a twist) and a narrower brighter core facing the eye (never
edge-on), both a little wider with distance. Unshaded, alpha, depth-tested
(hills hide it). Fades out within 10-45 m of the eye so the stretch under
your own plane doesn't paint the view. About 0.15 ms a frame headless while
it shows (grid points cached per line); nothing when no ghost flies.

Flags: `--ghost-trail=0` off, `--ghost-trail-secs=S` length (default 5).
Worth tuning (top of the script): `SECONDS`, `COLOR`, `WING_ALPHA` 0.32,
`CORE_ALPHA` 0.6, `WIDTH` 0.55 m, `CORE`/`CORE_PX` (near width, least share
of the eye's distance), `NEAR_FADE`, `TAPER`, `HEAD_IN`.
Proof: smoke passes; `scratch/ghost/trail.gd` records a line with turns and
two barrel rolls (Y, Z keys), passes and chases it, stills at 17:00 from the
chase camera, beside the ghost and from points on its line 1.5/4/7 s back.
Not verified: how it feels in motion in a hand-flown chase, against open
sky at 300-400 m off the line's axis, and over the sea.
## Guests (2026-12-05)

The rule for what of the world a line keeps besides its plane
(`scripts/endless/line_guests.gd`, header):

- Things placed by the seed (land, trees, rocks, ruins) need nothing.
- A thing that moves or comes and goes on its own clock joins as a guest:
  a node in the group `line_guests` with `line_guest_name` and
  `line_record_begin()`, `line_record_step(t, plane_pos)`,
  `line_record_end(t0) -> data or null` (plain JSON),
  `line_restore(data, t, path)` (each frame the line is out; `t` is the
  line's clock, 0 while parked; `data` is null for older lines) and
  `line_release()` (fade back to its own ways). Saved in the line's JSON
  under `guests`, by name. Lines without it load and play as before.
- A thing that should only stay out of the way keeps nothing and holds
  itself back near `path` in `line_restore`.

The guests are out from when the plane comes within 1.2 km of a parked
line's start (again only after going 1.6 km off), from a Lines-page pick
at once, and through the chase. They are put away after the result.

- **Balloons** (`endless_balloons.gd`, "Line guests"): each balloon that
  came within 600 m of the plane is kept: its cloth, size and kind, and its
  track (1 Hz while it hangs still, 5 Hz while it rocks or is bumped, with
  jolt, rock, swing, dent and shudder), so the recorder's bump plays at the
  same moment. While a line is out, the spawner puts none within 600 m of
  it and fades out the ones there. The line's own stand at the line's clock
  and fade in as they came. The player can bump them (the live springs add
  on top). Released, they fade out and the spawner carries on. The odd
  find groups (wilderness) are taped but never put back or held back, so
  finds are untouched. A 26 s line with 9 balloons: about 2.7 KB a balloon
  (the line's own rows are 34 KB).
- **Light** (`LineLight`): the sun's phase and the weather (kind, build)
  every 2 s. Put back, the day's clock eases to the line's over 2 s and
  follows its clock. The weather is held at the line's. Put away, both
  ease back over 2 s to the player's own clock and weather, which kept
  running. `--ghost-light=0` records it but never puts it back.

Proof (throwaway `scratch/ghost/guests.gd`): recorded among 10 balloons
and bumped one, kept 9. Flew away, put 6 strays by the line, chose it.
Parked: 9 restored within 0.17 m of their place at t 0, no strays, hour
back to the line's. Chase: every 0.5 s, all 9 within 0.33 m, none
missing, no strays, light following. After: none played, clock and
weather handed back. Same with a pass-by only (`--no-choose`) and with a
storm taped and fair weather at the chase (`--storm`). Bumping a restored
balloon: caught and thrown, jolt 1 m, stays on its tape. Stills:
`captures/ghost_guests/record_t8.png` and `chase_t8.png`. Clouds are not
guests and differ.
## World reactions (2026-12-05)

The world reacts to the flying ghost as to the player's plane, for the look
only. A small hook, `scripts/endless/passers.gd` (`game.passers`): a passer
`put`s its pose each frame it flies; `list()` holds the ones put this frame or
last. The ghost puts itself while it rolls, chases or peels (one line in
`ghost_lines.gd` after `_draw_pose`). The player's plane keeps its own path
through each system; the list is the rest. With none flying, each system
skips its passer work (same cost as before). `--ghost-react=0` (or
`--passers=0`) turns it off.

- Grass: `GrassReact.pass_wash` drops the passer's wash puffs on the player's
  terms (its own clock and spot; the player's `_wash` now shares `_wash_from`).
- Trees: through the same push map (trees take 40% of it), nothing new.
- Kicked grass and petals: `EndlessMotes.extra_washes`, carried on the passer's way.
- Water: the sea gets a third wake track (`ghost_points`, `ghost_count`,
  `ghost_head`, `ghost_spread` in endless_sea.gdshader, skipped while
  ghost_count < 2; EndlessSea `passer_at`, `_lay` shared with the plane's).
  Every water (rivers, ponds, sea): `WaterContact._passers_step` throws a
  rooster tail (its own emitters, made the first time) and lays foam and belly
  rings; no cushion, wingtips, sound, screen or splash events.
- Birds: a perched flock the passer comes at bursts off along its way and
  peels aside (`EndlessBirds._passer_flush`); it doesn't ride with it.
- Not followed: near misses, scoring, tree knocks, debris bursts (near-miss
  driven), the meadow coveys (`grass_birds`, a timed ration for the player's
  line), clock seeds, Peak snow furrows, cloud wakes, fish.

Proof (throwaway, `scratch/ghost_react/react.gd`, medium): a line recorded
through the real recorder low over the valley, then (`--skim`) its rows
replaced by a 4 m meadow pass past the trees and a 3 m river skim, chased
twice from 75-120 m back, passers on then off: grass puffs round the ghost
5-7 vs 0, ghost wash k up to 0.69 vs 0, water marks up to 78 vs 0, ghost
spray 361 frames vs 0, birds flushed 3-4 vs 1-2. Stills in
`captures/ghost_react/` (`on_/off_t05_near`, `t06_near`, `t10_near`). The
sea's third track was checked headless only (laid while flying, run out
4 s after); not seen in a still over the sea.

## Scrap (2026-12-05)

While a line is taped, the button held for SCRAP_HOLD (0.9 s) scraps it
(`scrap`; a coral bar fills under the recording plate, then LINE SCRAPPED); a
tap keeps it, on release. On the Lines page, Delete or X (the pad's X) arms
the selected line ("press again to delete") and the second press deletes its
file (`remove`); samples stay. Driven through the real keys
(scratch/ghost/scrap.gd); not hand-flown, the pad not pressed.
## Percent match (2026-12-05)

The H-O-R-S-E letters are gone: a chase ends with one number, 0-100%, on the
tag (big, in the numeral face), and under it a cream strip with a short word
and the three parts, e.g. `SPOT ON  trace 100 · moves 4/5 · clean`. Words:
95+ SPOT ON, 85+ MATCHED, 70+ CLOSE, else LOOSE; lost, LOST IT with the
percent earned so far out of the whole line. The Lines page shows each
line's best (`best 91%`). Nothing new on screen during the chase.

Code: `scripts/endless/ghost_score.gd` (the scorer, and the recorder's guest);
in `ghost_lines.gd` the scorer is made in `_start`, stepped in `_fly`
(`score.step(delta, t, me, game)`) and read in `_result`; bests in
`<ghost dir>/scores.json` as `{id: {best, tries}}` (`best_of(id)`). An old
`letters.json` is left on disk and never read; neither file is taken for a line.

- **Tracing, 50%.** Each frame, the nearest point of the line's own path
  from 6 s before the line's clock to 3 s after it (`TRACE_BEHIND`,
  `TRACE_AHEAD`): its distance (full credit within `TRACE_FULL` 15 m,
  smoothstep to none at `TRACE_ZERO` 45 m) and its line time (the plane's
  place along the line). Each stretch of line the plane moves on along is
  credited at that distance. So trailing the ghost costs nothing (after a
  pass start the plane trails it by 2.5-3 s for a whole flat-out line), and
  coming in behind the start neither scores nor costs. Out of the whole line.
- **Moves, 40%.** While a line is taped, a guest named `moves` (the
  line-guests contract, `line_guests.own(...)`: it needs a per-frame tick
  and a save under `guests`, which the contract already gives, and no
  ghost_lines code) keeps `[t, kind, x, y, z]` for every move the near
  misses' chain scores (`game._events.near.kind`: graze, pull-out, thread,
  canyon run, barrel roll, ...), plus a `skim` after 1 s low and fast, then
  every 4 s on (skimming is a state, not a move), and the knocks, scrapes and
  crashes as `hits`. On a chase, a move made within `MOVE_TIME` 2.5 s of a
  kept move along the line (by the plane's place on the line) and within
  `MOVE_OFF` 25 m of the line credits it: same kind in full, another kind
  `MOVE_OTHER` 0.6. Extra moves cost nothing. `MOVES_FULL` 0.8 of the credit
  counts as all of it, so the parts strip can read moves 4/5 under 100%.
- **Clean, 10%.** Each knock or scrape the recording didn't have within
  `HIT_TIME` 2 s along the line costs `HIT_COST` 0.5 (a crash all of it);
  hits within 0.75 s count once. Times the share of the line flown.
- Lines with no moves kept (all lines before this, the samples) score on
  tracing and clean only, weighed up to 100 (5/6 and 1/6).
- Only the recorded line counts: `step` takes the line's clock and adds only
  while it is within `[begin, end]` from `start(rows, moves, begin, end)`;
  now `begin` is the line's lift. The run-in lane's hookup is the `begin`
  argument in `_start`. `finish(matched)`: reaching the end with the ghost,
  the stretch the plane still has to fly (it trails) is scored as it flies
  then and the line's moves on it are left out; lost, nothing more.

Proof (throwaway `scratch/score/score.gd`, medium weight, real stick and Y
key): a 22.5 s line recorded at about 2.4 m over the valley meadow and river
from (330, 1430) south to (110, 300), kept 5 moves (graze 3.4 s, skim 7.3,
pull-out 9.8, skim 16.6, skim 20.6) and no hits. Chases (the driver lines up
220 m back at the start's height; the pass starts it 150 m out; pure pursuit
on the line, "faithful:N" = about N m of side wobble and N/4 up and down):

| chase | % | parts |
|---|---|---|
| faithful 0 | 91 | trace 100 · moves 4/5 · 1 hit (a tree the line passed) |
| faithful 2 | 100 | trace 100 · moves 4/5 · clean |
| faithful 4 | 88 | trace 100 · moves 3/4 · 1 hit |
| faithful 6 | 88 | trace 100 · moves 3/4 · 2 hits |
| faithful 9 | 83 | trace 100 · moves 3/4 · 2 hits |
| faithful 12 | 100 | trace 100 · moves 4/4 · clean |
| 40 m over the line | 13 | trace 7 · moves 0/4 · clean |
| 15-21 m off and 22 m up (26-31 m off) | 43 | trace 65 · moves 0/4 · clean |
| left at half way (LOST IT) | 45 | trace 41 · moves 2/5 · clean |
| clipped a tree 11 m off the line | 91 | trace 100 · moves 4/5 · 1 hit (vs 100 clean) |
| Sample · Hard (old, no moves), wobble 2 / 5 | 82 / 82 | trace 99 · 3 hits / 2 hits |

Stills (rendered, `captures/ghost_score/`, git-ignored): `result_faithful_2.png`
(the tag under the near-miss plate), `lines_page.png` (bests on the page).

Not verified: a hand-flown chase (the autopilot hugs the line within 2-5 m
once on it, so tracing reads 100 even at 12 m wobble; a human's numbers are
the real tuning); whether TRACE_FULL 15 m is too kind (12 m wobble still
scored 100); near-miss kinds come out differently from run to run at the
same spot (a graze one run, a pull-out the next), which MOVE_OTHER absorbs.
Tests: none known to break (no committed test reads the letters).
## Start beside it (2026-12-05)

Picking a line on the Lines page now parks the player on the ground beside
its ghost, wingtip to wingtip (13 m aside, same heading, on the flatter and
clearer side), instead of 400 m back in the air. Throttle up and both roll
and lift together. The pass-by and landing-beside starts stay for a line
met in the world without picking it.

Files: `scripts/endless/ghost_runin.gd` (the search and the run-in's
maths), one grouped section "Start beside it" in `ghost_lines.gd` (plus
small hooks in `_starts`, `_start`, `_fly`, `_guests_frame`, `park_next`),
`land_trees.gd` `near_begin`/`near_end` (builds only the tree blocks round
the strip, without waiting), the trail's cache key.

- **Taped from the ground**: both parked where it stood (row 0).
- **Taped in the air**: a run-in is made in front of it, in memory only
  (the saved file is untouched): a strip of dry, even turf found behind row
  0 (back along its way up to the 15 s limit, up to 120 m to either side,
  the strip along the way, aimed at row 0 or between), the medium plane's
  measured full-throttle roll (1.8 s, 10 m, lifting at 11 m/s), then a
  Hermite climb into row 0 with row 0's position, way and speed. The last
  1.6 s ease the pose onto row 0's. Turned down when the strip is wet,
  rough (uphill over 8% or downhill over 20%, bumps over 0.8 m) or has
  trees, rocks or ruins in it, or the climb turns over 1 rad/s, pitches
  over 0.5 rad/s, climbs over 0.5 rad, comes within 0.4 m + 12% of the
  distance (up to 8 m) of the land, passes through something standing, or
  the run-in takes over 15 s.
- **No strip**: an air start. The player is put flying 28 m behind and 12 m
  aside at row 0's speed. The ghost flies a 3 s lead-in (straight along row
  0's way, or coming in level or down onto it when that would cut the land)
  while the HUD tag counts 3-2-1 "hold straight", then GO.
- **Waiting for the player**: the ghost sits until the player rolls. On the
  ground its clock follows the player: the later of where the player's
  rolled distance and its speed fall on the ghost's roll, never back, at
  most 3x real time, held on its wheels until the player's wheels leave.
  Then it hurries to its lift (within about 0.8 s) and flies the run-in
  and the line at their own pace.
- **The line's own clock**: the flown line is the taped one with the
  run-in's rows ahead and its times moved on by `begin()`. `line_clock()`
  (`t - begin()`), `begun()` and the signal `line_begun(id)` mark when the
  recorded line starts: anything scored should count from there. The
  stay-close rule counts from the later of that and the lift + 3 s.
  Guests show the line's start state until it begins. The trail comes out
  of the ghost from the run-in's lift.
- **Cost**: the search is spread over frames at most 3 ms each
  (`SEEK_US`). Measured alone: 1.2 ms (ground line, 2 frames) to 85 ms
  (meadow line, all 747 candidates turned down, 34 frames); slowest frame
  4.1 ms. The player moves when it is done.

Proof (throwaway, `scratch/runin/`): `record.gd` taped lines through the
real Y key, `start.gd` picks one (`GhostLines.choose`) and flies it through
the real input (pilots `hand`, `late` 2 s before throttle, `weak` 0.4
throttle, `wobble` stick weave, with and without boost). All 48 runs matched.

| line | start | run-in | strip back | min clear | join dv / angle | gap run-in / join / line |
|---|---|---|---|---|---|---|
| meadow2, 19 m over the meadow | run-in | 5.0 s | 86 m | 5.5 m | 0.24 m/s, 0.4 deg | 19 / 11 / 6 m |
| river, 12 m over water | run-in | 5.8 s | 101 m | 3.7 m | 0.89 m/s, 1.4 deg | 13 / 9 / 11 m |
| narrows, 22 m up | run-in | 7.1 s | 133 m | 5.3 m | 0.22 m/s, 0.3 deg | 14 / 10 / 9 m |
| mid, 61 m up | run-in | 9.6 s | 181 m | 5.5 m | 0.66 m/s, 1.0 deg | 28 / 22 / 20 m |
| meadow, 17 m up, bumpy wet ground behind | air | 3 s | - | 11.5 m | 0.16 m/s | 43 / 28 / 28 m |
| high, by the ring, 67 m up | air | 3 s | - | 10.3 m | 0.2 m/s | 33 / 31 / 34 m |
| valley high, 221 m up | air | 3 s | - | 218 m | 0 | 31 / 13 / 12 m |
| from the ground | ground | - | - | - | - | 0 / 13 / 22 m |

Position, heading and speed match exactly at the join (the run-in ends on
row 0); "join dv" is the step in velocity between the last run-in row and
the line's own first rows, under the line's own row-to-row steps there (0.6
to 2.4 m/s). The run-in's largest step is the lift's rotation (about 1.3
m/s). Ghost and player wheels left within 0.1 s in every run (weak throttle
too).

Stills (`captures/runin/`, git-ignored): `meadow2_parked.png`,
`meadow2_parked_close.png`, `meadow2_takeoff.png`, `meadow2_join.png`,
`air_air_count.png` (the 3), `air_join.png`.

Not verified: a human flying it; the parked camera after a pick shows the
game's LANDED card (the parked launch's own); the pad; tree blocks built
for the strip on a slow machine (they are built on the workers before the
strip is checked for trees, a frame or more later).

## Land beside it (2026-12-06)

The user's ask: land next to the waiting plane, a popup asks to fly the
line, accept. Branch `worktree-agent-aefc2e091f006ccc5`.

- **It waits on the ground wherever it can.** The run-in search
  (ghost_runin.gd) now runs whenever a line parks (`park_next` ->
  `_plan_park`), not only on a Lines-page pick, spread over frames as before
  (`SEEK_US` 3 ms). A run-in found: the line is flown with it at once
  (`_apply_plan`), so the ghost stands at the start of its strip, heading
  down it. No strip: it hangs in the air at row 0 as before. Plans are kept
  per line id for the session (`_plans`), so a re-park after a chase is
  instant. The ghost isn't shown (nor startable) until the search is done
  (a few frames). A pick on the Lines page waits on the same search.
- **The offer** (`offer`, `offer_info`, `accept` in ghost_lines.gd;
  `_draw_offer` in ghost_lines_hud.gd). Shown while the ghost waits on the
  ground, the player is stopped (ManualLanding STOPPED, `can_exit()`)
  within `OFFER_R` 40 m of it, no overlay is up (pause, shop, logbook,
  photo, map, a find's reveal: all set `game.overlay`), the tree isn't
  paused, the menu isn't holding the flight, no line is being taped and none
  is chased. Rolling hides it; stopping near again shows it. A small tilted
  tag in the HUD's kit, hung below-left of the ghost on screen (or at the
  screen's left middle when the ghost is off screen), kept clear of the
  landing slip and the stop cue: the title on a dark plate with a gilt
  spine, a cream strip with its length and `best N%`, and one prompt chip,
  `Enter  fly this line` (pad: `A`). Hidden at once under the pause menu.
- **Accept: Enter, pad A.** Both are free while stopped: Space/RT roll,
  Shift/LT back up, Y/d-pad down tape a line, F/pad Y are flaps in the air
  only, and the shop opens by stopping on its strip (no key). The pad's A
  is the roll button in flight; the offer takes the press (handled) so no
  roll is asked. Accepting: a 0.22 s fade to dark, the player is set down
  beside it exactly as a Lines-page pick (`_bring` -> `_bring_now`, shared),
  a 0.35 s fade back; throttle up and both take off. Guests come out as for
  a pick.
- **Starts removed**: landing beside it and rolling again (it fired under
  the offer), and the low pass over a ghost on the ground (it took off
  unasked as you came in to land). The low pass stays for a ghost hung in
  the air (no strip), where the offer can't show.
- **No landing card for the move**: `PilotTallies.moved_parked()` marks the
  plane already stopped before the parked launch, so a pick from flight no
  longer raises LANDED +0. (Accepting the offer never did: you were already
  stopped; the slip still on screen is your real landing's.)
- **The ghost's plane is made once** at setup and kept hidden between parks
  (`_spare`): making a PlaneFigure was a 39 ms frame at the end of every
  park in flight.

Cost (headless, a line taped in flight over the meadow, the search
finishing as the plane flies on): 20-25 frames, 12-31 ms of work, slowest
slice 3.1-4.9 ms; worst whole frame during the search 9.8-14 ms against
10-15 ms flying just before it (rendered run: 12.8 vs 13.7). Not new but
worth knowing: the frame the line is kept (`keep`: file write and
`load_lines` re-reading and probing every line) is 18-29 ms.

Proof (throwaway `scratch/land/offer.gd`, medium weight, real keys):
- `full`: taped 10 s over the meadow with Y, run-in found (strip 86-101 m
  back), ghost stood on the strip; flew off 700 m; came back and landed by
  hand (glide path down, brake from 260 m, nose eased on, rolled out
  braking; 3 s roll out); the ghost stayed parked all the way in; stopped
  37 m off: offer up with the right title; Enter (a real key event): side
  by side 13.0 m aside, 0.0 along; no landing card; throttle up: both
  wheels off at 1.73-1.78 s, the same frame; chase to SPOT ON 100%. One
  rendered run stopped 77 m short and taxied in, as a hand would.
- `range`: parked 81 m back, no offer; taxied in, stopped 30 m off: offer;
  taxied past, stopped 75 m on: gone (and never shown while rolling).
- `pass`: 5 m across and 33 m over the grounded ghost: stays parked.
- `air`: a line by the ring 70 m up has no strip: hung in the air; a pass
  started it (`how: pass`).
- `hide`: Y while parked near it starts a line and hides the offer; Y again
  ends it (too short) and the offer is back; Esc opens the pause menu and
  hides it; back after; Enter takes it.
- `scratch/land/start.gd` (the Lines-page pick, run-in and air start) and
  `choose_card.gd` (no LANDED card after a pick from flight) still pass.
- Smoke: `--world=nahanni --ghost-lines` and plain: PASS, 0 errors.

Stills (`captures/land_beside/`, git-ignored): `offer.png` (the offer by
the ghost, camera turned toward it by the driver), `beside_now.png` and
`beside.png` (just after accept, and 100 frames on).

Not verified: a human landing and the pad's A; whether the stopped camera
shows the ghost without turning it (the side-on stopped view often leaves
it off screen; the driver turned the camera for the still); the ghost sits
in tall grass on meadow strips and reads small; the offer's look over other
ground and at other hours.

## Ring and window (2026-12-06)

The user's ask: a soft ring round the waiting plane; landing in it brings up
a separate window on the right, other than the post-flight card.

- **The ring** (`scripts/endless/ghost_ring.gd`, `shaders/ghost_ring.gdshader`).
  One mesh, built once per place the ghost waits (the land's height, or a
  river's water, read at each vertex: 128 segments, a 5-row band 6.4 m wide
  lifted 0.6 m, and a 4 m wall standing at the radius): a soft gold band on
  the land and a low glow standing over the grass, both fading where they
  meet the land or a blade (the depth) and breathing over 3.4 s, additive,
  unshaded. Brighter (`lit`) while the player is stopped inside. Shown only
  for a ghost waiting on the ground and shown (`ring_wanted`): not while a
  line is taped, during the accept fade, once taken (beside it), nor in a
  chase. Nothing per frame but `visible` and one parameter on a change.
- **One radius**: `OFFER_R` 55 m (was 40), and the ring is built at it, so
  inside the ring is the test.
- **The window** (`scripts/endless/ghost_offer_window.gd`) replaces the tilted
  tag by the ghost (removed from ghost_lines_hud.gd; `offer_shown()` there
  now asks the window). A cream slip from the kit, where the landing slip
  hangs (right 28, middle 0.45, slides in with `Kit.slip_in`): GHOST LINE and
  whose line it is, the title, LENGTH, BEST (or NOT FLOWN YET), and under it
  the prompt chip `Enter fly this line` (pad: `A`). Shown on `offer`, so the
  hide rules are the old popup's (overlays, pause, taping, chasing, rolling).
- **The LANDED card** (ui/landing_slip.gd) has a new `held`: while the window
  is up it isn't drawn (and its slide-in waits). Decision: rolling out of the
  ring takes the window away and the LANDED card slides back in; accepting
  drops the card for good (`summary.shown = false` in `accept`).

Proof (throwaway `scratch/ring/offer.gd`, the land lane's driver plus ring
and window checks; medium weight; real keys):
- `full`: taped in flight, flew off 700 m, landed by hand (stopped 58 m off,
  just outside: no offer), taxied in, stopped 17.8 m off: ring shown and lit,
  window up with the title, LANDED card held (shown, not drawn); Enter: card
  dropped, ring hidden, side by side 13 m aside, both lift at 1.78 s, chase
  to 100%.
- `out`: landed short (LANDED card, no window), taxied into the ring:
  window, card held; rolled on and stopped 112 m off: window gone, ring
  still shown, LANDED card back.
- `far`: landed and stopped 137 m off: no window, LANDED card as normal.
- `range`, `hide`: as before (no window while rolling, hidden while taping
  and under the pause menu, back after; Enter takes it).
- Smoke: `--world=nahanni --ghost-lines` and plain: PASS, 0 errors.

Stills (`captures/ghost_ring/`, git-ignored; `scratch/ring/look.gd`, meadow
line, ring ground spread 19 m across it): `c_*` at 16:30 and `d_*` at 07:00;
`approach` (flying in, 70 m up, 230 m out), `high` (a fixed eye off it),
`in` (stopped inside, the window). From the air it reads as a clear soft gold
loop; from the ground the band is hidden in the meadow's tall grass and the
standing glow shows as a warm band over the grass tops behind the ghost
(stronger at 07:00 than at 16:30, where it reads close to sunlight).

Not verified: a hand landing and the pad's A; night and other worlds; a
steeper slope than the meadow's 19 m spread; the ring over a lake (lakes
are the sea plane, not read: the ring would sit at the lake bed and be
hidden); the LANDED card's `held` with `--landing=old` (the old card has no
`held`, so it isn't held there). `place_lines_hud.gd` reads `summary.shown`
and may still leave room for the held card.

## Line visibility and on-the-line feedback (2026-12-06)

Asked after a chase: the line a bit more visible, and some sign you are
following it.

- **Brighter line** (ghost_trail.gd): a warmer, deeper amber
  `COLOR` (1.0, 0.74, 0.36), `WING_ALPHA` 0.32 -> 0.42, `CORE_ALPHA`
  0.6 -> 0.85, core `CORE` 0.09 -> 0.14 m and `CORE_PX` 0.0042 -> 0.006.
  `NEAR_FADE` 10-45 m -> 6-28 m: in a close chase (the ghost ~0.6 s ahead)
  the whole stretch between you and the ghost sat inside the old fade, which
  is most of why it read faint.
- **On the line** (ghost_lines.gd `on_line`, 0..1, default on): each chase
  frame, the score's own trace credit at the score's distance to the line
  (ghost_score.gd `_credit(off)`: full within 8 m, none by 35 m), times how
  nearly the plane's velocity runs along the line's way at its nearest point
  (`ON_ALIGN`: cosine 0.55 to 0.85, about 57 to 32 degrees), eased with a
  0.18 s time constant (`ON_EASE`). Zero outside the scored stretch and when
  not chasing. The trail then turns mint `LIT_COLOR` (0.5, 1.0, 0.8) and up
  to `LIT_BOOST` 45% more opaque within `LIT_NEAR` 90 m of the plane, fading
  to plain amber by `LIT_FAR` 260 m, written into the vertex colours the
  ribbon already rebuilds each frame (no new per-frame work beyond one
  distance per point).
- **`--ghost-glow`** (opt-in, ghost_glow.gd): one additive camera-facing quad
  (9 m, mint) 2.5 m behind the player's plane from the eye, its strength a
  shader uniform that swells with `on_line`. Hidden when the signal is off.

Proof (throwaway `scratch/score/score.gd`, the score lane's driver, with a
`swing` mode and `--onlog`): a recorded Nahanni line chased faithful (3 m
wobble): `on_line` 0.96-1.00 throughout once scored; swing (on the line, then
38 m off and 8 m up, every 12 s): 1.00 on, down through 0.43 at 27 m to 0.00
past 35 m, back up to 1.00, smooth both ways; loose (24-30 m off): 0.1-0.35,
trace 21. Smoke passes with `--world=nahanni --ghost-lines` (and
`--ghost-glow`).

Stills (`captures/ghost_line_feedback/`, git-ignored; rendered from the
chase camera at fixed points of the line): `before_*`/`after_*` (16:30, the
line's own light), `before_noon_*`/`after_noon_*` (`--hour=12
--ghost-light=0`), `glow_*` (`--ghost-glow`); `_onNN` in a name is
`on_line` x10. Sheets: `sheet_before_after_1630.png`,
`sheet_before_after_noon.png`, `sheet_on_vs_off.png`, `sheet_glow.png`.
Off the line the amber reads clearly thicker than before against grass and
river at 16:30, less so against bright noon grass; on it the mint stretch
reads at a glance. The glow is a small mint halo; over water it tints the
water under the plane.

Not verified: a hand-flown chase in a window (motion, how quickly the mint
reads while weaving); the moment the ghost sits straight ahead along the
camera axis (the lit stretch is then edge-on behind your own plane; the
noon on-line stills show no mint for that reason); night, sea, open sky;
GPU cost of the glow (one additive quad, not measured). The score driver's
first pick after a load sits at t 1.77 (pre-existing; the driver skips it).
Flying the line backwards should leave it dark (the heading term) but was
not driven.
