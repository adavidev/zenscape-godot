# Handoff: Nahanni survey map

## What's built
- **The bake** comes from the real generator. `tools/harness/survey_dump.gd` runs headless with `--world=nahanni` and samples heights and river/pond water every 8 m on worker threads; its spot check against the game's field passes with a 0.000 m difference. It counts the real trees, built block by block as the game builds them natively, every 16 m (38,307 trees), and lists the placed sites in play, the falls the game dresses (FinFall0, ValeFall0) and the start.
- **`tools/map_survey.py`** draws from that dump. The dump plus the bake takes about 2.5 min; with `--from-dump scratch/survey_nahanni` the bake alone takes about 45 s. It writes:
  - `assets/ui/map/land_nahanni.png`: 3072 px over x -5120..5120 and z -4560..5680, 3.33 m a px. It shows height tint, hill shade, contours every 25 m (firm every 250 m), lakes, rivers, ponds, and a tree-density wash.
  - `assets/ui/map/open_nahanni.png`: the open-ground layer, 1536 px, hatched orange. Open ground means: slope under 0.1 over about 24 m, 24 m from water, almost no trees, 250 m past any placed site's clear, 200 m from a fall and 150 m from the start (about 1.0 km² in all).
  - `scripts/endless/ui/map_land_nahanni.gd`: the box, the start and the places.
  - Both pictures' `.import` files are committed with mipmaps on (as `land_seed1.png.import`), so the whole-map view doesn't shimmer. The bake doesn't write them; keep them on a rebake.
- **The map page** (`scripts/endless/ui/map_page.gd`) draws the survey when the world at Nahanni's start is `nahanni` on seed 1 (`--world=nahanni`). Other worlds are unchanged (the seed-1 picture, or bare paper).

## The page on Nahanni
- The land picture over the survey's box, the open-ground layer when on, the places' glyphs and names (henges `rock`, aqueducts `arch`, cathedral `temple`, gorge ruins `ruin`, falls `falls`), numbered pins, the plane, north and scale.
- A crosshair on the frame's middle (the cursor) and a chip top left: its world x, z and the ground's height (`field.height`). An "OPEN GROUND" chip beside it while the layer is on. The sheet's tag reads NAHANNI.
- Zoom runs from the whole box down to one picture pixel at 2.5 screen px (about 0.75 px a metre in a 1440x900 window).

## Controls (the map open: M or the pad's View)
| | keys | pad |
|---|---|---|
| pan | arrows / WASD / mouse drag | left stick |
| zoom | Q E, - =, wheel | LT RT |
| pin at the cursor | P | A |
| remove the pin nearest the cursor | X | X |
| open ground on/off | O | RB |
| centre on the plane | C | Y |
| close | M, Esc | B, View |

None collide with the page's keys. In flight O is photo mode, but the map takes every key while it is up (its `_input` runs before the scene's `_unhandled_input`), so O on the map only toggles the layer; the driver checks photo mode stays shut.

## Pins
`user://map_pins.json`, on this PC `C:/Users/Tenut/AppData/Roaming/Godot/app_userdata/ZenScape — Landscape Sandbox/map_pins.json` (the game's own user folder, shared by every checkout). `{"note": ..., "pins": [{"n", "world", "x", "z", "y"}]}`: world x and z in metres (north is -z), y the ground's height there. Every drop prints `map: pin N at x, z (ground y m)`; a removal prints `map: pin N removed`. Numbers count up per world from the highest left.

## Checked
- Pad View opens and closes the map on Nahanni through `Input.parse_input_event` (the real path); stick pans; Q/E zoom; O and RB toggle; P and pad A drop, pad X removes the nearest; the file holds what was dropped, with the field's height.
- The plane placed at the start's river, the gorge head, Fin falls and the Great ring: its mark lands on the same picture uv as the world point (to 0.0005), and the stills show it on the river, the gorge, the falls' glyph and the ring's glyph.
- The default world: the smoke passes and the seed-1 path is untouched (every survey branch is behind `survey`); no still of it was taken.
- Driver: `scratch/map_nahanni.gd` (uncommitted, `python tools/drive.py scratch/map_nahanni.gd --rendered`), 20 checks pass. It backs up and restores the real pin file.
- The pictures load on a thread 2 s after the page enters the tree (retried until the world stands).

## Open
- The rivers' edges are stair-stepped when zoomed in: the bake samples water every 8 m. A finer water pass in `survey_dump.gd` would smooth them (rebake).
- Not tried with a real pad in hand; the events were injected.
- Pins can't be named or moved; there is no list of them on the page.

## Rebake
`python tools/map_survey.py`, then `python tools/godot.py --import`.
