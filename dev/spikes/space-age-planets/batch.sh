#!/usr/bin/env bash
# W2 spike: real Diggy on each Space Age planet (spawn still + dig film).
cd "$(dirname "$0")"
set -o pipefail
for p in vulcanus fulgora gleba aquilo; do
  ./launch.sh | tail -1 || { echo LAUNCH_FAILED; exit 1; }
  timeout 240 ./mock.sh still real_spawn_$p 2>&1 | tail -1
  timeout 1200 ./mock.sh film real_dig_$p 2>&1 | tail -1
done
../../gui-drive.sh stop >/dev/null 2>&1
echo BATCH_DONE
