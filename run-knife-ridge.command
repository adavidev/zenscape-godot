#!/bin/zsh
cd "${0:A:h}" || exit 1
exec ./run-bush-plane.command --at=-860,9860 --heading=0 "$@"
