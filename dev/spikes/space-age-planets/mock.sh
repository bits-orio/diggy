#!/usr/bin/env bash
# Capture a mock scene from the client launch.sh started.
#   mock.sh still <scene>   -> $OUT/shots/<scene>*.png
#   mock.sh film <scene>    -> $OUT/videos/<scene>.mp4 (+ poster .jpg)
#   mock.sh lua <code>      -> run console Lua
# OUT defaults to the durable media folder.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEV="$(cd "$HERE/../.." && pwd)"
RUN="$(cd "$DEV/.." && pwd)/.run/gui"
SO="$RUN/userdata/script-output"
OUT="${OUT:-/data/src/mts-promo-media/diggy-space-age-mocks/real}"
THREADS=$(( $(nproc) - 2 ))
mkdir -p "$OUT/shots" "$OUT/videos" "$OUT/frames"
fail() { echo "FAIL: $*"; exit 1; }
errors() { grep -n -E "Error|stack traceback" "$RUN/client.log" | grep -v "_TEST " | tail -5; }
# Send a console command and confirm its start marker reached the log;
# a command is occasionally dropped, so resend up to three times.
send() { # <lua> <marker>
  local before; before=$(grep -c "$2\$" "$RUN/client.log")
  for _ in 1 2 3; do
    "$DEV/gui-drive.sh" lua "$1" >/dev/null 2>&1 </dev/null
    for _ in $(seq 1 20); do
      [ "$(grep -c "$2\$" "$RUN/client.log")" -gt "$before" ] && return 0
      sleep 0.5
    done
  done
  return 1
}
case "$1" in
  lua) "$DEV/gui-drive.sh" lua "$2" ;;
  still)
    n="$2"; before=$(grep -c "MOCK_BUILT $n$" "$RUN/client.log")
    rm -f "$SO/shots/$n.png" "$SO/shots/$n"-*.png
    send "remote.call('mocks','still','$n')" "MOCK_STILL_START $n" || fail "still $n never started"
    for _ in $(seq 1 120); do
      [ "$(grep -c "MOCK_BUILT $n$" "$RUN/client.log")" -gt "$before" ] && break
      e=$(errors); [ -n "$e" ] && fail "$e"; sleep 0.5
    done
    sleep 3
    ls "$SO/shots/$n"*.png >/dev/null 2>&1 || fail "no shot for $n ($(errors))"
    cp "$SO/shots/$n"*.png "$OUT/shots/"; ls "$OUT/shots/$n"*.png ;;
  film)
    n="$2"; rm -rf "$SO/frames/$n"; before=$(grep -c "MOCK_DONE $n " "$RUN/client.log")
    send "remote.call('mocks','film','$n')" "MOCK_FILM_START $n" || fail "film $n never started"
    for _ in $(seq 1 1200); do
      [ "$(grep -c "MOCK_DONE $n " "$RUN/client.log")" -gt "$before" ] && break
      e=$(errors); [ -n "$e" ] && fail "$e"; sleep 1
    done
    [ "$(grep -c "MOCK_DONE $n " "$RUN/client.log")" -gt "$before" ] || fail "film $n did not finish"
    sleep 5
    rm -rf "$OUT/frames/$n"; cp -r "$SO/frames/$n" "$OUT/frames/$n"
    ffmpeg -y -loglevel error -threads "$THREADS" -framerate "${FPS:-30}" -i "$OUT/frames/$n/f%05d.png" \
      -vf "scale=trunc(iw/2)*2:trunc(ih/2)*2" -c:v libx264 -pix_fmt yuv420p -crf 26 -preset slow \
      -movflags +faststart "$OUT/videos/$n.mp4" || fail ffmpeg
    last=$(ls "$OUT/frames/$n" | tail -1)
    ffmpeg -y -loglevel error -i "$OUT/frames/$n/$last" -q:v 4 "$OUT/videos/$n.jpg"
    ls -la "$OUT/videos/$n.mp4" ;;
  *) echo "usage: mock.sh still|film <scene> | lua <code>"; exit 1 ;;
esac
