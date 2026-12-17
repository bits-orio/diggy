#!/usr/bin/env bash
# Real-engine probes: seismic charges (E3) and launch tremor (R2).
cd "$(dirname "$0")"
set -o pipefail
export OUT=/data/src/mts-promo-media/diggy-space-age-mocks/real
for f in real_seismic_nauvis real_tremor_nauvis; do
  ./launch.sh | tail -1 || { echo LAUNCH_FAILED; exit 1; }
  timeout 1500 ./mock.sh film $f 2>&1 | tail -1
  grep -E 'PROBE|SPIKE launch|traceback' ../../../.run/gui/client.log | sed 's/.*Script @[^ ]* //' | tail -3
done
../../gui-drive.sh stop >/dev/null 2>&1
echo BATCH_DONE
