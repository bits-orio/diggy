#!/usr/bin/env bash
# noise-attacks.sh <label> [seconds] [tuning]: build the stress world
# (demo_perf) on a rig named "perf", set the noise rule (default, or "tuned"
# for option N6), run for <seconds> of game time (default 300) and count the
# noise attacks by kind. Output in .run/perf/attacks-<label>.txt.
set -uo pipefail
cd "$(dirname "$0")"
S="$(cd ../../.. && pwd)/.run/perf"; mkdir -p "$S"
secs="${2:-300}"; tuning="${3:-}"
./rig.sh stop perf >/dev/null 2>&1
./rig.sh start perf 1280x720 | tail -1
./rig.sh lua perf 'log("WARM")' >/dev/null 2>&1
if [ -n "$tuning" ]; then
  ./rig.sh lua perf "remote.call(\"diggy-v2\",\"noise_tuning\",\"$tuning\")" >/dev/null 2>&1
fi
./rig.sh lua perf 'local p=game.player; if p.character then p.character.destroy() end; p.set_controller{type=defines.controllers.god}; remote.call("diggy-v2","demo_perf",p.index); log("NOISE_T0 "..game.tick)' >/dev/null 2>&1
./rig.sh record perf "$secs" "$S/attacks-$1.mp4" >/dev/null 2>&1
./rig.sh lua perf 'log("NOISE_T1 "..game.tick.." machines "..game.player.surface.count_entities_filtered{name={"burner-mining-drill","stone-furnace"}})' >/dev/null 2>&1
log="$(./rig.sh log perf)"
t0=$(grep -a "NOISE_T0" "$log" | sed 's/.*NOISE_T0 //' | tail -1)
t1=$(grep -a "NOISE_T1" "$log" | sed 's/.*NOISE_T1 //; s/ machines.*//' | tail -1)
left=$(grep -a "NOISE_T1" "$log" | sed 's/.* machines //' | tail -1)
{
  echo "label=$1 tuning=${tuning:-default} ticks=$t0..$t1 ($(( (t1 - t0) / 60 )) s of game time)"
  echo "attacks: $(grep -a -c 'noise attack' "$log")   machines left: $left of 345"
  grep -a 'noise attack' "$log" | sed 's/.* by //' | sort | uniq -c
  grep -a -i 'error' "$log" | head -3
} | tee "$S/attacks-$1.txt"
./rig.sh stop perf >/dev/null 2>&1
