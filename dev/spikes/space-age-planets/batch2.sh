#!/usr/bin/env bash
# Re-take Gleba and Vulcanus digs with planet-themed dig spawns.
cd "$(dirname "$0")"
set -o pipefail
for p in gleba vulcanus; do
  ./launch.sh | tail -1 || { echo LAUNCH_FAILED; exit 1; }
  OUT=/data/src/mts-promo-media/diggy-space-age-mocks/real timeout 1500 ./mock.sh film real_dig_$p 2>&1 | tail -1
  grep -E 'Error|traceback' ../../../.run/gui/client.log | head -3
done
../../gui-drive.sh stop >/dev/null 2>&1
echo BATCH_DONE
