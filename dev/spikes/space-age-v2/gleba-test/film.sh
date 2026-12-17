#!/usr/bin/env bash
# Film one Gleba take on the spike rig (rig.sh): builds demo_gleba <variant>,
# switches the player to a spectator over the pocket, records <secs> of
# realtime video with game audio.
#   film.sh <variant> <secs> <out.mp4> [zoom] [dy]
# The rig must be running: RIG_MODULES="devtools demos gleba" rig.sh start gleba
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RIG="$HERE/../rig.sh"
V="$1"; SECS="$2"; OUT="$3"; ZOOM="${4:-0.5}"; DY="${5:-2}"
"$RIG" lua gleba "remote.call('diggy-v2','gleba_stop'); local p=game.player; local i=remote.call('diggy-v2','demo_gleba',p.index,'$V'); p.set_controller{type=defines.controllers.spectator}; local cam=i.cam or i; p.teleport({cam.x, cam.y+$DY}); p.force.cancel_current_research(); p.force.research_queue={}; remote.call('diggy-v2','cinema',p.index,$ZOOM); p.game_view_settings.show_entity_info=true"
sleep 0.5
"$RIG" record gleba "$SECS" "$OUT"
