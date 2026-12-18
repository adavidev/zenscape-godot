#!/bin/zsh
# Double-click for the combined study, or pass base, A, B, or C.
set -eu
cd "${0:A:h}"
case "${1:-C}" in
    base) flags=() ;;
    A) flags=(--cliff-geometry) ;;
    B) flags=(--cliff-material) ;;
    C) flags=(--cliff-geometry --cliff-material) ;;
    *) echo "Usage: $0 [base|A|B|C] [game options...]" >&2; exit 2 ;;
esac
if (( $# )); then shift; fi
exec ./run-split-coast.command "${flags[@]}" "$@"
