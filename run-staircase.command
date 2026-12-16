#!/bin/zsh
cd "${0:A:h}" || exit 1
exec ./run-bush-plane.command --at=590,9750 --heading=0 "$@"
