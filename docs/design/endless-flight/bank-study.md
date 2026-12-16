# Wilderness shoreline study

Run `python3 tools/play.py --no-pull -- --no-title --world=wilderness --seed=1 --at=4,37 --alt=17 --hour=6.92 --day=0 --bank-study --grass-level=ultra`. Omit `--bank-study` for the default.

The ground shader varies the painted margin and adds damp gravel and short turf. Near grass workers place decorative cobbles, sedges and rushes on the cell grid. They fade over 34–52 m. Physical terrain, collision and water levels are unchanged. The raised lip between inlet and sea remains visible.

Headless import, 400-frame smoke and streamed instance checks in three places passed. Eight matched views in local `scratch/banks/index.html`. Flight cost and transitions in motion remain unverified. No known broken tests.
