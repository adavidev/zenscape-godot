# Spec: tree polish (loop `tree-polish`)

Asked 2026-12-08. Three changes to the spruce trees, judged by the user
flying both maps: the default world (no flags) and `--world=nahanni`. The
user flies low and flat out, medium weight, on the Full preset at 1440p.

## Done looks like

1. **Close trees are calm.** Flying beside and through trees, the crowns no
   longer read as noisy or static-like. The painterly crown stays: this
   removes grain and shimmer, it does not flatten the look.
2. **Trees appear further away.** The hand-over a player notices as trees
   popping in while flying low and fast happens further out, or stops being
   visible.
3. **The woods are flyable.** Inside the dense woods the gaps between trunks
   are wide enough to fly through at speed. The woods still read as woods
   from above and from a distance. The woods' edge, groves, copses and lone
   trees keep their present density.

Each change keeps the old behaviour behind a launch flag, so the user can
A/B it on one flight.

## Lanes (all three run at once, no trunk)

| Lane | Owns | Leaves alone |
|---|---|---|
| `noise` | The crown shaders' per-pixel terms: `shaders/reference_surface.gdshader`, `spruce_paint.gdshaderinc`, `spruce_tiers.gdshaderinc`, `endless_spruce_ring.gdshader`, `endless_spruce_sprite.gdshader`; anti-aliasing of the crowns | LOD distances, placement |
| `reach` | The LOD distances and fades in `scripts/endless/land_trees.gd` and `scripts/endless/spruce_sprites.gd`, and the presets' tree distances in `scripts/graphics_preset.gd` | Crown shading, placement |
| `thin` | Placement inside dense woods: `scripts/endless/tree_plan.gd` and its C++ mirror `native/terrain_kernels/tree_cell.h` | Shaders, LOD distances |

Lanes `noise` and `reach` begin with a diagnosis: find and prove the cause
in rendered stills before changing anything.

## Leads from the scouts (leads, not findings)

- Tiers in `land_trees.gd:129-163`: full crown to DETAIL 80 m, far crown to
  FAR_CUT 200 m, mid crowns from MID_START 400 m, sprites to SPRITE_END
  1440 m with a 60 m dither, a painted canopy from 1250 m. Hand-overs are a
  per-tree screen-space dither (LOD_SPREAD 30 m, LOD_SOFT_FADE 2 m).
  `--view=` does not scale SPRITE_END.
- Near crowns: the hand-over dither is interleaved gradient noise with a
  discard (`reference_surface.gdshader:935-940`), which MSAA does not
  smooth. Painted dabs are sized by `fwidth` (`spruce_paint.gdshaderinc:68-100`,
  `spruce_tiers.gdshaderinc:73-93`). MSAA is 2x, SMAA on high-end only
  (`endless_look.gd:321-343`).
- Placement: `tree_plan.gd` `mask()` ~289 and `area()` ~470: SLOT 6 m
  lattice, TAKE_DENSE 0.95, GAP_DENSE 1.0-1.5, TOY_GAP 2.6, lanes and
  clearings (LANE 320, CLEARING_ON 0.42). The C++ in `tree_cell.h` runs by
  default (`land_trees.gd` `native_wanted()` ~385; `--trees-native=0` for
  the GDScript). Nahanni runs forest 0.35, scatter 1.3
  (`world/profiles/nahanni.gd:145-151`).

## Proof

- Smoke: `studies/endless_flight.tscn`, with no flags and with
  `--world=nahanni`.
- Rendered stills, old and new side by side from the same spots, low among
  trees, on both maps. For `noise`, a short run of consecutive frames too,
  since shimmer does not show in one still.
- `reach` and `thin`: the GPU and CPU frame time before and after on the
  same driven low pass, repeated once.
- `thin`: a low driven pass straight through dense woods, counting trunk
  hits before and after, with a little wobble on the line.
