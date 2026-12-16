#!/bin/zsh
cd "${0:A:h}" || exit 1
exec ./run-bush-plane.command --at=661,7498 --heading=98 "$@"
