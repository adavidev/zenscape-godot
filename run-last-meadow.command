#!/bin/zsh
# Start on the grass facing the sheltered bay.
set -eu
cd "${0:A:h}"
exec python3 tools/play.py --no-pull -- --no-title --world=wilderness --seed=1 \
    --split-coast --cliff-geometry --cliff-material --coast-shelves --coast-kit --last-meadow \
    --start-parked --at=2070,6220 --heading=238 --hour=8.5 --day=0 --preset=full \
    --weather=off --sun-bearing=176.182379 --mood=alpine_morning --dawn-clarity=1.0 \
    --cloud-cover=0.41 --cloud-clock=49 --cloud-lighting --valley-fog=0.3 --valley-mist-density=0.06 \
    --fill=1.65 --light-follow=0.88 --haze-sun=0.14 --haze-end=1.07 \
    '--sea-set=path_break:0.87;glitter:1.42;glitter_filter:0.55;fresnel_power:8.5;distant_glitter:1.45' \
    --grass-tall=0.82 --grass=1.20 --flower-head=1.8 \
    --meadow-sat=1.0 --meadow-yellow=0.0 --meadow-value=0.84 --wind-blades=0.12 --grass-kick=0.15 "$@"
