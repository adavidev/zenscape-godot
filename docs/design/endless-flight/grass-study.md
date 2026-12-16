# Wilderness grass study

Run `python3 tools/play.py --no-pull -- --no-title --world=wilderness --seed=1 --at=732,418 --heading=0 --alt=7 --hour=8.6 --grass-level=ultra`. Add `--no-grass-study` for the original blades and seed heads.

The default changes the fine grass mesh and its material across worlds. SkyIslets sets it before shader folding. The extra blade segment allows twist. A stalk and masked oat share the tuft's wind and contact motion. The far ring and ground are unchanged. Rebuild the packed blade and oat data with `python3 tools/bake_meadow_grass.py` and Pillow 11.3.

Headless import and 400-frame smoke passed. Matched Wilderness views in local scratch/grass/index.html. The near mesh adds triangles and a discard path. Flight frame cost and shimmer at speed remain unverified. No known broken tests.
