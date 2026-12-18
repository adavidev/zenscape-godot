# Five places in Three Regions

Prototype five permanent terrain features using the existing piece system.
Keep the old home and crossings accessible. Use layout seed for variation.
Each terrain lane owns its new files. Supply a static rows(layout_seed: int)
returning an Array of piece dictionaries, plus a seed 1 approach and heading.
Use a local profile hook after the high meadow rows for proof. Leave the
hook uncommitted for integration by the parent.

- north lane, scripts/endless/world/north_places.gd and its new shapes.
  Grass Bowls in eastern Wilderness and Split Mountain in Nahanni.
- south lane, scripts/endless/world/south_places.gd and its new shapes.
  Knife Ridge and the Staircase in Amberlands. Keep the cliff drop intact.
- integration checkout, Hidden Lake west behind High Meadows. Raised shores,
  skimmable water and island. Try existing waterfall dressing if it fits.
- Integrate all five with direct starts, smoke, flight checks and visual review.

Smoke studies/endless_flight.tscn in three_regions, use scratch drivers for
actual flight or wheel input, and inspect short watchdog captures one window
at a time with --no-title. No committed tests. Default iteration cap.
