#!/bin/zsh
# Start in flight facing the Tarn Falls aqueduct. U marks a run, I retries.
cd "${0:A:h}" || exit 1
exec ./run-endless-flight.command --no-title --world=wilderness --seed=1 --at=400,-3018 --alt=12 --heading=90 --falls-crossings --eruptions "$@"
