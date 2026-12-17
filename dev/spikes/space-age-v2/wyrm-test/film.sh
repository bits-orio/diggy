#!/usr/bin/env bash
# Film one Magma Wyrm take on the spike rig (rig.sh): builds demo_wyrm
# <variant>, switches the player to a spectator over the pocket (offset
# dx, dy from its centre), hides the GUI, ALT mode on, records <secs> of
# realtime video with game audio.
#   film.sh <variant> <secs> <out.mp4> [zoom] [dx] [dy]
# Rig name: $RIG_NAME (default wyrm3). Start it first:
#   RIG_MODULES="devtools demos lava2 wyrm" rig.sh start wyrm3
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RIG="$HERE/../rig.sh"
NAME="${RIG_NAME:-wyrm3}"
V="$1"; SECS="$2"; OUT="$3"; ZOOM="${4:-0.6}"; DX="${5:-0}"; DY="${6:-0}"
"$RIG" lua "$NAME" "local p=game.player; if p.character == nil and p.controller_type ~= defines.controllers.spectator then p.set_controller{type=defines.controllers.spectator} end; local i=remote.call('diggy-v2','demo_wyrm',p.index,'$V'); p.set_controller{type=defines.controllers.spectator}; p.teleport({i.x+$DX, i.y+$DY}); remote.call('diggy-v2','cinema',p.index,$ZOOM); p.game_view_settings.show_entity_info=true"
"$RIG" record "$NAME" "$SECS" "$OUT"
