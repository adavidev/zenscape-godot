# Spruce needles and bark

Run `python3 tools/play.py -- --no-title --world=nahanni --side-meadow --seed=1 --at=-1710,2440 --heading=0 --alt=35 --hour=8.3 --ghost-lines=0`. Add `--no-spruce-needles` for the original trees.

`python3 tools/bake_spruce_needles.py` with Pillow 11.3 bakes the branch atlas and bark tile. The near crown reads the sprays mesh's two UV sets. Zero-length boughs store the centre of the internal cone, which narrows near the camera. The geometry changes are visual only. Collisions are unchanged.

Headless import and 400-frame smoke passed. Seven matched views in the local scratch/spruce viewer. Dense shade still obscures bark. Frame cost and transitions in motion remain unverified. No known broken tests.
