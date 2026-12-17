#!/usr/bin/env bash
# fulgora-check.sh [rig-name]: the Fulgora fauna (now the standalone AWE mod,
# no Diggy) on a private rig (Space Age client, game sound to a private sink):
# it uses AWE's own rig, ~/src/mods/alien-wildlife-enemies/dev/rig.sh. Exits non-zero on any failed check or
# any Lua error. Steps:
#   1. selftest (the removed fulgora_selftest remote is replaced by checks done
#      here: prototypes exist, remote "awe" has wave/flyer/boss for fulgora,
#      "awe-dev" fulgora_stats answers): FULGORA_TEST PASS/FAIL ... DONE
#   2. walls: a mimic, skitters and a wraith let loose next to a stone-wall
#      line and a powered grid for 40 s; every wall keeps full health
#      (FULGORA_WALLS ok/FAIL), the grid takes damage (proof they attacked)
#   3. CPU: bus profile 3600 ticks with dormant mimics and heaps only
#      (nothing awake), then 3600 ticks with one mimic and one wraith awake
#      (BUS_PROF fulgora lines; reported, not judged)
# Output: .run/rig-<name>/check.txt
set -uo pipefail
cd "$(dirname "$0")"
RIGSH=~/src/mods/alien-wildlife-enemies/dev/rig.sh
NAME="${1:-awefulgcheck}"
LOG() { "$RIGSH" log "$NAME"; }
fail=0
free_mb=$(free -m | awk '/Mem:/{print $7}')
[ "$free_mb" -gt 11000 ] || { echo "not enough free memory ($free_mb MB)"; exit 1; }
trap '"$RIGSH" stop "$NAME" >/dev/null 2>&1' EXIT
"$RIGSH" start "$NAME" 1280x720 | tail -1 || exit 1
# every step runs in a pcall so a failing step is logged, not lost in the console
L() { "$RIGSH" lua "$NAME" "local ok, err = pcall(function() $1 end); if not ok then log('FULGORA_STEP_ERROR ' .. tostring(err)) end" >/dev/null 2>&1; }
# the player lands on Fulgora's own surface (an ordinary open-world map)
L 'local pl=game.planets.fulgora; local sf=pl.surface or pl.create_surface(); sf.request_to_generate_chunks({0,0},4); sf.force_generate_chunk_requests(); game.player.teleport({0,0},sf); game.player.character.destructible=false'
sleep 2
L 'local f=0; local function chk(n,ok) if ok then log("FULGORA_TEST PASS "..n) else f=f+1; log("FULGORA_TEST FAIL "..n) end end; for _,n in pairs{"awe-scrap-skitter","awe-scrap-skitter-calm","awe-arc-wraith","awe-arc-wraith-calm","awe-scrap-mimic","awe-scrap-mimic-calm","awe-scrap-heap"} do chk("proto_"..n, prototypes.entity[n]~=nil) end; local h=remote.call("awe","has","fulgora"); chk("has_roles", h.wave and h.flyer and h.boss); chk("stats", type(remote.call("awe-dev","fulgora_stats"))=="table"); log("FULGORA_TEST DONE fails="..f)'
sleep 2
# 2. walls
L 'local p=game.player; local c=remote.call("awe-dev","demo","fulgora",p.index,"mimic"); storage.fc=c; p.character.destructible=false'
sleep 3
L 'local s=game.player.surface; local c=storage.fc; local w=s.find_entities_filtered{name="stone-wall",position=c,radius=20}; local n=0; for _,e in pairs(s.find_entities_filtered{force="player",position=c,radius=20}) do if e.type~="wall" and e.type~="character" and e.health then n=n+1 end end; storage.fn0=n; log("FULGORA_WALLS_BEFORE walls="..#w.." others="..n); remote.call("awe-dev","raid",s.index,c.x+4,c.y,3,0.5)'
sleep 40
L 'local s=game.player.surface; local c=storage.fc; local w=s.find_entities_filtered{name="stone-wall",position=c,radius=20}; local hurt=0; for _,e in pairs(w) do if e.health<e.max_health then hurt=hurt+1 end end; local gone=0; local m=s.find_entities_filtered{force="player",position=c,radius=20}; local dmg, alive=0, 0; for _,e in pairs(m) do if e.health and e.type~="wall" and e.type~="character" then alive=alive+1; if e.health<e.max_health then dmg=dmg+1 end end end; dmg=dmg+(storage.fn0-alive); log("FULGORA_WALLS walls="..#w.." hurt="..hurt.." damaged_other="..dmg.." stats="..serpent.line(remote.call("awe-dev","fulgora_stats")))'
sleep 2
# 3. CPU: idle (dormant only), then one mimic + one wraith awake
L 'local s=game.player.surface; for _,e in pairs(s.find_entities_filtered{force="enemy"}) do e.destroy() end; local c=storage.fc; for i=0,5 do s.create_entity{name="awe-scrap-mimic-dormant-"..(1+i%4),position={c.x+8+i*3,c.y-10},force="enemy"}; s.create_entity{name="awe-scrap-heap",position={c.x+8+i*3,c.y-13}} end; game.player.teleport({c.x-30,c.y}); remote.call("awe-dev","bus_profile",3600); log("FULGORA_PROF_IDLE start "..game.tick)'
sleep 64
# a fresh grid to feed on and buildings to hunt, one mimic and one wraith
L 'remote.call("awe-dev","bus_profile_dump"); local s=game.player.surface; local c=storage.fc; for i=0,3 do local a=s.create_entity{name="accumulator",position={c.x-10+i*2,c.y+10},force="player"}; if a then a.energy=5e6 end end; for i=0,4 do s.create_entity{name="medium-electric-pole",position={c.x-12+i*5,c.y+8},force="player"}; s.create_entity{name="small-lamp",position={c.x-12+i*5,c.y+12},force="player"} end; for i=0,5 do s.create_entity{name="wooden-chest",position={c.x+6+i,c.y-6},force="player"} end; game.player.teleport({c.x-30,c.y}); log("FULGORA_SPAWN mimic="..tostring(remote.call("awe-dev","fulgora_spawn",s.index,"mimic",c.x+8,c.y-3)).." wraith="..tostring(remote.call("awe-dev","fulgora_spawn",s.index,"wraith",c.x-6,c.y+3))); remote.call("awe-dev","bus_profile",3600); log("FULGORA_PROF_AWAKE start "..game.tick)'
sleep 64
L 'remote.call("awe-dev","bus_profile_dump"); log("FULGORA_AWAKE_STATS "..serpent.line(remote.call("awe-dev","fulgora_stats"))); log("FULGORA_CHECK_END")'
sleep 2
OUT="$(dirname "$(LOG)")/check.txt"
grep -a "FULGORA_\|BUS_PROF over\|BUS_PROF fulgora\|Error\|stack traceback" "$(LOG)" | sed 's/^.*:[0-9]*: //' > "$OUT"
cat "$OUT"
grep -q "FULGORA_TEST DONE" "$OUT" || { echo "FAIL: selftest did not finish"; fail=1; }
grep -q "FULGORA_TEST FAIL" "$OUT" && { echo "FAIL: selftest"; fail=1; }
grep -q "FULGORA_WALLS walls=[1-9][0-9]* hurt=0 damaged_other=[1-9]" "$OUT" || { echo "FAIL: walls hurt or nothing attacked"; fail=1; }
grep -qa "Error\|stack traceback" "$(LOG)" && { echo "FAIL: Lua/engine error in log"; fail=1; }
grep -q "FULGORA_CHECK_END" "$OUT" || { echo "FAIL: run did not finish"; fail=1; }
grep -q "FULGORA_STEP_ERROR" "$OUT" && { echo "FAIL: a step errored"; fail=1; }
[ $fail -eq 0 ] && echo "FULGORA CHECK PASS" || echo "FULGORA CHECK FAIL"
exit $fail
