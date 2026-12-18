#!/bin/zsh
# North to Nahanni. Pass --heading=180 to face Amberlands instead.
cd "${0:A:h}" || exit 1
exec ./run-endless-flight.command --no-title --world=three_regions --seed=1 "$@"
