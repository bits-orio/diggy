#!/usr/bin/env bash
# Diggy under Multi-Team Support with real teams. A headless server runs a
# fresh Space Age map (seed 1, made with non-default resource sliders) with
# Diggy, MTS (its committed master, DEPS in harness.conf) and
# dev/mods/diggy-mts-test. One graphical client on a private X display
# (dev/vdisplay.sh) joins as "tester" and starts a team through MTS's landing
# pen; the server digs that team's Nauvis. The client leaves, joins again as
# "tester2" and starts a second team, which is dug too. Last the server digs
# the same ground on the main map and checks every team found the same ore
# and wells there, tile for tile and amount for amount.
#
#   usage: dev/run-mts.sh [space-age|base]   (default: space-age)
#   MTS_DIR=<dir>         the MTS checkout (default ~/src/mods/multi-team-support)
#   HARNESS_PORT=<port>   server port (default: a free port the game picks)
#
# Exit status is non-zero on any DIGGY_TEST FAIL, a missing DIGGY_TEST DONE, a
# Lua or engine error, a desync or a failed step. Everything it started
# (client, server, display) is stopped on exit, also on failure. Logs and
# screenshots: .run/scen/mts/.
set -uo pipefail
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
SET="${1:-space-age}"
trap scen_cleanup EXIT
trap 'exit 130' INT TERM

# Click the landing pen's "Start a new team" until MTS reports the team.
claim_team() {
  local attempt
  "$DEV/gui-drive.sh" click "${WELCOME_CLOSE[@]}"; sleep 0.5
  for attempt in 1 2 3; do
    scen_mark
    "$DEV/gui-drive.sh" click "${PEN_BUTTON[@]}"
    if scen_wait "${ABBR}_TEST STEP fixtures: " 20; then
      echo "  $SCEN_NAME claimed $(scen_line "${ABBR}_TEST STEP fixtures: " | sed -E 's/.*team=//')"
      return 0
    fi
    scen_shot "claim-$SCEN_NAME-$attempt"
  done
  return 1
}

run() {
  RUN="$REPO/.run/scen/mts"; SCEN_MODS="$RUN/mods"; CLIENT_N=0
  rm -rf "$RUN"; mkdir -p "$RUN/server" "$RUN/shots"
  echo "== mts ($SET)"
  scen_preflight || return 1
  harness_stage "$RUN" "$SET" "$TEST_MOD_DIR" || return 1
  # Sliders a team world would not have on its own (it starts from the
  # planet's defaults): only reading them from the main Nauvis makes teams match.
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

  scen_client_setup; scen_client_start || return 1
  claim_team || return 1
  scen_step "/dmt dig" dug 120 || return 1
  echo "  $(scen_line "${ABBR}_TEST STEP dug")"
  scen_client_stop

  SCEN_NAME="tester2"
  scen_client_setup; scen_client_start || return 1
  claim_team || return 1
  scen_step "/dmt dig" dug 120 || return 1
  echo "  $(scen_line "${ABBR}_TEST STEP dug")"
  scen_client_stop

  scen_step "/dmt finish" finished 120 || return 1
}

run; status=$?
scen_cleanup
scen_evaluate mts || status=1
exit $status
