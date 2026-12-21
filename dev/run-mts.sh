#!/usr/bin/env bash
# Diggy, Multi-Team Support (MTS, its committed master) and Alien Wildlife
# Enemies (AWE, its working tree) together, with real teams (DEPS in
# harness.conf). A headless server runs a fresh Space Age map (seed 1, made
# with non-default resource sliders) with dev/mods/diggy-mts-test; one
# graphical client on a private X display (dev/vdisplay.sh) plays two
# players in turn, each starting a team through MTS's landing pen.
#   1. "tester" starts team 1: its world is dug for the ore comparison, a
#      burner mine with turrets draws noise attacks (team 1 online), raids
#      come in all four regions, a Fulgora dig brings a light pack, an
#      unsupported hall is opened. Team 1 researches Reinforced flooring.
#   2. "tester2" starts team 2: the same mine draws attacks on team 2 only
#      (team 1 is offline, its machines are quiet), team 1's hall has caved
#      in, and each team's concrete keeps flyers off by its own research.
#   3. The server saves and restarts, tester2 rejoins: research, sealed
#      floor and tracked machines are as before.
#   4. A soak of SOAK seconds (default 600) with tester2 connected and raids
#      out: attacks about once per gap on team 2, none on team 1.
#   5. The main map is dug last and every team found the same ore and wells.
# The logs of server and every client are checked for script and engine
# errors, desyncs and handler mismatches.
#
#   usage: dev/run-mts.sh          (Space Age only: AWE and the regions need it)
#   SOAK=<seconds>        length of the soak (default 600)
#   MTS_DIR=<dir>         the MTS checkout (default ~/src/mods/multi-team-support)
#   HARNESS_PORT=<port>   server port (default: a free port the game picks)
#
# Exit status is non-zero on any DIGGY_TEST FAIL, a missing DIGGY_TEST DONE, a
# Lua or engine error, a desync or a failed step. Everything it started
# (client, server, display) is stopped on exit, also on failure. Logs and
# screenshots: .run/scen/mts/. About 25 minutes with the default soak.
set -uo pipefail
# Copies, not links: clients join many minutes after the server loaded the
# mods, and an edit to a working tree in between would refuse them (ModsMismatch)
export HARNESS_SNAPSHOT="${HARNESS_SNAPSHOT:-1}"
DEV="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=harness-lib.sh
. "$DEV/harness-lib.sh"
# shellcheck source=vdisplay.sh
. "$DEV/vdisplay.sh"
# shellcheck source=scenario-lib.sh
. "$DEV/scenario-lib.sh"
PORT=""   # set by scen_server_start
TEST_MOD_DIR="$DEV/mods/diggy-mts-test"
PEN_BUTTON=(185 139)                                # "Start a new team" at 1280x720, UI scale 1 (MTS dev/run-scenarios.sh)
WELCOME_CLOSE=(846 53)                              # the welcome window's close button
SET="space-age"
SOAK="${SOAK:-600}"
trap scen_cleanup EXIT
trap 'exit 130' INT TERM

# Click the landing pen's "Start a new team" until MTS reports the team;
# sets SURF to the team's Nauvis.
claim_team() {
  local attempt team
  "$DEV/gui-drive.sh" click "${WELCOME_CLOSE[@]}"; sleep 0.5
  for attempt in 1 2 3; do
    scen_mark
    "$DEV/gui-drive.sh" click "${PEN_BUTTON[@]}"
    if scen_wait "${ABBR}_TEST STEP fixtures: " 20; then
      team=$(scen_line "${ABBR}_TEST STEP fixtures: " | sed -E 's/.*team=//')
      SURF="mts-nauvis-${team#team-}"
      echo "  $SCEN_NAME claimed $team ($SURF)"
      return 0
    fi
    scen_shot "claim-$SCEN_NAME-$attempt"
  done
  return 1
}

# A test-mod step from the server console; prints its STEP line.
step() { # <step> [arg]
  scen_step "/dmt $*" "$1" 180 || return 1
  echo "  $(scen_line "${ABBR}_TEST STEP $1" | sed -E 's/.*DIGGY_TEST //')"
}
wait_s() { echo "  waiting $1 s ($2)"; sleep "$1"; }

join_as() { # <name>
  SCEN_NAME="$1"
  scen_client_setup; scen_client_start
}

run() {
  RUN="$REPO/.run/scen/mts"; SCEN_MODS="$RUN/mods"; CLIENT_N=0
  rm -rf "$RUN"; mkdir -p "$RUN/server" "$RUN/shots"
  echo "== mts ($SET, soak ${SOAK} s)"
  scen_preflight || return 1
  harness_stage "$RUN" "$SET" "$TEST_MOD_DIR" || return 1
  # Sliders a team world would not have on its own: only reading them from
  # the main Nauvis would make teams match if MTS did not copy them.
  cat > "$RUN/map-gen-settings.json" <<'JSON'
{ "autoplace_controls": {
    "iron-ore": { "frequency": 1, "size": 1, "richness": 3 },
    "copper-ore": { "frequency": 1, "size": 2, "richness": 1 },
    "crude-oil": { "frequency": 2, "size": 1, "richness": 0.5 } } }
JSON
  harness_config "$RUN/server"
  scen_server_settings "$RUN/server-settings.json"
  "$FACTORIO" --config "$RUN/server/config.ini" --create "$RUN/world.zip" --mod-directory "$SCEN_MODS" \
    --map-gen-seed 1 --map-gen-settings "$RUN/map-gen-settings.json" > "$RUN/create.log" 2>&1 \
    || { tail -20 "$RUN/create.log"; return 1; }
  scen_server_start "$RUN/world.zip" || return 1

  echo "-- 1. team 1"
  join_as tester || return 1
  claim_team || return 1; local s1="$SURF"
  step dig && step base && step watch_start || return 1
  wait_s 150 "noise on $s1"
  step watch_end "$s1" && step raid "$s1" || return 1
  wait_s 8 "raids under way (they leave once nothing is left to hunt)"
  step creatures "$s1" && step fulgora "$s1" || return 1
  wait_s 6 "the Fulgora pack"
  step after_fulgora "$s1" && step collapse "$s1" || return 1
  scen_client_stop

  echo "-- 2. team 2"
  join_as tester2 || return 1
  claim_team || return 1; local s2="$SURF"
  step dig && step base && step watch_start || return 1
  wait_s 150 "noise on $s2 only"
  step watch_end "$s2" && step after_collapse "$s1" && step ladder && step remember || return 1
  scen_client_stop

  echo "-- 3. save and reload"
  scen_server_stop
  scen_server_start "$RUN/world.zip" || return 1
  join_as tester2 || return 1
  step after_load || return 1

  echo "-- 4. soak"
  step soak_start && step raid "$s2" || return 1
  wait_s "$SOAK" "soak with tester2 connected"
  step soak_end "$s2" || return 1
  scen_client_stop

  echo "-- 5. ore"
  step finish || return 1
}

run; status=$?
scen_cleanup
scen_evaluate mts || status=1
exit $status
