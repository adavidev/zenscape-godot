#!/bin/zsh
cd "${0:A:h}" || exit 1
exec ./run-endless-flight.command --no-title --world=three_regions --seed=1 --bush-plane --at=800,1940 --heading=0 --alt=70 "$@"
