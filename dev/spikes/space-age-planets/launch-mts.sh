#!/usr/bin/env bash
# Start a Space Age client with Diggy + the mock-scene mod on a private X
# display (same run folder as dev/run-gui.sh, so dev/gui-drive.sh drives it).
# Pinned to all cores but two (the user keeps two for browsing).
#   usage: launch.sh            then: mock.sh still|film <scene>
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEV="$(cd "$HERE/../.." && pwd)"
# shellcheck source=../../harness-lib.sh
. "$DEV/harness-lib.sh"
# shellcheck source=../../vdisplay.sh
. "$DEV/vdisplay.sh"
RUN="$REPO/.run/gui"
SIZE="${GUI_SIZE:-1280x720}"
CORES="${MOCK_CORES:-2-$(( $(nproc) - 1 ))}"
[ -f "$RUN/pid" ] && "$DEV/gui-drive.sh" stop >/dev/null 2>&1
# gui-drive's wait uses inotify (tail --pid -f), which fails when the watch
# limit is used up; poll until the old client has really released its lock.
for _ in $(seq 1 120); do
  pgrep -f -- "--config $RUN/config.ini" >/dev/null || break; sleep 0.5
done
sleep 1
mkdir -p "$RUN"; rm -f "$RUN/world.zip" "$RUN/client.log"
rm -rf "$RUN/userdata/script-output"
harness_world "$RUN/harness-world"
harness_config "$RUN" graphics
harness_stage "$RUN" space-age "$RUN/harness-world" "$HERE/diggy-sa-film" || exit 1
# M1: Multi-Team Support, committed tree only.
mkdir -p "$RUN/mods/multi-team-support"
git -C "$HOME/src/mods/multi-team-support" archive HEAD | tar -x -C "$RUN/mods/multi-team-support"
python3 - "$RUN/mods/mod-list.json" <<'PY'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
d["mods"].append({"name": "multi-team-support", "enabled": True})
json.dump(d, open(p, "w"), indent=1)
PY
taskset -c "$CORES" "$FACTORIO" --config "$RUN/config.ini" --create "$RUN/world.zip" --mod-directory "$RUN/mods" \
  --map-gen-seed 1 > "$RUN/create.log" 2>&1 || { tail -20 "$RUN/create.log"; exit 1; }
vdisplay_start "$RUN" "$SIZE" || exit 1
nohup taskset -c "$CORES" "$FACTORIO" --config "$RUN/config.ini" --mod-directory "$RUN/mods" \
  --window-size "$SIZE" --disable-audio --load-game "$RUN/world.zip" > "$RUN/client.log" 2>&1 &
PID=$!; echo "$PID" > "$RUN/pid"
for _ in $(seq 1 240); do
  grep -q HARNESS_READY "$RUN/client.log" 2>/dev/null && { echo "pid=$PID display=$DISPLAY ready"; exit 0; }
  kill -0 "$PID" 2>/dev/null || { echo "client exited:"; tail -20 "$RUN/client.log"; exit 1; }
  grep -q "Failed to load mods" "$RUN/client.log" 2>/dev/null && { grep -A3 "Failed to load mods" "$RUN/client.log"; "$DEV/gui-drive.sh" stop >/dev/null 2>&1; exit 1; }
  sleep 0.5
done
echo "client not ready after 120 s"; exit 1
