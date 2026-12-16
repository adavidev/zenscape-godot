# Wilderness riverbank study

This camera study stages static Blender poses on the actual seed 1 river and meadow. It only runs through the capture harness. The duck ripples, wrapped light and surface grain are previews confined to this study. Grass height is reduced and valley mist disabled for visibility. The posed meshes are confined to this study.

Run from the repo root with Blender 5.2. Bake again after editing either blend. The temporary files under scratch/wildlife store triangle positions, normals and linear RGBA in separate contiguous float32 arrays, in Godot coordinates.

```sh
python3 tools/blender.py run --timeout 75 --blend art/blender/ducks/mallards.blend art/blender/wildlife/bake.py
python3 tools/blender.py run --timeout 75 --blend art/blender/elk/bull.blend art/blender/wildlife/bake.py
python3 tools/drive.py art/blender/wildlife/stage.gd --rendered --timeout 155 --log scratch/wildlife/morning.log -- --out=scratch/wildlife/morning --views=ducks,elk,flock,leap,portrait,rest,start,wide,bend --hold=60 --win=1600x900 --full-size --scene-args --no-title --no-wildlife --world=wilderness --seed=1 --at=720,480 --hour=8.0 --grass-tall=1.65 --valley-mist=0 --day=0 --preset=full --grass-level=ultra --render-scale=1 --dynamic-res=0 --msaa=4 --ghost-lines=0
```

For backlighting, change the hour to 16.5 and the output folder to scratch/wildlife/late. Check the bank sightline and ripple height if terrain or river generation changes.

## Live encounters

Wilderness and its region of Three Regions now stream seeded groups near the active camera. The static study above only creates its own posed meshes. For an isolated studio capture, add `--no-wildlife` to the scene arguments. Either explicit `--elk=x,z` or `--ducks=x,z` also disables automatic placement for the whole run.

Launch either route from the root with `python3 tools/play.py --no-pull --` followed by the flags below. Neither uses a fixed animal position.

- Meadow herd — `--no-title --world=wilderness --seed=1 --at=1677,510 --heading=0 --alt=6 --hour=8 --day=0`
- River flock — `--no-title --world=wilderness --seed=1 --at=581.93,580.18 --heading=56.31 --alt=6 --hour=8 --day=0`

Both routes were checked in rendered flight. On the meadow route, headless Godot reported 400 completed frames then hung during shutdown even with `--no-wildlife`. The river smoke check exited normally.
