#!/bin/zsh
# The Drums, on a low pass from the south.
set -eu
cd "${0:A:h}"
exec python3 tools/play.py --no-pull -- --no-title --world=wilderness --seed=1 \
    --split-coast --cliff-geometry --cliff-material --coast-shelves --coast-kit --last-meadow --drums \
    --at=2438,7578 --alt=19 --heading=3.01 --hour=8.33 --day=0 --sun-bearing=68 --dawn-clarity=0.68 \
    --mood=alpine_morning --weather=shower --weather-local-light --weather-build=0.9 \
    --weather-offset=45600,12160 --weather-wet=0 --weather-pace=0.3 \
    --rain-air=0.86 --rain-fibres=0.95 --rain-sigma=0.0013 \
    --cloud-cover=0.58 --cloud-clock=49 --preset=full --key=1.35 --fill=1.34 --haze-end=0.48 "$@"
