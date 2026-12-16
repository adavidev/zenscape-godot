#!/bin/zsh
# Fly north from the flower meadow through the two headlands.
set -u
cd "${0:A:h}"
if [[ -n "${GODOT_BIN:-}" ]]; then export GODOT="$GODOT_BIN"; fi
exec python3 tools/play.py --no-pull -- --no-title --world=wilderness --split-coast --seed=1 \
    --at=1446,4140 --alt=7 --heading=2.4 --hour=9.65 --day=0 --preset=full --weather=off \
    --peak-sun=off --cloud-cover=0.68 --mood=alpine_morning --grass-tall=2.6 --grass=1.25 \
    --grass-silver=0.36 --meadow-sat=0.98 --meadow-yellow=0.16 --meadow-value=0.85 "$@"
