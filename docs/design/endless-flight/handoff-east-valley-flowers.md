# East valley flower fields (Nahanni)

Placed flower fields: wide fields of one existing flower kind, laid along a
spine, that override the hashed drifts. Two on `--world=nahanni`, both in the
east valley: magenta cosmos on the river's north bank at the mouth (from the
main valley's edge at about 420,-520 into the narrowing at 1060,-730), and
poppy on the east bank of the open reach below the bend (2150,-2150 down to
the lake shore at 2620,-2560).

## What changed

- `scripts/endless/world/profiles/nahanni.gd`: `FLOWER_FIELDS` table and
  `flora["flower_fields"]` (flora area only; nothing in the land, rock, trees
  or megaliths).
- `scripts/endless/endless_patch.gd`: `bloom()` keeps its drift rule, then
  `_field()` puts the fields over it at the drift's warped point (the 30 m warp
  rags the edges). `field_rows` turns the profile rows into pieces,
  `set_fields` stores them and their box, `field_values` reads a per-row value
  (paint, keep) for each piece.
- `native/terrain_kernels/grass_cell.h`: the same rule in `Patch::bloom` /
  `Patch::field`, config `bloom_fields` (the pieces) and `bloom_field_keep`
  (each piece's keep), and a bound `bloom_check(x, z)` for parity checks.
  A cell over a field builds a small grid of the keep cap (`field_cap`, read
  bilinear by `field_at`) and caps each flower try's keep with it.
- `shaders/endless_patch.gdshaderinc`: `ep_bloom_field` (ep_bloom plus the
  field weight and that piece's paint), with the field loop behind
  `#ifdef EP_FLOWER_FIELDS` so other includers get no new uniforms.
  `shaders/endless_ground.gdshader` defines it, and holds a field's colour
  under and past its drawn flowers and from up high (`FIELD_SOLID`,
  `FIELD_HIGH`, `FIELD_WASH`, `FIELD_UNDER`, scaled by the row's paint);
  drifts paint as before.
- `scripts/endless/endless_grass.gd`: reads the flora rows, `--flower-fields=`
  and `--flower-field-keep=`, sends the pieces, keeps and paints to the native
  config and the ground's uniforms (`_field_uniforms`; the dry-land copy syncs
  them on its own), `FIELD_KEEP` 0.35, `NATIVE_VERSION` 7, and a warning when
  the kernels are older than 7.

Pollen (`flower_pollen.gd`) and petals (`endless_motes.gd`) call
`Patch.bloom`, so they see the fields with no change of their own.

## Flags

- `--flower-fields=0`: no fields (drifts as before).
- `--flower-field-keep=X`: the share of flower tries kept inside every field
  (overrides each row's keep; default 0.35 for rows without one). 1 keeps
  every try, as the first pass did.
- The fields need the drifts on: `--no-drifts`, `--flower-drifts=0` and
  `--no-flowers` turn them off too.
- `--flower-field-more` from the first pass is gone.

## Row format

```gdscript
{"spine":[Vector3(x, z, half_width), ...], "kind":"magenta", "heart":1.3, "feather":45.0,
	"paint":1.0, "keep":0.35}
```

Each span of the spine is a tapered band, full inside half-width less
feather, fading to nothing at the half-width. The weight is `heart` at the
spine down to 0.65 of it at the edge, thinned to 0.7 where the drifts' clumps
are thinnest. Kinds: buttercup, daisy, poppy, lupine, pink, magenta,
dandelion (`EndlessPatch.FIELD_KINDS`). At most 16 spans across all fields
(the shader's arrays). A heart over 1 makes the field win over every drift.
`paint` (optional, 1) scales the ground's field colour; `keep` (optional)
caps the share of flower tries kept, easing from 1 at the field's edge to
the keep at its full width.

## Native version

`ZenScapeGrass::version()` 6 to 7 in `native/terrain_kernels/grass_cell.h`
(and `NATIVE_VERSION` 7 in `endless_grass.gd`); the second pass changed the
config but kept 7. This is the grass class, not the land field: if the
rockslide lane bumps `land_field.h`'s own version the two don't collide. If
it also bumps ZenScapeGrass, take the higher number in both places. DLLs were
rebuilt in this worktree only (both targets, after the last C++ change);
main's `bin/` needs a rebuild after the merge (an old v6 DLL paints the
fields but grows no field flowers, with a warning).

## Cost

Measured held still, 1440x898 at 3D scale 0.75, 16:30
(`scratch/field_views.gd`, GPU ms, two on/off pairs run one window at a time):

| view | on a | off a | on b | off b | delta a / b |
|---|---|---|---|---|---|
| mouth from 300 m | 4.65 | 4.66 | 4.72 | 4.72 | 0.0 / 0.0 |
| mouth from the main valley | 8.17 | 8.36 | 8.25 | 8.33 | -0.2 / -0.1 |
| mouth skimmed, 5 m | 10.29 | 9.40 | 10.31 | 9.18 | +0.9 / +1.1 |
| mouth, 12 m (pollen view) | 10.76 | 9.87 | 10.89 | 9.61 | +0.9 / +1.3 |
| reach from 300 m | 8.27 | 8.20 | 8.29 | 8.30 | +0.1 / 0.0 |
| reach from 70 m | 9.40 | 9.11 | 9.44 | 9.17 | +0.3 / +0.3 |
| reach skimmed | 10.29 | 9.68 | 10.25 | 9.49 | +0.6 / +0.8 |
| reach, 12 m (pollen view) | 11.15 | 10.89 | 11.09 | 10.50 | +0.3 / +0.6 |

First pass: +3.5 to +4.5 ms skimmed. Identical runs move about 0.3-1 ms.

Where the cost was: the full flower plants within about 30 m (their
instances and vertices). The delta was the same at render scale 0.5 as at
0.75, so not fill or overdraw; thinning the far plants saved nothing;
shortening the full-plant range cut 1-2.3 ms. The field kept nearly every
flower try (3.4 a square metre), as a drift's heart does, over the whole
field. Now a field keeps 0.35 of its tries (the cap is the same for every
kind, so a kind's own packing doesn't change it); the paint under the flowers
fills the gaps, and the skimmed stills still read full.

The shader test is a box check, then up to 6 segment distances, only in the
flower branch.

## Why poppy, not lupine, on the reach

Lupine read green from 70 m and thin when skimmed. Near the camera the grass
tufts get no drift colour (only far-ring tufts are washed with it), and a
lupine plant is mostly green stalk with a small violet head, so the drawn
flowers read as green grass while the painted ground beyond is violet: a seam.
From height, violet mixed with green reads grey. A stronger paint (1.5) and
more kept tries (0.6) made it violet from height but still sparse up close,
with a stark seam, at +1.55-1.8 ms. Tried instead: buttercup (yellow, hidden
under the grass when skimmed), daisy (beige, read as dirt from height), poppy
(orange-red from 300 m and 70 m, full when skimmed). Poppy was kept.

## Proof

- Smoke: `python tools/smoke.py studies/endless_flight.tscn -- --world=nahanni`
  and without `--world` both pass, 0 errors.
- Parity (`scratch/bloom_parity.gd`): GDScript `Patch.bloom` vs native
  `bloom_check`, 60,000 points inside, at the edge of, near and far from the
  fields: identical weight and kind at every point.
- Stills at 16:30, fields on and off, side by side in
  `scratch/fv5/sheet_on_off.png` (`scratch/fv5/*_on_a.png`, `*_off_a.png`):
  each field from 300 m, the mouth from the main valley, the reach from 70 m,
  each skimmed, and each from 12 m.

## Tests

No committed test reads these. `test_ground_look.gd` fails on
"reference_surface adds no varyings: 16 declarations"; that is in
reference_surface.gdshader, which this round doesn't touch.

## Not verified

- Pollen: wisps spawn over the fields at the held views, but nothing checked
  which spot each came from. They read the same `Patch.bloom` that matches
  the C++.
- Shader parity is by construction (the same lines), not by a check; the
  stills show the paint and the flowers in the same places.
- From 70 m the poppy paint beyond the near flowers reads a stronger orange
  than the drawn flowers in front; a softer seam than lupine's, still there.
- Not flown by hand, and no frame log from a real flight; the costs are held
  views.
- The GDScript fallback grower (no native kernels) has the field rule but not
  the keep cap, so it grows every try inside a field.
- Mac kernels not built.
