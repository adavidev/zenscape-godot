#!/bin/zsh
cd "${0:A:h}" || exit 1
exec ./run-endless-flight.command --no-title --world=three_regions --seed=1 --bush-plane --at=-1443,7880 --heading=0 --alt=18 --hour=17.8 --night=1 "$@"
