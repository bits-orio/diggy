#!/usr/bin/env bash
# Headless test of the Gleba creatures: stages a copy of the worktree with
# only the devtools/demos/gleba v2 modules (so other agents' unfinished
# modules can't interfere), adds the test mod, runs each variant.
#   dev/spikes/space-age-v2/gleba-test/run.sh [variant ...]   (default: kill exit swarm)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$(cd "$HERE/../../../.." && pwd)"
T="${GLEBA_STAGE:-$SRC/.run/gleba-stage}"
mkdir -p "$T"
rsync -a --delete --exclude .run --exclude .git "$SRC/" "$T/"
# GLEBA_OVERLAY=<dir>: copied over the staged tree (e.g. placeholder sheets)
[ -n "${GLEBA_OVERLAY:-}" ] && cp -r "$GLEBA_OVERLAY"/. "$T/"
python3 - "$T" <<'PY'
import re, sys, os
root = sys.argv[1]
for rel, names in (("scripts/v2/modules.lua", ["devtools", "demos", "gleba"]), ("prototypes/v2/init.lua", ["gleba"])):
    p = os.path.join(root, rel); s = open(p).read()
    s = re.sub(r'(local (?:MODULES|FILES) = \{\n)(.*?)(\})', lambda m: m.group(1) + "".join('    "%s",\n' % n for n in names) + m.group(3), s, flags=re.S)
    open(p, "w").write(s)
PY
echo 'TEST_MOD=diggy-gleba-test' >> "$T/dev/harness.conf"
mkdir -p "$T/dev/mods"; rm -rf "$T/dev/mods/diggy-gleba-test"; cp -r "$HERE/diggy-gleba-test" "$T/dev/mods/"
rc=0
for v in "${@:-kill exit swarm}"; do
  for one in $v; do
    echo "== variant $one"
    (cd "$T" && HARNESS_ARG="$one" HARNESS_TICKS=3700 HARNESS_RUN="$T/.run/t-$one" dev/run-tests.sh space-age) || rc=1
    grep -h "DIGGY_TEST" "$T/.run/t-$one"/space-age/*.log 2>/dev/null | sed 's/^.*DIGGY_TEST/DIGGY_TEST/' | sort -u
  done
done
exit $rc
