#!/bin/zsh
cd "${0:A:h}" || exit 1
exec ./run-bush-plane.command --at=-290,7570 --heading=273 "$@"
