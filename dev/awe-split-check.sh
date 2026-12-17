#!/usr/bin/env bash
# awe-split-check.sh: the cave creatures moved to Alien Wildlife Enemies
# (AWE, ~/src/mods/alien-wildlife-enemies). Fails (exit 1) if Diggy still
# requires a creature module or the old fauna seam, names the old fauna
# damage type or host rules, or requires a module that no longer exists.
# Diggy talks to AWE only through remote interfaces ("awe", "awe-dev") and
# its own "awe-host" interface and "awe-host-rules" mod-data.
set -uo pipefail
cd "$(dirname "$0")/.."
mapfile -t FILES < <(ls *.lua; find scripts prototypes -name "*.lua" | sort)
MOVED='scripts\.v2\.(crosser|wyrm|gleba[a-z_]*|fulgora[a-z_]*|cinder[a-z_]*|emberwing|aquilo[a-z_]*|fauna_host)|scripts\.lib\.fauna|prototypes\.v2\.(fauna_[a-z_]+|wyrm[a-z_]*|gleba[a-z_]*|fulgora[a-z_]*|cinder[a-z_]*|aquilo[a-z_]*)'
bad=0
for f in "${FILES[@]}"; do
  while IFS= read -r mod; do
    if [[ "$mod" =~ ^($MOVED)$ ]]; then echo "SPLIT $f requires moved module $mod"; bad=1; continue; fi
    case "$mod" in util|__*) continue ;; esac
    [ -f "${mod//.//}.lua" ] || { echo "SPLIT $f requires missing module $mod"; bad=1; }
  done < <(grep -oE 'require\(\s*"[^"]+"\s*\)' "$f" | sed -E 's/require\(\s*"([^"]+)"\s*\)/\1/')
  grep -nHE '"diggy-fauna"|fauna-host-rules|"fauna-protected"' "$f" | sed 's/^/SPLIT old fauna name: /' && bad=1
done
[ -d graphics/v2/wyrm ] || [ -d sound/v2/fauna ] && { echo "SPLIT creature assets still in Diggy"; bad=1; }
[ $bad -eq 0 ] && echo "awe split clean: ${#FILES[@]} files, no creature modules"
exit $bad
