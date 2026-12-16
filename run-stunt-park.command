#!/bin/zsh
# Fly the Western Isles in Stunt Park. The previous challenge remains available.
set -eu
cd "${0:A:h}"
case "${1:-}" in
    crossing) shift; exec ./run-endless-flight.command --no-title --world=three_regions --seed=1 --bush-plane --at=-537,7800 --heading=0 --alt=48 "$@" ;;
    ravine) shift; set -- --at=1100,3030 --alt=22 --heading=113 "$@" ;;
    arch) shift; set -- --at=2130,5820 --alt=17 --heading=0 "$@" ;;
    basin) shift; set -- --at=3210,3095 --alt=16 --heading=270 "$@" ;;
    keep) shift; set -- --at=1990,6960 --alt=49 --heading=90 "$@" ;;
    dive) shift; set -- --at=1460,1502 --alt=205 --heading=0 "$@" ;;
    skylight) shift; set -- --at=1440,1780 --alt=16 --heading=0 "$@" ;;
    crown) shift; set -- --at=1920,1230 --alt=24 --heading=270 "$@" ;;
    drums) shift; set -- --at=938,1528 --alt=19 --heading=3.01 "$@" ;;
    meadow) shift; set -- --start-parked --at=2070,6220 --heading=238 "$@" ;;
    gates) shift; set -- --at=2533,2740 --alt=17 --heading=348 "$@" ;;
    festival) shift; set -- --at=4050,4600 --alt=108 --heading=0 "$@" ;;
    fold) shift; set -- --at=2570,2780 --alt=55 --heading=350 "$@" ;;
    strand) shift; set -- --at=3550,4560 --alt=14 --heading=0 "$@" ;;
    split) shift; set -- --at=1446,4140 --alt=7 --heading=2.4 "$@" ;;
esac
exec python3 tools/play.py --no-pull -- --no-title --world=stunt_park --seed=1 \
    --hour=9.28 --day=0 --sun-bearing=96 --mood=alpine_morning \
    --weather=off --cloud-cover=0.66 --cloud-clock=49 --cloud-lighting \
    --preset=full --key=1.04 --fill=1.04 --haze-end=0.82 "$@"
