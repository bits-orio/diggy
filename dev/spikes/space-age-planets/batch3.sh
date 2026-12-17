#!/usr/bin/env bash
# Real-engine probes: frozen broods (Q3) and tungsten struts (P4).
cd "$(dirname "$0")"
set -o pipefail
export OUT=/data/src/mts-promo-media/diggy-space-age-mocks/real
for f in real_frozen_aquilo real_struts_nauvis; do
  ./launch.sh | tail -1 || { echo LAUNCH_FAILED; exit 1; }
  timeout 1500 ./mock.sh film $f 2>&1 | tail -1
  grep -E 'PROBE|traceback' ../../../.run/gui/client.log | sed 's/.*Script @[^ ]* //' | tail -3
done
../../gui-drive.sh stop >/dev/null 2>&1
echo BATCH_DONE
