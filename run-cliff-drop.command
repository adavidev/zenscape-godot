#!/bin/zsh
# A short run off a natural shelf in Amberlands. Back up for a longer run.
cd "${0:A:h}" || exit 1
exec ./run-bush-plane.command --at=-57,9398 --heading=270 "$@"
