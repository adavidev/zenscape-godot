#!/bin/zsh
cd "${0:A:h}" || exit 1
exec ./run-bush-plane.command --at=-1530,7820 --heading=0 "$@"
