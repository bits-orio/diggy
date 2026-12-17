#!/usr/bin/env bash
# Headless test of the Magma Wyrm: stages a copy of the worktree with only
# the devtools/demos/wyrm v2 modules (plus lava2/skylights, whose sprites
# core scripts draw), adds the test mod, runs each case. Exit status is the
# harness's: non-zero on any failed check or Lua error.
#   dev/spikes/space-age-v2/wyrm-test/run.sh [case ...]   (default: cross kill ghost)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$(cd "$HERE/../../../.." && pwd)"
T="${WYRM_STAGE:-$SRC/.run/wyrm-stage}"
mkdir -p "$T"
rsync -a --delete --exclude .run --exclude .git "$SRC/" "$T/"
python3 - "$T" <<'PY'
import re, sys, os
root = sys.argv[1]
for rel, names in (("scripts/v2/modules.lua", ["devtools", "demos", "lava2", "skylights", "wyrm"]),
                   ("prototypes/v2/init.lua", ["fauna_sounds", "fauna_damage", "lava2", "skylights", "wyrm"])):
    p = os.path.join(root, rel); s = open(p).read()
    s = re.sub(r'(local (?:MODULES|FILES) = \{\n)(.*?)(\})', lambda m: m.group(1) + "".join('    "%s",\n' % n for n in names) + m.group(3), s, flags=re.S)
    open(p, "w").write(s)
PY
echo 'TEST_MOD=diggy-wyrm-test' >> "$T/dev/harness.conf"
mkdir -p "$T/dev/mods"; rm -rf "$T/dev/mods/diggy-wyrm-test"; cp -r "$HERE/diggy-wyrm-test" "$T/dev/mods/"
rc=0
for one in ${@:-cross kill ghost}; do
  echo "== case $one"
  (cd "$T" && HARNESS_ARG="$one" HARNESS_TICKS=3700 HARNESS_RUN="$T/.run/t-$one" taskset -c 2-$(( $(nproc) - 1 )) dev/run-tests.sh space-age) || rc=1
  grep -h "DIGGY_TEST" "$T/.run/t-$one"/space-age/*.log 2>/dev/null | sed 's/^.*DIGGY_TEST/DIGGY_TEST/' | sort -u
done
exit $rc
