#!/usr/bin/env bash
# Script cost of the Magma Wyrm (bus profiler, module "wyrm" = wyrm.lua and
# the crosser engine) on a running rig:
#   1. idle: no crossing anywhere, 3600 ticks
#   2. one wyrm out, watched and engaged (demo "default"), over its whole
#      crossing (warning, emergence, hunt, exit), then scaled to 3600 ticks
#   3. one wyrm out, unwatched and unengaged (demo "ghost"), same
# Prints the BUS_PROF lines and writes them to <out.txt>.
#   profile.sh <out.txt>      (rig: RIG_NAME, default wyrm3, must be running)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RIG="$HERE/../rig.sh"
NAME="${RIG_NAME:-wyrm3}"
OUT="$1"
LOG="$("$RIG" log "$NAME")"
mark() { "$RIG" lua "$NAME" "log('WYRM_PROF $1 tick '..game.tick)" >/dev/null; }
run() { # label lua ticks seconds
  mark "begin-$1"
  "$RIG" lua "$NAME" "$2; remote.call('diggy-v2','bus_profile',$3)" >/dev/null
  sleep "$4"
  "$RIG" lua "$NAME" "remote.call('diggy-v2','bus_profile_dump')" >/dev/null
  mark "end-$1"
}
"$RIG" lua "$NAME" "local p=game.player; p.set_controller{type=defines.controllers.spectator}; p.teleport({0,0})" >/dev/null
run idle "log('idle')" 3600 64
run watched "local p=game.player; local i=remote.call('diggy-v2','demo_wyrm',p.index,'default'); p.teleport({i.x,i.y})" 1200 22
run ghost "local p=game.player; remote.call('diggy-v2','demo_wyrm',p.index,'ghost')" 1200 22
grep -a "WYRM_PROF\|BUS_PROF" "$LOG" | sed 's/^.*\(WYRM_PROF\|BUS_PROF\)/\1/' | tee "$OUT"
