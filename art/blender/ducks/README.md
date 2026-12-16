# Mallard pair

Open `mallards.blend` and jump to the timeline markers. The Blender poses use constant keys at frames 1 (drift), 20 (alert), 40 (running launch) and 60 (flight). These are pose studies. For the looping animations used in flight, run the exporter below.

The Drake and Hen collections each have one root empty. Forward is +X, up is +Z, and the root sits on the water at rest. Both roots have a Y offset for inspection. Keep the hen's 0.934 scale when centering. In flight, bill-to-tail and wingspan are 0.612 m and 0.940 m for the drake, 0.571 m and 0.878 m for the hen.

Body, neck, head, wings and feet have separate pivots. The folded and spread wings switch via scale 0/1. When exporting a pose, omit inactive wings before applying transforms. The folded drake and hen use 4,953 and 5,066 visible triangles respectively, rising to 7,829 and 7,942 in flight. Retain the corner color attribute `Plumage` on the shared material. The thin paint markings are open surfaces.

To rebuild from the repository root with Blender 5.2, run the following commands. The first overwrites the editable source. The second renders all four poses in a temporary studio under `scratch/duck_art/`.

```
python3 tools/blender.py run --timeout 90 --factory art/blender/ducks/mallards.py
python3 tools/blender.py run --timeout 180 --blend art/blender/ducks/mallards.blend art/blender/ducks/proof.py
```

## Animated pair

Run `python3 tools/blender.py run --timeout 90 --blend art/blender/ducks/mallards.blend art/blender/ducks/motion.py` from the repo root. This rebuilds local `drake.glb` and `hen.glb` alongside the script, leaving the source study intact. Copy both into the game after regeneration.

Each bird uses one skinned surface with vertex colors and 13 joints. A pair of wrist joints flexes the primary feathers, and ankle joints rotate the webbed feet independently of the leg. Unused wing forms shrink inside the torso. The GLB faces +X with +Y up and its root sits at the waterline. The hen's smaller scale is already baked in.

| Clip | Loop in seconds | Motion |
| --- | ---: | --- |
| drift | 4.00 | Paddle, glance and bob |
| alert | 1.00 | Lift the neck and scan |
| launch | 0.30 | Two alternating kicks and two wingbeats |
| flight | 0.16 | One full wingbeat with wrist flexion |

All clips loop in place. The launch includes breast lift while the root stays at the water surface. Raise the root as the bird takes flight. The drake's wings reach approximately 19 cm below the root at the bottom of a flight stroke.

Blender reimport confirmed the folded drake is 20–21 cm across and the flying wingspan reaches 94.5 cm. The hen reaches 88.2 cm. The exporter checks loop seams, clip names, colors and surface count.

## River encounter

Copy the two GLBs into `assets/models/wildlife/`, then run `python3 tools/godot.py --import`. The optional `--ducks=x,z` places a group of four on open river or pond water. Leave several metres of clear water upstream for the running takeoff. The birds react to predicted low aircraft passes and reset once the flock and its home are out of sight.

For a low pass over the seed 1 Wilderness river, run from the repository root.

```sh
python3 tools/play.py --no-pull -- --no-title --world=wilderness --seed=1 --at=624.37,551.89 --heading=56.31 --alt=10 --hour=8 --day=0 --valley-mist=0 --ghost-lines=0 --ducks=722,482 --preset=full
```

Set `--alt=58` to pass overhead without disturbing them. The encounter has no collision response or landing animation.
