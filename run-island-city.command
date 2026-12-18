#!/bin/zsh
set -u
PROJECT_DIR="${0:A:h}"
GODOT_BIN="${GODOT_BIN:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}"
LAUNCH_LOG="${TMPDIR:-/tmp}/zenscape-island-city-launch.log"

if [[ ! -x "$GODOT_BIN" ]]; then
  print -r -- "Godot could not be found at: $GODOT_BIN" | tee "$LAUNCH_LOG"
  print -r -- "Set GODOT_BIN to your Godot executable and try again."
  if [[ -t 0 ]]; then read -r "launch_reply?Press Return to close this window."; fi
  exit 1
fi

# --archipelago[=SEED]: bake a fresh group of islands (random seed unless one is
# given) into assets/islands/archipelago/ with tools/islandgen, and play on it.
# --adriatic[=SEED]: the same with the Dalmatian coast's islands (long karst
# islands in rows, the Kornati's islets, or two islands across a channel).
# Either takes a layout after the seed: --adriatic=7:dalmatian, --archipelago=:ring.
# --world-map[=SEED[:NATIONS]]: a world map of rival island nations (worldgen.js,
# 4 nations by default) baked into assets/islands/world/; wars between them.
# A bake is kept and reused when the seed, the layout and tools/islandgen are
# all unchanged since it was made (DIR/.bake-key); --rebake always bakes anew.
# A random seed (none given) always bakes.
rebake=0
for a in "$@"; do [[ "$a" == --rebake ]] && rebake=1; done
# bake SEED DIR SHAPE: run.mjs into DIR unless DIR's bake matches; prints its stats.
bake() {
  local seed="$1" dir="$2" shape="$3" key
  key="$seed|$shape|$(/bin/cat "$PROJECT_DIR"/tools/islandgen/*.js "$PROJECT_DIR"/tools/islandgen/*.mjs | /usr/bin/shasum | /usr/bin/cut -d' ' -f1)"
  if (( ! rebake )) && [[ -f "$dir/island.json" && -f "$dir/.bake-key" && -f "$dir/.bake-stats" && "$(<"$dir/.bake-key")" == "$key" ]]; then
    print -u2 -r -- "Same seed and generator as the last bake: reusing $dir (--rebake to bake anew)"
    /bin/cat "$dir/.bake-stats"
    return 0
  fi
  /bin/rm -f "$dir/.bake-key"
  local out
  out=$("$NODE_BIN" "$PROJECT_DIR/tools/islandgen/run.mjs" "$seed" "$dir" "$shape") || return 1
  print -r -- "$out" > "$dir/.bake-stats"
  print -r -- "$key" > "$dir/.bake-key"
  print -r -- "$out"
}
args=()
for a in "$@"; do
  if [[ "$a" == --world-map || "$a" == --world-map=* ]]; then
    seed="${a#--world-map}"; seed="${seed#=}"
    count=""
    if [[ "$seed" == *:* ]]; then count="${seed#*:}"; seed="${seed%%:*}"; fi
    [[ -z "$seed" ]] && seed=$(( RANDOM * 32768 + RANDOM ))
    NODE_BIN="${NODE_BIN:-$(command -v node || ls /opt/homebrew/bin/node /usr/local/bin/node $HOME/.local/bin/node 2>/dev/null | head -1)}"
    if [[ -z "$NODE_BIN" ]]; then
      print -r -- "--world-map needs Node.js (brew install node) to bake the world."
      if [[ -t 0 ]]; then read -r "launch_reply?Press Return to close this window."; fi
      exit 1
    fi
    print -r -- "Baking a world map, seed $seed"
    bake "$seed" "$PROJECT_DIR/assets/islands/world" "world${count:+:$count}" || exit 1
    args+=("--island=world")
  elif [[ "$a" == --archipelago || "$a" == --archipelago=* || "$a" == --adriatic || "$a" == --adriatic=* ]]; then
    kind="${a%%=*}"; kind="${kind#--}"
    seed="${a#--$kind}"; seed="${seed#=}"
    # SEED may carry a layout: --adriatic=7:dalmatian, --archipelago=:ring.
    want=""
    if [[ "$seed" == *:* ]]; then want=":${seed#*:}"; seed="${seed%%:*}"; fi
    [[ -z "$seed" ]] && seed=$(( RANDOM * 32768 + RANDOM ))
    NODE_BIN="${NODE_BIN:-$(command -v node || ls /opt/homebrew/bin/node /usr/local/bin/node 2>/dev/null | head -1)}"
    if [[ -z "$NODE_BIN" ]]; then
      print -r -- "--archipelago needs Node.js (brew install node) to bake the islands."
      if [[ -t 0 ]]; then read -r "launch_reply?Press Return to close this window."; fi
      exit 1
    fi
    print -r -- "Baking an archipelago ($kind), seed $seed"
    bake_out=$(bake "$seed" "$PROJECT_DIR/assets/islands/archipelago" "$kind$want") || exit 1
    layout=$(print -r -- "$bake_out" | /usr/bin/sed -n 's/.*"layout": *"\([a-z]*\)".*/\1/p' | head -1)
    print -r -- "Archipelago ($kind) seed $seed, layout ${layout:-unknown}"
    args+=("--island=archipelago")
  elif [[ "$a" != --rebake ]]; then
    args+=("$a")
  fi
done
set -- "${args[@]}"

print -r -- "Opening the island city. Launch log: $LAUNCH_LOG"
"$GODOT_BIN" --path "$PROJECT_DIR" --rendering-method forward_plus --windowed --resolution 1440x900 res://studies/island_city.tscn -- --no-title "$@" 2>&1 | tee "$LAUNCH_LOG"
launch_status=${pipestatus[1]}
# Godot can report script-load failures while returning a zero exit status.
if (( launch_status == 0 )) && /usr/bin/grep -Eq 'SCRIPT ERROR:|ERROR: Failed to load' "$LAUNCH_LOG"; then
  launch_status=1
fi
if (( launch_status != 0 )); then
  print -r -- "ZenScape stopped with an error (exit $launch_status)."
  print -r -- "Launch log: $LAUNCH_LOG"
  if [[ -t 0 ]]; then read -r "launch_reply?Press Return to close this window."; fi
fi
exit "$launch_status"
