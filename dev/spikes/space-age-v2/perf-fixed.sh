#!/usr/bin/env bash
# perf-fixed.sh <label>: perf-run.sh's stress world (demo_perf), but on fixed
# game ticks so runs are comparable: the world is built at tick BUILD (900),
# the bus profilers (Diggy's, and AWE's when it is staged) start at PROF
# (1800) and dump 3600 ticks later. Noise attacks roll on their tick, so
# with perf-run.sh (timed by wall clock) every run fights a different
# battle; here a build replays the same one. Output: .run/perf/fixed-<label>.txt.
#   AWE_COUNT=1   also count AWE's is_open callers (costs time: not for figures)
set -uo pipefail
cd "$(dirname "$0")"
S="$(cd ../../.. && pwd)/.run/perf"; mkdir -p "$S"
BUILD=900; PROF=1800; END=$((PROF + 3600))
./rig.sh stop perf >/dev/null 2>&1
./rig.sh start perf 1280x720 | tail -1
./rig.sh lua perf "local p=game.player; local B, P, E = $BUILD, $PROF, $END; local awe = remote.interfaces['awe-dev']; script.on_nth_tick(60, function(e) if e.tick == B then if p.character then p.character.destroy() end; p.set_controller{type=defines.controllers.god}; remote.call('diggy-v2','demo_perf',p.index); remote.call('diggy-v2','open_blob',1,-40,-40,20); log('PBUILD '..e.tick) elseif e.tick == P then remote.call('diggy-v2','bus_profile',3600); if awe then remote.call('awe-dev','bus_profile',3600); if '${AWE_COUNT:-}' ~= '' then remote.call('awe-dev','count_open',true) end end; log('PSTART '..e.tick) elseif e.tick == E then remote.call('diggy-v2','bus_profile_dump'); if awe then remote.call('awe-dev','bus_profile_dump'); if awe.count_open_dump then remote.call('awe-dev','count_open_dump') end end; log('PNOW '..e.tick); log('PERF_FIXED_DONE'); script.on_nth_tick(60, nil) end end); log('PSCHEDULED '..game.tick)" >/dev/null 2>&1
LOG="$(./rig.sh log perf)"
# console chunks log with the command text as their name: match ":1: <word>"
sched=$(grep -ao ":1: PSCHEDULED [0-9]*" "$LOG" | sed 's/.*PSCHEDULED //' | head -1)
[ -n "$sched" ] || { echo "schedule not accepted"; ./rig.sh stop perf; exit 1; }
[ "${sched:-99999}" -lt "$BUILD" ] || { echo "too late: scheduled at tick $sched"; ./rig.sh stop perf; exit 1; }
t0=$(date +%s)
until grep -aq ":1: PERF_FIXED_DONE" "$LOG"; do
  kill -0 "$(cat "$(dirname "$LOG")/pid")" 2>/dev/null || { echo "client died"; break; }
  [ $(( $(date +%s) - t0 )) -gt 400 ] && { echo "timeout"; break; }
  sleep 2
done
grep -a "DEMO_PERF\|:1: P[A-Z]* [0-9]\|BUS_PROF\|AWE_OPEN\|Error" "$LOG" | sed 's/.*:1: //; s/.*Script //; s/^.*DEMO_PERF/DEMO_PERF/' > "$S/fixed-$1.txt"
./rig.sh stop perf >/dev/null 2>&1
cat "$S/fixed-$1.txt"
