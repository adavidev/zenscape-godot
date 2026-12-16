#!/bin/zsh
# Compare additions to the refined Split Coast. Double-click for both.
set -eu
cd "${0:A:h}"
case "${1:-C}" in
    base) flags=() ;;
    A) flags=(--coast-shelves) ;;
    B) flags=(--coast-kit) ;;
    C) flags=(--coast-shelves --coast-kit) ;;
    *) echo "Usage: $0 [base|A|B|C] [game options...]" >&2; exit 2 ;;
esac
if (( $# )); then shift; fi
exec ./run-split-rock.command C "${flags[@]}" "$@"
