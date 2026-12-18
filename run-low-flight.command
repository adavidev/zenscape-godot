#!/bin/zsh
cd "${0:A:h}"
exec python3 tools/play.py --no-pull -- --no-title --seed=1 --at=-3275,1960 --heading=90 --alt=8 --hour=15 --low-flight "$@"
