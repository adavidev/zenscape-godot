# Bull elk

Open `bull.blend` in Blender 5.2. The bull faces +X, Z up, in metres. Its alert silhouette is 2.83 m long, 1.04 m across the antlers and 3.16 m tall. Select `Bull | FK` in Pose Mode. The frame markers are 1 (alert), 20 (bolting) and 40 (leaping). The leap includes 0.71 m of armature lift. These are pose studies. For looping movement and flight reactions, see the animated copy below.

There are 19 bones, 12,600 skin triangles and 7,396 detail triangles. Preserve the linear `Coat` color attribute on both meshes during export. The body uses point colors and the details use corner colors. Small glossy features use separate materials. The Blender rig uses preserve volume, so check shoulder and hip deformation when exporting to a linear-skinning runtime.

Rebuild from the repository root with `python3 tools/blender.py run --factory art/blender/elk/bull_build.py -- proof`. This overwrites the editable scene, checks weights and prints hoof heights. The proof renders under `scratch/elk_art/` include a temporary meadow and rock excluded from the model. Omit `-- proof` to skip the renders.

## Flight animations

Run `python3 tools/blender.py run --timeout 90 --blend art/blender/elk/bull.blend art/blender/elk/motion.py` from the repo root. This overwrites the editable `animated.blend` and creates a local `animated.glb` for copying into the game. The original study stays untouched. The animated copy adds two ear bones, uses linear skinning and combines all colors into one mesh surface.

Choose an action in the Blender Action Editor and set the playback range to match. All five start on frame zero at 60 fps and repeat their first pose at the end. Advance the animal externally at the matching speed for planted hooves.

| Action | Last frame | Seconds | Speed (m/s) |
| --- | ---: | ---: | ---: |
| idle | 300 | 5 | 0 |
| graze | 360 | 6 | 0 |
| stroll | 72 | 1.2 | 1.2 |
| alert | 150 | 2.5 | 0 |
| bolt | 30 | 0.5 | 9 |

The GLB faces +X with +Y up. Set the clips to loop in the player and crossfade into alert for the head lift. Ground contact assumes a level surface. The study's leap remains a separate pose.

The first pass checked each loop boundary on the evaluated mesh in Blender. All seams were under 0.001 mm. Over a full stroll the lowest point stayed 1.34 mm above ground, and a gallop reached 229 mm of clearance.

## Interactive meadow prototype

Copy the exported `animated.glb` to `assets/models/wildlife/bull.glb` and run `python3 tools/godot.py --import`. To fly toward one bull in the seed 1 meadow, use the following launch from the repo root.

```sh
python3 tools/play.py --no-pull -- --no-title --world=wilderness --seed=1 --at=709,550 --heading=0 --alt=12 --hour=8 --day=0 --valley-mist=0 --ghost-lines=0 --elk=713,464 --grass-tall=1.65 --preset=full
```

The optional `--elk=x,z` places one animal on open land. The low pass should send it running to the right. Try `--at=694,550 --alt=14` for an alert without a bolt, or `--alt=80` for a quiet pass. The camera alone cannot startle it. The bull follows the terrain with a body tilt and probes routes for water, steep slopes and obstacles. Individual feet have no terrain IK. No collision damage, jumping or population spawning is enabled.
