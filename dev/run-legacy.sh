#!/usr/bin/env bash
# Old-save test: a save made with the previous Diggy release still loads and
# keeps working with the code in this tree.
#   1. makes a save with OLD_REF's code (default: the newest tag), digging into
#      the rock and, with Space Age, visiting Vulcanus (dev/mods/diggy-legacy-test)
#   2. loads it with this tree (its version raised to 99.0.0 in the staged copy,
#      so on_configuration_changed runs like it does after a real update) and
#      checks what the update promises: the world keeps its shape, digging and
#      collapses still work, new planets are caves.
#   usage: dev/run-legacy.sh [base|space-age ...]   (default: both)
#   OLD_REF=<git ref>   the previous release's code (default: newest tag)
#   HARNESS_RUN=<dir>   run folder (default .run/legacy)
# Exit status is non-zero on any failed check, engine or Lua error, or a
# missing DONE line. Pin with taskset when running next to other jobs.
set -uo pipefail
# shellcheck source=harness-lib.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/harness-lib.sh"
RUN="${HARNESS_RUN:-$REPO/.run/legacy}"
OLD_REF="${OLD_REF:-$(git -C "$REPO" describe --tags --abbrev=0 2>/dev/null || echo master)}"
WANT=("$@"); [ ${#WANT[@]} -eq 0 ] && WANT=(base space-age)
TEST_SRC="$DEV_DIR/mods/diggy-legacy-test"

stage() { # <mods dir> <set> <old|new>
  local mods="$1" set="$2" which="$3" dlc=false names=("$MOD" diggy-legacy-test)
  rm -rf "$mods"; mkdir -p "$mods/$MOD"
  if [ "$which" = old ]; then
    git -C "$REPO" archive "$OLD_REF" | tar -x -C "$mods/$MOD"
  else
    rsync -a --exclude .git --exclude .run --exclude dev --exclude docs --exclude tools "$REPO/" "$mods/$MOD/"
    sed -i -E 's/("version": *")[^"]+"/\199.0.0"/' "$mods/$MOD/info.json"
    mkdir -p "$mods/diggy-dev"; rsync -a "$DEV_DIR/mods/diggy-dev/" "$mods/diggy-dev/"; names+=(diggy-dev)
  fi
  harness_patch_version "$mods/$MOD"
  mkdir -p "$mods/diggy-legacy-test"; rsync -a "$TEST_SRC/" "$mods/diggy-legacy-test/"
  [ "$which" = new ] && sed -i -E 's/("version": *")[^"]+"/\10.1.1"/' "$mods/diggy-legacy-test/info.json"
  [ "$set" = space-age ] && dlc=true
  python3 - "$mods/mod-list.json" "$dlc" "${names[@]}" <<'PY'
import json, sys
path, dlc, names = sys.argv[1], sys.argv[2] == "true", sys.argv[3:]
mods = [{"name": "base", "enabled": True}]
mods += [{"name": n, "enabled": dlc} for n in ("elevated-rails", "quality", "space-age")]
mods += [{"name": n, "enabled": True} for n in names]
json.dump({"mods": mods}, open(path, "w"), indent=1)
PY
}

run_set() { # <set>
  local set="$1" dir="$RUN/$1" status=0 pid
  rm -rf "$dir"; mkdir -p "$dir" "$dir/userdata/saves"; harness_config "$dir"
  cat > "$dir/server-settings.json" <<JSON
{ "name": "legacy", "description": "", "visibility": { "public": false, "lan": false },
  "require_user_verification": false, "auto_pause": false, "autosave_interval": 0, "max_players": 0 }
JSON
  echo "[$set] making the save with $OLD_REF"
  stage "$dir/mods-old" "$set" old
  "$FACTORIO" --config "$dir/config.ini" --create "$dir/make.zip" --mod-directory "$dir/mods-old" --map-gen-seed 1 \
    > "$dir/make-create.log" 2>&1 || { echo "[$set] --create failed"; tail -5 "$dir/make-create.log"; return 1; }
  "$FACTORIO" --config "$dir/config.ini" --mod-directory "$dir/mods-old" --start-server "$dir/make.zip" --port 0 \
    --server-settings "$dir/server-settings.json" > "$dir/make.log" 2>&1 &
  pid=$!
  for _ in $(seq 1 240); do
    grep -q "DIGGY_LEGACY SAVED" "$dir/make.log" && break
    kill -0 $pid 2>/dev/null || break
    sleep 0.5
  done
  sleep 1; kill $pid 2>/dev/null; sleep 1; kill -9 $pid 2>/dev/null
  grep -q "DIGGY_LEGACY SAVED" "$dir/make.log" || { echo "[$set] the old Diggy never saved"; tail -15 "$dir/make.log"; return 1; }
  grep -h "DIGGY_LEGACY old" "$dir/make.log" | sed -E 's/^.*DIGGY_LEGACY /  /'
  local errs; errs=$(harness_errors "$dir/make.log" "$dir/make-create.log"); [ -n "$errs" ] && { echo "$errs" | head | sed 's/^/  OLD ERROR: /'; status=1; }
  local save="$dir/userdata/saves/legacy.zip"
  [ -f "$save" ] || { echo "[$set] no save at $save"; return 1; }
  echo "[$set] loading it with this tree"
  stage "$dir/mods-new" "$set" new
  "$FACTORIO" --config "$dir/config.ini" --test-save "$save" --test-ticks 1500 --mod-directory "$dir/mods-new" \
    > "$dir/load.log" 2>&1 || { echo "[$set] --test-save failed"; status=1; }
  grep -h "DIGGY_LEGACY \(PASS\|FAIL\)" "$dir/load.log" | sed -E 's/^.*DIGGY_LEGACY /  /'
  grep -q "DIGGY_LEGACY DONE" "$dir/load.log" || { echo "  missing DIGGY_LEGACY DONE"; status=1; }
  grep -q "DIGGY_LEGACY FAIL" "$dir/load.log" && status=1
  errs=$(harness_errors "$dir/load.log"); [ -n "$errs" ] && { echo "$errs" | head -20 | sed 's/^/  ERROR: /'; status=1; }
  grep -h "updated on an existing map\|stay as they were" "$dir/load.log" | head -3 | sed 's/^/  /'
  echo "[$set] $([ $status -eq 0 ] && echo ok || echo FAILED)   (logs: $dir)"
  return $status
}

overall=0
for set in "${WANT[@]}"; do run_set "$set" || overall=1; done
[ $overall -eq 0 ] && echo "ALL PASS" || echo "FAILED"
exit $overall
