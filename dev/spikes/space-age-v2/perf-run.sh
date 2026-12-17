#!/usr/bin/env bash
# perf-run.sh <label>: build the stress world (demo_perf) on a rig named
# "perf", let it settle 15 s, then profile 3600 ticks per module through the
# bus (remote bus_profile) and print the BUS_PROF lines.
#   RIG_MODULES="none" perf-run.sh core   baseline without the v2 modules
#   PRE='storage.noise_gain_boost = 0' perf-run.sh quiet   a __diggy__ command first
#   EXTRA='<lua>' perf-run.sh spill   run with the profile start (level context)
#   AWE_COUNT=1 perf-run.sh count   also count AWE's is_open calls by caller
#     ("AWE_OPEN" lines; the counting itself costs time: not for figures)
# Output and screenshots: .run/perf/ (the rig is stopped afterwards).
# With Alien Wildlife Enemies staged (rig.sh does by default) its own bus is
# profiled too ("awe-dev" bus_profile): its lines come from
# @__alien-wildlife-enemies__, Diggy's from @__diggy__.
set -uo pipefail
cd "$(dirname "$0")"
S="$(cd ../../.. && pwd)/.run/perf"; mkdir -p "$S"
./rig.sh stop perf >/dev/null 2>&1
./rig.sh start perf 1280x720 | tail -1
./rig.sh lua perf 'local p=game.player; if p.character then p.character.destroy() end; p.set_controller{type=defines.controllers.god}; remote.call("diggy-v2","demo_perf",p.index); remote.call("diggy-v2","open_blob",1,-40,-40,20); log("CHUTE_OPEN "..tostring(pcall(remote.call,"diggy-dev","open_chute",1,-40,-40)))' >/dev/null 2>&1
./rig.sh record perf 15 $S/settle.mp4 >/dev/null 2>&1
[ -n "${PRE:-}" ] && ./rig.sh lua perf "__diggy__ $PRE" >/dev/null 2>&1
./rig.sh lua perf "remote.call(\"diggy-v2\",\"bus_profile\",3600); if remote.interfaces[\"awe-dev\"] then remote.call(\"awe-dev\",\"bus_profile\",3600) end; log(\"PSTART \"..game.tick) ${AWE_COUNT:+; remote.call(\"awe-dev\",\"count_open\",true)} ${EXTRA:-}" >/dev/null 2>&1
t0=$(date +%s)
./rig.sh record perf 68 $S/perf-$1.mp4 >/dev/null 2>&1
./rig.sh lua perf 'remote.call("diggy-v2","bus_profile_dump"); if remote.interfaces["awe-dev"] then remote.call("awe-dev","bus_profile_dump") end; if remote.interfaces["awe-dev"] and remote.interfaces["awe-dev"].count_open_dump then remote.call("awe-dev","count_open_dump") end; log("PNOW "..game.tick)' >/dev/null 2>&1
echo "wall $(( $(date +%s)-t0 ))s"
grep -a "DEMO_PERF\|CHUTE_OPEN\|PSTART\|PNOW\|BUS_PROF\|AWE_OPEN\|Error" "$(./rig.sh log perf)" | sed 's/.*Script //; s/^.*DEMO_PERF/DEMO_PERF/' | grep -v "^local p=" > $S/prof-$1.txt
./rig.sh shot perf $S/perf-$1.png >/dev/null
./rig.sh stop perf >/dev/null 2>&1
cat $S/prof-$1.txt
